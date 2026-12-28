extends RefCounted
## Vestígio. All points are in the 136 × 320 crystal's native pixel grid.
## Only the presentation clock advances here. Idle choices use a private RNG
## so watching a tooltip cannot change the next game roll.

const WIDTH := 136
const HEIGHT := 320
const HOME := Vector2(66, 121)
const TRAIL_AGE := 0.86
const PALETTE := [Color("0b5e65"), Color("0b8a8f"), Color("0eaf9b"), Color("30e1b9"), Color("8ff8e2")]
const BEND_X := [5.0, 4.0, 0.0, -4.0, 2.0]
const BEND_Y := [3.0, -2.0, 0.0, 3.0, -4.0]
# The fourth coordinate is the time at each stop, including the pause.
const PATH := [
	Vector4(61, 126, 0.72, 1.35), Vector4(87, 117, 0.32, 0.75),
	Vector4(96, 71, 0.52, 1.30), Vector4(55, 23, 0.77, 1.55),
	Vector4(34, 64, 0.26, 0.85), Vector4(49, 84, 0.41, 0.75),
	Vector4(77, 169, 0.91, 1.62), Vector4(99, 204, 0.45, 1.10),
	Vector4(92, 267, 0.68, 1.08), Vector4(58, 226, 0.26, 1.32),
	Vector4(25, 279, 0.53, 1.54), Vector4(14, 225, 0.76, 1.14),
	Vector4(40, 175, 0.42, 0.90), Vector4(40, 119, 0.90, 1.42),
]

var center := Vector2(61, 126)
var mode := "idle"
## Local direction toward the visible tooltip. Zero looks out at the player.
var gaze_direction := Vector2.ZERO
var form := 0.0
var radius := 15.0
var _depth := 0.72
var _rng := RandomNumberGenerator.new()
var _faces := PackedByteArray()
var _bends := PackedVector2Array()
var _bend_ids := PackedByteArray()
var _deltas := PackedVector2Array()
var _clock := 0.0
var _age := 0.0
var _key := ""
var _wait := 0.0
var _exposed := float(HEIGHT)
var _mouse := Vector2.ZERO
var _step := 0.0
var _index := 0
var _origin: Vector4 = PATH[0]
var _trail: Array[Vector4] = []
var _shape := "idle"
var _anchor := Vector2.ZERO
var _gesture_size := 1.0
var _zoom := 1.0
var _grin := 0.0
var _smile_left := 0.0
var _smile_in := 0.0
var _growth_left := 0.0
var _growth_in := 0.0
var _launch_origin := Vector2.ZERO
var _launch_direction := Vector2.RIGHT
var _launch_radius := 0.0
var _launch_clock := 0.0
var _stretch := 1.0
var _fade := 1.0

func setup(ground: Image) -> void:
	_rng.randomize()
	_echoes.resize(STRIDE * (HEIGHT + 2 * PAD))
	_smile_in = _rng.randf_range(11.0, 29.0)
	_growth_in = _rng.randf_range(65.0, 125.0)
	_faces.resize(WIDTH * HEIGHT)
	_faces.fill(0)
	_bend_ids.resize(WIDTH * HEIGHT)
	_bends.clear()
	for y in HEIGHT:
		var end := 116 if y < 65 else (110 if y < 146 else (120 if y < 190 else 130))
		for x in end:
			var source := ground.get_pixel(x, y)
			if source.a == 0.0:
				continue
			var tone := PALETTE.find(source)
			if tone < 0 or (y < 36 and x > 110) or (y < 45 and tone == 0):
				continue
			var i := y * WIDTH + x
			_faces[i] = tone + 1
			var dx: float = BEND_X[tone] * (-1 if x < 55 else 1)
			var dy: float = BEND_Y[tone]
			if y < 87 or y > 181:
				var facet: int = [5, 2, 1, 3, 4][tone]
				dx += 2.7 * sin((x >> 4) * 1.7 + facet)
				dy += 1.0 if tone == 2 else -1.0
			var bend := Vector2(dx, dy)
			var index := _bends.find(bend)
			if index < 0:
				index = _bends.size()
				_bends.append(bend)
			_bend_ids[i] = index
	_deltas.resize(_bends.size())

