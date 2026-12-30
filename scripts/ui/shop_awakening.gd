extends Node2D
## First ignition and the one-time transfer of light from the wall lamp.
## Positions are in the native 640 × 360 room. All animation time is supplied
## by reconstruction so pausing or skipping cannot leave a timer running.

const LENS := Vector2(613, 205)
const CRYSTALS := [Vector2(495, 62), Vector2(558, 92)]
const DELAYS := [0, 18, 21, 31]
const CENTERS := [Vector2i(105,111), Vector2i(71,102), Vector2i(134,98), Vector2i(122,53)]
const MAIN := [1,1,2,1,2,3,5,4,3,3,2,2,3,5,8,11,10,13,12,8,10,13,12,11,9,7,10,8,6,8,9,6,7,5,6,5]
const SECONDARY := [1,1,2,1,2,3,5,4,6,7,5,7,10,9,8,10,12,8,7,11,9,7,9,8,6,7,8,6,8,7,6,5,7,5]
const HEAT := [Color("#b33831"),Color("#ea4f36"),Color("#fb6b1d"),Color("#f79617"),Color("#f9c22b"),Color("#fbff86")]
const FIRE_BOUNDS := [Rect2i(99,95,17,18),Rect2i(69,83,4,22),Rect2i(132,75,5,26),Rect2i(115,35,14,21)]
const GLASS := Rect2(606,181,34,46)

var _room: Node
var _light
var _orbits
var _cold: Texture2D
var _mask: Image
var _flare: Texture2D
var _extinct: Texture2D
var _strength: float
var _shadow: float
var _fire_progress := -1.0
var _progress := -1.0
var _age := -1
var _halo: Texture2D
var _glow: Node2D
var _halos: Array = []

func setup(art: Node, _shop: Node, textures: Dictionary) -> void:
	_room = art
	_light = art.get_node("RoomLighting")
	_orbits = art.get_node_or_null("RelicCrystalOrbits")
	_strength = _light.idle_strength
	_shadow = _light.shadow_strength
	_cold = textures.cold
	_mask = _cold.get_image()
	_flare = textures.flare
	_extinct = textures.extinct
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_glow = Node2D.new()
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = blend
	add_child(_glow)
	_glow.draw.connect(_draw_halos)
	var img := Image.create(69,69,false,Image.FORMAT_RGBA8)
	for y in 69:
		for x in 69:
			var n := clampi(11-ceili(Vector2(x-34,y-34).length()*10/34.0),0,10)
			img.set_pixel(x,y,Color(1,1,1,0.006*n*(n+1)))
	_halo = ImageTexture.create_from_image(img)

func apply_seal(progress: float) -> void:
	_progress = clampf(progress,-1,1)
	if not _orbits:
		_orbits = _room.get_node_or_null("RelicCrystalOrbits")
	if _orbits:
		# The altar still owns orbit visibility, including capture and release.
		_orbits.modulate.a = 1.0 if _progress >= 0.90 else 0.0
	queue_redraw()

func apply_fire(progress: float) -> void:
	_fire_progress = clampf(progress,-1,1)
	# 20 authored samples per second. 45 frames of reconstruction before ignition.
	_age = roundi(_fire_progress*116)-45
	var ambient := smoothstep(5.0,47.0,float(_age))
	var tubes := smoothstep(11.0,37.0,float(_age))
	_light.furnace_enabled = ambient > 0
	_light.fire_enabled = _age >= 18
	_light.tubes_enabled = tubes > 0
	_light.shadows_enabled = ambient > 0
	_light.idle_strength = _strength*ambient
	_light.shadow_strength = _shadow*ambient
	_light.tubes.modulate.a = tubes
	_light.fire.modulate.a = smoothstep(18.0,30.0,float(_age))
	_light._update_light()
	_light._update_tubes(0.0)
	queue_redraw()

func _draw() -> void:
	_halos.clear()
	if _progress >= 0 and _progress < 0.90:
		_lamp()
		if _orbits:
			_flights()
	elif _progress >= 0.90:
		draw_texture_rect_region(_extinct,GLASS,GLASS)
	if _fire_progress >= 0.355 and _age < 70:
		_ignite()
	if _glow:
		_glow.queue_redraw()

