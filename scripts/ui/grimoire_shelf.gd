extends Control
## The approved 640 × 360 shelf. The same scene index travels into round one.
signal confirmed
signal cancelled

const Catalog := preload("res://scripts/ui/grimoire_catalog.gd")
const Passage := preload("res://scripts/ui/shop_passage.gd")
const ART := "res://sprites/ui/grimoire_shelf/"
const LANDSCAPES := [0, 0, 2, 3, 4, 1, 0, 1, 4, 3, 4, 2, 3, 1, 5]
const CENTERS := [54, 143, 232, 320, 408, 497, 586]
const LIFT_TIME := 0.147
const HOVER_HEIGHT := 7
const SELECTED_HEIGHT := 3 * HOVER_HEIGHT
# Transparent emblems in shelf order. Each loop occupies 36 consecutive cells.
const INK := preload("res://sprites/ui/grimoire_shelf/selection_ink.png")
const INK_FRAMES := 36
const INK_FPS := 20
const INK_COLUMNS := 21
const INK_SIZE := Vector2(80, 112)
const INK_OFFSET := Vector2(24, -16)

var _world: int
var _selected := -1
var _hover := -1
var _locked := false
var _lift := PackedFloat32Array()
var _suspension := PackedFloat32Array()
var _ink_time := 0.0
var _background: Texture2D
var _covers: Texture2D
var _shadow: Texture2D
var _raised_shadow: Texture2D
var _exit := Button.new()
var _reader := preload("res://scripts/ui/grimoire_reader.gd").new()
var _books: Array[Button] = []


func _init(world := choose_world()) -> void:
	_world = world


static func choose_world() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return rng.randi_range(0, LANDSCAPES.size() - 1)


static func art_paths(world: int) -> PackedStringArray:
	var paths := PackedStringArray()
	for part in ["background", "covers", "shadow", "hover_shadow"]:
		paths.append(ART + part + "_%d.png" % LANDSCAPES[world])
	return paths


func _ready() -> void:
	name = "GrimoireShelf"
	size = Vector2(640, 360)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var paths := art_paths(_world)
	_background = load(paths[0])
	_covers = load(paths[1])
	_shadow = load(paths[2])
	_raised_shadow = load(paths[3])
	_lift.resize(CENTERS.size())
	_suspension.resize(CENTERS.size())
	for i in CENTERS.size():
		var book := Button.new()
		book.name = "Book%d" % i
		book.accessibility_name = Catalog.NAMES[i]
		book.position = Vector2(CENTERS[i] - 41, 108)
		book.size = Vector2(82, 111)
		book.self_modulate.a = 0
		book.focus_mode = FOCUS_NONE
		book.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		book.mouse_entered.connect(_preview.bind(i))
		book.mouse_exited.connect(_preview.bind(-1))
		book.pressed.connect(_select.bind(i))
		book.gui_input.connect(_book_input.bind(i))
		_books.append(book)
		add_child(book)

	add_child(_reader)
	_reader.closed.connect(_close_book)
	_exit.name = "Passage"
	_exit.accessibility_name = "Iniciar partida"
	_exit.focus_mode = FOCUS_NONE
	_exit.pressed.connect(_confirm)
	add_child(_exit)
	var passage := Passage.new()
	add_child(passage)
	passage.attach(_exit)
	_select(-1)


func choice() -> Vector2i:
	return Vector2i(_selected, _world)


func _preview(index: int) -> void:
	_hover = index
	set_process(true)


func _select(index: int) -> void:
	if _locked or _reader.visible:
		return
	if _selected != index:
		_ink_time = 0.0
	_selected = index
	_exit.visible = index >= 0
	for i in _books.size():
		# Keep the original hit area and include the raised top of the chosen cover.
		var extra := SELECTED_HEIGHT if i == index else 0
		_books[i].position.y = 108 - extra
		_books[i].size.y = 111 + extra
	queue_redraw()
	set_process(true)


func _book_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		_open_book(index)


