extends RuneNotebookPage
## One inscription for the handheld book, the result spread and its turning leaf.
const Glossary := preload("res://scripts/ui/grimoire_glossary.gd")
const Etching := preload("res://scripts/ui/grimoire_ink.gd")
const ROWS := 4
var explanation := RichTextLabel.new()
var engraving := Etching.new()
var definition := Etching.new()
var effect_pages := 1
var _link := ""
var _face_top := 0
var _marks: Array = []
var _history: Array = []


func _ready() -> void:
	super()
	portrait.reparent(_print, false)
	meta.reparent(_print, false)
	_print.add_child(engraving)
	_header_rule.hide()
	add_child(definition)
	_setup_rich(explanation, definition, BODY_FONT, 13)
	explanation.position = Vector2(2, 74)
	explanation.size = Vector2(130, 108)
	explanation.hide()
	definition.hide()
	for block: RichTextLabel in [header, meta, label, result]:
		block.meta_underlined = false
		block.mouse_filter = MOUSE_FILTER_IGNORE
		block.meta_hover_started.connect(_select)
		block.meta_hover_ended.connect(_deselect)
		block.add_theme_constant_override("line_separation", 0)
	header.add_theme_font_override("normal_font", TITLE_FONT)
	header.add_theme_color_override("default_color", RUBRIC)


func _place(node: RichTextLabel, value: String, x: int, y: int, span: int) -> int:
	return super(node, Glossary.annotate(value), x, y, span)


func _title(value: String, sale := false) -> void:
	var px := 17
	while px > 9 and TITLE_FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > COLUMN:
		px -= 1
	_font_size(header, px)
	var text := Glossary.link("reciclar", value) if sale else value
	header.position = Vector2(MARGIN, 21 if sale else 0)
	header.size = Vector2(COLUMN, 1)
	header.text = "[center]" + text + "[/center]"
	header.size.y = header.get_content_height()


func _rune_line(data: Dictionary) -> String:
	var price: String = data.price_text
	var status: String = data.life_text
	var rarity: String = data.rarity_text
	var tone: String = {"Rara":"0054a6", "Comum":"48505a", "Incomum":"006235"}.get(rarity, "80314a")
	var line := "[color=#%s]%s[/color]" % [tone, rarity]
	if not price.is_empty():
		line += "\t" + price
	elif not status.is_empty():
		line += "\t" + status
	line += "\n" + str(data.get("sigils", data.affinities))
	if data.show_uses:
		line += "\n" + str(data.uses_text)
	else:
		var counter := NotebookContent.rich("{activation}%d" % data.charge_base)
		if data.charge_gain != 0:
			counter += " [color=#c04a04]%+d[/color]" % data.charge_gain
		if data.charge_extra != 0:
			counter += " %+d" % data.charge_extra
		line += "\t" + counter
	if not price.is_empty() and not status.is_empty():
		line += "\n" + status
	return line


func _layout_short(data: Dictionary) -> void:
	_history = data.get("history", []).duplicate(true)
	_marks = data.get("marks", [])
	var sale: bool = data.get("recycling", false)
	var rune := data.has("affinities")
	engraving.sale = sale
	portrait.texture = data.get("icon")
	portrait.visible = portrait.texture != null
	_font_size(meta, 13 if rune else 14)
	meta.tab_stops = PackedFloat32Array([44.0] if rune else [76.0])
	var first := 36 if portrait.visible else 2
	var metadata: String = data.get("meta", "")
	if rune:
		metadata = _rune_line(data)
	elif data.has("kind_text"):
		metadata = data.kind_text
		if not data.tag.is_empty():
			metadata += "\n" + str(data.tag)
		var rarity: String = data.rarity_text
		if not data.price_text.is_empty(): rarity += "\t" + data.price_text
		if data.tag.is_empty():
			metadata += "\n" + rarity
		else:
			metadata = "[indent]" + metadata.replace("\n", "[/indent]\n[indent]") + "[/indent]\n" + rarity
			first = 2
	meta.tab_size = 11
	var end := _place(meta, metadata, first, 19, PRINT_WIDTH - first - 1)
	_face_top = maxi(51 if portrait.visible else 19, end) + 16
	var text: String = data.compact.replace("\n\n", "\n")
	label.tab_stops = PackedFloat32Array([53.0 if data.get("entity_id") == "estagnacao" else 14.0] if rune else [78.0])
	label.add_theme_font_override("bold_font", BODY_FONT if rune else BOLD_FONT)
	label.add_theme_font_override("normal_font", TITLE_FONT if sale else BODY_FONT)
	_font_size(label, 18 if sale else INK_PX)
	if sale:
		_face_top = 130
		# Currency in the refund is a balance, never a mark in a slot.
		label.position = Vector2.ZERO
		label.size = Vector2(COLUMN, 1)
		label.text = "[center]" + Glossary.link("saldo", "[color=#004687]" + text + "[/color]") + "[/center]"
		label.size.y = label.get_content_height()
		_height = ceili(label.size.y)
	else:
		_height = _place(label, text, 0, 0, COLUMN)
		for px in [13, 12]:
			if _height <= 164 - _face_top: break
			_font_size(label, px)
			_height = _place(label, text, 0, 0, COLUMN)
	var outcome: String = data.get("result", "")
	_result_rule.visible = not outcome.is_empty()
	if _result_rule.visible:
		_result_rule.position = Vector2(0, _height + 4)
		_result_rule.size = Vector2(COLUMN, 1)
		_height += 8
	_height = _place(result, outcome, 0, _height, COLUMN)
	_paginate(_face_top)


