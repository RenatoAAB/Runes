extends Node2D
## Optional lessons. The shop and shelf remain interactive while the wizard reads.
const Book := preload("res://scripts/ui/grimoire_motion.gd")
const Leaf := preload("res://scripts/tutorial/desbloqueios/pagina.gd")
const Light := preload("res://scripts/tutorial/desbloqueios/luz.gd")
const Record := preload("res://scripts/tutorial/lapidario/registro.gd")
const STATIONS := ["","neutro","elementos","maquina","expansao","modificador","altar","selo","fornalha"]
const COVERS := {"cinzento":3,"tempestuoso":4,"alquimico":5}
const FIRST_ELEMENT := ["fonte","sorte"]
const FIRST_FIRE := ["danificada","anomalo"]

var record: Record
var board: MainController
var tips: TooltipManager
var shelf: Control
var book := Book.new()
var light := Light.new()
var current := ""
var pages: Array[String] = []
var position_in_book := -1
var _was_visible := false
var _age := 0.0
var _bring_relic := false

func _ready() -> void:
	name = "UnlockLessons"
	z_index = 180
	add_child(book)
	for buffer in book._buffers: buffer.add_child(Leaf.new())
	add_child(light)
	set_process(false)

func bind_shop(scene: MainController, profile: Record) -> void:
	board = scene
	record = profile
	tips = board.get_node("UI/TooltipManager")
	board.get_node("UI").add_child(self)
	board.shop_ui.visibility_changed.connect(_location)
	board.shop_ui.element_chosen.connect(_element_chosen)
	board.shop_ui.overclock_started.connect(_overclock_started)
	board.shop_ui.relic_purchased.connect(_bought_relic)
	board.game_manager.phase_changed.connect(_phase_changed)

func bind_shelf(scene: Control, profile: Record, earned: Array[String]) -> void:
	shelf = scene
	record = profile
	shelf.add_child(self)
	_enqueue(earned)

func stations_ready() -> void:
	if not board.shop_ui.is_visible_in_tree(): return
	var unlocked := []
	for id in range(1,STATIONS.size()):
		if record.shop_seen(id): unlocked.append(STATIONS[id])
	if record.tried("elementos"): unlocked.append_array(FIRST_ELEMENT)
	if board.get_shop_manager().overclock_purchased_this_round:
		unlocked.append_array(FIRST_FIRE)
	_enqueue(unlocked)

func _element_chosen() -> void:
	record.mark_tried("elementos")
	_enqueue(FIRST_ELEMENT)

func _overclock_started() -> void:
	_enqueue(FIRST_FIRE)

func _bought_relic(_relic: RelicInstance) -> void:
	_bring_relic = not record.read_lesson("suportes")

func _phase_changed(phase: int) -> void:
	if phase != GameEnums.GamePhase.PLANNING: close()

func _location() -> void:
	close()
	if not board.shop_ui.is_visible_in_tree() and _bring_relic and board.game_manager.current_phase == GameEnums.GamePhase.PLANNING:
		_enqueue(["suportes"])

func _enqueue(keys: Array) -> void:
	for key in keys:
		if not record.read_lesson(key) and not pages.has(key):
			pages.append(key)
	if current.is_empty() and not pages.is_empty(): _show_page(0)

func _show_page(index: int) -> void:
	var dir := signi(index-position_in_book)
	position_in_book = index
	current = pages[index]
	_age = 0
	if board:
		if not book.visible:
			_was_visible = tips.visible
			tips.hide()
		light.aim(board,current)
	elif shelf:
		shelf._select(COVERS[current])
	var left := current in ["suportes","altar","selo"] or COVERS.has(current)
	var buffer := book.inspect(current,Vector2(550,125) if left else Vector2(60,125),dir)
	buffer.get_child(0).write(current)
	set_process(true)

func _acknowledge() -> void:
	if current.is_empty(): return
	record.mark_lesson(current)
	if current=="suportes": _bring_relic=false

func _process(delta: float) -> void:
	if get_viewport().gui_is_dragging() or (shelf and (shelf._reader.visible or shelf._locked)):
		close()
		return
	_age += delta
	if _age >= Book.SLIDE + 0.08:
		_acknowledge()
		set_process(false)

func _notification(what: int) -> void:
	if what==NOTIFICATION_DRAG_BEGIN and not current.is_empty(): close()

func close() -> void:
	if current.is_empty(): return
	light.clear()
	book.cancel()
	current = ""
	position_in_book = -1
	pages.clear()
	set_process(false)
	if is_instance_valid(tips) and _was_visible:
		tips.show()
		tips._update_display()

func _input(event: InputEvent) -> void:
	if current.is_empty() or not event.is_pressed() or event.is_echo(): return
	if event is InputEventKey:
		if event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_DOWN,KEY_ENTER,KEY_SPACE]:
			close()
		return
	if not event is InputEventMouseButton: return
	var button := (event as InputEventMouseButton).button_index
	if button in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		get_viewport().set_input_as_handled()
		if _age < 0.23: return
		_acknowledge()
		if button==MOUSE_BUTTON_WHEEL_UP:
			if position_in_book>0: _show_page(position_in_book-1)
		elif position_in_book+1 < pages.size():
			_show_page(position_in_book+1)
		else:
			close()
	elif button in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		# Clicks on the page never buy an obscured item. World clicks pass through.
		if book.reading_bounds().has_point(event.position):
			get_viewport().set_input_as_handled()
		_acknowledge()
		close()

