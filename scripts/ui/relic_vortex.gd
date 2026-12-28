extends Node2D
# É a mesma inscrição da bancada. A posição do encaixe nunca se move.
var book
var center: Vector2
var icon
var light
var target: Vector2
var movement: Tween
var visited := false
var r=-1
var mode="idle"
var lift=0.0
var energy=0.0
var flash=0.0
var phase=0.0
var ratio=0.0
var load_n=0
var last=false
var flight=Vector2.ZERO
var bursts=[]
var spin=0.0
var lit_pixels=[]
var edge=[]
var rise=0.0
const COOL=Color("4d9be6")
const SKY=Color("8fd3ff")
const CY=Color("30e1b9")
const MINT=Color("8ff8e2")
const WHITE=Color.WHITE
const AMBER=Color("f9c22b")
const FIRE=Color("fb6b1d")
const SUN=Color("fbff86")
const SHADE=Color("2e222f")

func _ready():
	set_process(false)
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST


func active() -> bool:
	return r >= 0 and is_instance_valid(icon)

func approach(reader_light, score, item, id: String) -> Tween:
	light = reader_light
	book = score
	icon = item
	r = 1 if id == "relic_inferno" else 0
	center = to_local(icon.get_global_transform() * (icon.size * 0.5)).round()
	target = center
	if id == "relic_boulder":
		target += Vector2(-7, 7)
	elif r == 1:
		target += Vector2(-1, 1)
	light.set_process(false)
	light._flight_duration = 0.0
	light.ink.set_shader_parameter("impact", 0.0)
	light.spell.start_spell()
	set_process(true)
	var start: Vector2 = light.head
	var drift := Vector2(40, 5) if r == 0 else Vector2(-35, 4)
	var c1 := start + (Vector2(-2, -36) if visited else drift)
	var c2 := target + (Vector2(-3, -34) if visited else Vector2(-28, -53))
	movement = create_tween()
	movement.tween_method(_fly.bind(start, c1, c2), 0.0, 1.0, 0.275 if visited else 0.4)
	movement.tween_callback(_capture)
	movement.tween_method(catch_light, 0.0, 1.0, 0.2)
	visited = true
	return movement

func _fly(u: float, start: Vector2, c1: Vector2, c2: Vector2) -> void:
	var point := start.bezier_interpolate(c1, c2, target, u)
	arrival(r, point, u)
	_orb(point, 1.0 - 0.62 * smoothstep(0.82, 1.0, u))

func _orb(point: Vector2, power: float) -> void:
	light._place(point, get_process_delta_time())
	light.ink.set_shader_parameter("strength", power)
	light.ink.set_shader_parameter("breath", (power - 1.0) * 2.5)
	light.orb.visible = power > 0.01

func _capture() -> void:
	_orb(target, 0.0)
	begin(r)

func pulse(index: int, count: int, duration: float, value: int) -> void:
	var lit_frames := roundi(maxi(5, roundi(11.0 / (1.0 + 0.11 * index))) * 0.68)
	book.inscription_rate = maxf(1.0, book._end_time() * 40.0 / lit_frames)
	book.set_value(value)
	light.spell.strike(r == 1, index, count)
	strike(index, count)
	if movement: movement.kill()
	movement = create_tween()
	movement.tween_method(bounce, 0.0, 1.0, duration)

func depart() -> Tween:
	if not active(): return null
	light.spell.release_spell()
	book.inscription_rate = 1.0
	rise = lift
	if movement: movement.kill()
	movement = create_tween()
	movement.tween_method(_leave, 0.0, 1.0, 0.175)
	movement.tween_callback(_resume)
	return movement

func _leave(u: float) -> void:
	_orb(target + Vector2(4, -15) * u, u)
	release_light(u)

func _resume() -> void:
	light._orbit_center = light.head - light._orbit_offset()
	light.set_process(true)
	rest()
	set_process(false)
	queue_redraw()

