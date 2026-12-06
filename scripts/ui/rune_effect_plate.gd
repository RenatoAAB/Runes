extends Control
## One tablet for board, shop and inventory. The wheel moves the engraving's
## focus without removing or relaying out the other seals.
const WIDTH := 195
const ROW := 39
const GUTTER := 36
const FONT := preload("res://text/Born2bSportyFS.otf")
const INK := Color("#23172e")
const SOCKET := Color("#6b5361")
const BRONZE := Color("#9d6356")
const GOLD := Color("#ffdc8f")
const LIGHT := Color("#f9cf9c")
const MUTED := Color("#bbabb3")

var pages: Array[Dictionary] = []
var focus_position := -1
var _boxes: Array[Rect2] = []

func present(entries: Array[Dictionary], focus: int) -> void:
	if pages != entries:
		pages = entries.duplicate()
		_compose()
	focus_position = focus
	queue_redraw()


func _compose() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_boxes.clear()
	var top := 0
	var pos := 0
	while pos < pages.size():
		var first := pos
		# Local events share one register, as in the two upper sockets of Gota.
		var pair: bool = pages[pos].location == "Aqui" and pos + 1 < pages.size() and pages[pos + 1].location == "Aqui" and pages[pos].condition_seal == pages[pos + 1].condition_seal
		var width := (WIDTH - GUTTER) / 2 if pair else WIDTH - GUTTER
		for column in (2 if pair else 1):
			var box := Rect2(GUTTER + column * width, top + 2, width - 1, ROW - 4)
			_boxes.append(box)
			_add_seal(pos, box, pair)
			pos += 1
		top += ROW
		var gate: String = pages[first].condition_seal
		if not gate.is_empty():
			_label("Condition%d" % first, "Sintonia  " + gate, Rect2(GUTTER, top - 1, WIDTH - GUTTER, 16), 13, LIGHT)
			top += 16
	custom_minimum_size = Vector2(WIDTH, top + 1)


func _add_seal(pos: int, box: Rect2, paired: bool) -> void:
	var page := pages[pos]
	var tile := Rect2(box.position + Vector2(2, 2), Vector2(30, 31))
	var copy := Rect2(box.position + Vector2(35, 0), box.size - Vector2(36, 0))
	var live: bool = page.enabled and (not page.known or not page.shape_cells.is_empty())
	var color := LIGHT if live else MUTED
	# Local pairs share the spatial caption. Keep each seal's meaning on its node.
	var location := _label("Location%d" % pos, page.location, Rect2(0, box.position.y, GUTTER, box.size.y), 12, LIGHT)
	location.visible = box.position.x == GUTTER
	var target: String = page.target
	if not page.known and page.location == "Aqui" and not page.affects_cell:
		target = page.subject
	var has_portrait := "[img" in target
	if has_portrait:
		target = target.replace("21x21", "15x15" if target.count("[img") > 1 else "30x30").replace("[/img] [img", "[/img][img")
	var symbols: String = page.symbols if not page.symbols.is_empty() else "◇"
	var magnitude: String = page.amount
	var action := symbols + (" " + magnitude if not magnitude.is_empty() else "")
	var caption: String = page.caption if not page.caption.is_empty() else "inscrição"
	if not paired and page.known and page.shape_cells.size() > 1 and not page.possible:
		caption += " · %d casas" % page.shape_cells.size()
	if has_portrait and page.glyphs == PackedStringArray(["destroyed_x"]):
		_label("Target%d" % pos, target, tile, 12, Color.WHITE, true)
		# Use the original full-size destruction stamp over the portrait.
		_label("Action%d" % pos, TooltipFormatter.glyph_text(page.glyphs, 30), tile, 13, color, true)
		_label("Caption%d" % pos, caption, copy, 13, color)
	elif has_portrait:
		_label("Target%d" % pos, target, tile, 12, Color.WHITE, true)
		_label("Action%d" % pos, action + "\n" + caption, copy, 13, color)
	elif page.affects_cell and magnitude.is_empty() and not page.possible:
		_label("Action%d" % pos, symbols, tile, 13, color, true)
		var cell_caption: String = caption if live and page.location == "Aqui" else target
		_label("Target%d" % pos, cell_caption, copy, 13, color)
	else:
		var socket_text := "runa"
		if page.affects_cell:
			socket_text = "casa"
		if page.known and page.shape_cells.is_empty():
			socket_text = "—"
		_label("Target%d" % pos, socket_text, tile, 12, color, true)
		var qualifier := caption
		if page.possible:
			qualifier = target
		elif page.known and not live:
			qualifier = "sem alvo" if page.enabled else "aguarda"
		_label("Action%d" % pos, action + "\n" + qualifier, copy, 13, color)
	if not paired and page.shape_size > 0:
		# Leave space for the actual or schematic footprint at the end of the row.
		for child in get_children():
			if child.name in ["Target%d" % pos, "Action%d" % pos] and child.position.x == copy.position.x:
				child.size.x -= 23


func _label(id: String, bbcode: String, bounds: Rect2, font_size: int, tint: Color, centered := false) -> RichTextLabel:
	var node := RichTextLabel.new()
	node.name = id
	node.bbcode_enabled = true
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.scroll_active = false
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for role in ["normal", "bold", "italics", "bold_italics"]:
		node.add_theme_font_override(role + "_font", FONT)
		node.add_theme_font_size_override(role + "_font_size", font_size)
	node.add_theme_constant_override("line_separation", 0)
	node.add_theme_color_override("default_color", tint)
	node.position = bounds.position
	node.size = bounds.size
	node.text = "[center]%s[/center]" % bbcode if centered else bbcode
	add_child(node)
	return node


func _draw() -> void:
	for i in pages.size():
		var page := pages[i]
		var box := _boxes[i]
		if box.position.x == GUTTER:
			draw_line(Vector2(0, box.position.y - 1), Vector2(WIDTH, box.position.y - 1), BRONZE.darkened(0.28))
		var frame := Rect2(box.position + Vector2(1, 1), Vector2(32, 33))
		draw_rect(frame, INK)
		draw_rect(frame.grow(-2), SOCKET)
		draw_line(frame.position + Vector2(2, 30), frame.position + Vector2(29, 30), BRONZE)
		if box.size.x > 100 and page.shape_size > 0:
			_draw_shape(page, box.end - Vector2(12, 16))
		if i == focus_position:
			draw_rect(box, GOLD, false, 1.0)


func _draw_shape(page: Dictionary, center: Vector2) -> void:
	var side := int(page.shape_size)
	var pitch := mini(6, floori(21.0 / side))
	var start := (center - Vector2.ONE * (side * pitch / 2.0)).round()
	var accent := EffectColors.get_effect_ui_color(page.index) if page.index >= 0 else LIGHT
	for y in side:
		for x in side:
			var cell := Vector2i(x, y)
			var rect := Rect2(start + Vector2(cell) * pitch, Vector2.ONE * (pitch - 1))
			draw_rect(rect, accent if cell in page.shape_cells else BRONZE.darkened(0.45))
			if cell == page.shape_source:
				draw_rect(rect, LIGHT, false, 1.0)