func is_crystal(point: Vector2) -> bool:
	return point.x >= 0 and point.y >= 0 and point.x < WIDTH and point.y < HEIGHT \
		and _faces[int(point.y) * WIDTH + int(point.x)] != 0

func clear_hover() -> void:
	_key = ""
	_wait = 0.0

func tick(dt: float, key: String, mouse: Vector2, exposed := float(HEIGHT)) -> void:
	if mode == "expel":
		return
	_clock += dt
	# Choose visible stops during the wait. The eye still forms in place,
	# even when the notebook covers the bottom of the crystal.
	if not is_equal_approx(exposed, _exposed):
		_exposed = exposed
		if mode == "idle":
			_resume_path()
		elif mode == "eye" and _key == key and _anchor.y + 10.0 * _gesture_size > _exposed:
			# The book can enter the frame after the eye has already opened.
			_fit_nearby("eye")
	if _key != key:
		_key = key
		_wait = 0.0
	_wait += dt
	_mouse = mouse
	if key.is_empty() and mode == "idle":
		_growth_in -= dt
		_smile_in -= dt
		if _growth_in <= 0.0:
			_growth_left = 4.35
			_growth_in = _rng.randf_range(65.0, 125.0)
		if _smile_in <= 0.0 and _growth_left <= 0.0:
			_smile_left = 2.55
			_smile_in = _rng.randf_range(21.0, 45.0)
	_growth_left = maxf(0.0, _growth_left - dt)
	_smile_left = maxf(0.0, _smile_left - dt)
	var desired := "idle"
	if key == "crystal" and _wait >= 3.0 - 1e-7:
		desired = "hand"
	elif key.begins_with("tip") and _wait >= 5.0 - 1e-7:
		desired = "eye"
	elif _smile_left > 0.0:
		desired = "smile"
	if desired != mode:
		_change_mode(desired)
	_age += dt
	var t := floorf(_clock * 16.0) / 16.0
	_grin = 0.0
	if mode == "idle":
		_wander(dt, t)
	else:
		var reach := (_mouse - _anchor) * 0.32 if mode == "hand" else Vector2.ZERO
		center = center.lerp(_anchor + reach.limit_length(3.5), 1.0 - exp(-dt * 9.0))
		_grin = smoothstep(0.14, 0.79, _age)
	form = clampf(form + dt * (-3.8 if mode == "idle" else (2.9 if _age > 0.18 else 0.0)), 0.0, 1.0)
	var bloom := smoothstep(0.0, 1.15, 4.35 - _growth_left) * smoothstep(0.0, 1.6, _growth_left)
	if mode == "idle":
		_depth = lerpf(_depth, 1.0, bloom)
	var size := lerpf(3.6 + 16.4 * smoothstep(0.1, 1.01, _depth), 43.0, bloom)
	radius = lerpf(size, 14.8 * _gesture_size, smoothstep(0.0, 1.0, form)) * (1.0 + 0.045 * sin(t * 4.0))
	_zoom = maxf(_gesture_size, 1.0 + 1.05 * bloom) if bloom > 0.0 and mode != "idle" else _gesture_size
	if mode == "eye":
		var target := center.direction_to(_mouse) if fmod(_age, 3.5) < 1.8 else Vector2.ZERO
		gaze_direction = gaze_direction.lerp(target, 1.0 - exp(-dt * 14.0))
		if gaze_direction.distance_squared_to(target) < 0.0001:
			gaze_direction = target
	else:
		gaze_direction = Vector2.ZERO
	if _trail.is_empty() or t != _trail[0].w:
		_trail.push_front(Vector4(roundf(center.x), roundf(center.y), roundf(radius), t))
	while not _trail.is_empty() and t - _trail.back().w > TRAIL_AGE:
		_trail.pop_back()

