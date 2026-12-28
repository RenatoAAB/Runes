extends Node2D

## Planning only. All positions belong to the grid, never to the mouse hitboxes.
const Planner := preload("res://scripts/ui/resonance_plan.gd")
const SOUL := preload("res://scripts/ui/soul_presentation.gd")
const GHOST_ALPHA := 0.30
const FIRE := [Color("fb6b1d"), Color("f9c22b"), Color("e6904e")]
const WATER := [Color("2268b2"), Color("4d9be6"), Color("8ff8e2")]
const RIFT := [Color("ff4f99"), Color("00e5f6"), Color("ff8b29")]
const LEAF := [Color("31b569"), Color("5fdb7f"), Color("91ef99")]
const ORE := [Color("ac6343"), Color("d98e48"), Color("f5b880")]
const WIND := [Color("abafcf"), Color("d6cfee"), Color("f5ecff")]
const GOLD := [Color("f9c22b"), Color("fbb954"), Color("ffe09a")]
const INK := Color("332338")
const HALF := Vector2(16,16)

var plan: Array[Dictionary] = []
var elapsed := 0.0
var _planner := Planner.new()
var _main: Node
var _period := 0.0
var _muted: Dictionary = {}
var _shapes: Dictionary = {}
var _ghosts: Dictionary = {}
var _cycle := 0

func clear() -> void:
	_restore()
	plan.clear()
	queue_redraw()

func _restore() -> void:
	for node in _muted:
		if is_instance_valid(node):
			node.self_modulate = _muted[node]
	_muted.clear()

func _mute(node: CanvasItem) -> void:
	if is_instance_valid(node) and not _muted.has(node):
		_muted[node] = node.self_modulate
		node.self_modulate = Color.TRANSPARENT

func preview(game: Node, rune: RuneInstance, slot: GridSlot) -> void:
	clear()
	_main = game
	elapsed = 0.0
	_cycle = 0
	plan = _planner.build(game, rune, slot)
	_period = 1.75
	for op in plan:
		_period = maxf(_period, op.delay + 1.2)
		if op.kind == "ghost" and not _ghosts.has(op.id):
			var path := "res://sprites/runes/%s.png" % op.id
			if ResourceLoader.exists(path):
				_ghosts[op.id] = load(path)
	queue_redraw()

func advance(delta: float) -> void:
	if not plan.is_empty():
		elapsed += delta
		if elapsed >= _period:
			elapsed = fmod(elapsed, _period)
			_cycle += 1
		queue_redraw()

func _point(at: Vector2i) -> Vector2:
	var cell: SlotUI = _main.grid_ui_slots[at]
	return to_local(cell.global_position + cell.size * 0.5).round()

func _ease(t: float) -> float:
	return smoothstep(0.0, 1.0, t)

func _pixel(p: Vector2, color: Color, opacity := 1.0, height := 1) -> void:
	draw_rect(Rect2(p.round(), Vector2(1, height)), Color(color, opacity))

func _grain(p: Vector2, color: Color, alpha := 1.0, height := 1) -> void:
	_pixel(p + Vector2.DOWN, INK, alpha * 0.55, height)
	_pixel(p, color, alpha, height)

func _flight(a: Vector2, b: Vector2, t: float, colors: Array, count := 8) -> void:
	if a == b or t <= 0 or t >= 1:
		return
	for i in count:
		var seed := i + int(b.x + b.y) * 31 % 43
		var u := (t - fposmod(seed * 0.618, 1.0) * 0.4) / (0.43 + fposmod(seed * 0.737, 1.0) * 0.15)
		if u <= 0 or u >= 1:
			continue
		var p := a.lerp(b, u * (0.62 + 0.38 * u))
		p.x += sin(seed*17.21) * (3.0 + 5.0*u)
		p.y += lerpf(3, cos(seed*7.65)*7, u) - sin(PI*u) * (9 if a.y >= b.y else 3)
		if u > 0.16 and u < 0.87:
			_grain(p - (b-a).sign(), colors[0], 0.7)
		_grain(p, colors[i % colors.size()], minf(u*14, 1.0), 2 if i%3 == 0 else 1)

func _pool(p: Vector2, t: float, bad: bool) -> void:
	var count := 25 if bad else 15
	for i in int(count*_ease((t-0.11)/0.28)):
		var phase := 4.07*i + t*(1.4+fposmod(i*0.371,1.0)*1.7)
		var dx := fposmod(i*27.18, 32.0)-16.0 + 1.5*cos(phase)
		var dy := fposmod(i*18.23, 19.0)-4.0 + 2.0*sin(phase)
		var ink: Color = WATER[i%3]
		if bad and i>=18:
			ink = RIFT[i%3]
			dx += sin(floor(t*14.0)*2.3+i)
		_grain(p+Vector2(dx,dy),ink,0.92,2 if i%6==0 else 1)

