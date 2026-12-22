extends Control
## The journal is mounted in the board's canvas, below its native tooltips.
signal details_changed
signal continue_requested
const Objective := preload("res://scripts/practice/practice_objective.gd")
const Ink := preload("res://scripts/ui/keyword_ink.gd")

@onready var page: PanelContainer = $Page
@onready var rows: VBoxContainer = $Page/Body/Rows
@onready var heading: Label = $Page/Body/Header/Title
@onready var index_button: Button = $Page/Body/Tabs/Index
@onready var hint: Button = $Page/Body/Tabs/Hint
@onready var action: Button = $Page/Body/Tabs/Action
@onready var book: PanelContainer = $Book
@onready var contents: ScrollContainer = $Book/Body/Contents
@onready var close_button: Button = $Book/Body/Header/Close
@onready var reset_button: Button = $Book/Body/Foot/Reset
@onready var back_button: Button = $Book/Body/Foot/Back
@onready var annotation: PanelContainer = $Annotation
@onready var continue_button: Button = $Page/Body/Tabs/Continue
@onready var continue_surface: Control = $ContinueSurface
var _continue_down := false
var _margin_ink := StyleBoxEmpty.new()
var _shop_book: TooltipManager
@onready var rule: RichTextLabel = $Annotation/Copy/Rule
@onready var note: RichTextLabel = $Annotation/Copy/Note
@onready var timer: Timer = $FadeNote

var introductory := false
var in_shop := false
var at_altar := false
var crystal_presenting := false
var _crystal_focus := false
var _pinned_note := ""
var details_open := false:
	set(value):
		if details_open != value:
			details_open = value
			details_changed.emit()

func _ready() -> void:
	Ink.setup(rule, true)
	Ink.setup(note, true)
	continue_button.pressed.connect(func() -> void: continue_requested.emit())
	continue_surface.gui_input.connect(_continue_input)
	page.add_theme_stylebox_override("panel", Ink.surface())
	book.add_theme_stylebox_override("panel", Ink.surface())
	annotation.add_theme_stylebox_override("panel", Ink.surface())
	for button: Button in [index_button, hint, close_button, reset_button, back_button]:
		Ink.style_button(button)
	Ink.style_button(continue_button, true)
	continue_button.custom_minimum_size.x = 82
	Ink.style_button(action, true)
	action.custom_minimum_size.x = 48
	hint.custom_minimum_size.x = 48
	page.resized.connect(_dock)
	page.minimum_size_changed.connect(page.reset_size, CONNECT_DEFERRED)
	annotation.resized.connect(_dock)
	annotation.minimum_size_changed.connect(_fit_annotation, CONNECT_DEFERRED)
	timer.timeout.connect(dismiss_note)
	_dock()

func start_lesson(lesson: Dictionary) -> void:
	crystal_presenting = false
	_crystal_focus = false
	_pinned_note = ""
	dismiss_cue()
	note.text = ""
	$Page/Body/Header/Glyph.texture = load("res://sprites/ui/notebook/icons/%s.png" % lesson.icon)
	for old in rows.get_children():
		old.free()
	introductory = lesson.get("intro", false)
	var free_play: bool = lesson.steps.is_empty() and not introductory
	$Page/Body/Free.visible = free_play
	rows.visible = not free_play and not introductory
	if not free_play:
		for step: Array in lesson.steps:
			var row := Objective.new()
			row.wording = step[0]
			rows.add_child(row)
	book.visible = false
	$BookBackdrop.hide()
	page.visible = true
	_dock.call_deferred()

func mark_steps(done: int) -> void:
	for i in rows.get_child_count():
		var row := rows.get_child(i) as Objective
		var state := Objective.State.PENDING
		if i < done:
			state = Objective.State.DONE
		elif i == done:
			state = Objective.State.CURRENT
		if row.state != state:
			row.set_state(state, state == Objective.State.DONE)
	page.reset_size()
	_dock()

func set_location(shopping: bool, altar: bool, lesson: Dictionary) -> void:
	var changed := in_shop != shopping
	in_shop = shopping
	at_altar = altar
	heading.text = lesson.get("shelf_title", lesson.title) if in_shop else lesson.title
	$Page/Body/Header.visible = not in_shop and not introductory
	$Page/Body/Rule.visible = not in_shop and not introductory
	if changed:
		$Page/Body.add_theme_constant_override("separation", 0 if in_shop else 2)
		page.add_theme_stylebox_override("panel", Ink.surface(in_shop))
	# All reading holds share the same footer, even when the text is short.
	page.custom_minimum_size.y = 220 if continue_button.visible and not in_shop and not introductory else 0
	annotation.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Long hints stay to the right of the fire pedestal and all three offers.
	var paper_width := 204.0 if details_open else 252.0
	annotation.custom_minimum_size.x = paper_width if in_shop else 0.0
	var container: Control = self if in_shop else $Page/Body
	if annotation.get_parent() != container:
		annotation.reparent(container, false)
		if in_shop:
			move_child(annotation, $BookBackdrop.get_index())
		else:
			container.move_child(annotation, $Page/Body/Tabs.get_index())
		annotation.add_theme_stylebox_override("panel", Ink.surface() if in_shop else _margin_ink)
		_fit_annotation()
	_dock()