func _change_mode(desired: String) -> void:
	if desired == "idle":
		_resume_path()
	else:
		var last_size := radius if mode == "idle" else 14.8 * _gesture_size
		_gesture_size = clampf(0.52 + last_size * 0.043, 0.68, 2.15)
		_fit_nearby(desired)
		if desired != "smile":
			_smile_left = 0.0
		if mode != "idle":
			form = 0.0
		_shape = desired
	mode = desired
	_age = 0.0

func _resume_path() -> void:
	_origin = Vector4(center.x, center.y, _depth, 1.3)
	_step = 0.0

func _waypoint(index: int) -> Vector4:
	var stop: Vector4 = PATH[index]
	if stop.y + 15.0 > _exposed:
		var limit := maxf(6.0, _exposed - 17.0)
		stop.y = maxf(6.0, limit * (0.52 + 0.46 * stop.z))
		stop.x = clampf(stop.x, 36.0, 87.0)
	return stop

func _wander(dt: float, t: float) -> void:
	_step += dt
	while _step >= _origin.w:
		_step -= _origin.w
		_index = (_index + 1) % PATH.size()
		_origin = _waypoint(_index)
	var next := _waypoint((_index + 1) % PATH.size())
	var p := smoothstep(0.23, 1.0, _step / _origin.w)
	var point := _origin.lerp(next, p)
	center = Vector2(point.x, point.y)
	center += sin(PI * p) * Vector2(6.0 * cos(_index * 4.0), 4.0 * sin(_index * 2.0))
	center += Vector2(1.5 * sin(t * 2.2), 1.3 * cos(t * 2.6))
	_depth = clampf(point.z + 0.08 * sin(t * 3.0), 0.0, 1.0)

# Search within ten pixels of the nearest exposed part of the crystal.
func _fit_nearby(gesture: String) -> void:
	if gesture == "eye" and _exposed < 35.0:
		_gesture_size = clampf(_gesture_size, 0.64, maxf(0.64, _exposed / 24.0))
	var best := -INF
	var size := _gesture_size
	var extent := Vector2(14.0, 19.0) if gesture == "hand" else Vector2(18.0, 8.0)
	var nearby := center.round()
	if gesture == "eye":
		var last_row := maxf(6.0, _exposed - ceilf(10.0 * _gesture_size) - 2.0)
		if nearby.y > last_row:
			nearby = Vector2(clampf(nearby.x, 36.0, 87.0), last_row)
	_anchor = nearby
	for dy in range(-10, 11, 2):
		for dx in range(-10, 11, 2):
			var offset := Vector2(dx, dy)
			var pos := nearby + offset
			if offset.length_squared() > 100.0 or not is_crystal(pos):
				continue
			for factor: float in [1.0, 0.85, 0.70]:
				var penalty := 0.019 * offset.length() + 0.29 * (1.0 - factor)
				if 1.0 - penalty <= best:
					continue
				var scale := _gesture_size * factor
				var score := 0.0
				for a in range(-4, 5):
					for b in range(-2, 3):
						var point := pos + (Vector2(a * 0.25, b * 0.5) * extent * scale + Vector2(0.5, 0.5)).floor()
						if point.y < _exposed and is_crystal(point):
							score += 0.45 if _faces[int(point.y) * WIDTH + int(point.x)] == 1 else 1.0
				score = score / 45.0 - penalty
				if score > best:
					best = score
					size = scale
					_anchor = pos
	_gesture_size = maxf(0.64, size)

func start_launch(focus: Vector2) -> void:
	_launch_clock = _clock
	_launch_origin = center
	_launch_direction = center.direction_to(focus)
	if _launch_direction.is_zero_approx():
		_launch_direction = Vector2.RIGHT
	_launch_radius = radius if mode == "idle" else 14.8 * _gesture_size
	_clear_gestures()
	mode = "expel"
	advance_launch(0.0)

# The final stretched pixels are the source of the fragments. The reader
# takes this frame once at 0.36 s and controls visibility during the flight.
func advance_launch(seconds: float) -> void:
	var elapsed := clampf(seconds, 0.0, 0.36)
	var reach := smoothstep(0.0, 0.38, elapsed)
	_clock = _launch_clock + elapsed
	center = _launch_origin + _launch_direction * minf(6.0, _launch_radius * 0.28) * reach
	radius = lerpf(_launch_radius, clampf(_launch_radius, 8.5, 25.0), reach)
	_stretch = 1.0 + 0.39 * reach