func _warm(p: Vector2, t: float) -> void:
	if t > 0.9:
		return
	var phase := TAU * (1.0-pow(1.0-clampf(t/0.77,0,1),2))
	var colors := [Color("dc7552"),Color("ffb26d"),Color("ffe9a5")]
	for y in range(-18,19):
		var tempo := t-0.0022*absf(y)
		var opacity := _ease(tempo/0.12)*(1.0-_ease((tempo-0.25)/0.51))
		var start := -18
		var band := -1
		for x in range(-18,20):
			var level := sin(0.23*x+0.17*y-phase+1.4*cos(0.19*y+phase))+cos(0.24*y-0.08*x+phase)
			var next := 2 if level>1.15 else (1 if level > -0.54 else 0)
			if x==19 or band!=next:
				if x>start:
					draw_rect(Rect2(p+Vector2(start,y),Vector2(x-start,1)),Color(colors[band],opacity*(0.58+0.13*band)))
				band=next
				start=x

func _element(at: Vector2i) -> Array:
	var cell: SlotUI = _main.grid_ui_slots.get(at)
	if cell and cell.rune_ui and cell.rune_ui.rune_instance:
		var elems := cell.rune_ui.rune_instance.get_elements()
		for pair in [[GameEnums.Element.AIR,WIND],[GameEnums.Element.FIRE,FIRE],[GameEnums.Element.EARTH,ORE],[GameEnums.Element.WATER,WATER]]:
			if pair[0] in elems:
				return pair[1]
	return WIND

## Split only inside the existing silhouette. No second border around either half.
func _shards(tex: Texture2D) -> Array:
	if _shapes.has(tex):
		return _shapes[tex]
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	var halves := [Image.create(32,32,false,Image.FORMAT_RGBA8), Image.create(32,32,false,Image.FORMAT_RGBA8)]
	for y in 32:
		var cut: int = [11,11,12,12,13,13,14,14,15,15,16,16,12,12,13,13,14,14,14,15,15,18,18,17,17,18,18,19,19,20,20,21][y]
		for x in 32:
			var value := img.get_pixel(x,y)
			if value.a>0.5 and x in [cut-1,cut] and img.get_pixel(2*cut-1-x,y).a>0.5:
				value = Color("583949") if x<cut else Color("432e44")
			halves[int(x>=cut)].set_pixel(x,y,value)
	_shapes[tex]=[ImageTexture.create_from_image(halves[0]), ImageTexture.create_from_image(halves[1])]
	return _shapes[tex]

func _stone(p: Vector2, t: float) -> void:
	var width := roundi(17*_ease(t/0.247))
	for side in [-1,1]:
		var left := -17 if side<0 else 17-width
		draw_rect(Rect2(p+Vector2(left,-17),Vector2(width,34)), Color("69557295"))
		draw_line(p+Vector2(left,16),p+Vector2(left+width,16), Color("442f4d95"))

func _soul(a: Vector2, b: Vector2, t: float) -> void:
	if t>=0.45:
		return
	var frame := 0
	while frame<7 and t*1000 >= SOUL.ABSORB_END_MS[frame]:
		frame+=1
	var u := _ease((t-0.065)/0.31)
	var p := a.lerp(b-Vector2(0,5),u)
	if a!=b:
		p.y-=8*sin(PI*u)
	draw_texture_rect_region(SOUL.ABSORB,Rect2((p-Vector2(11,10)).round(),Vector2(22,21)),Rect2(22*frame,0,22,21))

func _star(a: Vector2, b: Vector2, t: float) -> void:
	var p := a.lerp(b,_ease((t-0.16)/0.34)).round()-Vector2(0,14)
	for axis in [Vector2.RIGHT,Vector2.DOWN]:
		draw_line(p-3*axis+Vector2.DOWN,p+3*axis+Vector2.DOWN,Color("674152"))
		draw_line(p-3*axis,p+3*axis,Color("fff1ba"))
	_pixel(p,Color.WHITE)

func _lift(poses: Dictionary, at: Vector2i, height: float, t: float) -> void:
	var lift := roundi(height*_ease(t/0.152)+1.3*sin(PI*clampf(t/0.19,0,1)))
	poses[at] = maxi(poses.get(at,0),lift)