func _paginate(top: int) -> void:
	_clip.position = Vector2(MARGIN, top)
	_body.size = Vector2(COLUMN, _height)
	_breaks = PackedInt32Array([0])
	var limit := 164 if not _history.is_empty() or not _marks.is_empty() or _height + top > 180 else 180
	for block: RichTextLabel in [label, result]:
		if not block.visible:
			continue
		for i in block.get_line_count():
			var start := int(block.position.y + block.get_line_offset(i))
			var end := int(block.position.y + block.size.y)
			if i + 1 < block.get_line_count():
				end = int(block.position.y + block.get_line_offset(i + 1))
			if i == 0 and block == result: start -= 8
			if end - _breaks[-1] > limit - top and start > _breaks[-1]:
				_breaks.append(start)
	_breaks.append(_height)
	effect_pages = _breaks.size() - 1
	page_count = effect_pages + ceili(float(_history.size()) / ROWS)
	page_index = mini(page_index, page_count - 1)
	_show_page()


func _show_page() -> void:
	var past := page_index >= effect_pages
	var sale := engraving.sale
	_title("Histórico" if past else str(_last_data.title), sale)
	portrait.position = Vector2(51, 21) if past else (Vector2(35, 51) if sale else Vector2(1, 19))
	portrait.size = Vector2.ONE * (64 if sale else 32)
	meta.visible = not past and not meta.text.is_empty()
	_clip.visible = not past
	engraving.marks = [] if past else _marks
	engraving.divider = -1 if sale or past else _face_top - 10
	engraving.rows = []
	if past:
		var start := (page_index - effect_pages) * ROWS
		engraving.rows = _history.slice(start, start + ROWS)
	else:
		super()
	_more.visible = page_count > 1
	_more.text = "%d / %d" % [page_index + 1, page_count] if _more.visible else ""
	_more.position.y = 166
	engraving.queue_redraw()


func investigate(active: bool) -> void:
	definition.visible = active
	_select("")
	for block: RichTextLabel in [header, meta, label, result]:
		block.mouse_filter = MOUSE_FILTER_STOP if active else MOUSE_FILTER_IGNORE


func inspect_at(point: Vector2) -> void:
	_inspect_local(get_global_transform().affine_inverse() * point)


func _inspect_local(local: Vector2) -> void:
	var symbol := engraving.lookup(local)
	_define(symbol if not symbol.is_empty() else _link)


func _select(term: String) -> void:
	_link = term
	_define(term)


func _define(term: String) -> void:
	if term == definition.term: return
	definition.term = term
	definition.component = _last_data.get("installed_modifier", {}) if term == "mod" else {}
	var item := definition.component
	explanation.visible = not item.is_empty()
	if explanation.visible:
		var parts := PackedStringArray()
		for field in ["tag", "result", "compact"]:
			if not item[field].is_empty(): parts.append(item[field])
		explanation.text = "\n".join(parts)
		_font_size(explanation, 13)
		if explanation.get_content_height() > 108:
			_font_size(explanation, 12)
	else:
		explanation.clear()
	definition.queue_redraw()


func _deselect(term: String) -> void:
	if _link == term: _select("")
