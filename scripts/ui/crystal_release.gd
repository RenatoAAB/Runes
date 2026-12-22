extends RefCounted
## Visual-only release. All positions are in the native board coordinate system.
## Capture the extended silhouette once, before refracting the bare crystal.

const W := 136
const H := 320
const DISSOLVE := 0.36
const LAUNCH := 0.765
const TRAVEL := 0.614 / 3.0
const DURATION := LAUNCH + TRAVEL + 0.301
const TINTS := [0x0b5e65, 0x0b8a8f, 0x0eaf9b, 0x30e1b9, 0x8ff8e2,
	0x6b3e75, 0x905ea9, 0xa884f3, 0xeaaded]
const INKS := [Color("0b5e65"), Color("0b8a8f"), Color("0eaf9b"),
	Color("30e1b9"), Color("8ff8e2"), Color.WHITE]
const BENDS := [-18, 12, -36, 25, -7, 2, -27]
const LIGHT := [Color.WHITE, Color("8ff8e2"), Color("30e1b9"), Color("0b8a8f"),
	Color("4d65b4aa"), Color("4d65b470"), Color("4d9be637")]

class Facet:
	var pixels := PackedInt32Array()
	var violet: bool
	var side: float
	var center_y: float

class Grain:
	var pos: Vector2
	var ink: Color
	var noise: float
	var life: float
	var keep: bool

class Shard:
	var center: Vector2
	var grains: Array[Grain] = []
	var radius: float
	var start_frame: float
	var end_frame: float
	var finish: float
	var bend: float
	var spin: float

var _ids := PackedInt32Array()
var _faces: Array[Facet] = []
var _parts: Array[Shard] = []
var _origin: Vector2
var _target: Vector2
var _fusion: Vector2


func setup(ground: Image) -> void:
	_faces.clear()
	_ids.resize(W * H)
	_ids.fill(0)
	var src := ground.get_data()
	var colors := PackedInt32Array()
	colors.resize(W * H)
	for i in W * H:
		var k := i * 4
		if src[k + 3]:
			colors[i] = (src[k] << 16) | (src[k + 1] << 8) | src[k + 2]
	# Each connected patch of a single ink refracts independently.
	for i in W * H:
		if _ids[i]:
			continue
		var tone := TINTS.find(colors[i])
		if tone < 0:
			continue
		var face := Facet.new()
		_faces.append(face)
		var id := _faces.size()
		face.pixels.append(i)
		_ids[i] = id
		var sx := 0.0
		var sy := 0.0
		var cursor := 0
		while cursor < face.pixels.size():
			var k := face.pixels[cursor]
			cursor += 1
			var x := k % W
			sx += x
			sy += floori(float(k) / W)
			for step: int in [-1, 1, -W, W]:
				var j := k + step
				if j < 0 or j >= W * H or _ids[j] or absi(j % W - x) > 1:
					continue
				if colors[j] == colors[i]:
					_ids[j] = id
					face.pixels.append(j)
		face.violet = tone >= 5
		face.center_y = sy / face.pixels.size()
		face.side = -1.0 if sx / face.pixels.size() < 62.0 else 1.0
		if tone % 2:
			face.side *= -1.0


func begin(origin: Vector2, target: Vector2) -> void:
	_parts.clear()
	_origin = origin
	_target = target
	_fusion = origin.lerp(target, 0.623) + Vector2(0, -12.1)


func fusion_point() -> Vector2:
	return _fusion


static func _noise(x: float, y: float) -> float:
	var n := sin(x * 41.233 + y * 139.71) * 43758.541
	return n - floorf(n)


