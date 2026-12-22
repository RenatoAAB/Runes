extends Node2D
## B1 · transição das faíscas até as arestas do selo. O controle original continua dono do quadro, da máscara e do selo.
const N := 150  # Ciclo de 6 s a 25 quadros por segundo.
const STEP := 0.04
const R := 52
const SIDE := R * 2 + 1
const ICE := Color("#8fd8ff")
const CYAN := Color("#8ff8e2")
const BLUE := Color("#4d9be6")
const WHITE := Color("#ffffff")
var control: Button
var clock := 0.0
var surfaces := []
var receivers := []
var clean: Image
var sprites := []
var edited: Texture2D
var old_frame := -1
var unbound: Texture2D
var trace: Array = []
var routes = [[], []]
var previous_phase = "open"
var amount = 0.0
var from_lock = 0.0
const TARGETS = [Vector2(0, -11), Vector2(6, -3), Vector2(6, 3), Vector2(0, 11), Vector2(-6, 3), Vector2(-6, -3)]

func setup(button: Button) -> void:
	control = button
	var sheet: Image = control.crystals[0].texture.get_image()
	sheet.convert(Image.FORMAT_RGBA8)
	clean = sheet.get_region(Rect2i(0, 0, 25, 33))
	# A faceta central ocupa as colunas 8–16 e as linhas 8–24. Os pontos soltos são os únicos pixels externos.
	for y in 33:
		for x in 25:
			if (x < 8 or x > 16 or y < 8 or y > 24) and clean.get_pixel(x, y).a > 0:
				clean.set_pixel(x, y, Color.TRANSPARENT)
				sheet.set_pixel(x, y, Color.TRANSPARENT)
	edited = ImageTexture.create_from_image(sheet)
	# Guardar o contorno real do quarto quadro, sem redesenhar o corpo.
	for y in 33:
		for x in 25:
			var c = sheet.get_pixel(100+x, y)
			if c.a > 0.0 and c != clean.get_pixel(x, y):
				trace.append([Vector2i(x-12, y-16), c])
	var blank: Image = sheet.duplicate()
	for f in range(1, 6): blank.blit_rect(clean, Rect2i(0, 0, 25, 33), Vector2i(f*25, 0))
	unbound = ImageTexture.create_from_image(blank)
	for i in 2:
		var crystal = control.crystals[i]
		crystal.texture = edited
		prepare_surface(i, crystal)
		var pair = []
		for j in 2:
			var node = Sprite2D.new()
			node.centered = false
			node.position = crystal.position+Vector2(12-R, 16-R)
			node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			var map = Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
			node.texture = ImageTexture.create_from_image(map)
			if j == 0:
				var mat = CanvasItemMaterial.new()
				mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
				node.material = mat
			add_child(node)
			pair.append([node, map])
		sprites.append(pair)
	_sample(0)

# O altar chama esta função após atualizar o próprio quadro, inclusive na compra.
func advance(delta: float) -> void:
	if not control.is_visible_in_tree():
		# Guarde as mudanças de estado sem desenhar órbitas no fundo da partida.
		if previous_phase != control.phase:
			_sample(int(clock / STEP) % N)
		old_frame = -1
		return
	clock = fmod(clock + delta, N * STEP)
	var idx := int(clock / STEP) % N
	if previous_phase == control.phase:
		if control.phase == "sealed" or (control.phase == "open" and idx == old_frame):
			return
	_sample(idx)

func behind(p: Vector2i) -> bool:
	var u = p+Vector2i(12-R, 16-R)
	return u.x >= 0 and u.x < 25 and u.y >= 0 and u.y < 33 and clean.get_pixelv(u).a > 0.0

func spark(pair: Array, pos: Vector2, depth: float, power: float, size: float, style: int, twinkle: float, points: bool) -> void:
	var p = Vector2i(pos.round())+Vector2i(R, R)
	var far = depth < 0.0
	if far and behind(p): return
	var glow: Image = pair[0][1]
	var ink: Image = pair[1][1]
	var energy = power*(0.68+0.32*depth)*(0.9+0.1*twinkle)
	var radius = int(ceil(size))
	for y in range(-radius, radius+1):
		for x in range(-radius, radius+1):
			var q = p+Vector2i(x, y)
			if q.x < 0 or q.y < 0 or q.x >= SIDE or q.y >= SIDE: continue
			var u = maxf(0.0, 1.0-float(x*x+y*y)/(size*size))
			var level = roundf(9.0*u*u*clampf(energy, 0.0, 1.0))/9.0
			if level <= 0 or (far and behind(q)): continue
			var c = glow.get_pixelv(q)
			var v = level*0.30
			glow.set_pixelv(q, Color(c.r+0.26*v, c.g+0.70*v, c.b+v, 1))
	if not points: return
	var color = ICE if (not far or style%2 == 0) else BLUE
	if not far and style%2 == 0: color = CYAN
	if depth > 0.45 and style%3 == 0: color = WHITE
	ink.set_pixelv(p, color)
	if style%3 == 0 and depth > 0.04:
		ink.set_pixelv(p+Vector2i(1, 0), ICE)