func set_return(fraction: float) -> void:
	center = HOME
	_depth = 0.63
	_stretch = 1.0
	_fade = smoothstep(0.0, 1.0, fraction)
	radius = 11.0 * _fade

func reset() -> void:
	_clear_gestures()
	mode = "idle"
	set_return(1.0)
	_resume_path()

func _clear_gestures() -> void:
	clear_hover()
	gaze_direction = Vector2.ZERO
	_age = 0.0
	_smile_left = 0.0
	_growth_left = 0.0
	_shape = "idle"
	form = 0.0
	_fade = 1.0
	_trail.clear()

# Evaluate the echoes once in undistorted crystal space. Each facet then
# samples the same field with its own depth-dependent displacement.
const PAD := 10
const STRIDE := WIDTH + 2 * PAD
var _echoes := PackedFloat32Array()
var _wave_y := PackedFloat32Array()

func _stamp_trail(t: float, morph: float, bounds: Rect2i) -> Rect2i:
	_echoes.fill(0.0)
	_wave_y.resize(STRIDE)
	for x in STRIDE:
		_wave_y[x] = cos((x - PAD) * 0.2 - t * 4.0) * 4.0
	for i in range(1, _trail.size(), 2):
		var echo := _trail[i]
		var age := (t - echo.w) / TRAIL_AGE
		var weight := (1.0 - morph) * 0.54 * (1.0 - age)
		if weight < 0.135:
			break
		# Invert smoothstep at the minimum visible ink so we can skip the
		# transparent margin, which grows as each echo dissipates.
		var divisor := echo.z * echo.z * (1.0 - age * 0.72)
		var cutoff := divisor * (0.5 + sin(asin(1.0 - 2.0 * 0.135 / weight) / 3.0))
		var limit := ceili(sqrt(cutoff) + 4.0 * age)
		var area := Rect2i(int(echo.x) - limit, int(echo.y) - limit, 2 * limit + 1, 2 * limit + 1)
		bounds = bounds.merge(area)
		area = area.intersection(Rect2i(-PAD, -PAD, STRIDE, HEIGHT + 2 * PAD))
		for y in range(area.position.y, area.end.y):
			var x0 := echo.x - sin(y * 0.18 + t * 5.0) * age * 4.0
			var row := (y + PAD) * STRIDE + PAD
			for x in range(area.position.x, area.end.x):
				var u := x - x0
				var v := y - echo.y + _wave_y[x + PAD] * age
				var d2 := u * u + v * v
				if d2 > cutoff:
					continue
				var strength := weight * smoothstep(0.0, 1.0, 1.0 - d2 / divisor)
				_echoes[row + x] = maxf(_echoes[row + x], strength)
	return bounds