func capture(plain: Image, shaded: Image) -> void:
	_parts.clear()
	var clear_pixels := plain.get_data().to_int32_array()
	var shadow_pixels := shaded.get_data().to_int32_array()
	var grains: Array[Grain] = []
	for i in W * H:
		if clear_pixels[i] == shadow_pixels[i]:
			continue
		var grain := Grain.new()
		grain.pos = Vector2(i % W, floori(float(i) / W))
		grain.ink = shaded.get_pixelv(Vector2i(grain.pos))
		grain.noise = _noise(grain.pos.x, grain.pos.y)
		grains.append(grain)
	if grains.is_empty():
		var grain := Grain.new()
		grain.pos = _origin.round()
		grain.ink = INKS[0]
		grain.noise = _noise(grain.pos.x, grain.pos.y)
		grains.append(grain)
	var count := clampi(roundi(sqrt(grains.size()) / 3.9), 1, 7)
	var axis := _origin.direction_to(_fusion)
	var radius := clampf(sqrt(float(grains.size()) / count) * 0.40, 1.7, 7.8)
	# Choose separated seeds in actual shadow ink, biased along the launch axis.
	for j in count:
		var shard := Shard.new()
		var best := -INF
		for grain in grains:
			var delta := grain.pos - _origin
			var nearest := 1000.0 - delta.length_squared() if j == 0 else INF
			for other in _parts:
				nearest = minf(nearest, grain.pos.distance_squared_to(other.center))
			var score := nearest * (0.8 + grain.noise * 0.2) - 0.42 * (
				delta.dot(axis) ** 2 * 0.48 + delta.cross(axis) ** 2)
			if score > best:
				best = score
				shard.center = grain.pos
		shard.radius = radius * (1.26 if j == 0 else 0.8 + 0.4 * _noise(j, 13))
		_parts.append(shard)
	for grain in grains:
		var x := grain.pos.x
		var y := grain.pos.y
		var warped := grain.pos + Vector2(1.05 * sin(0.63 * y) + 0.5 * grain.noise, 0.86 * cos(0.52 * x))
		var owner := _parts[0]
		for shard in _parts:
			if warped.distance_squared_to(shard.center) <= warped.distance_squared_to(owner.center):
				owner = shard
		var radial := warped.distance_to(owner.center) / owner.radius
		var value := radial + 0.26 * (grain.noise - 0.5) + 0.13 * cos(x * 0.8 + y * 0.5)
		grain.life = 0.365 + 0.42 * clampf(1.53 - 0.59 * value + 0.18 * (grain.noise - 0.5), 0, 1)
		grain.keep = value < 0.92 or grain.pos == owner.center
		owner.grains.append(grain)
	_parts.sort_custom(func(a: Shard, b: Shard) -> bool: return a.center.dot(axis) > b.center.dot(axis))
	for j in count:
		var shard := _parts[j]
		var n := float(j) / maxi(1, count - 1)
		shard.start_frame = 0.245 * n
		shard.end_frame = 0.502 + 0.112 * n
		shard.finish = LAUNCH + TRAVEL * (2.0 - sqrt(4.0 - shard.end_frame / TRAVEL))
		shard.bend = BENDS[j]
		shard.spin = (1.0 if j % 2 else -1.0) * (0.14 + 0.2 * _noise(j, 2))


static func _power(p: float) -> float:
	return smoothstep(0.0, 0.415, p) * (1.0 - smoothstep(0.55, 0.765, p))


func camera(t: float) -> Vector2:
	var p := t / 1.32
	if p <= 0.0 or p >= 0.765:
		return Vector2.ZERO
	var a := p * TAU * (6.5 + 5.5 * p)
	return (Vector2(2.85 * sin(a) + 0.7 * sin(a * 1.73), 1.72 * cos(a * 1.39)) * _power(p)).round()


func refract(image: Image, t: float) -> void:
	var p := t / 1.32
	if p <= 0.0 or p > 0.755:
		return
	var power := _power(p)
	var src := image.get_data()
	var out := src.duplicate()
	for index in _faces.size():
		var face := _faces[index]
		var id := index + 1
		var phase := face.center_y * 0.027 + face.side * 1.28
		var amp := power * (0.72 + 0.28 * cos(phase + p * 13.0))
		var offset := int(face.side) * roundi((2.8 + 2.1 * sin(p * 18 + phase)) * amp)
		var base := 0.10 + 0.11 * sin(face.side * 1.3 + face.center_y * 0.06 + p * 22)
		var bright := 0xeaaded if face.violet else 0x8ff8e2
		var dark := 0x6b3e75 if face.violet else 0x4d65b4
		for i in face.pixels:
			var x := i % W
			var y := floori(float(i) / W)
			var k := i * 4
			if x > 39 and x < 91 and y > 94 and y < 151 and src[k + 1] <= 138:
				continue
			var near := i + offset
			var far := i - offset
			var leading := near < 0 or near >= W * H or _ids[near] != id
			var color := bright
			var amount: float
			if not leading and src[near * 4] == 143 and src[k] != 143:
				color = 0x8ff8e2
				amount = amp
			elif not leading and src[near * 4] == 48 and src[k] == 143:
				color = 0x30e1b9
				amount = amp * 0.92
			elif leading or far < 0 or far >= W * H or _ids[far] != id:
				color = bright if leading else dark
				amount = amp * (0.84 if leading else 0.66)
			else:
				var glint := maxf(0.0, 1.0 - absf(y + 0.32 * x - (350 - 620 * p)) / 67.0)
				amount = power * (base + 0.33 * glint)
			var blend := roundf(clampf(amount, 0, 1) * 6.0) / 6.0
			if blend > 0.0:
				out[k] = roundi(lerpf(src[k], color >> 16, blend))
				out[k + 1] = roundi(lerpf(src[k + 1], (color >> 8) & 255, blend))
				out[k + 2] = roundi(lerpf(src[k + 2], color & 255, blend))
	image.set_data(W, H, false, Image.FORMAT_RGBA8, out)