# A máscara vem da parede B3 e dos pixels opacos de cada pedestal.
# Separar as lombadas e os chanfros preserva a leitura dos materiais e das juntas.
func prepare_surface(i: int, crystal: Sprite2D) -> void:
	var node = Sprite2D.new()
	node.centered = false
	node.position = crystal.position+Vector2(12-R, 16-R)
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var img = Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	node.texture = ImageTexture.create_from_image(img)
	var m = CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	node.material = m
	add_child(node)
	surfaces.append([node, img])
	var wall: Image = load("res://sprites/scenes/shop/shop-luck-wall.png").get_image()
	var stone: Image = control.hit_images[i]
	var start = Vector2i(473, 65) if i == 0 else Vector2i(536, 95)
	var cells = []
	for y in SIDE:
		for x in SIDE:
			var p = Vector2i(x, y)
			var w = p+Vector2i(node.position)
			if behind(p): continue
			var s = w-start
			var gain = 0.0
			var book = false
			if Rect2i(Vector2i.ZERO, stone.get_size()).has_point(s) and stone.get_pixelv(s).a > 0.5:
				var face = stone.get_pixelv(s)
				gain = 0.18 if face.r8 < 100 else 0.33
				if face.b8 > 130: gain = 1.0 if s.y < 15 else 0.71
				elif face.b8 > 80: gain = 0.59
				if s.y > 0 and stone.get_pixelv(s-Vector2i.DOWN).a < 0.5: gain = 0.90
			else:
				var near_shelf = (w.x >= 462 and w.x <= 523 and absf(w.y-(29.0+0.303*(w.x-462))) < 11.5) if i == 0 else (w.x >= 581 and w.x <= 617 and absf(w.y-(65.0+0.8*(w.x-581))) < 13.5)
				if near_shelf:
					var face = wall.get_pixelv(w)
					if face.a > 0.0 and face.r8 != 69 and face.r8 != 46 and face.r8 != 105:
						book = true
						gain = 0.6+0.48*face.v
						if face.r8 == 62 or face.r8 == 98: gain = 0.46
						if face.r8 == 171 or face.r8 == 150: gain = 1.12
			if gain > 0: cells.append([p, Vector2(x-R, y-R), gain, book])
	receivers.append(cells)

func bounce(i: int, lamps: Array) -> void:
	var node = surfaces[i][0]
	var out: Image = surfaces[i][1]
	out.fill(Color(0, 0, 0, 0))
	var intensity = 0.77
	for c in receivers[i]:
		var book: bool = c[3]
		var reach = 25.5 if book else 18.0
		if book and i == 1: reach = 34.5
		var value = 0.0
		var highest = 0.0
		var pos: Vector2 = c[1]
		for lamp in lamps:
			var d = pos.distance_squared_to(Vector2(lamp.x, lamp.y))
			var k = maxf(0.0, 1.0-d/(reach*reach))
			var power = k*k*k*lamp.z
			highest = maxf(highest, power)
			value += power
		var level = clampf((highest*0.75+value*0.25)*intensity*(1.18 if book else 0.76), 0.0, 1.0)
		var band = roundf(9.0*level)/9.0
		if band > 0:
			var lum = band*c[2]
			out.set_pixelv(c[0], Color(0.098*lum, 0.30*lum, 0.47*lum, 1))
	node.texture.update(out)

