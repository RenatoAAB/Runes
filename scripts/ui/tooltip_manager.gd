class_name TooltipManager
extends Control

signal effect_focus_changed(index: int)

const TooltipFxManaResidue = preload("res://scripts/ui/tooltip_fx_mana_residue.gd")
const TooltipFxManaAnomaly = preload("res://scripts/ui/tooltip_fx_mana_anomaly.gd")

@export var label_settings: LabelSettings
@export var planning_anchor: Marker2D
@export var planning_style: StyleBox

@onready var label: RichTextLabel = $RuneTooltip/Content/Text
@onready var header: RichTextLabel = $RuneTooltip/Content/Header
@onready var diagram = $RuneTooltip/Content/Diagram
@onready var hint: Label = $RuneTooltip/Content/Hint
@onready var panel: PanelContainer = $RuneTooltip

@onready var stats_label: RichTextLabel = RichTextLabel.new()
@onready var stats_panel: PanelContainer = PanelContainer.new()

var _force_left: bool = false
var _rune_card := false
var _pin_to_panel := false
var _plate_visible := false
var _rune_text: String = ""
var _slot_text: String = ""
var _item_text: String = ""  # For relics, modifiers, pieces
var _stats_text: String = ""  # Secondary tooltip: previous round stats
var effect_pages: Array[Dictionary] = []
var inspected_rune: RuneInstance
var focused_effect_index := -1
var _rune_owner: RuneUI
var _page_position := -1
var _shift_held := false
var _details_by_default := false

func _ready() -> void:
	# The manager and text controls must be transparent to input too. Ignoring
	# only the panels lets tooltips steal hover/drop events from the board.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Setup simple tooltip UI
	
	# Configure RichTextLabel
	label.fit_content = true
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.bbcode_enabled = true
	_install_custom_effects(label)
	
	if label_settings:
		_apply_label_settings()
		_apply_label_settings_to(header)
		hint.add_theme_font_override("font", label_settings.font)
		for role in ["normal", "bold", "italics", "bold_italics"]:
			header.add_theme_font_size_override(role + "_font_size", 16)
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color("#e3bbab"))
	header.hide()
	diagram.hide()
	hint.hide()
	
	panel.hide()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	# Style
	panel.z_index = 100 # On top
	
	# Setup secondary stats tooltip
	add_child(stats_panel)
	stats_panel.add_child(stats_label)
	stats_label.fit_content = true
	stats_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	stats_label.bbcode_enabled = true
	_install_custom_effects(stats_label)
	if label_settings:
		_apply_label_settings_to(stats_label)
	stats_panel.hide()
	stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.z_index = 100

func _process(_delta: float) -> void:
	if panel.visible or stats_panel.visible:
		var mouse_pos = get_global_mouse_position()
		var offset = Vector2(15, 15)
		var target_pos: Vector2
		
		if _plate_visible and _pin_to_panel and planning_anchor.is_visible_in_tree():
			target_pos = planning_anchor.global_position
		elif _force_left:
			target_pos = mouse_pos - Vector2(panel.size.x + 15, -15)
		else:
			target_pos = mouse_pos + offset
		
		# Viewport clamping
		var viewport_size = get_viewport_rect().size
		target_pos.x = clampf(target_pos.x, 0, viewport_size.x - panel.size.x)
		target_pos.y = clampf(target_pos.y, 0, viewport_size.y - panel.size.y)

		panel.global_position = target_pos
		
		# Position stats panel beside the main panel
		if stats_panel.visible:
			var stats_pos: Vector2 = mouse_pos + offset
			if panel.visible:
				stats_pos = Vector2(target_pos.x + panel.size.x + 4, target_pos.y)
			# If it overflows right, place it to the left instead
			if stats_pos.x + stats_panel.size.x > viewport_size.x:
				var left_edge: float = target_pos.x if panel.visible else mouse_pos.x
				stats_pos.x = maxf(0.0, left_edge - stats_panel.size.x - 4)
			stats_pos.y = clampf(stats_pos.y, 0, viewport_size.y - stats_panel.size.y)
			stats_panel.global_position = stats_pos

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_SHIFT and not event.echo:
		_set_shift_held(event.pressed)
		return
	if not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return
	if is_reading_details() or not _has_effect_card() or get_viewport().gui_is_dragging():
		return
	if get_viewport().gui_get_hovered_control() != _rune_owner:
		return
	var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
	_page_position = wrapi(_page_position + step, -1, effect_pages.size())
	_update_display()
	get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		_set_shift_held(false)

func _set_shift_held(held: bool) -> void:
	if _shift_held != held:
		_shift_held = held
		if _rune_card:
			_update_display()

func is_reading_details() -> bool:
	return _details_by_default != _shift_held


func focused_page() -> Dictionary:
	if _page_position >= 0 and not is_reading_details() and _has_effect_card():
		return effect_pages[_page_position]
	return {}


func _has_effect_card() -> bool:
	if not is_instance_valid(_rune_owner) or effect_pages.is_empty():
		return false
	var game := get_tree().get_first_node_in_group("game_manager") as GameManager
	return not game or game.current_phase not in [GameEnums.GamePhase.BATTLE, GameEnums.GamePhase.RESOLUTION]

