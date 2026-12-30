extends "res://scripts/tutorial/lapidario/pagina.gd"
## The same print area, engravings and keyword inks as the first two lessons.
const RUNES := [
	preload("res://sprites/runes/queimadura.png"),
	preload("res://sprites/runes/sopro.png"),
	preload("res://sprites/runes/fluxo.png"),
	preload("res://sprites/runes/tempo.png")
]
const MANA_GEM := preload("res://sprites/ui/notebook_icons/mana.png")
const READ_ORDER := [2, 0, 1]
var _inscriptions: Array[RichTextLabel] = []
var selected := -1


func _ready() -> void:
	super()
	for i in RUNES.size():
		_stones[i].texture = RUNES[i]
	_hand.size = Vector2(28, 28)
	_hand.pivot_offset = _hand.size * 0.5
	_hand.position = Vector2(41, 43)
	_hand.rotation_degrees = -90
	for i in 4:
		var line := RichTextLabel.new()
		add_child(line)
		LETTERS.setup(line, true)
		for role in ["normal", "bold"]:
			line.add_theme_font_override(role + "_font", Page.BODY_FONT)
			line.add_theme_font_size_override(role + "_font_size", 14)
		line.add_theme_color_override("default_color", INK)
		line.autowrap_mode = TextServer.AUTOWRAP_OFF
		line.position = Vector2(0, 89 + 16 * i)
		line.size = Vector2(134, 18)
		line.mouse_filter = MOUSE_FILTER_IGNORE
		_inscriptions.append(line)


func present(title: String, rows: Array, art: String, ready_to_turn: bool, value: String = "") -> void:
	selected = -1
	super(title, [], art, ready_to_turn, value)
	_rows = rows.duplicate()
	for i in _inscriptions.size():
		var line := _inscriptions[i]
		line.visible = i < rows.size()
		if line.visible:
			line.text = "[center]" + LETTERS.format_text(rows[i]) + "[/center]"


func track(_value_now: int, index: int) -> void:
	selected = index
	queue_redraw()


func _layout() -> void:
	if _stones.is_empty():
		return
	for icon in _stones:
		icon.hide()
	_seal.visible = _art == "seal"
	_hand.visible = _art in ["passage", "return"]
	match _art:
		"place0", "place1":
			var step := _art.right(1).to_int()
			if step == 1:
				_show_icon(0, Vector2(91, 38), 16)
			_show_icon(step, Vector2(26, 56), 56)
		"read":
			for i in 2:
				_show_icon(i, Vector2(36 + 62 * i, 48), 40)
		"spent":
			_show_icon(0, Vector2(46, 55), 52)
		"buy":
			_show_icon(3, Vector2(44, 55), 56)
		"tempo":
			_show_icon(3, Vector2(67,55), 56)
		"double":
			_show_icon(0, Vector2(67,55), 56)
		"solution":
			_show_icon(3,Vector2(86,36),16)
			for i in READ_ORDER.size():
				_show_icon(READ_ORDER[i],Vector2(48+19*i,55),16)
		"charges","hint_fluxo":
			_show_icon(2, Vector2(67, 55), 56)
		"hint_sopro":
			_show_icon(1, Vector2(67, 55), 56)
		"retry":
			for i in READ_ORDER.size():
				_show_icon(READ_ORDER[i], Vector2(27 + 40 * i, 55), 32)


func _draw() -> void:
	if _ready_to_turn:
		_turn_hint()
	_type(_heading, 15, Page.TITLE_FONT, 17, WINE)
	draw_line(Vector2(2, 22), Vector2(60, 22), PALE)
	draw_line(Vector2(74, 22), Vector2(132, 22), PALE)
	_diamond(Vector2(67, 22), 2, WINE)
	match _art:
		"place0", "place1":
			_opening_grid()
		"read":
			_reading()
		"spent":
			draw_texture_rect(BOLT, Rect2(84, 45, 22, 22), false, Color(1, 1, 1, 0.4))
			draw_line(Vector2(82, 43), Vector2(108, 69), WINE)
		"passage", "return":
			_passage()
		"buy":
			draw_texture_rect(MANA_GEM, Rect2(77, 44, 22, 22), false)
			draw_string(Page.TITLE_FONT, Vector2(101, 62), "2", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("004687"))
		"shop","pouch","fountain":
			preload("res://scripts/tutorial/cientista/gravuras.gd").draw(self,_art)
		"trial":
			_crystal_plate()
		"solution":
			preload("res://scripts/tutorial/cientista/diagrama600.gd").draw(self)
		"interest":
			preload("res://scripts/tutorial/cientista/gravuras.gd").draw(self,"interest")
		"prize":
			draw_texture_rect(MANA_GEM, Rect2(30,39,32,32), false)
			draw_string(Page.TITLE_FONT, Vector2(69,64), "+"+str(ShopConfig.VICTORY_MANA), HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("004687"))
		"retry":
			for i in READ_ORDER.size():
				var p := Vector2(8 + 40 * i, 36)
				draw_rect(Rect2(p, Vector2(38, 38)), INK, false)
				draw_line(p + Vector2(2, 35), p + Vector2(36, 35), PALE)
		"mountain", "win":
			var offset := 344 if _art == "win" else 172
			draw_texture_rect_region(PLATES, Rect2(7, 27, 120, 59), Rect2(offset, 0, 172, 84))


func _reading() -> void:
	_arrow(Vector2(55, 48), Vector2(79, 48), RUST)
	# Follow the light back from Sopro, even when Queimadura has no charges.
	draw_polyline(PackedVector2Array([
		Vector2(98, 71), Vector2(98, 76), Vector2(94, 80),
		Vector2(40, 80), Vector2(36, 76), Vector2(36, 71)
	]), WINE)
	draw_polyline(PackedVector2Array([Vector2(32, 75), Vector2(36, 71), Vector2(40, 75)]), WINE)
	if selected in [0, 1]:
		var x := 36 + 62 * selected
		draw_line(Vector2(x - 15, 67), Vector2(x + 15, 67), WINE)
		_diamond(Vector2(x, 67), 2, WINE)


func _passage() -> void:
	# Both directions share the same bottom-left hot corner.
	draw_rect(Rect2(26, 32, 82, 46), INK, false)
	for i in range(4, 26, 3):
		draw_line(Vector2(28, 76 - i), Vector2(28 + i, 76), PALE)
	_diamond(Vector2(33, 71), 4, PAPER)
	_diamond(Vector2(33, 71), 3, WINE)


func _opening_grid() -> void:
	var corner := Vector2(64,29)
	var step := _art.right(1).to_int()+1
	for y in 3:
		for x in 3:
			var p := corner + Vector2(x,y)*18
			var target := x==step and y==0
			var tint := WINE if target else INK
			draw_rect(Rect2(p + Vector2(1, 1), Vector2(16, 16)), tint, false, 1.0)
			draw_line(p + Vector2(3, 15), p + Vector2(15, 15), PALE)
			if target:
				for j in range(3, 14, 3):
					draw_line(p + Vector2(j, 3), p + Vector2(3, j), PALE)
					draw_line(p + Vector2(j, 14), p + Vector2(14, j), PALE)
				_diamond(p + Vector2(9, 9), 4, PAPER)
				_diamond(p + Vector2(9, 9), 3, WINE)
	_arrow(Vector2(53,56),Vector2(61,56),RUST)