func _light_at(p: Vector2, r: float, gain: float, tint: Color, aspect := 1.0) -> void:
	if gain <= 0.0:
		return
	var offset := Vector2(roundf(r*aspect),r)
	tint.a = gain
	_halos.append([Rect2(p.round()-offset,2.0*offset+Vector2.ONE),tint])

func _draw_halos() -> void:
	for entry in _halos:
		_glow.draw_texture_rect(_halo,entry[0],false,entry[1])

func _lamp() -> void:
	var off := smoothstep(0.535,0.637,_progress)
	var energy := smoothstep(0.10,0.30,_progress)*(1-off)*(0.93+0.07*sin(_progress*42.0))
	draw_texture_rect_region(_flare,GLASS,GLASS,Color(1,1,1,minf(1,1.28*energy)))
	draw_texture_rect_region(_extinct,GLASS,GLASS,Color(1,1,1,off))
	_light_at(Vector2(614,203),34,0.52*energy,Color("#368eed"),1.11)
	_light_at(Vector2(613,206),16,0.90*energy,Color("#58c6fc"))
	_light_at(Vector2(613,206),8,0.54*energy,Color("#8ff8e2"))
	_light_at(LENS,7,smoothstep(0.38,1.0,energy),Color.WHITE)

func _flights() -> void:
	for j in 2:
		# Follow the production B1 orbit at its own clock for a seamless handoff.
		var angle: float = _orbits.phase_angle(floorf(_orbits.clock/0.04),j)
		for m in 6:
			var start := 0.304+0.021*(2*m+j)
			var s := clampf((_progress-start)/(0.364-0.039*j),0,1)
			if s <= 0.0:
				continue
			var dest: Vector3 = _orbits.flight(angle,m,j)
			var target: Vector2 = CRYSTALS[j]+Vector2(dest.x,dest.y)
			var p := _path(j,m,s,target).round()
			var depth := 0.75 if s < 0.8 else dest.z
			if depth < 0 and _orbits.behind(Vector2i(p-CRYSTALS[j])+Vector2i(52,52)):
				continue
			var pulse := sin(6*angle+2.48*m)
			var gain := minf(1,0.65+7*s)
			var v := (0.99+0.10*pulse)*(0.78+0.22*depth)*gain
			_light_at(p,9 if s < 1 else 6,v*0.59,Color("#4098ef"))
			if p.y < 53 and p.x > 460 and p.x < 525:
				_light_at(Vector2(p.x,maxf(28,minf(p.y-4,29+0.303*(p.x-461)))),11,0.22*v,Color("#4d9be6"),1.45)
			if p.y < 112 and p.x > 578:
				_light_at(p+Vector2(3,0),11,0.2*v,Color("#4d9be6"))
			if s >= 0.75:
				_light_at(p+Vector2(0,4),12,v*0.11,Color("#399eff"))
			var ink := Color("#8ff8e2") if m%2 == 0 else Color("#8fd3ff")
			if depth < 0:
				ink = Color("#4d9be6")
			elif depth > 0.45 and m%3 == 0:
				ink = Color.WHITE
			ink.a = gain
			draw_rect(Rect2(p,Vector2(2 if m%3 == 0 and depth > 0.04 else 1,1)),ink)
			if s < 0.8 and pulse > 0.1:
				draw_rect(Rect2(p+Vector2.UP,Vector2.ONE),Color("#8fd3ff"))

func _path(j: int, m: int, s: float, target: Vector2) -> Vector2:
	var phase := m*2.39996+j*1.814
	var fan := (m-2.5)/2.5
	var eased := 1.0-pow(1.0-s,1.55)
	var bell := 4*eased*(1.0-eased)
	var sweep := smoothstep(0.08,0.77,s)
	var bend := sin(TAU*s*0.98+0.24*fan)
	var curl := 1.0-smoothstep(0.15,0.89,s)
	var x := curl*(-27 if j else 5)+17*bend+fan*5+sin(s*8+phase)*1.75
	var y := 7*cos(s*5+phase)*s+6*bend-4+(-1 if j else 12)*(1-sweep)
	return LENS.lerp(target,eased)+bell*Vector2(x,y)