# Cada voo é periódico, com aceleração e recuos diferentes por partícula.
func flight(t: float, k: int, i: int) -> Vector3:
	var bank = k%2
	var side = 1.0 if bank == 0 else -1.0
	var seed = k*2.39996+i*1.814
	var ph = TAU*floorf(k*0.5)/3.0+bank*0.91+0.7*i
	var a = 2*t*side+ph
	var tilt = 0.9*side
	var r = 14.5
	var p = Vector2.ZERO
	var drift = sin(t*3+seed)
	var beat = sin(5*t+seed*1.17)
	var flutter = sin(13*t+seed*2.24)
	a += 0.37*drift+0.19*beat+0.07*flutter
	tilt += 0.26*sin(t*2.0+seed)
	r += 2.2*sin(4.0*t+seed)+0.8*flutter
	p = Vector2(r*cos(a), (7.8+1.5*beat)*sin(a)).rotated(tilt)
	p += Vector2(1.0*beat, 1.7*drift+0.55*flutter)
	return Vector3(p.x, p.y, sin(a))

func phase_angle(frame: float, i: int)->float:
	return TAU*(frame/N+0.133*i)

func assign(frame: float, i: int) -> Array:
	# Conservar a ordem circular e escolher a rotação de menor percurso.
	var order = []
	for k in 6:
		var v = flight(phase_angle(frame, i), k, i)
		var p = Vector2(v.x, v.y)
		order.append([p.angle(), k, p])
	order.sort_custom(func(a, b): return a[0] < b[0])
	var best = INF
	var dest = []
	for rotation in 6:
		var cost = 0.0
		var trial = [0, 0, 0, 0, 0, 0]
		for j in 6:
			var target = TARGETS[(j+rotation)%6]
			trial[order[j][1]] = target
			cost += order[j][2].distance_squared_to(target)
		if cost < best:
			best = cost
			dest = trial
	return dest

func _sample(frame: int) -> void:
	var phase: String = control.phase
	var elapsed: float = control.phase_time
	if phase != previous_phase:
		from_lock = amount
		if phase in ["capture", "release"] and (previous_phase in ["open", "sealed"] or routes[0].is_empty()):
			for i in 2: routes[i] = assign(frame+(10.0 if phase == "release" else 2.0), i)
		previous_phase = phase
	var q = clampf(elapsed/0.5, 0.0, 1.0)
	match phase:
		"open": amount = 0.0
		"capture": amount = lerpf(from_lock, 1.0, q)
		"release": amount = lerpf(from_lock, 0.0, q)
		"sealed": amount = 1.0
	var original_frame = control.current_frame
	var sheet: Texture2D = unbound if (amount < 0.59999 or original_frame < 4) and original_frame > 0 else edited
	for crystal in control.crystals:
		if crystal.texture != sheet:
			crystal.texture = sheet
	visible = phase != "sealed"
	old_frame = frame
	if not visible: return
	var tlock = amount*0.5
	for i in 2:
		var pair = sprites[i]
		for plane in pair: plane[1].fill(Color(0, 0, 0, 0))
		var t = phase_angle(frame, i)
		var lamps = []
		var anchors = []
		var light_strength = 1.0-smoothstep(0.21, 0.49, tlock)
		var shine = 1.0-smoothstep(0.27, 0.42, tlock)
		for back in [true, false]:
			for k in 6:
				var v = flight(t, k, i)
				var pos = Vector2(v.x, v.y)
				var depth = v.z
				var lock = 0.0
				if amount > 0.0:
					var target: Vector2 = routes[i][k]
					var lag = 0.012*((k+i)%3)
					lock = smoothstep(lag, 0.26+lag, tlock)
					var swirl = sin(PI*lock)*(1 if k%2 == 0 else -1)
					pos = pos.lerp(target, lock)+target.normalized().orthogonal()*swirl*1.45
					depth = lerpf(depth, 0.64, lock)
				if (depth < 0) != back: continue
				anchors.append(pos)
				var pulse = sin(6*t+2.48*k)
				var power = 0.99+0.10*pulse
				lamps.append(Vector3(pos.x, pos.y, power*(0.89+0.11*depth)*light_strength))
				if shine > 0.0:
					spark(pair, pos, depth, power*shine, 4.6+0.55*pulse+0.5*lock, k, pulse, tlock < 0.35)
		if tlock > 0.13 and original_frame > 0 and control.crystals[0].texture == unbound:
			# Os trechos nascem no ponto de encontro das faíscas com a moldura.
			var length = 0.75+5.4*smoothstep(0.14, 0.30, tlock)
			for cell in trace:
				var dist = 999.0
				for p in anchors: dist = minf(dist, Vector2(cell[0]).distance_to(p))
				if dist <= length: pair[1][1].set_pixelv(cell[0]+Vector2i(R, R), cell[1])
		bounce(i, lamps)
		for plane in pair: plane[0].texture.update(plane[1])

