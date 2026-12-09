extends Control
## The marks show actual target cells on the board, or the selector's schematic
## away from it. The page order and original effect indices stay independent.
const WIDTH := 167
const BODY: Font = preload("res://text/fonts/body.tres")
const INK := Color("332632")
const LINE := Color("aa8270")
const TARGET := Color("68a99b")
var pages: Array[Dictionary] = []
var focus_position := -1
var _rows: Array[Rect2] = []
var _overview: Dictionary = {}

func present(entries: Array[Dictionary], focus: int, overview: Dictionary = {}) -> void:
	var general := overview if focus < 0 else {}
	if pages != entries or general != _overview:
		pages = entries.duplicate()
		_overview = general
		_compose()
	focus_position = focus
	queue_redraw()

func _compose() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_rows.clear()
	if not _overview.is_empty():
		var heading := _label("Scope", "[b]%s[/b]" % _overview.scope, 42, 1, 13)
		var caption := _label("Outcome", _overview.caption, 42, ceili(heading.size.y) + 2, 13)
		custom_minimum_size = Vector2(WIDTH, maxf(36, caption.position.y + caption.size.y + 2))
		return
	var y := 0
	for pos in pages.size():
		var page := pages[pos]
		var x := 36
		var top := y
		var location := str(page.location)
		var where := _label("Location%d" % pos, location, x, y, 13)
		y += ceili(where.size.y)
		var target: String = page.target
		var action := str(page.symbols)
		if not str(page.amount).is_empty():
			action += " " + str(page.amount)
			if page.caption in ["pontos", "pontos base", "pontos permanentes", "por runa ativada", "por runa de Fogo", "por runa de Ar ou Fogo", "passos de recuo"]:
				action += " " + ("passo de recuo" if page.caption == "passos de recuo" and str(page.amount) == "1" else str(page.caption))
		elif not str(page.caption).is_empty():
			action += " " + str(page.caption)
		var act := _label("Action%d" % pos, action, x, y, 12)
		y += ceili(act.size.y)
		if target == location:
			target = ""
		var status := str(page.get("condition_status", ""))
		if not status.is_empty():
			target += ("\n" if not target.is_empty() else "") + status
		var gate := str(page.condition_seal)
		if not gate.is_empty():
			target += (" · " if not target.is_empty() else "") + gate
		var receiver := _label("Target%d" % pos, target.replace("21x21", "14x14"), x, y, 12)
		if not target.is_empty():
			y += ceili(receiver.size.y)
		y = maxi(top + 34, y) + 3
		_rows.append(Rect2(0, top, WIDTH, y - top))
	custom_minimum_size = Vector2(WIDTH, y)

func _label(id: String, code: String, x: int, y: int, px: int) -> RichTextLabel:
	var node := RichTextLabel.new()
	node.name = id
	node.bbcode_enabled = true
	node.scroll_active = false
	node.mouse_filter = MOUSE_FILTER_IGNORE
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	node.add_theme_font_override("normal_font", BODY)
	node.add_theme_font_size_override("normal_font_size", px)
	node.add_theme_color_override("default_color", INK)
	node.add_theme_constant_override("line_separation", 0)
	add_child(node)
	node.position = Vector2(x, y)
	node.size = Vector2(WIDTH - x, 1)
	node.text = NotebookContent.ink(code)
	node.size.y = maxi(1, node.get_content_height())
	return node

func _draw() -> void:
	if not _overview.is_empty():
		var side := int(_overview.side)
		if side == 0:
			draw_texture_rect(preload("res://sprites/ui/notebook/icons/heat.png"), Rect2(1, 8, 12, 12), false)
			draw_line(Vector2(14,14), Vector2(24,14), INK)
			draw_line(Vector2(24,14), Vector2(21,11), INK)
			draw_line(Vector2(24,14), Vector2(21,17), INK)
			draw_texture_rect(preload("res://sprites/ui/notebook/icons/multiplier.png"), Rect2(26, 8, 12, 12), false)
		else:
			var pitch := mini(10, floori(35.0 / side))
			var origin: Vector2i = _overview.source
			for y in side:
				for x in side:
					var coord := Vector2i(x, y)
					var board := coord + origin - Vector2i.ONE if _overview.known and side == 3 else coord
					var rect := Rect2(1 + x*pitch, 2 + y*pitch, pitch-1, pitch-1)
					if board in _overview.cells:
						draw_rect(rect, TARGET)
						draw_line(rect.position + Vector2(1, rect.size.y-2), rect.position + Vector2(rect.size.x-2, 1), INK)
					draw_rect(rect, INK, false, 1)
					if board == origin:
						draw_rect(rect.grow(-1), Color("794575"), false, 1)
						draw_circle(rect.get_center(), 1.3, INK)
		return
	for index in _rows.size():
		var entry := pages[index]
		var box := _rows[index]
		if index == focus_position:
			draw_rect(box, LINE, false, 1)
		if index > 0:
			draw_line(box.position, Vector2(WIDTH, box.position.y), LINE)
		var side := int(entry.shape_size)
		if side <= 0:
			# A multiplier, an ordered effect, or a custom rule can have no grid.
			var source: String = entry.subject
			var open := source.find("]")
			var end := source.find("[/img]")
			if open >= 0 and end > open:
				var path := source.substr(open + 1, end - open - 1)
				if ResourceLoader.exists(path):
					draw_texture_rect(load(path), Rect2(3, box.position.y + 3, 24, 24), false)
			continue
		var step := mini(9, floori(30.0 / side))
		var origin := Vector2(2, box.position.y + 2)
		for y in side:
			for x in side:
				var coord := Vector2i(x, y)
				var rect := Rect2(origin + Vector2(coord) * step, Vector2.ONE * (step - 1))
				if coord in entry.shape_cells:
					draw_rect(rect, TARGET)
				draw_rect(rect, INK, false, 1)
				if coord == entry.shape_source:
					draw_rect(rect.grow(-1), Color("794575"), false, 1)
					draw_circle(rect.get_center(), 1.3, INK)
