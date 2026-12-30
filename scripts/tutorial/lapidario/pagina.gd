extends Control
## One face of the wizard's book. All measurements use logical book pixels.
const Page := preload("res://scripts/ui/notebook_page.gd")
const PLATES := preload("res://sprites/ui/grimoire_shelf/illustrations.png")
const HAND := preload("res://sprites/ui/cursor.png")
const LETTERS := preload("res://scripts/ui/keyword_ink.gd")
const BOLT := preload("res://sprites/ui/notebook/icons/activation.png")
const ACTIVATOR := preload("res://sprites/scenes/ativador.png")
const IDS := ["quartzo", "ametista", "rocha", "topazio"]
const STONES := [
	preload("res://sprites/runes/quartzo.png"),
	preload("res://sprites/runes/ametista.png"),
	preload("res://sprites/runes/rocha.png"),
	preload("res://sprites/runes/topazio.png"),
]
const CELLS := [Vector2(0, 0), Vector2(1, 0), Vector2(2, 0), Vector2(1, 1)]
const INK := Page.INK
const WINE := Page.RUBRIC
const RUST := Color("9e4539")
const PALE := Color("c28263")
const PAPER := Color("fdcbb0")
var wheel_lines := []
var _highlight := -1
var _heading := ""
var _rows: Array = []
var _art := ""
var _ready_to_turn := false
var _value := ""
var _stones: Array[TextureRect] = []
var _seal: TextureRect
var _wheel_time := 0.0
var _wheel_frame := 0
var _hand: TextureRect
var _phrase := RichTextLabel.new()
var _icons: Array[Texture2D] = []
var charge := 1
var spark := 0.0
var flash: Tween


func _ready() -> void:
	size = Vector2(Page.PRINT_WIDTH, Page.PRINT_HEIGHT)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	var engraving := ShaderMaterial.new()
	engraving.shader = Page.PORTRAIT_INK
	engraving.set_shader_parameter("ink", INK)
	for texture in STONES:
		_stones.append(_portrait(texture, engraving))
	var disk := AtlasTexture.new()
	disk.atlas = ACTIVATOR
	disk.region = Rect2(486, 64, 123, 130)
	_seal = _portrait(disk, engraving)
	_seal.position = Vector2(38, 25)
	_seal.size = Vector2(58, 62)
	_hand = _portrait(HAND, engraving)
	_hand.position = Vector2(90, 59)
	_hand.size = Vector2(24, 24)
	for i in 5:
		_icons.append(load(ElementIcons.ICON_PATHS[i]))
	add_child(_phrase)
	LETTERS.setup(_phrase,true)
	for role in ["normal","bold"]:
		_phrase.add_theme_font_override(role+"_font",Page.BODY_FONT)
		_phrase.add_theme_font_size_override(role+"_font_size",14)
	_phrase.mouse_filter = MOUSE_FILTER_IGNORE
	_phrase.autowrap_mode = TextServer.AUTOWRAP_OFF
	_phrase.size = Vector2(134,18)
	_phrase.hide()
	_layout()
	set_process(false)


func _portrait(texture: Texture2D, engraving: ShaderMaterial) -> TextureRect:
	var icon := TextureRect.new()
	icon.material = engraving
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.texture = texture
	add_child(icon)
	return icon


func _process(delta: float) -> void:
	var viewport := get_viewport() as SubViewport
	if viewport and viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		return
	_wheel_time = fmod(_wheel_time + delta, 1.20)
	var frame := mini(3, int(_wheel_time / 0.14))
	if frame != _wheel_frame:
		_wheel_frame = frame
		queue_redraw()


func present(title: String, rows: Array, art: String, ready_to_turn: bool, value: String = "") -> void:
	if flash: flash.kill()
	spark = 0.0
	_highlight = -1
	_phrase.hide()
	for i in rows.size():
		if "formação rochosa" in str(rows[i]).to_lower() or (art=="elements" and "pedra" in str(rows[i]).to_lower()):
			_highlight = i
			var baseline: int = [39,136,152][i] if art=="elements" else 102+16*i
			_phrase.position = Vector2(0,baseline-13)
			_phrase.add_theme_color_override("default_color",INK)
			_phrase.text = "[center]"+LETTERS.format_text(str(rows[i]))+"[/center]"
			_phrase.show()
			break
	_heading = title
	_rows = rows.duplicate()
	_art = art
	_ready_to_turn = ready_to_turn
	_wheel_time = 0.0
	_wheel_frame = 0
	set_process(ready_to_turn)
	_value = value
	_layout()
	queue_redraw()


