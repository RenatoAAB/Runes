extends Node
## Nonvisual pause controller. P works throughout a match and guided practice.
signal pause_changed(active: bool)

@onready var board: MainController = get_parent().get_parent()
var _owns_pause := false
var _click_guide: Control
var _continue_down := false

func _input(event: InputEvent) -> void:
	# Godot's GUI drag callbacks can still be queried on a paused Control.
	# Keep hover and scrolling live, and send clicks only to reading controls.
	if _owns_pause and event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		var over := get_viewport().gui_get_hovered_control()
		if _click_guide and event.button_index == MOUSE_BUTTON_LEFT:
			var on_guide := over != null and _click_guide.is_ancestor_of(over)
			if _continue_down or not on_guide:
				get_viewport().set_input_as_handled()
				if event.pressed:
					_continue_down = true
				elif _continue_down:
					resume_reading()
				return
		if not over or not over.can_process():
			get_viewport().set_input_as_handled()
			return
	if event is not InputEventKey or not event.pressed or event.echo or event.get_keycode_with_modifiers() != KEY_P:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	get_viewport().set_input_as_handled()
	_toggle()

func pause_for_reading(inspect_pointer := true, click_guide: Control = null) -> void:
	if click_guide:
		_click_guide = click_guide
	if get_tree().paused:
		return
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	_owns_pause = true
	get_tree().paused = true
	if board.reader.is_running and inspect_pointer:
		var hovered := get_viewport().gui_get_hovered_control()
		if hovered is RuneUI or hovered is SlotUI:
			hovered._on_mouse_entered()
	pause_changed.emit(true)

func _toggle() -> void:
	if not _owns_pause:
		pause_for_reading()
	else:
		resume_reading()

func resume_reading() -> void:
	if not _owns_pause:
		return
	_click_guide = null
	_continue_down = false
	_owns_pause = false
	get_tree().paused = false
	if board.reader.is_running:
		var tooltip: TooltipManager = board.get_node("UI/TooltipManager")
		tooltip.clear_slot_tooltip()
		tooltip.hide_tooltip()
		board.grid_highlighter.clear_highlights()
	pause_changed.emit(false)

func _exit_tree() -> void:
	if _owns_pause:
		get_tree().paused = false