func show_tooltip(text: String, force_left: bool = false) -> void:
	set_rune_tooltip(text, force_left)

func show_rune_card(text: String, pin_to_panel: bool, in_inventory: bool, face: RuneUI,
		header_text: String, pages: Array[Dictionary]) -> void:
	# The spatial reading order is independent of gameplay execution order.
	pages = pages.duplicate()
	pages.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.index < b.index if a.order == b.order else a.order < b.order)
	var same_rune := is_instance_valid(_rune_owner) and _rune_owner == face and inspected_rune == face.rune_instance
	var old_index := -2
	if same_rune and _page_position >= 0:
		old_index = effect_pages[_page_position].index
	_page_position = -1
	if same_rune and old_index >= -1:
		for position_in_card in pages.size():
			if pages[position_in_card].index == old_index:
				_page_position = position_in_card
				break
	_rune_owner = face
	inspected_rune = face.rune_instance
	header.text = header_text.get_slice("\n", 0).replace("[img=9x9]", "[img=14x14]")
	effect_pages = pages
	_rune_card = true
	_pin_to_panel = pin_to_panel
	_details_by_default = in_inventory
	_set_primary_text(text, in_inventory)

func set_rune_tooltip(text: String, force_left: bool = false) -> void:
	_clear_effect_card()
	_set_primary_text(text, force_left)

func _set_primary_text(text: String, force_left: bool) -> void:
	_rune_text = text
	_force_left = force_left
	_update_display()

func set_slot_tooltip(text: String) -> void:
	_slot_text = text
	_update_display()

func hide_tooltip() -> void:
	clear_rune_tooltip()

func clear_rune_tooltip(face: RuneUI = null) -> void:
	if face and face != _rune_owner:
		return
	_clear_effect_card()
	_rune_text = ""
	_stats_text = ""
	_update_display()
	_update_stats_display()

func _clear_effect_card() -> void:
	_rune_card = false
	_details_by_default = false
	_rune_owner = null
	inspected_rune = null
	_page_position = -1
	effect_pages = []

func clear_slot_tooltip() -> void:
	_slot_text = ""
	_update_display()


func set_stats_tooltip(text: String) -> void:
	_stats_text = text
	_update_stats_display()


func clear_stats_tooltip() -> void:
	_stats_text = ""
	_update_stats_display()


## Show tooltip for an ItemUI (relic, modifier, piece)
func show_item_tooltip(item_ui: ItemUI) -> void:
	if not item_ui or not item_ui.item_data:
		return
	
	var text = ""
	
	match item_ui.item_type:
		ItemUI.ItemType.RELIC:
			var relic_data = item_ui.item_data as RelicData
			var relic_instance = item_ui.item_instance as RelicInstance
			text = TooltipBuilder.build_relic_tooltip(relic_data, relic_instance)
		
		ItemUI.ItemType.MODIFIER:
			var modifier_data = item_ui.item_data as SlotModifierData
			text = TooltipBuilder.build_modifier_tooltip(modifier_data)
		
		ItemUI.ItemType.PIECE:
			var piece_data = item_ui.item_data as SlotPieceData
			text = TooltipBuilder.build_piece_tooltip(piece_data)
	
	_item_text = text
	_update_display()


func hide_item_tooltip() -> void:
	_item_text = ""
	_update_display()


func _update_display() -> void:
	var use_plate := _rune_card and not _rune_text.is_empty()
	var can_switch := use_plate and _has_effect_card()
	var show_diagram := can_switch and not is_reading_details()
	var index: int = effect_pages[_page_position].index if show_diagram and _page_position >= 0 else -1
	if focused_effect_index != index:
		focused_effect_index = index
		effect_focus_changed.emit(index)
	header.visible = show_diagram
	diagram.visible = show_diagram
	hint.visible = can_switch
	if show_diagram:
		var position_text := "Geral"
		if _page_position >= 0:
			position_text = "%d/%d" % [_page_position + 1, effect_pages.size()]
		diagram.present(effect_pages, _page_position)
		var to_sheet := "Solte Shift: ficha" if _details_by_default else "Shift: ficha"
		hint.text = "%s   ·   Rolar: efeitos   ·   %s" % [position_text, to_sheet]
	elif can_switch:
		hint.text = "Shift: ver selos" if _details_by_default else "Solte Shift: ver selos"
	if use_plate != _plate_visible:
		_plate_visible = use_plate
		if use_plate:
			panel.add_theme_stylebox_override("panel", planning_style)
		else:
			panel.remove_theme_stylebox_override("panel")
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if use_plate else TextServer.AUTOWRAP_OFF
		label.custom_minimum_size.x = 195 if use_plate else 0
		var font_size := maxi(13, label_settings.font_size) if use_plate else label_settings.font_size
		for role in ["normal", "bold", "italics", "bold_italics"]:
			label.add_theme_font_size_override(role + "_font_size", font_size)
	var final_text = ""
	if show_diagram:
		if _page_position >= 0:
			final_text = effect_pages[_page_position].text
	elif not _rune_text.is_empty():
		final_text = _rune_text
	
	if _item_text != "":
		if final_text != "":
			final_text += "\n" + TooltipTexts.SEPARATOR + "\n"
		final_text += _item_text
		
	if _slot_text != "":
		if final_text != "":
			final_text += "\n" + TooltipTexts.SEPARATOR + "\n"
		final_text += _slot_text
		
	label.visible = not final_text.is_empty()
	label.text = _wrap_text(final_text, 90)
	panel.visible = show_diagram or label.visible
	if panel.visible:
		panel.size = Vector2.ZERO # Reset size to fit content