func _ignite() -> void:
	# Each aperture is heated independently. The real animated sheet stays
	# underneath and gradually takes over from the first hand-shaped flames.
	var areas := [Rect2(80,65,46,64),Rect2(62,65,18,64),Rect2(126,65,34,64),Rect2(8,10,152,55)]
	for chamber in 4:
		var age: int = _age-DELAYS[chamber]
		var heat := smoothstep(0.0,26.0 if chamber == 0 else 17.0,float(age))
		heat = clampf(heat+0.036*sin(age*1.12)*sin(PI*heat),0,1)
		draw_texture_rect_region(_cold,areas[chamber],areas[chamber],Color(1,1,1,1-heat))
	var tubes := Rect2(8,65,54,64)
	draw_texture_rect_region(_cold,tubes,tubes,Color(1,1,1,1-smoothstep(11,37,float(_age))))
	for j in 4:
		_first_flame(j,_age-DELAYS[j])

func _tongue(ch: int, origin: Vector2i, height: int, width: float, age: int, bend: float, alpha: float, seed_value: float) -> void:
	if height < 1 or alpha <= 0.0:
		return
	var limit: Rect2i = FIRE_BOUNDS[ch]
	for j in height:
		var v := float(j)/height
		var radius := roundi(width*pow(1.0-v,0.70)*(0.92+0.1*sin(age*0.6-j*0.6+seed_value)))
		var drift := sin(age*0.60-j*0.56+seed_value)*0.78+0.3*cos(age*0.83-j*0.28)
		var cx := roundi(origin.x+bend*v*v+drift*(0.2+1.6*v))
		for x in range(cx-radius,cx+radius+1):
			var p := Vector2i(x,origin.y-j)
			if not limit.has_point(p) or _mask.get_pixelv(p).a == 0.0:
				continue
			var d := absf(x-cx)/(radius+0.64)
			var t := 0.22+(1.0-v)*0.84-d*0.52+0.09*sin(0.7*age-j*0.55+seed_value)
			var ink: Color = HEAT[clampi(floori(t*6),1,5)]
			ink.a = alpha
			draw_rect(Rect2(Vector2(p),Vector2.ONE),ink)

func _spark(origin: Vector2, u: float, phase: float, rise: float) -> void:
	if u <= 0 or u >= 1:
		return
	var p := origin+Vector2(sin(u*5+phase)*2+cos(phase)*u*6,-(1-pow(1-u,1.7))*rise)
	draw_rect(Rect2(p.round(),Vector2(1,2 if u < 0.28 else 1)),HEAT[5 if u < 0.27 else (4 if u < 0.74 else 2)])

func _first_flame(j: int, age: int) -> void:
	if age < 0 or age > 39:
		return
	var origin: Vector2i = CENTERS[j]
	var p := Vector2(origin)
	var main := j == 0
	var side := j == 1 or j == 2
	var h: int = MAIN[mini(age,MAIN.size()-1)] if main else maxi(1,roundi((0.78 if side else 0.94)*SECONDARY[mini(age+2,SECONDARY.size()-1)]))
	var fade := 1.0-smoothstep(23 if main else 14,35 if main else 26,float(age))
	var intensity := minf(h/9.0,1.0)
	var glow := (0.25+0.56*intensity)*(1.0-smoothstep(21,38,float(age)))
	_light_at(p-Vector2(0,roundf(h*0.32)),11+roundi(h*0.7) if main else (8 if side else 12),glow,HEAT[2])
	if main:
		_light_at(p-Vector2(0,3),33,0.42*intensity*fade,Color("#f57d4a"),1.35)
		if age < 4:
			draw_rect(Rect2(p+Vector2.LEFT,Vector2(3,1)),HEAT[2])
			draw_rect(Rect2(p+Vector2.UP,Vector2.ONE),HEAT[2 if age == 1 else 5])
			return
	var wiggle := 1.75*sin(age*0.47+j)+0.7*cos(age*0.21)
	var width := 1.0 if side else (minf(4,0.45+h*0.31) if main else minf(3,0.52+h*0.27))
	if main and age >= 6:
		var alt := roundi(h*0.52+sin(age*0.82)*1.5)
		_tongue(j,origin+Vector2i(-4,1),alt,1.6,age,-1.8,fade,2.2)
		if age >= 8:
			_tongue(j,origin+Vector2i(5,-2),maxi(2,h-alt+1),1.55,age,2.4,fade,4.6)
	_tongue(j,origin,h,width,age,wiggle,fade,j*0.79)
	if main:
		for m in 4:
			_spark(p-Vector2(0,3),(age-6-m*2)/13.0,m*2.39,10+m*1.6)
	elif j == 3:
		_spark(p-Vector2(0,2),(age-5)/11.0,2.57,13)