static func _dot(node: Node2D, pos: Vector2, color: Color, size := 1) -> void:
	node.draw_rect(Rect2(pos.round(), Vector2(size, size)), color)


static func _star(node: Node2D, pos: Vector2, radius: float, color: Color) -> void:
	if radius < 0.55:
		return
	var a := roundi(radius)
	var b := maxi(1, roundi(0.67 * radius))
	node.draw_rect(Rect2(pos.round() - Vector2(0, a), Vector2(1, 2 * a + 1)), color)
	node.draw_rect(Rect2(pos.round() - Vector2(b, 0), Vector2(2 * b + 1, 1)), color)
	if radius > 4:
		_dot(node, pos - Vector2.ONE, color, 3)
		_dot(node, pos, Color.WHITE)


static func _orb(node: Node2D, pos: Vector2, radius: float, speed: float) -> void:
	if radius < 0.5:
		return
	var tail := minf(17.0, speed * (0.22 + 0.46 * 0.12))
	var side := maxf(1.0, radius * 0.89 - minf(0.33 * radius, speed * 0.085))
	var limit := ceili(radius + tail + 2)
	for b in range(-limit, limit + 1):
		for a in range(-limit, limit + 1):
			var extent := radius + (tail if a < 0 else minf(2.0, speed * 0.13))
			var d := (a / extent) ** 2 + (b / side) ** 2
			if d >= 1.0:
				continue
			var tone := 0 if d < 0.082 else 1 if d < 0.22 else 2 if d < 0.39 else 3 if d < 0.56 else 4 if d < 0.74 else 5 if d < 0.88 else 6
			_dot(node, pos + Vector2(a, b), LIGHT[tone])


func _arc(start: Vector2, bend: float, z: float) -> Vector2:
	var p := z * (1.24 - 0.24 * z)
	return start.lerp(_fusion, p) + Vector2(0, bend * 4.0 * p * (1.0 - p))


func draw(node: Node2D, t: float) -> void:
	if t < DISSOLVE or t > DURATION or _parts.is_empty():
		return
	# Integrate the linear 4x -> 2x deceleration, independent of rendering FPS.
	var s := clampf(t - LAUNCH, 0.0, TRAVEL)
	var frame := s * (4.0 - s / TRAVEL)
	var loosen := smoothstep(0.55, 0.81, t)
	for shard in _parts:
		if t > shard.finish:
			continue
		var q := clampf((frame - shard.start_frame) / (shard.end_frame - shard.start_frame), 0.0, 1.0)
		var start := shard.center + loosen * (shard.center - _origin) * Vector2(0.14, 0.19)
		var center := _arc(start, shard.bend, q)
		var angle := shard.spin * sin(q * PI) * 2.1
		var scale := 1.0 - 0.57 * smoothstep(0, 1, q)
		for j in range(1, 9):
			var z := q - j * 0.013
			if z < 0.0 or (j > 4 and j % 2 == 0):
				continue
			var size := clampi(floori(shard.radius * 0.64 * (1.0 - j / 10.0) * (1.0 - q * 0.6)), 1, 3)
			var tone := mini(4, floori(q * 4) + (0 if j > 4 else 1))
			_dot(node, _arc(start, shard.bend, z) - Vector2.ONE * size * 0.5, INKS[tone], size)
		for grain in shard.grains:
			if not grain.keep:
				if t < grain.life:
					_dot(node, grain.pos, grain.ink)
				else:
					var m := (t - grain.life) / 0.19
					if m < 1.0 and grain.noise < 0.21:
						var drift := Vector2(4 + grain.noise * 32, -3 - 7 * sin(54 * grain.noise))
						_dot(node, grain.pos + m * drift, INKS[3] if grain.noise < 0.045 else INKS[1])
				continue
			var pos := center + (grain.pos - shard.center).rotated(angle) * scale
			var shade := (0 if grain.ink == INKS[0] else 1) + floori(4.3 * smoothstep(0.14, 0.98, q) + grain.noise * 0.58)
			_dot(node, pos, grain.ink if q == 0.0 else INKS[mini(5, shade)])
	var first := _parts[0].finish
	var last := _parts[-1].finish
	if t < first:
		return
	var lit := smoothstep(first, last + 0.025, t)
	if t < last:
		_star(node, _fusion, 1.0 + 3.0 * lit, INKS[4])
	else:
		var p := smoothstep(last, DURATION, t)
		var pos := _fusion.lerp(_target, p) - Vector2(0, 3 * sin(p * PI))
		_orb(node, pos, 7.0 * lit, 14 * sin(p * PI))
		_star(node, pos, 7.0 * smoothstep(0.0, 1.0, 1.0 - absf(t - last - 0.035) / 0.115), Color.WHITE)