func paint(image: Image) -> void:
	if _fade <= 0.0:
		return
	var t := floorf(_clock * 16.0) / 16.0
	var morph := smoothstep(0.0, 1.0, form)
	var c := center.round()
	var r := roundf(radius)
	var extent := ceili((r * 1.13 + 8.0) * _stretch)
	if morph > 0.0:
		_prepare_gesture()
		extent = maxi(extent, ceili(_zoom * 26.0) + 1)
	var bounds := Rect2i(int(c.x) - extent, int(c.y) - extent, extent * 2 + 1, extent * 2 + 1)
	var has_trail := _trail.size() > 1 and morph < 1.0
	if has_trail:
		bounds = _stamp_trail(t, morph, bounds)
	if morph == 1.0:
		# Gestures retain only 7% of the facet displacement. The margin
		# includes rounding to the nearest source pixel after scaling.
		var span := Vector2(22, 25)
		if _shape == "eye":
			span = Vector2(19, 16)
		elif _shape == "smile":
			span = Vector2(23, 15)
		var half := Vector2i((span * _zoom).ceil()) + Vector2i.ONE
		bounds = Rect2i(Vector2i(c) - half, 2 * half + Vector2i.ONE)
	else:
		bounds = bounds.grow(PAD)
	bounds = bounds.intersection(Rect2i(0, 0, WIDTH, HEIGHT))
	var lens := Vector2(1.15 - 0.45 * _depth, 1.12 - 0.4 * _depth)
	for i in _bends.size():
		_deltas[i] = (_bends[i] * lens + Vector2(0.5, 0.5)).floor()
	var normal := _launch_direction.orthogonal()
	var wide := sqrt(_stretch)
	var shell_limit := (r * 1.13 + 8.0) ** 2
	var core_limit := maxf(r * 0.87 - 4.0, 0.0) ** 2
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var i := y * WIDTH + x
			if not _faces[i]:
				continue
			var point := Vector2(x, y)
			var projected := point + _deltas[_bend_ids[i]]
			var local := projected - c
			if _stretch != 1.0:
				local = _launch_direction * local.dot(_launch_direction) / _stretch + normal * local.dot(normal) * wide
			var alpha := 0.0
			var distance_sq := local.length_squared()
			if morph < 1.0 and distance_sq < core_limit:
				alpha = 0.54 + 0.34 * _depth
			elif morph < 1.0 and distance_sq <= shell_limit:
				var angle := local.angle()
				var wave := 0.08 * sin(3.0 * angle + t * 3.0) + 0.05 * cos(5.0 * angle - t * 2.0)
				var edge := local.length() - r * (1.0 + wave)
				alpha = smoothstep(0.0, 1.0, 0.48 - edge / 7.6) * (0.54 + 0.34 * _depth)
				var rim := absf(edge - 2.6 * sin(2.0 * angle + t * 3.0) - 2.0)
				alpha = maxf(alpha, 0.36 * smoothstep(0.0, 3.0, 3.0 - rim) * (0.5 + 0.5 * cos(3.0 * angle - t * 3.0)))
			if morph > 0.0 and absf(local.x) < 58 and absf(local.y) < 60:
				var sample := (local.lerp(point - c, 0.93) / _zoom + Vector2(0.5, 0.5)).floor()
				alpha = lerpf(alpha, _gesture(int(sample.x), int(sample.y)) * 0.86, morph)
			if has_trail:
				alpha = maxf(alpha, _echoes[(int(projected.y) + PAD) * STRIDE + int(projected.x) + PAD])
			alpha *= _fade
			if alpha < 0.135:
				continue
			# Sample the moving reflections, never the original flat colour.
			var lit := image.get_pixel(x, y)
			var tone := 4 if lit.r8 == 143 else (3 if lit.r8 == 48 else (2 if lit.r8 == 14 else (1 if lit.g8 == 138 else 0)))
			if tone == 0:
				continue
			var target := maxi(0, tone - (2 if alpha > 0.48 else 1))
			if morph > 0.76 and alpha > 0.48:
				target = 0
			image.set_pixel(x, y, PALETTE[target])

const HALF_WIDTH := [18, 17, 16, 14, 13, 11, 10, 8, 6, 3]
const OPENING := [15, 13, 11, 9, 7, 5, 2]
const PUPIL := [3, 3, 3, 3, 2, 2, 1]
const ROOTS := [Vector2(-6, 3), Vector2(-5, 0), Vector2(0, -2), Vector2(5, 0)]
const JOINTS := [Vector2(-13, -1), Vector2(-9, -10), Vector2(0, -14), Vector2(9, -9)]
const TIPS := [Vector2(-18, -8), Vector2(-10, -19), Vector2(2, -23), Vector2(13, -16)]
var _pupil := Vector2i.ZERO
var _hand_cache := PackedFloat32Array()
var _palm := PackedFloat32Array()

func _prepare_gesture() -> void:
	if _shape == "eye":
		# Intersect the sight line with an ellipse inside the lids. Scaling
		# each axis separately would pull diagonal glances sideways.
		var extent := (gaze_direction.normalized() / Vector2(8, 4)).length()
		_pupil = Vector2i((gaze_direction / extent).round()) if extent > 0.0 else Vector2i.ZERO
	elif _shape == "hand":
		_prepare_hand()

