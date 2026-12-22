extends RefCounted
## Pixel accents in board space. The reader owns the clock and the cell owns
## its loose soul and residue. No sprite, tween or random state survives a stroke.

const COAL := Color("#6e2727")
const FIRE := Color("#fb6b1d")
const GOLD := Color("#f9c22b")
const HOT := Color("#fbff86")
const PLUM := Color("#45293f")
const VIOLET := Color("#a884f3")
const LILAC := Color("#eaaded")
const DEEP := Color("#323353")
const BLUE := Color("#4d9be6")
const SKY := Color("#8fd3ff")
const AQUA := Color("#8ff8e2")


static func paint(canvas: CanvasItem, kind: StringName, origin: Vector2, destination: Vector2, t: float, packet: int) -> void:
	if t < 0.0 or t >= 1.0:
		return
	match kind:
		&"heat_gain": _rise(canvas, origin, t)
		&"mana_deposit": _rain(canvas, origin, destination, t, packet)


static func _box(c: CanvasItem, p: Vector2, w: int, h: int, ink: Color) -> void:
	c.draw_rect(Rect2(p.round(), Vector2(w, h)), ink)


static func _spark(c: CanvasItem, p: Vector2, rim: Color, ink: Color, flare := false) -> void:
	_box(c, p - Vector2(1, 0), 3, 1, rim)
	_box(c, p - Vector2(0, 1), 1, 3, rim)
	if flare:
		_box(c, p - Vector2(0, 2), 1, 5, ink)
		_box(c, p - Vector2(1, 0), 3, 1, ink)
	_box(c, p, 1, 1, Color.WHITE if flare else ink)


static func _rise(c: CanvasItem, center: Vector2, t: float) -> void:
	for i in 3:
		var u := (t - 0.09 * i) / 0.82
		if u <= 0.0 or u >= 1.0:
			continue
		var side := -1.0 if i == 0 else 1.0
		var x := side * (6.0 if i == 2 else 13.0) + 1.5 * sin(7.0 * u + i)
		var y := lerpf(-4.0, -19.0, u) if i == 2 else lerpf(12.0, -14.0, u)
		var p := center + Vector2(x, y)
		if u > 0.24:
			_spark(c, p + Vector2(-side * 2, 7 + 3 * u), COAL, FIRE)
		if u < 0.10 or u > 0.83:
			_spark(c, p, COAL, GOLD)
			continue
		# Fork the crown while the heavier orange foot pinches off below it.
		var lift := roundi(4 * sin(PI * u))
		var curl := roundi(1.6 * sin(10 * u + i))
		_box(c, p - Vector2(3, 2), 7, 5, COAL)
		_box(c, p - Vector2(2, 3), 5, 7, COAL)
		_box(c, p + Vector2(curl - 1, -3 - lift), 3, lift + 3, COAL)
		_box(c, p - Vector2(2, 1), 5, 3, FIRE)
		_box(c, p - Vector2(1, 2), 3, 5, GOLD)
		_box(c, p + Vector2(curl, -2 - lift), 1, lift + 1, FIRE)
		_box(c, p + Vector2(-side * 2, -3), 1, 3, GOLD)
		_box(c, p, 1, 2, HOT)


static func _rain(c: CanvasItem, origin: Vector2, target: Vector2, t: float, seed_index: int) -> void:
	# Stagger separate grains. Each packet spreads as it leaves the carved edge.
	for i in 25:
		var a := float(i + 31 * seed_index)
		var start := fposmod(a * 0.618034,1.0) * 0.48
		var u := (t - start) / (0.37 + 0.15 * fposmod(a * 0.737,1.0))
		if u < 0.0 or u > 1.0:
			continue
		var drop := u * (0.62 + 0.38*u)
		var x := sin(a * 17.21) * (6.0 + u*9.0) + sin(a+u*6.0)*2.4
		var p := origin.lerp(target,drop) + Vector2(x,lerpf(7.0,cos(a*7.65)*13.0,u))
		if origin.y >= target.y:
			p.y -= 14.0 * sin(PI*u)
		var color: Color = [AQUA, SKY, Color.WHITE, BLUE][i%4]
		_box(c,p+Vector2(0,1),1,1,DEEP)
		_box(c,p,1,1,color)
		if i%4==0:
			_box(c,p-Vector2(0,1),1,1,SKY)
		if i%7==0 and u>0.20 and u<0.58:
			_spark(c,p,BLUE,AQUA,true)


static func birth(c: CanvasItem, center: Vector2, pixels: Image, t: float) -> void:
	# The white carving opens and closes inside the fixed silhouette of Seixo.
	var first := exp(-pow((t - 0.131) / 0.066,2))
	var second := exp(-pow((t - 0.354) / 0.079,2))
	var rest := exp(-pow((t - 0.237) / 0.043,2))
	var beat := first * 0.82 + second - rest * 0.24
	var shade := smoothstep(0.39,0.623,t)
	var split := smoothstep(0.56,0.985,t)
	var spread := smoothstep(0.689,0.964,t)
	var mid := Vector2(15.5,15.5)
	var start := center.round() - Vector2(16,16)
	for y in 32:
		for x in 32:
			var base := pixels.get_pixel(x,y)
			if base.a < 0.1:
				continue
			var q := Vector2(x,y)-mid
			var ink := base
			if beat > 0.006 or beat < -0.006:
				var probe := (mid + q / Vector2(1.0+0.37*beat,1.0+0.174*beat)).round()
				if absf(q.x)<9.1 and absf(q.y)<11.0:
					var part := pixels.get_pixel(int(probe.x),int(probe.y))
					# Keep highlights of the shell in place. Move only the inlay and its keyline.
					if part.g>0.82 or (part.r<0.22 and absf(probe.x-15.5)<7.0 and absf(probe.y-15.5)<10.0):
						ink = part
					elif base.g>0.82 or (base.r<0.22 and absf(q.x)<7.0 and absf(q.y)<10.0):
						ink = part if part.a>0.5 else Color("#905ea9")
			ink = ink.lerp(Color("#261c33") if ink.g < 0.82 else Color("#5b3b76"),shade*0.94)
			var point := start+Vector2(x,y)
			if split>0.0:
				# Ragged, stable groups of pixels separate only after visible gaps form.
				var tile := floorf((x+sin(float(y)*2.13)*0.74)/3.0) + 17.0*floorf((y+sin(float(x)*3.17)*0.69)/3.0)
				var salt := fposmod(sin(tile*27.311)*3314.77,1.0)
				var fleck := fposmod(sin(x*47.1+y*113.2)*9532.7,1.0)
				var life := 0.03 + 0.67*salt + 0.235*fleck + 0.05*absf(q.y)/14.0
				if life <= split:
					continue
				var drift := (q.normalized()*3.2 + Vector2.from_angle(17.1*tile)*2.3)*spread
				point += drift.round()
				ink.a *= smoothstep(0.0,0.10,life-split)
			_box(c,point,1,1,ink)
