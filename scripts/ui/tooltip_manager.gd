class_name TooltipManager
extends Control
const Ink := preload("res://scripts/ui/keyword_ink.gd")

signal effect_focus_changed(index: int)
signal rune_inspected(face: RuneUI)
signal shop_action_changed

var shop_actions_paused := false:
	set(value):
		shop_actions_paused = value
		if value and has_shop_action():
			hide_item_tooltip()
var _reading_shop_action := false
@export var label_settings: LabelSettings
@export var planning_anchor: Marker2D
@export var planning_style: StyleBox

@onready var _plain: PanelContainer = $RuneTooltip
@onready var _plain_label: RichTextLabel = $RuneTooltip/Content/Text
var notebook := preload("res://scripts/ui/grimoire_page.gd").new()
var panel: Control
var label: RichTextLabel
var header: RichTextLabel
var diagram: Control
var hint: Label
var stats_label: RichTextLabel
var stats_panel: Control
var effect_pages: Array[Dictionary] = []
var inspected_rune: RuneInstance
var focused_effect_index := -1
var _rune_owner: RuneUI
var _page_position := -1
var _shift_held := false
var _force_left := false
var _plain_anchor: Control
var _rune_card: Dictionary = {}
var _item_card: Dictionary = {}
var _slot_card: Dictionary = {}
var _rune_text := ""
var _item_text := ""
var _slot_text := ""

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_plain.mouse_filter = MOUSE_FILTER_IGNORE
	_plain_label.mouse_filter = MOUSE_FILTER_IGNORE
	Ink.setup(_plain_label, true)
	_plain_label.custom_minimum_size.x = 180
	_plain.add_theme_stylebox_override("panel", Ink.surface())
	for child in _plain_label.get_parent().get_children():
		child.visible = child == _plain_label
	_plain.hide()
	add_child(notebook.motion)
	add_child(notebook)
	header = notebook.header
	diagram = notebook.diagram
	hint = notebook.hint
	stats_panel = notebook.result
	stats_label = notebook.result
	panel = _plain
	label = _plain_label
	z_index = 100

func _process(_delta: float) -> void:
	if _plain.visible:
		var area := get_viewport_rect().size
		var pos := get_global_mouse_position() + Vector2(15, 15)
		if is_instance_valid(_plain_anchor):
			var bounds := _plain_anchor.get_global_rect()
			# Leave the adjacent sockets and offers uncovered when the pouch is at the edge.
			pos = Vector2(maxf(4, bounds.end.x - _plain.size.x), bounds.position.y - _plain.size.y - 4).round()
		elif _force_left:
			# The pedestal tooltip stays in the left margin, clear of the fountain offers.
			pos = Vector2(4, 8)
		_plain.global_position = pos.clamp(Vector2.ZERO, (area - _plain.size).max(Vector2.ZERO))

func _input(event: InputEvent) -> void:
	if event is InputEventKey and (event.keycode == KEY_SHIFT or event.physical_keycode == KEY_SHIFT) and not event.echo:
		_set_shift_held(event.pressed)
		return
	if not notebook.visible or get_viewport().gui_is_dragging():
		return
	var step := 0
	if event is InputEventKey and event.pressed and event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		step = 1 if event.keycode == KEY_PAGEDOWN else -1
		if notebook.scroll_by(step * 90):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
			step = 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
	if step == 0:
		return
	if _shift_held and _has_effect_card() and get_viewport().gui_get_hovered_control() == _rune_owner:
		_page_position = wrapi(_page_position + step, -1, effect_pages.size())
		_update_display()
	elif not notebook.scroll_by(step * 48):
		return
	get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN and is_node_ready():
		if has_shop_action():
			hide_item_tooltip()
		notebook.motion.cancel()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		_set_shift_held(false)

func _set_shift_held(held: bool) -> void:
	if _shift_held != held:
		_shift_held = held
		_update_display()