func _layout() -> void:
	for icon in _stones:
		icon.hide()
	if _stones.is_empty():
		return
	_seal.visible = _art == "seal"
	_hand.visible = _art in ["quartzo", "rocha"]
	if _art == "path":
		_show_icon(0, Vector2(108, 44), 32)
	elif _art == "restore":
		_show_icon(0, Vector2(49, 56), 45)
	elif _art == "growth":
		_show_icon(2, Vector2(67, 56), 45)
	elif _art in IDS:
		_show_icon(IDS.find(_art), Vector2(60, 56), 56)
	elif _art == "rock":
		_show_icon(IDS.find("rocha"), Vector2(67, 56), 44)
	elif _art.begins_with("place"):
		var step := clampi(_art.trim_prefix("place").to_int(), 0, 3)
		for i in step:
			_show_icon(i, Vector2(73, 38) + CELLS[i] * 18, 16)
		_show_icon(step, Vector2(26, 56), 56)


func _show_icon(i: int, center: Vector2, extent: int) -> void:
	var icon := _stones[i]
	icon.size = Vector2.ONE * extent
	icon.position = center - icon.size * 0.5
	icon.show()


func _type(text: String, y: int, font: Font, px: int, color: Color) -> void:
	var span := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, Vector2(67 - roundi(span * 0.5), y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _diamond(p: Vector2, r: int, tint: Color) -> void:
	for dy in range(-r, r + 1):
		var w := r - absi(dy)
		draw_rect(Rect2(p + Vector2(-w, dy), Vector2(w * 2 + 1, 1)), tint)


func _arrow(a: Vector2, b: Vector2, tint: Color) -> void:
	draw_line(a, b, tint)
	for dx in [1, 2, 3]:
		for s in [1, -1]:
			draw_rect(Rect2(b + Vector2(-dx, s * dx), Vector2.ONE), tint)


func _grid() -> void:
	var placement := _art.begins_with("place")
	var corner := Vector2(64 if placement else 40, 29)
	var step := clampi(_art.trim_prefix("place").to_int(), 0, 3) if placement else -1
	for y in 3:
		for x in 3:
			var p := corner + Vector2(x, y) * 18
			var target: bool = (placement and CELLS[step] == Vector2(x, y)) or (_art == "panel" and x == 1 and y == 1)
			var tint := WINE if target else INK
			draw_rect(Rect2(p + Vector2(1, 1), Vector2(16, 16)), tint, false, 1.0)
			draw_line(p + Vector2(3, 15), p + Vector2(15, 15), PALE)
			if target:
				for j in range(3, 14, 3):
					draw_line(p + Vector2(j, 3), p + Vector2(3, j), PALE)
					draw_line(p + Vector2(j, 14), p + Vector2(14, j), PALE)
				_diamond(p + Vector2(9, 9), 4, PAPER)
				_diamond(p + Vector2(9, 9), 3, WINE)
			elif _art == "path":
				_arrow(p + Vector2(4, 9), p + Vector2(13, 9), WINE)
	if placement:
		_arrow(Vector2(53, 56), Vector2(61, 56), RUST)
	elif _art == "path":
		for y in 3:
			draw_string(Page.BODY_FONT, Vector2(28, 42 + y * 18), str(y + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, RUST)
		for y in [43, 61]:
			_diamond(Vector2(101, y), 1, RUST)
			draw_line(Vector2(101, y + 3), Vector2(101, y + 8), RUST)
			draw_line(Vector2(98, y + 6), Vector2(101, y + 9), RUST)
			draw_line(Vector2(104, y + 6), Vector2(101, y + 9), RUST)
	else:
		for s in [-1, 1]:
			_diamond(Vector2(67 + s * 36, 56), 1, RUST)
			draw_line(Vector2(67 + s * 40, 56), Vector2(67 + s * 52, 56), PALE)


func _crystal_plate() -> void:
	# As on the board, the cap slopes above a broad, unmarked front face.
	for y in range(43, 73, 4):
		draw_line(Vector2(77, y + 4), Vector2(82, y - 1), PALE)
	for x in [70, 73, 76]:
		draw_line(Vector2(x, 38), Vector2(x + 4, 33), PALE)
	draw_polyline(PackedVector2Array([
		Vector2(51, 44), Vector2(56, 36), Vector2(64, 29), Vector2(78, 29),
		Vector2(83, 38), Vector2(83, 74), Vector2(73, 84), Vector2(58, 84),
		Vector2(51, 77), Vector2(51, 44)
	]), INK)
	draw_polyline(PackedVector2Array([Vector2(51, 44), Vector2(56, 47),
		Vector2(71, 41), Vector2(76, 42), Vector2(83, 38)]), INK)
	draw_polyline(PackedVector2Array([Vector2(56, 36), Vector2(61, 45)]), RUST)
	draw_polyline(PackedVector2Array([Vector2(78, 29), Vector2(71, 41)]), INK)
	draw_polyline(PackedVector2Array([Vector2(56, 47), Vector2(56, 75),
		Vector2(73, 80), Vector2(76, 76), Vector2(76, 42)]), INK)
	draw_line(Vector2(51, 77), Vector2(56, 75), INK)
	draw_line(Vector2(73, 80), Vector2(73, 84), INK)
	draw_line(Vector2(76, 76), Vector2(83, 74), INK)
	draw_line(Vector2(53, 49), Vector2(53, 66), PALE)


func _turn_hint() -> void:
	var first := _art == "panel"
	var p := Vector2(13, 157) if first else Vector2(67, 160)
	# The mouse is drawn at the same logical pixel pitch as the grid.
	draw_polyline(PackedVector2Array([
		p + Vector2(-3, 0), p + Vector2(3, 0), p + Vector2(6, 3),
		p + Vector2(6, 14), p + Vector2(3, 17), p + Vector2(-3, 17),
		p + Vector2(-6, 14), p + Vector2(-6, 3), p + Vector2(-3, 0)
	]), WINE)
	for sign_x in [-1, 1]:
		draw_line(p + Vector2(sign_x * 6, 7), p + Vector2(sign_x * 2, 7), WINE)
	draw_rect(Rect2(p + Vector2(-1, 2), Vector2(3, 6)), PALE)
	draw_rect(Rect2(p + Vector2(-1, 2 + _wheel_frame), Vector2(3, 3)), WINE)
	var tip := p + Vector2(0, 10 + _wheel_frame)
	draw_polyline(PackedVector2Array([tip + Vector2(-2, -2), tip, tip + Vector2(2, -2)]), WINE)
	if first:
		var lines := wheel_lines
		var px := 12
		for i in lines.size():
			draw_string(Page.BODY_FONT, Vector2(24, 163 + 14 * i), lines[i],
				HORIZONTAL_ALIGNMENT_CENTER, 108, px, WINE)
	else:
		for side in [-1, 1]:
			draw_line(p + Vector2(side * 13, 9), p + Vector2(side * 32, 9), PALE)
			_diamond(p + Vector2(side * 35, 9), 1, RUST)


func set_charge(value: int, pulse: bool) -> void:
	charge = value
	if pulse and _art in ["restore","path"]:
		if flash: flash.kill()
		flash = create_tween()
		if _art == "restore": flash.tween_interval(0.27)
		flash.tween_method(_pulse,0.0,1.0,0.12)
		flash.tween_method(_pulse,1.0,0.0,0.46)
	queue_redraw()

func _pulse(amount: float) -> void:
	spark = amount
	queue_redraw()

func _counter(pos: Vector2) -> void:
	var hue := Color("704304").lerp(Color("00867c"),spark)
	var alpha := 1.0 if charge else 0.60
	draw_texture_rect(BOLT,Rect2(pos, Vector2(13,13)),false,Color(1,1,1,alpha))
	draw_string(Page.TITLE_FONT,pos+Vector2(16,13),str(charge),HORIZONTAL_ALIGNMENT_LEFT,-1,17,hue)
	if spark > 0.23:
		_diamond(pos+Vector2(14,-3-roundf(spark*2.0)),1,Color("228579"))

func _elements() -> void:
	for i in _rows.size():
		if i != _highlight: _type(_rows[i],[39,136,152][i],Page.BODY_FONT,14,INK)
	for i in 5:
		var word: String = NotebookContent.ELEMENT_NAMES[i]
		var hue := Color(LETTERS.PALETTE[word.to_lower()][0])
		var y := 46 + 16*i
		draw_texture_rect(_icons[i],Rect2(30,y,14,14),false)
		draw_string(Page.BODY_FONT,Vector2(51,y+12),word,HORIZONTAL_ALIGNMENT_LEFT,-1,14,hue)


func _draw() -> void:
	if _ready_to_turn:
		_turn_hint()
	if _art == "entry":
		return
	_type(_heading, 15, Page.TITLE_FONT, 17, WINE)
	draw_line(Vector2(2, 22), Vector2(60, 22), PALE)
	draw_line(Vector2(74, 22), Vector2(132, 22), PALE)
	_diamond(Vector2(67, 22), 2, WINE)
	if _art in ["next", "mountain"]:
		var offset := 172 if _art == "next" else 0
		draw_texture_rect_region(PLATES, Rect2(7, 27, 120, 59), Rect2(offset, 0, 172, 84))
	elif _art == "meta":
		_crystal_plate()
	elif _art == "elements":
		_elements()
		return
	elif _art == "restore":
		_counter(Vector2(80,49))
	elif _art == "path":
		draw_set_transform(Vector2(-24,0))
		_grid()
		draw_set_transform(Vector2.ZERO)
		_counter(Vector2(94,63))
	elif _art in ["panel", "trial"] or _art.begins_with("place"):
		_grid()
	for i in mini(4, _rows.size()):
		if i==_highlight: continue
		_type(str(_rows[i]), 102 + 16 * i, Page.BODY_FONT, 14, INK)