func _gesture(x: int, y: int) -> float:
	if absi(x) > 25 or absi(y) > 25:
		return 0.0
	if _shape == "eye":
		var row := absi(y)
		var col := absi(x)
		if row < HALF_WIDTH.size() and col <= HALF_WIDTH[row]:
			if row >= OPENING.size() or col > OPENING[row]:
				return 1.0
			var pupil_row := absi(y - _pupil.y)
			if pupil_row < PUPIL.size() and absi(x - _pupil.x) <= PUPIL[pupil_row]:
				return 1.0
		if row <= HALF_WIDTH.size() and col <= HALF_WIDTH[maxi(0, row - 1)]:
			if row + 1 >= OPENING.size() or col >= OPENING[row + 1]:
				return 0.36
		return 0.0
	if _shape == "smile":
		return _smile(x, y)
	var d := _hand_cache[(y + 25) * 51 + x + 25]
	return 1.0 if d >= -0.14 else (0.36 if d >= -1.16 else 0.0)

func _smile(x: int, y: int) -> float:
	var u := x / (10.0 + 10.0 * _grin)
	var q := absf(u)
	var top := -1.0 - 7.0 * q * q - 2.2 * u + 1.2 * sin(1.7 + u * 2.0) * (1.0 - _grin)
	var h := y - top
	if q > 0.83 and q < 1.09 and absf(h - 1.0) < 0.8:
		return 1.0
	if q > 1.0:
		return 0.0
	var height := (1.0 - pow(q, 1.8)) * (2.0 + 9.0 * _grin)
	var reveal := clampf((_grin - 0.1) / 0.82, 0.0, 1.0)
	var gap := 2.22 * (1.0 - clampf((h - 1.5) / 5.2, 0.0, 1.0))
	if absi((x + 42) % 5 - 2) < gap and h > 1.25 and h < minf(6.6, height - 1.2) and q < 0.86 * reveal:
		return 0.0
	var edge := minf(h, height - h)
	return 1.0 if edge >= 0.0 else (0.33 if edge > -0.95 else 0.0)

func _prepare_hand() -> void:
	# Only the four tips move. Keep the wrist, palm and lower joints.
	if _palm.is_empty():
		_palm.resize(51 * 51)
		_palm.fill(-INF)
		for y in range(-8, 15):
			for x in range(-11, 12):
				var i := (y + 25) * 51 + x + 25
				_palm[i] = 7.8 - Vector2(x - 0.09 * y, (y - 3.0) * 0.89).length()
		_hand_cache = _palm
		_stamp_segment(Vector2(0, 7), Vector2(2, 17), 5.7, 0.01)
		for i in ROOTS.size():
			_stamp_segment(ROOTS[i], JOINTS[i], 2.9, 1.95)
	_hand_cache = _palm.duplicate()
	for i in TIPS.size():
		var tip: Vector2 = TIPS[i]
		tip.x += 0.7 * sin(_age * 3.0 + tip.x)
		_stamp_segment(JOINTS[i], tip, 1.95, 0.06)

func _stamp_segment(a: Vector2, b: Vector2, r1: float, r2: float) -> void:
	var margin := r1 + 1.16
	for y in range(maxi(-25, ceili(minf(a.y, b.y) - margin)), mini(25, floori(maxf(a.y, b.y) + margin)) + 1):
		var shear := y * 0.09
		var left := ceili(minf(a.x, b.x) - margin + shear)
		var right := floori(maxf(a.x, b.x) + margin + shear)
		for x in range(left, right + 1):
			var i := (y + 25) * 51 + x + 25
			_hand_cache[i] = maxf(_hand_cache[i], _taper(Vector2(x - shear, y), a, b, r1, r2))

func _taper(p: Vector2, a: Vector2, b: Vector2, r1: float, r2: float) -> float:
	var axis := b - a
	var t := clampf((p - a).dot(axis) / (axis.length_squared() + 0.0001), 0.0, 1.0)
	return lerpf(r1, r2, t) - p.distance_to(a + t * axis)