func _fit_annotation() -> void:
	if in_shop and annotation.get_parent() == self:
		annotation.reset_size()

func _dock() -> void:
	if not is_node_ready():
		return
	$Marks.queue_redraw()
	# This shelf sits between the money label and the bag. The left
	# margin beside the panel has no rune, activator, relic socket or dial.
	if in_shop:
		page.position = Vector2(minf(198.0, 383.0 - page.size.x), 359 - page.size.y)
	elif introductory and not crystal_presenting and not _crystal_focus:
		page.position = Vector2(4, 7)
	elif crystal_presenting or _crystal_focus:
		page.position = Vector2(size.x - page.size.x - 4, minf(26, maxf(0, size.y - page.size.y)))
	else:
		# Grow upward from the same click target when opening and closing a hint.
		var bottom := 225.0
		page.position = Vector2(4, maxf(4, bottom - page.size.y))
	book.position = Vector2(size.x - book.size.x - 4, 26) if crystal_presenting or _crystal_focus else Vector2(4, 7)
	if in_shop and annotation.get_parent() == self:
		annotation.position = Vector2(7, 3) if at_altar else Vector2(637 - annotation.size.x, 26)

func set_crystal_presenting(active: bool) -> void:
	crystal_presenting = active
	_dock()

func focus_crystal(active: bool) -> void:
	_crystal_focus = active
	_dock()

## The lesson owns the screen while waiting for Continue.
func bind_shop_notes(shop_ref: WeakRef) -> void:
	var shop = shop_ref.get_ref()
	if not is_instance_valid(shop):
		return
	_shop_book = shop.get_tree().get_first_node_in_group("tooltip_manager")
	if _shop_book:
		_shop_book.shop_action_changed.connect(_place_shop_notes)
		_place_shop_notes()

func _place_shop_notes() -> void:
	if not in_shop or not is_instance_valid(_shop_book):
		return
	if annotation.get_parent() == self and not book.visible:
		var hovering_station := _shop_book.has_shop_action()
		annotation.visible = continue_button.visible or ((details_open or not _pinned_note.is_empty() or not timer.is_stopped()) and not hovering_station)

func tell(message: String, seconds := 5.0) -> void:
	if message == note.get_parsed_text() and annotation.visible and not details_open:
		return
	_pinned_note = message if seconds <= 0.0 else ""
	details_open = false
	rule.hide()
	note.text = Ink.format_text(message)
	annotation.visible = not book.visible and not message.is_empty()
	if annotation.visible:
		if seconds > 0.0:
			timer.start(seconds)
		else:
			timer.stop()
		_place_shop_notes()
	_fit_annotation()
	_dock()

func show_details(rule_text: String, tip: String) -> void:
	if details_open:
		dismiss_note()
		return
	details_open = true
	timer.stop()
	rule.text = Ink.format_text(rule_text)
	note.text = Ink.format_text(tip)
	rule.show()
	annotation.show()
	_fit_annotation()
	_dock()

func dismiss_note() -> void:
	_pinned_note = ""
	details_open = false
	timer.stop()
	annotation.hide()
	rule.hide()

func show_cue(message: String) -> void:
	details_open = false
	timer.stop()
	rule.hide()
	note.text = Ink.format_text(message)
	continue_button.show()
	continue_surface.visible = in_shop
	if _shop_book:
		_shop_book.shop_actions_paused = true
	annotation.visible = not book.visible
	_fit_annotation()
	_dock()

func dismiss_cue() -> void:
	if _shop_book:
		_shop_book.shop_actions_paused = false
	_continue_down = false
	continue_surface.hide()
	continue_button.hide()
	dismiss_note()

func _continue_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		continue_surface.accept_event()
		if event.pressed:
			_continue_down = true
		elif _continue_down:
			_continue_down = false
			continue_requested.emit()

func _row_hover() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#f3b987")
	style.anti_aliasing = false
	return style

func build_index(lessons: Array, choose: Callable) -> void:
	var list := contents.get_node("List") as VBoxContainer
	for i in lessons.size():
		var entry: Dictionary = lessons[i]
		var button := Button.new()
		button.flat = true
		button.add_theme_stylebox_override("hover", _row_hover())
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.custom_minimum_size = Vector2(0, 24)
		button.set_meta("lesson", i)
		button.pressed.connect(choose.bind(i))
		list.add_child(button)
		var row := Objective.new()
		row.wording = entry.title
		button.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_top = 4
		row.offset_bottom = -4
		row.offset_left = 3

func show_index(on: bool, current: int, completed: Dictionary) -> void:
	_continue_down = false
	var keep := _pinned_note
	dismiss_note()
	_pinned_note = keep
	book.visible = on
	page.visible = not on
	$BookBackdrop.visible = on
	if not on:
		if not _pinned_note.is_empty():
			tell(_pinned_note, 0.0)
		index_button.grab_focus()
		return
	for child in contents.get_node("List").get_children():
		if child is Button:
			var i: int = child.get_meta("lesson")
			var row := child.get_child(0) as Objective
			var state := Objective.State.DONE if completed.has(i) else (Objective.State.CURRENT if i == current else Objective.State.PENDING)
			row.set_state(state)
			child.accessibility_name = row.accessibility_name
			if i == current:
				child.grab_focus()
				contents.ensure_control_visible.call_deferred(child)