func reset() -> void:
	if movement: movement.kill()
	if is_instance_valid(book): book.inscription_rate = 1.0
	rest()
	visited = false
	set_process(false)
	queue_redraw()

func _process(dt):
	var frames = dt * 40.0
	spin += (0.155 + 0.152 * energy) * frames
	for j in range(bursts.size()-1,-1,-1):
		var wave = bursts[j]
		wave.age += frames
		if wave.age >= wave.dur: bursts.remove_at(j)
	queue_redraw()

func arrival(k,p,u):
	r=k
	mode="travel"
	phase=u
	flight=p
func begin(k):
	r=k
	icon.self_modulate.a=0.0
	mode="capture"
	lit_pixels.clear()
	edge.clear()
	var img=icon.texture.get_image()
	if img.is_compressed():img.decompress()
	if not img or img.get_size() != Vector2i(32, 32):return
	for x in 32:
		for y in 32:
			var col=img.get_pixel(x,y)
			if col.a<0.5:continue
			var point=Vector2(x-16,y-16)
			if col.g>col.r+0.05 or (col.r>0.34 and col.r<0.45):
				lit_pixels.append([point,col.g>col.r+0.05])
			for off in [Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]:
				if not Rect2i(0,0,32,32).has_point(Vector2i(x,y)+off) or img.get_pixel(x+off.x,y+off.y).a<0.5:
					edge.append(point)
					break
	spin=0.0
	load_n=0
	energy=0.0
	ratio=0.0
	last=false
func catch_light(u):
	phase=u
	energy=0.12+u*0.085
	flash=pow(1.0-u,2.0)*0.45
	lift=sin(PI*0.5*u)*6.0

func strike(i,n):
	mode="hit"
	last=n>=5 and i==n-1
	load_n=i+1
	# O estado de carga depende apenas das batidas já ouvidas.
	ratio=1.0-exp(-0.165*load_n)
	energy=0.21+0.79*ratio
	var impact=center-Vector2(0,roundf(lift))
	bursts.append({"p":impact,"r":r,"age":-1,"dur":16 if last else 8,"end":last,"v":ratio})
func bounce(u):
	phase=u
	flash=pow(1.0-u,3.0)*(0.45+0.4*ratio)
	lift=6+6*ratio+sin(u*PI)*2.0+sin(spin*0.82)*1.25
	if last:
		flash=pow(1.0-u,2.0)
		lift+=5*sin(u*TAU-0.35)*(1-u)
func release_light(u):
	mode="release"
	phase=u

	lift=rise*(1.0-smoothstep(0,1,u))
	flash=0.18*sin(PI*u)
	energy=(0.21+0.79*ratio)*pow(1.0-u,2.0)
func rest():
	if is_instance_valid(icon): icon.self_modulate.a=1.0
	icon = null
	bursts.clear()
	mode="idle"
	r=-1
	lift=0.0
	flash=0.0
	energy=0.0

func dot(p,c,alpha=1.0,w=1,h=1):
	draw_rect(Rect2(p.round(),Vector2(w,h)),Color(c,clampf(alpha,0.0,1.0)))
func glint(p,c,size:int=2,a:float=1.0):
	dot(p-Vector2(size,0),c,a,size*2+1,1)
	dot(p-Vector2(0,size),c,a,1,size*2+1)
	dot(p,WHITE,a)
func disc(p,rad,sy,c,alpha):
	var ry=maxi(1,roundi(rad*sy))
	for y in range(-ry,ry+1):
		var w=roundi(rad*sqrt(1.0-y*y/float(ry*ry)))
		dot(p+Vector2(-w,y),c,alpha,2*w+1)
func shine(p,rad,sy,c,a):
	for j in range(6,0,-1):
		disc(p,rad*j/6.0,sy,c,a*(7.0-j)*0.057)