func _open_book(index: int) -> void:
	if _locked:
		return
	_hover = -1
	_reader.open(index)
	_exit.visible = index == _selected
	queue_redraw()


func _close_book() -> void:
	_reader.close()
	_exit.visible = _selected >= 0
	_preview(-1)
	queue_redraw()


func _confirm() -> void:
	if not _locked and _selected >= 0 and _exit.visible:
		_locked = true
		_reader.mouse_filter = MOUSE_FILTER_IGNORE
		confirmed.emit()


func resume() -> void:
	_locked = false
	_reader.mouse_filter = MOUSE_FILTER_STOP
	_close_book()
	_select(-1)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _locked or not event.is_pressed() or event.is_echo():
		return
	var right_click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT
	if _reader.visible and (right_click or event.is_action_pressed("ui_cancel")):
		_close_book()
	elif event.is_action_pressed("ui_cancel"):
		if _selected >= 0:
			_select(-1)
		else:
			cancelled.emit()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		var step := -1 if event.is_action_pressed("ui_left") else 1
		if _reader.visible:
			_open_book(posmod(_reader.book + step, CENTERS.size()))
		else:
			var origin := 0 if _selected < 0 and step < 0 else _selected
			_select(posmod(origin + step, CENTERS.size()))
	elif not _reader.visible and _selected >= 0 and event.is_action_pressed("ui_down"):
		_open_book(_selected)
	elif _reader.visible and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_page_down")):
		_reader.turn(1)
	elif _reader.visible and (event.is_action_pressed("ui_up") or event.is_action_pressed("ui_page_up")):
		_reader.turn(-1)
	elif event.is_action_pressed("ui_accept"):
		if _selected >= 0:
			_confirm()
		elif not _reader.visible:
			_select(maxi(0, _hover))
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _reader.visible:
		set_process(false)
		return
	var moving := false
	for i in CENTERS.size():
		var target := 1.0 if i == _selected else 0.0
		if i == _hover and i != _selected:
			target = 1.0 if _selected < 0 else 0.4
		var selected := 1.0 if i == _selected else 0.0
		if not is_equal_approx(_lift[i], target) or _suspension[i] != selected:
			moving = true
			_lift[i] = move_toward(_lift[i], target, delta / LIFT_TIME)
			_suspension[i] = move_toward(_suspension[i], selected, delta / LIFT_TIME)
	var redraw := moving
	if _selected >= 0:
		var previous_frame := int(_ink_time * INK_FPS)
		_ink_time = fmod(_ink_time + delta, float(INK_FRAMES) / INK_FPS)
		redraw = redraw or previous_frame != int(_ink_time * INK_FPS)
	set_process(moving or _selected >= 0)
	if redraw:
		queue_redraw()


func _draw_background() -> void:
	draw_texture(_background, Vector2.ZERO)


func _draw() -> void:
	_draw_background()
	for i in CENTERS.size():
		if _reader.visible and i == _reader.book:
			continue
		var x: int = CENTERS[i]
		var lift := roundi(HOVER_HEIGHT * smoothstep(0.0, 1.0, _lift[i])
			+ (SELECTED_HEIGHT - HOVER_HEIGHT) * smoothstep(0.0, 1.0, _suspension[i]))
		if _reader.visible:
			lift = 0
		var origin := Vector2(x - 56, 107 - lift)
		var strip := Rect2(x - 44, 208, 88, 13)
		draw_texture_rect_region(_raised_shadow if lift > 0 else _shadow, strip, strip)
		draw_texture_rect_region(_covers, Rect2(origin, Vector2(112, 120)),
			Rect2(i * 112, 0, 112, 120))
		if i == _selected:
			var cell := i * INK_FRAMES + int(_ink_time * INK_FPS)
			var tile := Vector2(cell % INK_COLUMNS, floori(float(cell) / INK_COLUMNS))
			draw_texture_rect_region(INK, Rect2(origin + INK_OFFSET, INK_SIZE),
				Rect2(tile * INK_SIZE, INK_SIZE))
