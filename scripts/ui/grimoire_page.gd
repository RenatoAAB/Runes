extends RuneNotebookPage
## The live short entry and the expanded sheet share the same labels, portrait
## and scroll state. The result screen still uses RuneNotebookPage directly.

const Motion = preload("res://scripts/ui/grimoire_motion.gd")
const PRINT_WIDTH := Motion.INK_SIZE.x
const PRINT_HEIGHT := Motion.INK_SIZE.y
const INK_PX := 16
var motion := Motion.new()
var _details := Control.new()
var _print := Control.new()
var _more := Label.new()
var _entry_key := ""


func _ready() -> void:
	super()
	_details.mouse_filter = MOUSE_FILTER_IGNORE
	var page_children := get_children()
	add_child(_details)
	for child in page_children:
		child.reparent(_details, false)
	_details.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	label.tab_stops = PackedFloat32Array([78.0])
	_print.mouse_filter = MOUSE_FILTER_IGNORE
	_print.size = Vector2(PRINT_WIDTH, PRINT_HEIGHT)
	add_child(_print)
	_more.mouse_filter = MOUSE_FILTER_IGNORE
	_more.add_theme_font_override("font", BODY_FONT)
	_more.add_theme_font_size_override("font_size", INK_PX)
	_more.add_theme_color_override("font_color", Color("753c54"))
	_more.position = Vector2(0, PRINT_HEIGHT - 18)
	_print.add_child(_more)


func _mode(details: bool) -> void:
	var parent := _details if details else _print
	if header.get_parent() == parent:
		return
	_details.visible = details
	for control in [header, _clip]:
		control.reparent(parent, false)
	# Only pin the title. Long metadata must leave the rules reachable at 16 px.
	for control in [portrait, meta, _header_rule]:
		control.reparent(_details if details else _body, false)
	for node in [header, meta, label, result]:
		node.add_theme_color_override("default_color", Color.BLACK if details else Color("382433"))
		node.add_theme_constant_override("line_separation", 2 if details else 0)
		_font_size(node, 13 if details else INK_PX)
	_header_rule.color = RULE if details else Color("966c6c")
	for role in ["normal", "bold", "italics", "bold_italics"]:
		header.add_theme_font_override(role + "_font", TITLE_FONT)
	if details:
		_font_size(header, 24)
		meta.tab_stops = PackedFloat32Array()
		label.tab_stops = PackedFloat32Array([78.0])
		for node in [meta, label, result]:
			node.add_theme_font_override("bold_font", BOLD_FONT)


func _font_size(node: RichTextLabel, px: int) -> void:
	for role in ["normal", "bold", "italics", "bold_italics"]:
		node.add_theme_font_size_override(role + "_font_size", px)


func present(data: Dictionary, held: bool, pages: Array[Dictionary] = [], focus := -1) -> void:
	if data.is_empty():
		motion.release_entry()
		super(data, held, pages, focus)
		return
	if held:
		motion.cancel()
		_mode(true)
		super(data, held, pages, focus)
		return

	var fresh: bool = not visible or _last_data.get("title") != data.title
	var saved_scroll := int(-_body.position.y) if not _held and _last_data == data else 0
	var pointer := get_global_mouse_position()
	# The slot and its item can exit on different notifications. Refreshing the
	# surviving card is not an inspection of whatever the mouse now points to.
	if not visible or not is_same(data, _last_data) or _held:
		var owner_control := get_viewport().gui_get_hovered_control()
		var owner_id := owner_control.get_instance_id() if owner_control else 0
		_entry_key = "%s:%s" % [owner_id, data.get("entity_id", data.title)]
	var target := motion.inspect(_entry_key, pointer, _held and visible)
	if _print.get_parent() != target:
		_print.reparent(target, false)
	_mode(false)
	_last_data = data
	_held = false
	diagram.hide()
	diagram_note.hide()
	for icon in _margin_icons:
		icon.hide()
	_layout_short(data, saved_scroll)
	# Expose the visible footprint of the book and glove, not just the ink.
	var bounds := motion.reading_bounds()
	size = bounds.size
	position = bounds.position
	show()
	if fresh and portrait.visible and is_visible_in_tree():
		get_node("/root/SoundManager").play_detail(&"nib_touch")


func _layout_short(data: Dictionary, scroll: int) -> void:
	var rune := data.has("affinities")
	var px := 19 if rune else INK_PX
	while px > INK_PX and TITLE_FONT.get_string_size(data.title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > PRINT_WIDTH:
		px -= 1
	_font_size(header, px)
	header.add_theme_font_override("normal_font", TITLE_FONT if rune else BOLD_FONT)
	for node in [meta, label, result]:
		node.add_theme_font_override("bold_font", BODY_FONT if rune else BOLD_FONT)
	var wide_price := rune and BODY_FONT.get_string_size(data.price_text, HORIZONTAL_ALIGNMENT_LEFT, -1, INK_PX).x > 46
	meta.tab_stops = PackedFloat32Array([55.0 if wide_price else 59.0]) if rune else PackedFloat32Array()
	var print_size := PRINT_SIZE
	var text_inset := 36
	if rune:
		print_size = 23 if wide_price else 27
		text_inset = print_size + 2
	label.tab_stops = PackedFloat32Array([53.0 if data.get("entity_id") == "estagnacao" else 14.0]) if rune else PackedFloat32Array([78.0])
	var top := _place(header, data.title, 0, 0, PRINT_WIDTH) + (2 if rune else 0)
	var y := 0
	portrait.texture = data.get("icon")
	portrait.visible = portrait.texture != null
	portrait.position = Vector2(0, y + (3 if rune else 2))
	portrait.size = Vector2.ONE * print_size
	var metadata: String = data.get("meta", "")
	if rune:
		metadata = data.rarity_text
		if not data.price_text.is_empty():
			metadata += "\t" + data.price_text
		metadata += "\n" + data.affinities + ("\n" + data.uses_text if data.get("show_uses", false) else "\t" + data.charges)
		if not data.life_text.is_empty():
			metadata += "\n" + data.life_text
	elif not str(data.get("rarity_text", "")).is_empty():
		metadata = metadata.replace(" · " + data.rarity_text, "\n" + data.rarity_text)
	var inset := text_inset if portrait.visible else 0
	var end := _place(meta, metadata, inset, y, PRINT_WIDTH - inset)
	y = maxi(y + (PRINT_SIZE if portrait.visible else 0), end)
	_header_rule.position = Vector2(1, y + 4)
	_header_rule.size = Vector2(131, 1)
	var text: String = data.compact.replace("\n\n", "\n")
	var outcome: String = data.get("result", "")
	_height = _place(label, text, 0, y + (8 if rune else 9), PRINT_WIDTH)
	_result_rule.visible = not outcome.is_empty()
	if _result_rule.visible:
		_result_rule.position = Vector2(0, _height + 4)
		_result_rule.size = Vector2(PRINT_WIDTH, 1)
		_height += 8
	_height = _place(result, outcome, 0, _height, PRINT_WIDTH)
	_more.visible = top + _height > PRINT_HEIGHT
	_more.text = "Rolar · PgUp/PgDn"
	_clip.position = Vector2(0, top)
	_clip.size = Vector2(PRINT_WIDTH, maxi(1, PRINT_HEIGHT - top - (19 if _more.visible else 0)))
	_body.size = Vector2(PRINT_WIDTH, _height)
	_body.position = Vector2(0, -clampi(scroll, 0, maxi(0, _height - int(_clip.size.y))))
