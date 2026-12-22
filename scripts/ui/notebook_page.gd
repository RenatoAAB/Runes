class_name RuneNotebookPage
extends Control
## Bottom-anchored manuscript for compact and expanded tooltips. Its controls never take the hover
## away from the object being inspected. Long entries scroll inside the paper.

const WIDTH := 196
const LEFT := 19
const TEXT_X := 21
const RIGHT := 184
const TOP_MARGIN := 13
const BODY_FONT: Font = preload("res://text/fonts/body.tres")
const BOLD_FONT: Font = preload("res://text/fonts/bold.tres")
const TITLE_FONT: Font = preload("res://text/fonts/title.tres")
const Plate = preload("res://scripts/ui/rune_effect_plate.gd")
const Ink := preload("res://scripts/ui/keyword_ink.gd")
const PRINT_SIZE := 32
const PORTRAIT_INK := preload("res://resources/shaders/engraved_portrait.gdshader")
const RULE := Color("ac8170")

var header := RichTextLabel.new()
var meta := RichTextLabel.new()
var life := RichTextLabel.new()
var portrait := TextureRect.new()
var label := RichTextLabel.new()
var result := RichTextLabel.new()
var hint := Label.new()
var keycap := Label.new()
var diagram := Plate.new()
var diagram_note := RichTextLabel.new()
var _clip := Control.new()
var _body := Control.new()
var _rule_y := 0
var _foot_y := 0
var _result_rule := ColorRect.new()
var _header_rule := ColorRect.new()
var _footer_rule := ColorRect.new()
var _height := 0
var _last_data: Dictionary = {}
var _held := false
var _margin_icons: Array[TextureRect] = []

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var paper := Panel.new()
	paper.add_theme_stylebox_override("panel", Ink.surface())
	paper.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(paper)
	paper.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_setup_rich(header, self, TITLE_FONT, 24)
	_setup_rich(meta, self, BODY_FONT, 13)
	_setup_rich(life, self, BODY_FONT, 13)
	# The material belongs to the print, never to the shared source texture.
	var engraving := ShaderMaterial.new()
	engraving.shader = PORTRAIT_INK
	portrait.material = engraving
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(portrait)
	_clip.clip_contents = true
	_clip.mouse_filter = MOUSE_FILTER_IGNORE
	_body.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_clip)
	_clip.add_child(_body)
	diagram.mouse_filter = MOUSE_FILTER_IGNORE
	_body.add_child(diagram)
	_setup_rich(diagram_note, _body, BOLD_FONT, 13)
	_setup_rich(label, _body, BODY_FONT, 15)
	_setup_rich(result, _body, BODY_FONT, 13)
	_result_rule.color = RULE
	_result_rule.mouse_filter = MOUSE_FILTER_IGNORE
	_body.add_child(_result_rule)
	hint.mouse_filter = MOUSE_FILTER_IGNORE
	hint.add_theme_font_override("font", BODY_FONT)
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color.BLACK)
	add_child(hint)
	keycap.text = "Shift"
	keycap.mouse_filter = MOUSE_FILTER_IGNORE
	keycap.add_theme_font_override("font", BODY_FONT)
	keycap.add_theme_font_size_override("font_size", 13)
	keycap.add_theme_color_override("font_color", Color.BLACK)
	var key_style := StyleBoxFlat.new()
	key_style.bg_color = Color("ffe1c1")
	key_style.border_color = Color("8b6b60")
	key_style.set_border_width_all(1)
	key_style.content_margin_left = 3
	key_style.content_margin_right = 3
	keycap.add_theme_stylebox_override("normal", key_style)
	add_child(keycap)
	for rule in [_header_rule, _footer_rule]:
		rule.color = RULE
		rule.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(rule)
	get_viewport().size_changed.connect(_on_viewport_resize)
	hide()

func _setup_rich(node: RichTextLabel, parent: Control, font: Font, px: int) -> void:
	if node != header:
		Ink.install(node)
	node.bbcode_enabled = true
	node.scroll_active = false
	node.mouse_filter = MOUSE_FILTER_IGNORE
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	node.add_theme_color_override("default_color", Color.BLACK)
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

func _effect_text(text: String, y: int, compact: bool) -> int:
	for icon in _margin_icons:
		icon.hide()
		icon.queue_free()
	_margin_icons.clear()
	var lines := text.split("\n")
	var images: Dictionary = {}
	if compact:
		for i in lines.size():
			var row := lines[i]
			if row.is_empty():
				lines[i] = "[font_size=6] [/font_size]"
			elif row.begins_with("[img=10x10]res://sprites/ui/notebook/icons/"):
				var end := row.find("[/img]")
				var path := row.substr(row.find("]")+1, end - row.find("]")-1)
				images[i] = load(path)
				lines[i] = row.substr(end+6).trim_prefix(" ").strip_edges()
	# Leave room for the margin icons along the tilted edge of a tall page.
	var body_x := TEXT_X if images.is_empty() else TEXT_X + 4
	var bottom := _place(label, "\n".join(lines), body_x, y, RIGHT - body_x)
	for line: int in images:
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		icon.texture = images[line]
		icon.size = Vector2(10,10)
		icon.position = Vector2(body_x - 12, y + label.get_paragraph_offset(line) + 2)
		_body.add_child(icon)
		_margin_icons.append(icon)
	return bottom