func ribbon(p,rad,sy,tilt,start,span,c,a):
	var count=ceili(abs(span)*rad*1.45)
	var prev=Vector2.ZERO
	for j in count+1:
		var ang=start+span*j/count
		var q=p+Vector2(cos(ang),sin(ang)*sy).rotated(tilt)*rad
		if j==0 or q.round()!=prev:
			dot(q,c,a*(0.1+0.9*j/count))
			prev=q.round()
	return prev
func aura(p,hub):
	var power=0.24+0.73*energy+0.18*flash
	var lit=MINT if r==0 else SUN
	var ice=SKY if r==0 else AMBER
	var radius=16+7*energy+3*flash
	shine(hub,22+11*energy,0.9,COOL,0.39*power)
	shine(p,radius+3,1.03,CY,0.76*power)
	if r==1:shine(p+Vector2(0,-6),18+4*flash,1.0,FIRE,0.64*power)
	disc(hub+Vector2(0,14),14.0-lift*0.3,0.15,SHADE,0.82)
	# Vórtice de luz no corpo da relíquia.
	for k in 3:
		var theta=spin+k*TAU/3
		var rad=radius+2*k-2
		var sy=0.79
		var tilt=0.25*sin(spin)
		if mode=="capture":rad+=12*(1.0-phase)
		rad+=3*sin(spin*1.6+k)-2*energy
		ribbon(p,rad,sy,tilt,theta,1.3+energy*1.45,ice if k==0 else CY,0.33+power*0.72)

func engraving(p):
	draw_texture(icon.texture,p-Vector2(16,16))
	var eye=p+(target - center)
	var tint=MINT if r==0 else SUN
	var bottom=1.0 if mode=="hit" else 0.58
	for a in lit_pixels:
		var pt=a[0]
		var origin=pt.distance_to((target - center))
		var wave=clampf(1.0-abs(origin-(phase*35.0))/6.0,0,1)
		var f=0.08*energy+0.68*flash+0.41*wave
		f+=0.68*energy*bottom
		var color=MINT if r==0 or pt.y>1 else (SUN if flash>0.25 else AMBER)
		if a[1]:dot(p+pt,WHITE)
		else:dot(p+pt,color,f*minf(1.0,energy*4.0+flash))
	for pt in edge:
		if pt.y<-3 or pt.x<-8:
			dot(p+pt,SKY if r==0 else AMBER,0.55*flash+0.2*energy)
	shine(eye,7+3*flash+3*energy,0.8,CY,energy*0.7+0.27)
	glint(eye,MINT,2+roundi(flash*3+energy),0.65+flash)
	dot(eye+Vector2(1,0),WHITE,0.88)
	for k in 2:
		var ang=spin+k*PI
		ribbon(p,15+5*energy,0.80,0.18,ang,1.05+energy,MINT if k==0 else SKY,0.5+energy*0.4)

func waves():
	for b in bursts:
		var u=clampf(b.age/float(b.dur),0,1)
		var inv=1.0-u
		var p=b.p
		var c=MINT if b.r==0 else SUN
		var rad=12.0+(12+4*b.v)*(1.0-inv*inv)
		for k in 3:
			ribbon(p,rad,0.93,0,k*TAU/3+u*0.6,1.47,c,(0.45+0.46*b.v)*inv)
		if not b.end:continue
		for k in 4:
			for j in 38:
				var t=j/38.0
				var d=Vector2.RIGHT.rotated(k*PI*0.5+t*1.84+u*4)
				var q=p+d*(11+(1-t)*22+u*3)
				dot(q,c if k%2==0 else SKY,sin(PI*t)*inv,1+int(j%7==0),1)
func _draw():
	if mode=="travel":
		shine(flight,15,1,MINT,0.24)
		if phase>0.46:shine(center,20,0.8,CY,(phase-0.46)*0.58)
	elif active():
		var hub=center
		var p=hub-Vector2(0,roundf(lift))
		aura(p,hub)
		engraving(p)
	waves()