## A redraw or a moving tooltip does not start a new inspection. Different
## owners (even two copies of one rune) and effect pages do.
func inspection_key() -> String:
	if not is_instance_valid(panel) or not panel.is_visible_in_tree():
		return ""
	if is_instance_valid(_rune_owner) and inspected_rune:
		return "tip:rune:%s:%s:%s" % [_rune_owner.get_instance_id(), inspected_rune.get_instance_id(), focused_effect_index]
	var anchor := _plain_anchor if is_instance_valid(_plain_anchor) else get_viewport().gui_get_hovered_control()
	var owner_id := anchor.get_instance_id() if is_instance_valid(anchor) else 0
	var content := _rune_text if not _rune_text.is_empty() else _slot_text
	return "tip:%s:%s" % [owner_id, content]


func is_reading_details() -> bool:
	return _shift_held

func _has_effect_card() -> bool:
	if not is_instance_valid(_rune_owner) or effect_pages.is_empty():
		return false
	var game := get_tree().get_first_node_in_group("game_manager") as GameManager
	return not game or get_tree().paused or game.current_phase not in [GameEnums.GamePhase.BATTLE, GameEnums.GamePhase.RESOLUTION]

func focused_page() -> Dictionary:
	if _page_position >= 0 and _shift_held and _has_effect_card():
		return effect_pages[_page_position]
	return {}

func show_rune_notebook(face: RuneUI, pages: Array[Dictionary], ctx: EffectContext, price: String) -> void:
	var changed := _rune_owner != face
	var old_index := -2
	if _rune_owner == face and inspected_rune == face.rune_instance and _page_position >= 0:
		old_index = effect_pages[_page_position].index
	_rune_owner = face
	inspected_rune = face.rune_instance
	effect_pages = pages.duplicate()
	_page_position = -1
	for i in effect_pages.size():
		if effect_pages[i].index == old_index:
			_page_position = i
			break
	_rune_card = NotebookContent.rune(inspected_rune, pages, TooltipBuilder.build_rune_stats_tooltip(inspected_rune), price, ctx)
	# Existing shop hover owners compare this identity with the actual offer.
	_rune_text = TooltipBuilder.build_rune_header(inspected_rune, price) + "\n" + _rune_card.compact
	_item_card = {}
	_item_text = ""
	_update_display()
	if changed:
		rune_inspected.emit(face)

func show_modifier(data: SlotModifierData, price := "") -> void:
	_show_item(NotebookContent.modifier(data, price))

func show_relic(data: RelicData, instance: RelicInstance = null, price := "") -> void:
	_show_item(NotebookContent.relic(data, instance, price))

func show_piece(data: SlotPieceData, instance: SlotPieceInstance = null, price := "") -> void:
	_show_item(NotebookContent.piece(data, instance, price))

func has_shop_action() -> bool:
	return _item_card.has("action_owner")

func show_shop_action(control: Node, card: Dictionary) -> void:
	if shop_actions_paused or get_viewport().gui_is_dragging():
		return
	if _item_card.get("action_owner") == control.get_instance_id() and is_same(_item_card.get("source"), card):
		return
	var page := card.duplicate()
	page.action_owner = control.get_instance_id()
	page.source = card
	_show_item(page)

func clear_shop_action(control: Node) -> void:
	if _item_card.get("action_owner") == control.get_instance_id():
		hide_item_tooltip()

func _show_item(data: Dictionary) -> void:
	_clear_rune()
	_item_card = data
	_item_text = "\n".join(PackedStringArray([data.get("title", ""), data.get("meta", ""), data.details if has_shop_action() else data.get("compact", "")]))
	_rune_text = _item_text
	_update_display()

func show_item_tooltip(item: ItemUI) -> void:
	if not item or not item.item_data:
		return
	match item.item_type:
		ItemUI.ItemType.RELIC: show_relic(item.item_data, item.item_instance)
		ItemUI.ItemType.MODIFIER: show_modifier(item.item_data)
		ItemUI.ItemType.PIECE: show_piece(item.item_data, item.item_instance)