## Wrap long tooltip lines so individual rune descriptions don't need manual breaks.
func _wrap_text(text: String, max_chars: int = 90) -> String:
	if text.is_empty() or max_chars <= 10:
		return text

	# Normalize spacing around [img] tags so wrapping doesn't split them
	text = _normalize_img_spacing(text)
	var result: Array[String] = []
	for raw_line in text.split("\n"):
		var line = raw_line.strip_edges(false, false)
		if _visible_length(line) <= max_chars:
			result.append(line)
			continue
		var words = line.split(" ")
		var current = ""
		for word in words:
			if current.is_empty():
				current = word
				continue
			var candidate = current + " " + word
			if _visible_length(candidate) > max_chars:
				result.append(current)
				current = word
			else:
				current = candidate
		if not current.is_empty():
			result.append(current)
		# Preserve blank line if original ended with newline
	if text.ends_with("\n"):
		result.append("")
	return "\n".join(result)


func _normalize_img_spacing(text: String) -> String:
	if text.is_empty():
		return text
	var s := text
	var start := 0
	while true:
		var open_idx := s.find("[img", start)
		if open_idx == -1:
			break
		# Ensure there's a space before the opening tag
		if open_idx > 0:
			var prev_ch := s.substr(open_idx - 1, 1)
			if prev_ch != " " and prev_ch != "\n" and prev_ch != "\t":
				s = s.substr(0, open_idx) + " " + s.substr(open_idx, s.length() - open_idx)
				open_idx += 1
		# Find end of opening tag
		var open_end := s.find("]", open_idx)
		if open_end == -1:
			start = open_idx + 4
			continue
		# Find closing tag
		var close_idx := s.find("[/img]", open_end)
		var close_end := 0
		if close_idx == -1:
			close_end = open_end + 1
		else:
			close_end = close_idx + 6
		# Ensure there's a space after the closing tag (or after the opening tag if no close)
		if close_end < s.length():
			var next_ch := s.substr(close_end, 1)
			if next_ch != " " and next_ch != "\n" and next_ch != "\t":
				s = s.substr(0, close_end) + " " + s.substr(close_end, s.length() - close_end)
		start = close_end + 1
	return s


func _visible_length(text: String) -> int:
	var length = 0
	var i = 0
	while i < text.length():
		if text[i] == "[":
			# [img]...[/img] counts as 2 visible chars (icon width)
			if text.find("[img", i) == i:
				var close_idx = text.find("[/img]", i)
				length += 2
				if close_idx == -1:
					i += 4
				else:
					i = close_idx + 6
				continue
			# All other BBCode tags ([color=], [b], [mana_residue_fx], etc.) are invisible markup
			var close = text.find("]", i)
			if close != -1:
				i = close + 1
				continue
		length += 1
		i += 1
	return length

func _apply_label_settings() -> void:
	_apply_label_settings_to(label)


func _install_custom_effects(target_label: RichTextLabel) -> void:
	if not target_label:
		return
	target_label.custom_effects = [
		TooltipFxManaResidue.new(),
		TooltipFxManaAnomaly.new(),
	]


func _apply_label_settings_to(target_label: RichTextLabel) -> void:
	if not label_settings or not target_label:
		return
		
	if label_settings.font:
		target_label.add_theme_font_override("normal_font", label_settings.font)
		target_label.add_theme_font_override("bold_font", label_settings.font)
		target_label.add_theme_font_override("italics_font", label_settings.font)
		target_label.add_theme_font_override("bold_italics_font", label_settings.font)
	
	if label_settings.font_size > 0:
		var base_size = label_settings.font_size
		target_label.add_theme_font_size_override("normal_font_size", base_size)
		target_label.add_theme_font_size_override("bold_font_size", base_size)
		target_label.add_theme_font_size_override("italics_font_size", base_size)
		target_label.add_theme_font_size_override("bold_italics_font_size", base_size)
		
	if label_settings.font_color != Color(1, 1, 1, 1):
		target_label.add_theme_color_override("default_color", label_settings.font_color)
	
	if label_settings.outline_size > 0:
		target_label.add_theme_constant_override("outline_size", label_settings.outline_size)
		target_label.add_theme_color_override("outline_color", label_settings.outline_color)


func _update_stats_display() -> void:
	if _stats_text.is_empty():
		stats_panel.hide()
	else:
		stats_label.text = _stats_text
		stats_panel.show()
		stats_panel.size = Vector2.ZERO
