extends Control

const Motion := preload("res://scripts/ui/book_motion.gd")
const TUTORIAL := "res://scenes/practice/grimoire_tutorial.tscn"
const PRACTICE := "res://scenes/practice/practice_room.tscn"
const PLAY := "res://scenes/grimoire_game.tscn"
const Shelf := preload("res://scripts/ui/grimoire_shelf.gd")
var _shelf: Shelf
var _world := Shelf.choose_world()
const POOLS := ["runes/common", "runes/uncommon", "runes/rare", "runes/epic", "runes/legendary", "slot_pieces", "slot_modifiers", "relics"]
var _pending: Array[String] = []
var _warm: Dictionary[String, Resource] = {}
var _target := ""
var _pools_requested := false
var _idle_before := false

func _ready() -> void:
	Motion.arrive($Layout)
	var arrival := get_tree().process_frame if DisplayServer.get_name() == "headless" else RenderingServer.frame_post_draw
	arrival.connect(_wake, CONNECT_ONE_SHOT)
	$Layout/Tutorial.pressed.connect(_open.bind(TUTORIAL))
	$Layout/Practice.pressed.connect(_open.bind(PRACTICE))
	$Layout/Play.pressed.connect(_browse)
	$Layout/Tutorial.grab_focus()
	# The practice board inherits Main. Loading its scene warms both choices
	# without instantiating managers, starting a run or touching history.
	_idle_before = OS.low_processor_usage_mode
	OS.low_processor_usage_mode = true
	for path in Shelf.art_paths(_world):
		_request(path)
	_request(PRACTICE, true)
	_request_shop_art()

func _wake() -> void:
	if is_inside_tree() and _target.is_empty():
		get_node("/root/SoundManager").play_detail(&"chamber_wake")

func _request_shop_art() -> void:
	_request("res://sprites/scenes/shop/furnace-benches/overclock-sigil.png")
	for file in ResourceLoader.list_directory("res://sprites/scenes/shop/relic-altar/"):
		if file.ends_with(".png"):
			_request("res://sprites/scenes/shop/relic-altar/" + file)

# Give the shared board priority. A click during its load should not
# wait for the entire second wave of background requests.
func _request_pools() -> void:
	_pools_requested = true
	_request(PLAY)
	if OS.is_debug_build():
		_request("res://scenes/debug/rune_console.tscn")
	_request("res://resources/runes/drop_rates.tres")
	for pool in POOLS:
		var folder: String = "res://resources/" + pool + "/"
		for file in ResourceLoader.list_directory(folder):
			if file.ends_with(".tres"):
				_request(folder + file)

func _request(path: String, parallel := false) -> void:
	if ResourceLoader.load_threaded_request(path, "", parallel) == OK:
		_pending.append(path)

func _process(_delta: float) -> void:
	for i in range(_pending.size() - 1, -1, -1):
		var path := _pending[i]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_pending.remove_at(i)
		var resource := ResourceLoader.load_threaded_get(path)
		if resource:
			_warm[path] = resource
	if _pending.is_empty() and not _pools_requested and _target.is_empty():
		_request_pools()
	if _pending.is_empty():
		OS.low_processor_usage_mode = _idle_before
		set_process(false)
		_enter_if_ready()

func _browse() -> void:
	if not _target.is_empty():
		return
	if not _shelf:
		_shelf = Shelf.new(_world)
		$Layout.add_child(_shelf)
		_shelf.cancelled.connect(_back_to_menu)
		_shelf.confirmed.connect(_open.bind(PLAY))
	$Layout/Tutorial.hide()
	$Layout/Practice.hide()
	$Layout/Play.hide()
	_shelf.show()

func _back_to_menu() -> void:
	_shelf.hide()
	$Layout/Tutorial.show()
	$Layout/Practice.show()
	$Layout/Play.show()
	$Layout/Play.grab_focus()

func _open(scene_path: String) -> void:
	if not _target.is_empty():
		return
	_target = scene_path
	if not _pending.is_empty():
		$Layout/Tutorial.disabled = true
		$Layout/Practice.disabled = true
		$Layout/Play.disabled = true
		$Layout/Hint.text = "Carregando…"
	_enter_if_ready()

func _enter_if_ready() -> void:
	if _target.is_empty() or not _pending.is_empty():
		return
	_switch.call_deferred()

func _switch() -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	# Keep the dynamically loaded shop pools alive until the new managers
	# own them. The menu itself is freed before the next scene is ready.
	var keep_alive := _warm
	var release := func(): keep_alive.clear()
	tree.scene_changed.connect(release, CONNECT_ONE_SHOT)
	# SceneTree detaches this scene immediately. Publish only a successful choice.
	var choice := _shelf.choice() if _target == PLAY else Vector2i(-1, -1)
	var scene := _warm.get(_target) as PackedScene
	var error := tree.change_scene_to_packed(scene) if scene else tree.change_scene_to_file(_target)
	if error == OK:
		if _target == TUTORIAL:
			tree.set_meta(&"tutorial_world", _world)
		if choice.x >= 0:
			tree.set_meta(Shelf.Catalog.CHOICE, choice)
	else:
		if _target == PLAY:
			_shelf.resume()
			_back_to_menu()
		tree.scene_changed.disconnect(release)
		_target = ""
		$Layout/Tutorial.disabled = false
		$Layout/Practice.disabled = false
		$Layout/Play.disabled = false
		$Layout/Hint.text = "Não foi possível abrir. Tente de novo."

func _exit_tree() -> void:
	OS.low_processor_usage_mode = _idle_before
	for path in _pending:
		ResourceLoader.load_threaded_get(path)
	_pending.clear()
