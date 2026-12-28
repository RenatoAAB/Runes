extends CanvasLayer

## Each pair of lossless sheets holds one 64-frame landscape, in reading order.
const TOTAL := 15
const FPS := 8
const BLACK := 0.32
const REVEAL := 0.36
const CLOSE := 0.78
const HOLD := 0.24
const RETURN := 0.72
const LENGTH := 8.0
const ORIGINAL_POWER := 8
const RUN_VICTORY_POWER := 10
const ROUNDS_PER_POWER := 2
const FOLDER := "res://resources/victory_laser/"
signal finished

var shot_power := 1
var scene_index := -1
var playing := false
var won := false
var _random := RandomNumberGenerator.new()
var _time := 0.0
var _back := ColorRect.new()
var _picture := Sprite2D.new()
var _sound := AudioStreamPlayer.new()
var _pages: Array[Texture2D] = []

func _ready() -> void:
	layer = 110
	_random.randomize()
	_back.color = Color.BLACK
	add_child(_back)
	_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_picture.hframes = 4
	_picture.vframes = 8
	add_child(_picture)
	_sound.bus = &"SFX"
	add_child(_sound)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_hide_shot()

func _layout() -> void:
	var size := get_viewport().get_visible_rect().size
	_picture.position = (size / 2).floor()
	_picture.scale = Vector2.ONE * minf(size.x / 640.0, size.y / 360.0)

func begin_round(level: int, _target: int) -> void:
	if playing:
		_hide_shot()
		finished.emit()
	shot_power = clampi(ceili(float(level) / ROUNDS_PER_POWER), 1, RUN_VICTORY_POWER - 1)
	# A new run starts at level 1. Standalone boards may start at a later level.
	if level == 1 or scene_index < 0:
		_choose()

func _choose() -> void:
	# Separate RNG keeps visual choices independent from shops and combat.
	if scene_index < 0:
		scene_index = _random.randi_range(0, TOTAL - 1)
	else:
		scene_index = (scene_index + _random.randi_range(1, TOTAL - 1)) % TOTAL

func _outcome_path(is_victory: bool, run_victory: bool) -> String:
	var power := RUN_VICTORY_POWER if is_victory and run_victory else shot_power
	var outcome := "valley" if is_victory else "fall"
	# Both original level 8 animations and their audio live at the root.
	if power == ORIGINAL_POWER:
		return FOLDER + outcome
	return FOLDER + "power/%02d/%s" % [power, outcome]

func play_outcome(is_victory: bool, run_victory: bool = false) -> void:
	if scene_index < 0 or playing:
		return
	won = is_victory
	var path := _outcome_path(won, run_victory)
	for page in 2:
		var sheet := load("%s_%d_%d.png" % [path, scene_index, page]) as Texture2D
		if not sheet:
			_pages.clear()
			return
		_pages.append(sheet)
	_sound.stream = load(path + ".wav") as AudioStream
	_time = -BLACK
	playing = true
	visible = true
	_back.modulate.a = 0
	_picture.visible = false
	set_process_input(true)
	set_process(true)
	await finished

func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	var previous := _time
	_time += delta
	if _time < 0:
		_back.modulate.a = smoothstep(-BLACK, 0.0, _time)
	elif _time < LENGTH:
		if previous < 0:
			_back.modulate.a = 1
			_picture.visible = true
			var sound := get_node_or_null("/root/SoundManager")
			if _sound.stream and (not sound or sound.sfx_enabled):
				_sound.play(_time)
		var index := mini(63, int(_time * FPS))
		_picture.texture = _pages[index >> 5]
		_picture.frame = index % 32
		_picture.modulate.a = smoothstep(0.0, REVEAL, _time) * smoothstep(0.0, CLOSE, LENGTH - _time)
	elif _time < LENGTH + HOLD + RETURN:
		_picture.visible = false
		_back.modulate.a = 1.0 - smoothstep(0.0, RETURN, _time - LENGTH - HOLD)
	else:
		_hide_shot()
		finished.emit()

func _hide_shot() -> void:
	playing = false
	visible = false
	set_process(false)
	set_process_input(false)
	_sound.stop()
	_sound.stream = null
	_picture.texture = null
	_pages.clear()
