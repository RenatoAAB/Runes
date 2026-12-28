class_name RuneNotebookPage
extends Control
## A single inscription shared by the handheld grimoire and the round ledger.
const Motion = preload("res://scripts/ui/grimoire_motion.gd")
const PRINT_WIDTH := Motion.INK_SIZE.x
const PRINT_HEIGHT := Motion.INK_SIZE.y
const MARGIN := 1
const COLUMN := PRINT_WIDTH - MARGIN * 2
const PRINT_SIZE := 32
const INK_PX := 14
const INK := Color("492716")
const RUBRIC := Color("80314a")
const RULE := Color("96502d99")
const BODY_FONT: Font = preload("res://text/fonts/body.tres")
const BOLD_FONT: Font = preload("res://text/fonts/bold.tres")
const TITLE_FONT: Font = preload("res://text/fonts/title.tres")
const Ink := preload("res://scripts/ui/keyword_ink.gd")
const PORTRAIT_INK := preload("res://resources/shaders/engraved_portrait.gdshader")
var header := RichTextLabel.new()
var meta := RichTextLabel.new()
var portrait := TextureRect.new()
var label := RichTextLabel.new()
var result := RichTextLabel.new()
var _clip := Control.new()
var _body := Control.new()
var _result_rule := ColorRect.new()
var _header_rule := ColorRect.new()
var _height := 0
var _last_data: Dictionary = {}
var _print := Control.new()
var _more := Label.new()
var page_index := 0
var page_count := 1
var _breaks := PackedInt32Array()


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_print.size = Vector2(PRINT_WIDTH, PRINT_HEIGHT)
	_print.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_clip.clip_contents = true
	add_child(_print)
	_print.add_child(_clip)
	_clip.add_child(_body)
	_body.add_child(portrait)
	var engraving := ShaderMaterial.new()
	engraving.shader = PORTRAIT_INK
	engraving.set_shader_parameter("ink", INK)
	portrait.material = engraving
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	for rich in [header, meta, label, result]:
		_setup_rich(rich, _print if rich == header else _body, BODY_FONT, INK_PX)
		Ink.install(rich)
	for rule in [_header_rule, _result_rule]:
		rule.color = RULE
		_body.add_child(rule)
	_more.add_theme_font_override("font", BODY_FONT)
	_more.add_theme_font_size_override("font_size", 13)
	_more.add_theme_color_override("font_color", RUBRIC)
	_more.position = Vector2(MARGIN, PRINT_HEIGHT - 21)
	_print.add_child(_more)
	for node in [_print, _clip, _body, portrait, _more, _header_rule, _result_rule]:
		node.mouse_filter = MOUSE_FILTER_IGNORE
	hide()


func present(data: Dictionary) -> void:
	if data.is_empty():
		_last_data = {}
		page_index = 0
		page_count = 1
		hide()
		return
	if not visible or _last_data != data:
		page_index = 0
	_last_data = data
	_layout_short(data)
	show()


func _setup_rich(node: RichTextLabel, parent: Control, font: Font, px: int) -> void:
	node.bbcode_enabled = true
	node.scroll_active = false
	node.mouse_filter = MOUSE_FILTER_IGNORE
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	node.add_theme_color_override("default_color", INK)
	node.add_theme_constant_override("line_separation", 2)
	for role in ["normal", "bold", "italics", "bold_italics"]:
		node.add_theme_font_override(role + "_font", BOLD_FONT if font == BODY_FONT and "bold" in role else font)
		node.add_theme_font_size_override(role + "_font_size", px)
	parent.add_child(node)

func _place(node: RichTextLabel, value: String, x: int, y: int, width: int) -> int:
	node.visible = not value.is_empty()
	if value.is_empty():
		node.text = ""
		return y
	node.position = Vector2(x, y)
	node.size = Vector2(width, 1)
	node.text = value if node == header else Ink.format_text(value)
	node.size.y = maxi(1, node.get_content_height())
	return y + ceili(node.size.y)

