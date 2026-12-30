extends "res://scripts/tutorial/lapidario/pagina.gd"

const FLAMES := [
	preload("res://sprites/runes/calor.png"),
	preload("res://sprites/runes/labareda.png"),
	preload("res://sprites/runes/lava.png")
]
const SITES := [Vector2(1,0),Vector2(0,0),Vector2(2,0)]
const FIRE := preload("res://sprites/ui/notebook/icons/heat.png")
const GAIN := preload("res://sprites/ui/notebook/icons/permanent.png")
const RED := Color("a2290f")
var hybrid_ink: ShaderMaterial
var cycle: Tween
var selected := -1
var _symbols: Array[TextureRect] = []
var _inscriptions := []

func _ready() -> void:
	super()
	for i in 3: _stones[i].texture = FLAMES[i]
	for i in 4:
		var line := RichTextLabel.new()
		add_child(line)
		LETTERS.setup(line,true)
		for role in ["normal","bold"]:
			line.add_theme_font_override(role+"_font",Page.BODY_FONT)
			line.add_theme_font_size_override(role+"_font_size",14)
		line.add_theme_color_override("default_color",INK)
		line.autowrap_mode = TextServer.AUTOWRAP_OFF
		line.position = Vector2(0,89+16*i)
		line.size = Vector2(134,18)
		line.mouse_filter = MOUSE_FILTER_IGNORE
		_inscriptions.append(line)
	hybrid_ink = ShaderMaterial.new()
	hybrid_ink.shader = Shader.new()
	hybrid_ink.shader.code = """
shader_type canvas_item;
render_mode unshaded;
uniform float progress = -1.0;
void fragment(){
	vec2 p = floor(UV/TEXTURE_PIXEL_SIZE);
	float x = (p.x+floor(p.y*.4))*TEXTURE_PIXEL_SIZE.x;
	float d = abs(x-mix(-.2,1.6,progress));
	float flash = (1.-step(.22,d))*.22+(1.-step(.09,d))*.40;
	float relief = smoothstep(.15,.39,max(COLOR.r,COLOR.g));
	vec3 glint = mix(COLOR.rgb,vec3(1.,.88,.55),.70);
	COLOR.rgb = mix(COLOR.rgb,glint,flash*relief);
}
"""
	for i in [0,2]:
		var symbol := TextureRect.new()
		symbol.texture = _icons[i]
		symbol.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		symbol.position = Vector2(78,35+i*12)
		symbol.size = Vector2(18,18)
		symbol.mouse_filter = MOUSE_FILTER_IGNORE
		symbol.material = hybrid_ink
		symbol.hide()
		add_child(symbol)
		_symbols.append(symbol)

func _shine(t:float) -> void:
	hybrid_ink.set_shader_parameter("progress",t)

func present(title:String,rows:Array,art:String,ready_to_turn:bool,value:String="") -> void:
	selected = -1
	super(title,[],art,ready_to_turn,value)
	_rows = rows.duplicate()
	for i in _inscriptions.size():
		var line = _inscriptions[i]
		line.visible = i<rows.size()
		if line.visible: line.text = "[center]"+LETTERS.format_text(rows[i])+"[/center]"
	if cycle: cycle.kill()
	for symbol in _symbols: symbol.visible = art=="hybrid"
	if art=="hybrid":
		_shine(-1)
		cycle = create_tween().set_loops()
		cycle.tween_interval(0.35)
		cycle.tween_method(_shine,0.0,1.0,0.81)
		cycle.tween_interval(0.84)

func _layout() -> void:
	if _stones.is_empty(): return
	for icon in _stones: icon.hide()
	_hand.hide()
	_seal.visible = _art=="seal"
	if _art.begins_with("place"):
		var step := _art.right(1).to_int()
		for i in step: _show_icon(i,Vector2(73,38)+SITES[i]*18,16)
		_show_icon(step,Vector2(26,56),56)
	elif _art=="hybrid":
		_show_icon(2,Vector2(44,56),56)
	elif _art=="crystal":
		_show_icon(2,Vector2(67,55),48)
	elif _art=="bonus":
		_show_icon(2,Vector2(42,56),56)
	elif _art=="hint":
		_show_icon(1,Vector2(67,55),52)
	elif _art=="heat":
		for i in 3: _show_icon([1,0,2][i],Vector2(23+i*44,46),32)
	elif _art=="retry":
		for i in 3: _show_icon(i,Vector2(27+i*40,55),32)