func _draw() -> void:
	_restore()
	if plan.is_empty() or not is_instance_valid(_main) or get_viewport().gui_is_dragging():
		return
	var poses := {}
	var breaks := {}
	var active: Array[Dictionary] = []
	for op in plan:
		var t: float = elapsed-op.delay
		var at: Vector2i = op.target
		if t<0 or not _main.grid_ui_slots.has(at) or not _main.grid_ui_slots.has(op.origin):
			continue
		active.append(op)
		match op.kind:
			"formation":
				var rise := _ease(t/0.125)*(1.0-_ease((elapsed-op.duration+0.125)/0.125))
				poses[at] = maxi(poses.get(at,0),roundi(4*rise))
			"source": _lift(poses,at,5,t)
			"earth","fire": _lift(poses,op.origin,2,t)
			"next","activate","charge_shift","charge_permanent","charge_refund","score_permanent":
				_lift(poses,at,4,t)
			"destroy":
				_lift(poses,at,4,t)
				breaks[at] = _ease((t-0.048)/0.154)
			"burn":
				_warm(_point(at),t)
			"stone": _stone(_point(at),t)
			"bind","sacrifice":
				var cell: SlotUI = _main.grid_ui_slots[op.origin]
				if cell.current_slot_data and cell.current_slot_data.loose_souls==1:
					_mute(cell.get_node_or_null("LooseSoul"))
			"take_mana","take_anomaly":
				var cell: SlotUI = _main.grid_ui_slots[op.origin]
				if cell.residue_visual.units==1 and t>0.12:
					_mute(cell.residue_visual)
					cell.residue_visual.self_modulate = Color(Color.WHITE,1.0-_ease((t-0.12)/0.22))
	for at: Vector2i in poses:
		var cell: SlotUI = _main.grid_ui_slots[at]
		var body := cell.rune_ui
		if not is_instance_valid(body) or not body.texture or body.is_dragging_rune():
			continue
		var h: int = poses[at]
		var gap: float = breaks.get(at,0.0)
		if not h and gap==0.0:
			continue
		_mute(body)
		var top := _point(at)-HALF
		var here := top-Vector2(0,h)
		var tex := body.texture
		if gap>0.15:
			var shards := _shards(tex)
			draw_texture(shards[0],here+Vector2(-round(2*gap),-round(gap)))
			draw_texture(shards[1],here+Vector2(round(2*gap),round(2*gap)))
		else:
			draw_texture(tex,top+Vector2(1,2),Color(INK,0.39))
			draw_texture(tex,top+Vector2.DOWN,Color(INK,0.29))
			draw_texture(tex,here)
	for op in active:
		_effect(op,elapsed-op.delay,poses)

func _effect(op: Dictionary, t: float, poses: Dictionary) -> void:
	var a := _point(op.origin)
	var b := _point(op.target)
	var p := b-Vector2(0,poses.get(op.target,0))
	match op.kind:
		"ghost":
			var tex: Texture2D = _ghosts.get(op.id)
			if op.has("option") and posmod(int(op.option)-_cycle*2,int(op.total)) >= 2:
				return
			if tex:
				draw_texture(tex,b-HALF,Color(Color.WHITE,GHOST_ALPHA*_ease(t/0.22)))
		"star": _star(a,b,t)
		"bind","sacrifice": _soul(a,b,t)
		"release":
			draw_texture_rect_region(SOUL.IDLE,Rect2(b-Vector2(11,round(9+10*_ease(t/0.38))),Vector2(22,21)),Rect2(0,0,22,21))
		"mana_deposit","anomaly_deposit":
			var bad: bool = op.kind=="anomaly_deposit"
			_flight(a,b,t/0.435,RIFT if bad else WATER)
			_pool(b,t,bad)
		"short":
			_flight(a,a.lerp(b,0.58),sin(PI*clampf(t/0.58,0,1))*0.55,RIFT if op.get("anomaly",false) else WATER,10)
		"heat":
			for i in 3:
				var u := (t/0.47-0.085*i)/0.815
				if u<=0 or u>=1: continue
				var dx: float = (6 if i==2 else 13)*(1 if i else -1)+1.5*sin(7*u+i)
				_grain(b+Vector2(dx,-4-15*u if i==2 else 12-26*u),FIRE[int(u>=0.56)],sin(PI*u),2 if i<2 else 1)
		"charge_shift","charge_refund","charge_permanent","activate","earth","fire","score_permanent","points","take_mana","take_anomaly":
			var palette: Array = GOLD
			match op.kind:
				"activate": palette=_element(op.target)
				"earth": palette=ORE
				"fire": palette=FIRE
				"take_mana": palette=WATER
				"take_anomaly": palette=RIFT
				"charge_shift","charge_refund","charge_permanent": palette=LEAF
			_flight(a,b,t/0.372,palette)
			if a==b or op.kind in ["score_permanent","charge_permanent"]:
				for i in 4:
					var u := (t-i*0.037)/0.36
					if u>0 and u<1:
						_grain(p+Vector2(10*cos(i*2.6),6-19*u),palette[i%3],sin(u*PI))