func turn_page(direction: int) -> bool:
	var target := page_index + direction
	if not visible or absi(direction) != 1 or target < 0 or target >= page_count:
		return false
	page_index = target
	_show_page()
	return true


func _show_page() -> void:
	var start := _breaks[page_index]
	_clip.size = Vector2(COLUMN, _breaks[page_index + 1] - start)
	_body.position = Vector2(0, -start)
	_more.visible = page_count > 1
	_more.text = "%d / %d" % [page_index + 1, page_count] if _more.visible else ""
	_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_more.size = Vector2(COLUMN - 3, 14)


func _paginate(top: int) -> void:
	_clip.position = Vector2(MARGIN, top)
	_body.size = Vector2(COLUMN, _height)
	_breaks = PackedInt32Array([0])
	if top + _height > PRINT_HEIGHT - 7:
		# Split only between shaped lines, including wrapped text and inline icons.
		# A divider travels with the first line of the following section.
		var capacity := PRINT_HEIGHT - top - 22
		for block: RichTextLabel in [meta, label, result]:
			if not block.visible:
				continue
			for row in block.get_line_count():
				var start := int(block.position.y + block.get_line_offset(row))
				var end := int(block.position.y + block.size.y)
				if row + 1 < block.get_line_count():
					end = int(block.position.y + block.get_line_offset(row + 1))
				if row == 0 and block != meta:
					start -= 8
				if end - _breaks[-1] > capacity and start > _breaks[-1]:
					_breaks.append(start)
	_breaks.append(_height)
	page_count = _breaks.size() - 1
	page_index = mini(page_index, page_count - 1)
	_show_page()


func _font_size(node: RichTextLabel, px: int) -> void:
	for role in ["normal", "bold", "italics", "bold_italics"]:
		node.add_theme_font_size_override(role + "_font_size", px)


func _layout_short(data: Dictionary) -> void:
	var rune := data.has("affinities")
	var px := 17 if rune else INK_PX
	while rune and px > INK_PX and TITLE_FONT.get_string_size(data.title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > COLUMN:
		px -= 1
	_font_size(header, px)
	header.add_theme_font_override("normal_font", TITLE_FONT if rune else BOLD_FONT)
	header.add_theme_color_override("default_color", RUBRIC)
	for node in [meta, label, result]:
		_font_size(node, INK_PX)
		node.add_theme_constant_override("line_separation", 1 if rune else 0)
		node.add_theme_font_override("bold_font", BODY_FONT if rune else BOLD_FONT)
	meta.tab_stops = PackedFloat32Array([47.0]) if rune else PackedFloat32Array()
	label.tab_stops = PackedFloat32Array([53.0 if data.get("entity_id") == "estagnacao" else 14.0]) if rune else PackedFloat32Array([78.0])
	var title_x := maxi(0, floori((COLUMN - TITLE_FONT.get_string_size(data.title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) / 2)) if rune else 0
	var top := _place(header, data.title, MARGIN + title_x, 0, COLUMN - title_x) + (4 if rune else 0)
	var y := 0
	portrait.texture = data.get("icon")
	portrait.visible = portrait.texture != null
	# Native pixels keep the etched edges intact, even beside a long price.
	portrait.position = Vector2(0, y + (0 if rune else 2))
	portrait.size = Vector2.ONE * PRINT_SIZE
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
	var inset := PRINT_SIZE + 2 if portrait.visible else 0
	var end := _place(meta, metadata, inset, y, COLUMN - inset)
	y = maxi(y + (PRINT_SIZE if portrait.visible else 0), end)
	_header_rule.position = Vector2(1, y + 4)
	_header_rule.size = Vector2(COLUMN - 2, 1)
	var text: String = data.compact.replace("\n\n", "\n")
	var outcome: String = data.get("result", "")
	_height = _place(label, text, 0, y + (8 if rune else 9), COLUMN)
	_result_rule.visible = not outcome.is_empty()
	if _result_rule.visible:
		_result_rule.position = Vector2(0, _height + 4)
		_result_rule.size = Vector2(COLUMN, 1)
		_height += 8
	_height = _place(result, outcome, 0, _height, COLUMN)
	_paginate(top)