func _grid() -> void:
	var spot: Vector2 = SITES[_art.right(1).to_int()]
	for y in 3:
		for x in 3:
			var p := Vector2(64,29)+Vector2(x,y)*18
			var target := spot==Vector2(x,y)
			draw_rect(Rect2(p+Vector2.ONE,Vector2(16,16)),WINE if target else INK,false)
			draw_line(p+Vector2(3,15),p+Vector2(15,15),PALE)
			if target:
				for k in range(3,14,3):
					draw_line(p+Vector2(k,3),p+Vector2(3,k),PALE)
					draw_line(p+Vector2(k,14),p+Vector2(14,k),PALE)
				_diamond(p+Vector2(9,9),4,PAPER)
				_diamond(p+Vector2(9,9),3,WINE)
	_arrow(Vector2(53,56),Vector2(61,56),RUST)

func track(h:int,index:int) -> void:
	_value = str(h)
	selected = index
	queue_redraw()

func _draw() -> void:
	if _ready_to_turn: _turn_hint()
	_type(_heading,15,Page.TITLE_FONT,17,WINE)
	draw_line(Vector2(2,22),Vector2(60,22),PALE)
	draw_line(Vector2(74,22),Vector2(132,22),PALE)
	_diamond(Vector2(67,22),2,WINE)
	if _art.begins_with("place"): _grid()
	elif _art in ["next","mountain"]:
		draw_texture_rect_region(PLATES,Rect2(7,27,120,59),Rect2(344 if _art=="next" else 172,0,172,84))
	elif _art=="meta": _crystal_plate()
	elif _art=="bonus":
		draw_texture_rect(GAIN,Rect2(76,46,18,18),false)
		draw_string(Page.TITLE_FONT,Vector2(94,62),"+"+_value,HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color("006066"))
	elif _art=="crystal":
		draw_rect(Rect2(41,29,52,53),INK,false)
		draw_rect(Rect2(43,31,48,49),Color("76a8a5"),false)
		for corner in [Vector2(44,32),Vector2(90,32),Vector2(44,79),Vector2(90,79)]:
			var sx := 1 if corner.x<67 else -1
			var sy := 1 if corner.y<55 else -1
			for i in [0,4,8]:
				var p: Vector2 = corner + Vector2(i*sx,0)
				draw_polyline(PackedVector2Array([p,p+Vector2(sx,7*sy),p+Vector2(3*sx,3*sy),p+Vector2(3*sx,0)]),Color("386766"))
		for side in [-1,1]:
			_diamond(Vector2(67+side*35,56),2,RUST)
	elif _art=="hybrid":
		draw_line(Vector2(69,56),Vector2(102,56),PALE)
	elif _art=="meter":
		var rim := PackedVector2Array([Vector2(50,35),Vector2(71,27),Vector2(87,38),Vector2(84,59),Vector2(65,69),Vector2(47,57),Vector2(50,35)])
		draw_polyline(rim,INK,1)
		draw_polyline(PackedVector2Array([Vector2(50,35),Vector2(57,40),Vector2(76,34),Vector2(87,38)]),RUST)
		draw_line(Vector2(57,40),Vector2(54,60),RUST)
		draw_line(Vector2(76,34),Vector2(80,61),RUST)
		draw_texture_rect(FIRE,Rect2(59,41,16,16),false)
		for j in 2: draw_rect(Rect2(62,70+8*j,10,6),WINE,false)
	elif _art=="retry":
		# A strip of adjacent sockets, in panel order. The rightmost one is crystallized.
		for i in 3:
			var p := Vector2(8+40*i,36)
			draw_rect(Rect2(p,Vector2(38,38)),WINE if i==1 else INK,false)
			draw_line(p+Vector2(2,35),p+Vector2(36,35),PALE)
		draw_rect(Rect2(90,38,34,34),Color("386766"),false)
		for x in [91,116]:
			for dx in [0,4]:
				var p := Vector2(x+dx,39)
				draw_polyline(PackedVector2Array([p,p+Vector2(0,6),p+Vector2(3,3),p+Vector2(3,0)]),Color("386766"))
		_diamond(Vector2(67,79),2,WINE)
	elif _art=="heat":
		for i in [37,81]: _arrow(Vector2(i,46),Vector2(i+14,46),RUST)
		if selected>=0:
			var x := 23+selected*44
			draw_line(Vector2(x-12,63),Vector2(x+12,63),RED)
			_diamond(Vector2(x,63),2,RED)
		draw_texture_rect(FIRE,Rect2(50,68,18,18),false)
		draw_string(Page.TITLE_FONT,Vector2(72,84),_value,HORIZONTAL_ALIGNMENT_LEFT,-1,17,RED)