func present(data: Dictionary, held: bool, pages: Array[Dictionary] = [], focus := -1) -> void:
	if data.is_empty():
		_last_data = {}
		hide()
		return
	# Refreshing stats or reflowing the same entry should not replay a sound.
	var new_entry: bool = not visible or _last_data.get("title", "") != data.title
	var expanding: bool = not new_entry and held and not _held
	var was_scrolled := int(-_body.position.y) if visible and _last_data == data and _held == held and diagram.focus_position == focus else 0
	_last_data = data
	_held = held
	var y := _place(header, data.title, LEFT, 12, RIGHT - LEFT)
	portrait.texture = data.get("icon")
	portrait.visible = portrait.texture != null
	portrait.position = Vector2(LEFT, y + 1)
	portrait.size = Vector2.ONE * PRINT_SIZE
	var meta_x := LEFT + PRINT_SIZE + 4 if portrait.visible else LEFT
	var metadata: String = data.get("meta", "")
	# Keep the tier and its number together even beside a long rarity or price.
	metadata = metadata.replace(" · Grau ", "  Grau ")
	var badge := ""
	if not held and not str(data.get("elements_text", "")).is_empty():
		metadata = data.elements_text + "\n" + data.uses_text + " · " + data.rarity_text
		if not str(data.get("price_text", "")).is_empty():
			metadata += "\n" + str(data.price_text)
		badge = str(data.get("life_text", ""))
		if TITLE_FONT.get_string_size(data.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + BODY_FONT.get_string_size(badge,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x > RIGHT-LEFT-14:
			if not badge.is_empty(): metadata += "\n" + badge
			badge = ""
	_place(life, "[right]" + badge + "[/right]" if not badge.is_empty() else "", 86, 16, RIGHT-86)
	var meta_end := _place(meta, metadata, meta_x, y, RIGHT - meta_x)
	_rule_y = maxi(meta_end, y + (PRINT_SIZE if portrait.visible else 0)) + 4
	_clip.position = Vector2(0, _rule_y + 6)
	y = 0
	diagram.visible = held and (not pages.is_empty() or not data.get("overview", {}).is_empty())
	var visible_pages: Array[Dictionary] = []
	if held: visible_pages = pages
	diagram.present(visible_pages, focus if held else -1, data.get("overview", {}) if held else {})
	if diagram.visible:
		diagram.position = Vector2(LEFT, y)
		diagram.size = diagram.custom_minimum_size
		y += ceili(diagram.size.y) + 5
	var graphic: String = data.get("diagram_text", "") if held and (pages.is_empty() or focus == -1) else ""
	if diagram.visible and not data.get("overview", {}).is_empty(): graphic = ""
	y = _place(diagram_note, graphic, TEXT_X, y, RIGHT - TEXT_X)
	if diagram_note.visible:
		y += 5
	var px := 13 if held else 15
	for role in ["normal", "bold", "italics", "bold_italics"]:
		label.add_theme_font_size_override(role + "_font_size", px)
	var text: String = data.details if held else data.compact
	if held and focus >= 0 and focus < pages.size():
		text = data.get("focus_texts", {}).get(pages[focus].index, NotebookContent.ink(pages[focus].text))
	y = _effect_text(text, y, not held)
	var outcome: String = data.get("result", "")
	_result_rule.visible = not outcome.is_empty()
	if _result_rule.visible:
		_result_rule.position = Vector2(LEFT, y + 5)
		_result_rule.size = Vector2(RIGHT - LEFT, 1)
		y += 9
	y = _place(result, outcome, LEFT, y, RIGHT - LEFT)
	_height = y
	var max_height := floori(get_viewport_rect().size.y) - TOP_MARGIN
	var visible_height := maxi(30, mini(_height, max_height - int(_clip.position.y) - 39))
	var both_controls := held and pages.size() > 1 and _height > visible_height
	var extra_footer := 15 if both_controls else 0
	visible_height = maxi(30, visible_height - extra_footer)
	_clip.size = Vector2(WIDTH, visible_height)
	_body.size = Vector2(WIDTH, _height)
	_body.position = Vector2(0, -clampi(was_scrolled, 0, maxi(0, _height - visible_height)))
	_foot_y = int(_clip.position.y) + visible_height + 4
	_header_rule.position = Vector2(LEFT, _rule_y)
	_footer_rule.position = Vector2(LEFT, _foot_y)
	_header_rule.size = Vector2(RIGHT - LEFT, 1)
	_footer_rule.size = Vector2(RIGHT - LEFT, 1)
	hint.text = "Ver anotações"
	if held:
		hint.text = "Roda · ver efeitos" if pages.size() > 1 else "Solte para fechar"
	if _height > visible_height:
		hint.text = "Roda · efeitos\nPgUp/PgDn · texto" if both_controls else ("PgUp/PgDn · texto" if held else "Ver mais · rolar texto")
	keycap.position = Vector2(LEFT, _foot_y + 3)
	hint.position = Vector2(LEFT + 33, _foot_y + 3)
	size = Vector2(WIDTH, _foot_y + 31 + extra_footer)
	anchor_page()
	show()
	if is_visible_in_tree():
		if new_entry and portrait.visible:
			get_node("/root/SoundManager").play_detail(&"nib_touch")
		elif expanding:
			get_node("/root/SoundManager").play_detail(&"folio_shift")
			preload("res://scripts/ui/book_motion.gd").turn(self)

func anchor_page() -> void:
	pivot_offset = Vector2(0, size.y)
	position = Vector2(0, get_viewport_rect().size.y - 2 - size.y)

func scroll_by(amount: int) -> bool:
	var start := int(-_body.position.y)
	var next := clampi(start + amount, 0, maxi(0, _height - int(_clip.size.y)))
	_body.position.y = -next
	return start != next

func _on_viewport_resize() -> void:
	if visible and not _last_data.is_empty():
		present(_last_data, _held, diagram.pages, diagram.focus_position)