func set_board_slot(slot: GridSlot, verbose: String, role := "") -> void:
	_slot_text = verbose
	_slot_card = {}
	if slot and slot.slot:
		var state := NotebookContent.slot_status(slot)
		var mod := slot.slot.get_applied_modifier_data()
		if mod:
			_slot_card = NotebookContent.modifier(mod, "", slot.slot.data, slot.slot)
			if not state.is_empty():
				_slot_card.compact = "[b]Neste slot[/b]\n" + state + "\n\n[b]Modificador[/b]\n" + _slot_card.compact
			var extra := TooltipBuilder.build_slot_tooltip(slot, false).strip_edges()
			if not role.is_empty(): extra = role + "\n" + extra
			if not extra.is_empty(): _slot_card.details += "\n\n" + NotebookContent.ink(extra.strip_edges())
			_slot_text = _slot_card.title + "\n" + _slot_card.details
			if not _slot_card.result.is_empty():
				_slot_text += "\n" + _slot_card.result
		elif not verbose.strip_edges().is_empty():
			var details := NotebookContent.ink(verbose).strip_edges()
			_slot_card = {"title":"Slot", "meta":"", "icon":slot.slot.data.texture,
				"compact":state if not state.is_empty() else details, "details":details, "result":""}
	_update_display()

func show_distribution(card: Dictionary) -> void:
	_force_left = false
	_slot_card = card
	_slot_text = _slot_card.title + "\n" + _slot_card.compact
	_update_display()

func set_slot_tooltip(text: String) -> void:
	_force_left = false
	_slot_card = {}
	_slot_text = text
	_update_display()

func clear_slot_tooltip() -> void:
	_slot_card = {}
	_slot_text = ""
	_update_display()

func show_tooltip(text: String, force_left := false) -> void:
	set_rune_tooltip(text, force_left)

func show_tooltip_above(anchor: Control, text: String) -> void:
	set_rune_tooltip(text)
	_plain_anchor = anchor

func set_rune_tooltip(text: String, force_left := false) -> void:
	_clear_rune()
	_item_card = {}
	_item_text = ""
	_rune_text = text
	_force_left = force_left
	_update_display()

func _clear_rune() -> void:
	_plain_anchor = null
	var had_rune := inspected_rune != null
	_rune_card = {}
	_rune_owner = null
	inspected_rune = null
	_page_position = -1
	effect_pages = []
	_rune_text = ""
	if had_rune:
		rune_inspected.emit(null)

func clear_rune_tooltip(face: RuneUI = null) -> void:
	if face and face != _rune_owner:
		return
	_clear_rune()
	_update_display()

func hide_item_tooltip() -> void:
	if not _item_card.is_empty():
		_rune_text = ""
	_item_card = {}
	_item_text = ""
	_update_display()

func hide_tooltip() -> void:
	_clear_rune()
	_item_card = {}
	_item_text = ""
	_update_display()

func _update_display() -> void:
	if _reading_shop_action != has_shop_action():
		_reading_shop_action = has_shop_action()
		shop_action_changed.emit()
	var data := _rune_card if not _rune_card.is_empty() else _item_card
	if data.is_empty() and _rune_text.is_empty() and _item_text.is_empty():
		data = _slot_card
	var entries: Array[Dictionary] = []
	var focus := -1
	if not _rune_card.is_empty():
		entries = effect_pages
		if _shift_held and _has_effect_card():
			focus = _page_position
		if _shift_held and not _slot_text.strip_edges().is_empty():
			data = data.duplicate()
			data.details += "\n\n[b]Neste slot[/b]\n" + NotebookContent.ink(_slot_text)
	var index: int = entries[focus].index if focus >= 0 else -1
	if index != focused_effect_index:
		focused_effect_index = index
		effect_focus_changed.emit(index)
	notebook.present(data, _shift_held, entries, focus)
	if not data.is_empty():
		_plain.hide()
		panel = notebook
		label = notebook.label
		return
	panel = _plain
	label = _plain_label
	var plain := _rune_text if not _rune_text.is_empty() else (_item_text if not _item_text.is_empty() else _slot_text)
	_plain_label.text = Ink.format_text(plain)
	_plain.visible = not _plain_label.text.strip_edges().is_empty()
	if _plain.visible:
		notebook.motion.cancel()
		_plain.reset_size()
