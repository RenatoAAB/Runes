class_name TooltipManager
extends Control
const Ink := preload("res://scripts/ui/keyword_ink.gd")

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
var inspected_rune: RuneInstance
var _rune_owner: RuneUI
var _force_left := false
var _plain_anchor: Control
var _rune_card: Dictionary = {}
var _item_card: Dictionary = {}
var _slot_card: Dictionary = {}
## Inspection identity follows the topmost card. The underlying owner keeps
## its own text so leaving the fountain can restore it without a second hover.
var _rune_text := "":
	get:
		if not _recycling.is_empty():
			return _recycling.title + "\n" + _recycling.compact
		return _rune_text
var _item_text := ""
var _slot_text := ""
var _recycling: Dictionary = {}
var _locked_key := ""

func show_recycling(card: Dictionary) -> void:
	_recycling = card
	_update_display()

func clear_recycling() -> void:
	if _recycling.is_empty(): return
	_recycling = {}
	notebook.motion.recycling = false
	_update_display()

func _unlock() -> void:
	if not notebook.motion.investigating: return
	notebook.investigate(false)
	_locked_key = ""
	_update_display()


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
	visibility_changed.connect(_on_visibility)
	header = notebook.header
	panel = _plain
	label = _plain_label
	z_index = 100

func _on_visibility() -> void:
	if not is_visible_in_tree():
		_unlock()
		notebook.motion.cancel()

func _input(event: InputEvent) -> void:
	if notebook.motion.investigating:
		if event is InputEventMouseMotion:
			notebook.inspect_at(event.position)
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ALT, KEY_ESCAPE]:
			_unlock()
		if event is InputEventMouse or event is InputEventKey:
			get_viewport().set_input_as_handled()
		return
	if not is_visible_in_tree() or not notebook.motion.visible: return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ALT:
		if notebook.visible and not get_viewport().gui_is_dragging():
			_locked_key = inspection_key()
			notebook.investigate(true)
			get_viewport().set_input_as_handled()
		return
	if not notebook.visible or get_viewport().gui_is_dragging():
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
			if notebook.turn_page(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1):
				get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if not is_node_ready(): return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_unlock()
	if what == NOTIFICATION_DRAG_END:
		clear_recycling()
	if what == NOTIFICATION_DRAG_BEGIN:
		_unlock()
		if has_shop_action():
			hide_item_tooltip()
		notebook.motion.cancel()

## A redraw or a moving tooltip does not start a new inspection. Different
## owners (even two copies of one rune) do.
func inspection_key() -> String:
	if notebook.motion.investigating: return _locked_key
	if not is_instance_valid(panel) or not panel.is_visible_in_tree():
		return ""
	if is_instance_valid(_rune_owner) and inspected_rune:
		return "tip:rune:%s:%s" % [_rune_owner.get_instance_id(), inspected_rune.get_instance_id()]
	var anchor := _plain_anchor if is_instance_valid(_plain_anchor) else get_viewport().gui_get_hovered_control()
	var owner_id := anchor.get_instance_id() if is_instance_valid(anchor) else 0
	var content := _rune_text if not _rune_text.is_empty() else _slot_text
	return "tip:%s:%s" % [owner_id, content]


func show_rune_notebook(face: RuneUI, pages: Array[Dictionary], ctx: EffectContext, price: String) -> void:
	var changed := _rune_owner != face
	_rune_owner = face
	inspected_rune = face.rune_instance
	_rune_card = NotebookContent.rune(inspected_rune, pages, price, ctx)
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
	if not is_inside_tree() or notebook.motion.investigating: return
	if _reading_shop_action != has_shop_action():
		_reading_shop_action = has_shop_action()
		shop_action_changed.emit()
	var data := _rune_card if not _rune_card.is_empty() else _item_card
	if data.is_empty() and _rune_text.is_empty() and _item_text.is_empty():
		data = _slot_card
	if not _recycling.is_empty():
		data = _recycling
	elif get_viewport().gui_is_dragging():
		data = {}
	elif data.is_empty():
		var text := _rune_text if not _rune_text.is_empty() else _slot_text
		if not text.strip_edges().is_empty():
			data = NotebookContent.shop_action("", "", NotebookContent.ink(text))
	notebook.present(data)
	if not data.is_empty():
		_plain.hide()
		panel = notebook
		label = notebook.label
		return
	panel = _plain
	label = _plain_label
	_plain_label.text = ""
	_plain.hide()
