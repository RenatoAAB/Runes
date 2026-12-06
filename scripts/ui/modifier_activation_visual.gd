extends Node2D
## Approved modifier activation presentation. Gameplay never waits on ordinary pulses.
## Never owns gameplay, transforms the host or captures pointer input.
var key := "igniter"
var energy := 1.0
var duration := 0.72
var elapsed := 0.0
var active := false
var played := 0
var manual := false
var lights_enabled := true
var particles_enabled := true
const WARM := Color("ffae45")
const HOT := Color("fff0a2")
const COOL := Color("69e8dc")
const WHITE := Color("e6fff4")
signal playback_ended(reason: String)
const PRESERVED=["accumulator","charger","conector","igniter","purifier","resonator"]
var overlay:Sprite2D
var original_overlay:Texture2D
var sheet:Texture2D
var atlas:AtlasTexture
var frames:=16
var elemental_variant:="fire"

func _process(delta:float) -> void:
	if not manual:advance(delta)

func pulse(t:float,start:float=0.0,width:float=0.5)->float:
	return maxf(0.0,sin(clampf((t-start)/width,0.0,1.0)*PI))

func lamp(p:Vector2,c:Color,a:float)->void:
	if not lights_enabled or a<=0.0:return
	draw_rect(Rect2(p.round()-Vector2(3,3),Vector2(7,7)),Color(c,a*0.15*energy))
	draw_rect(Rect2(p.round()-Vector2.ONE,Vector2(3,3)),Color(c,a*0.65))
	draw_rect(Rect2(p.round(),Vector2.ONE),Color(WHITE,a))

func dot(p:Vector2,c:Color,a:float=1.0)->void:
	if particles_enabled and a>0.0:draw_rect(Rect2(p.round(),Vector2.ONE),Color(c,a))

func streak(a:Vector2,b:Vector2,c:Color,alpha:float)->void:
	if particles_enabled and alpha>0.0:draw_line(a.round(),b.round(),Color(c,alpha),1.0,false)

func jet(o:Vector2,v:Vector2,t:float,c:Color,start:float=0.08)->void:
	var q:=clampf((t-start)/0.62,0.0,1.0)
	if q<=0.0 or q>=1.0:return
	var p:=o+v*q*energy+Vector2(0,3*q*q)
	streak(p-v.normalized()*2.0,p,c,1.0-q);dot(p,HOT,1.0-q*0.7)

func bind_overlay(target:Sprite2D,texture:Texture2D=null,frame_count:int=16)->void:
	overlay=target;original_overlay=target.texture;sheet=texture;frames=frame_count
	if sheet:
		atlas=AtlasTexture.new();atlas.atlas=sheet;atlas.region=Rect2(0,0,40,40)

func _sync_overlay()->void:
	if not is_instance_valid(overlay) or not sheet:return
	if active:
		var index:=mini(frames-1,int(elapsed/duration*frames))
		atlas.region=Rect2(index*40,0,40,40);overlay.texture=atlas
	else:overlay.texture=original_overlay

func beam(a:Vector2,b:Vector2,c:Color,alpha:float)->void:
	if not lights_enabled or alpha<=0.0:return
	draw_line(a.round(),b.round(),Color(c,alpha*0.12),3,false)
	draw_line(a.round(),b.round(),Color(c,alpha*0.85),1,false)

func play() -> void:
	elapsed=0.0;active=true;played+=1;_sync_overlay();queue_redraw()
func cancel() -> void:
	active=false;elapsed=0.0;_sync_overlay();queue_redraw();playback_ended.emit("cancelled")
func advance(delta: float) -> void:
	if not active:return
	elapsed+=maxf(delta,0.0)
	if elapsed>=duration:active=false
	_sync_overlay();queue_redraw()
	if not active:playback_ended.emit("completed")
func _exit_tree() -> void:
	if is_instance_valid(overlay) and original_overlay:overlay.texture=original_overlay
	playback_ended.emit("removed")

func _draw_runtime()->void:
	if not active:return
	var t:=elapsed/duration
	match key:
		"accumulator":
			for n in 7:lamp(Vector2(-18,14-n*3),COOL,pulse(t,n*0.045,0.32))
			for n in 4:jet(Vector2(-18,-12),Vector2(-10,-8+n*4),t,WARM,0.32+n*0.03)
		"catalyzer":
			for n in 5:
				var p:=Vector2(-10+n*7,-18)
				lamp(p,WARM,pulse(t,n*0.055,0.35));jet(p,Vector2((n-2)*3,-11),t,HOT,0.16+n*0.055)
		"charger":
			for n in 9:lamp(Vector2(-7+n*2,-18),HOT,pulse(t,n*0.025,0.38))
			lamp(Vector2(-18,9),COOL,pulse(t,0.0,0.35))
			for n in 3:
				var a:=pulse(t,0.18+n*0.12,0.18)
				streak(Vector2(-10,-19),Vector2(-5,-23-n),COOL,a);streak(Vector2(-5,-23-n),Vector2(1,-19),HOT,a)
				streak(Vector2(4,-19),Vector2(10,-24+n),COOL,a)
		"condenser":
			for n in 7:lamp(Vector2(17,-14+n*4),COOL,pulse(t,n*0.055,0.30))
			for n in 5:jet(Vector2(16,17),Vector2(5+n*2,-10-n*2),t,COOL,0.32+n*0.035)
		"conector":
			for side in [-1,1]:
				for n in 5:
					lamp(Vector2(side*18,-8+n*4),WARM,pulse(t,n*0.045,0.3))
					jet(Vector2(side*20,-8+n*4),Vector2(side*(9+n%2*5),0),t,WARM,0.18+n*0.04)
			lamp(Vector2(0,-18),COOL,pulse(t,0.38,0.30));lamp(Vector2(0,18),COOL,pulse(t,0.46,0.30))
		"dispenser":
			for n in 10:
				var a:=TAU*n/10.0
				lamp(Vector2(cos(a),sin(a))*11.0,WARM,pulse(t,n*0.025,0.3))
			for n in 7:jet(Vector2(-8+n*2,-10),Vector2((n-3)*4,-15-absf(n-3)*2),t,HOT,0.24+n*0.025)
		"enhancer":
			for side in [-1,1]:
				for repeat in 2:
					var a:=pulse(t,0.08+repeat*0.3,0.27)
					lamp(Vector2(side*18,4),WARM,a)
					for n in 3:jet(Vector2(side*19,3+n*2),Vector2(side*(8+repeat*3),-6+n*5),t,HOT,0.10+repeat*0.3+n*0.02)
		"igniter":
			for n in 3:
				var o:=Vector2(-18,-17+n*17)
				lamp(o,WARM,pulse(t,n*0.05,0.5))
				for j in 4:jet(o,Vector2(-5-j*2,-7-j*2),t,Color("ff683b"),n*0.05+j*0.045)
			for n in 4:
				var o:=Vector2(-2+n*4,18);var a:=pulse(t,0.15+n*0.06,0.48)
				lamp(o,WARM,a)
				if particles_enabled:
					draw_rect(Rect2(o+Vector2(0,-a*7.0*energy),Vector2(2,maxf(1,a*7))),Color("ff683b",a))
					streak(o,o+Vector2(0,-a*4.0*energy),HOT,a)
		"pressurizer":
			for n in 7:
				lamp(Vector2(-18,-7+n*2),WARM,pulse(t,n*0.025,0.32))
				jet(Vector2(-20,-7+n*2),Vector2(-15-n%2*4,-2),t,WHITE,0.14+n*0.025)
			for n in 4:jet(Vector2(17,15),Vector2(12,-9+n*4),t,COOL,0.42+n*0.025)
		"purifier":
			for n in 9:lamp(Vector2(-12+n*3,-18),WHITE,pulse(t,n*0.035,0.27))
			for n in 7:lamp(Vector2(18,-11+n*4),COOL,pulse(t,0.24+n*0.035,0.27))
			for n in 5:jet(Vector2(17,-17),Vector2(-4+n*3,-13-n%2*3),t,WHITE,0.32+n*0.045)
		"refractor":
			lamp(Vector2(-18,-11),WHITE,pulse(t,0.0,0.3))
			streak(Vector2(-19,-11),Vector2(-19,15),WARM,pulse(t,0.1,0.35))
			for n in 5:
				var c:Color=[COOL,Color("a585ff"),Color("ff8cd5"),HOT,COOL][n]
				var p:=Vector2(-12+n*6,18);lamp(p,c,pulse(t,0.20+n*0.025,0.4));jet(p,Vector2((n-2)*4,10+absf(n-2)*2),t,c,0.26+n*0.025)
		"resonator":
			for n in 4:
				var p:Vector2=[Vector2(-17,-17),Vector2(17,-17),Vector2(17,17),Vector2(-17,17)][n]
				for repeat in 2:
					var a:=pulse(t,n*0.06+repeat*0.27,0.23);lamp(p,COOL,a)
					var o:=p*1.12;streak(o,o+Vector2(signf(p.x)*a*7,0),COOL,a);streak(o,o+Vector2(0,signf(p.y)*a*7),COOL,a)
		"stabilizer":
			for n in 4:
				var p:Vector2=[Vector2(-17,-17),Vector2(17,17),Vector2(17,-17),Vector2(-17,17)][n]
				lamp(p,HOT,pulse(t,(n/2)*0.20,0.48))
				jet(p,Vector2(signf(p.x)*7,signf(p.y)*6),t,WARM,0.16+(n/2)*0.2)
		"transmuter":
			for n in 7:
				var c:Color=[WARM,COOL,Color("838dff"),WARM,WHITE,Color("ff84c2"),HOT][n]
				var p:=Vector2(-16+n*5,-18);lamp(p,c,pulse(t,n*0.055,0.28));jet(p,Vector2(1,-6),t,c,0.1+n*0.055)
			for n in 5:lamp(Vector2(18,-4+n*4),COOL,pulse(t,0.4+n*0.04,0.27))

func _draw_equipment()->void:
	if not active:return
	var t:=elapsed/duration
	if key=="refractor":
		var a:=pulse(t,0.05,0.86)
		beam(Vector2(-18,-11),Vector2(-18,15),WHITE,a)
		for n in 5:
			var p:=Vector2(-12+n*6,18)
			var c:Color=[COOL,Color("a585ff"),Color("ff8cd5"),HOT,COOL][n]
			beam(Vector2(-18,15),p,c,pulse(t,0.08+n*0.025,0.76))
			beam(p,p+Vector2((n-2)*5,11),c,pulse(t,0.13+n*0.025,0.68))
	elif key=="dispenser":
		var a:=pulse(t,0.0,0.92)
		lamp(Vector2(-18,0),HOT,a);lamp(Vector2(17,0),HOT,a)
		for side in [-1,1]:
			beam(Vector2(side*18,0),Vector2(side*13,0),WARM,a)
		for n in 16:
			var angle:=TAU*n/16.0;var next:=angle+TAU/16.0
			var phase:=fposmod(n/16.0-t*1.45,1.0)
			var strength:=a*(1.0 if phase<0.24 else 0.18)
			beam(Vector2(-1,0)+Vector2(cos(angle),sin(angle))*12.5,Vector2(-1,0)+Vector2(cos(next),sin(next))*12.5,WARM,strength)
	elif key=="transmuter":
		var colors:={"fire":Color("F9C22B"),"water":Color("8FD3FF"),"earth":Color("FBB954"),"air":Color.WHITE,"spirit":Color("EAADED")}
		var indices:={"fire":0,"water":1,"earth":2,"air":3,"spirit":4}
		var c:Color=colors[elemental_variant];var origin:=Vector2(-17+int(indices[elemental_variant])*8,-18)
		var q:=clampf((t-0.20)/0.25,0.0,1.0);var a:=pulse(t,0.18,0.66)
		if q>0.0:
			var raised:=Vector2(origin.x,-22);var elbow:=Vector2(18,-22)
			beam(origin,origin.lerp(raised,minf(1.0,q*5.0)),c,a)
			if q>0.20:beam(raised,raised.lerp(elbow,minf(1.0,(q-0.20)/0.45)),c,a)
			if q>0.65:beam(elbow,elbow.lerp(Vector2(18,-6),(q-0.65)/0.35),c,a)
	# Remaining six are authored Aseprite overlays; no R01 spark layer persists.

func _draw_enhancer() -> void:
	var t:=elapsed/duration
	var index:=mini(15,int(t*16));var offset:float=[0,0,1,1,2,2,2,1,2,2,1,1,0,0,0,0][index]
	var a:=maxf(pulse(t,0.05,0.48),pulse(t,0.43,0.50))
	for p in [Vector2(-18+offset,4),Vector2(-18+offset,7),Vector2(17-offset,4),Vector2(17-offset,7)]:lamp(p,Color("EAADED"),a)

func _draw_refractor()->void:
	if not active:return
	var t:=elapsed/duration
	var a:=pulse(t,0.05,0.86)
	# All endpoint coordinates correspond to existing equipment or frame pixels.
	# Native source (2,9), left prism (4,33); local origin is (20,20).
	var source:=Vector2(-18,-11);var left_prism:=Vector2(-16,13)
	beam(source,left_prism,WHITE,a)
	for n in 5:
		var prism:=Vector2([9,15,21,27,34][n]-20,16)
		var receiver:=Vector2(18,7+n*2) # Existing right frame: pixel x38, y27..35.
		var c:Color=[COOL,Color("a585ff"),Color("ff8cd5"),HOT,COOL][n]
		var level:=pulse(t,0.13+n*0.025,0.68)
		beam(left_prism,prism,c,pulse(t,0.08+n*0.025,0.76))
		beam(prism,receiver,c,level)
		arrival(receiver,c,level)

func arrival(p:Vector2,c:Color,alpha:float)->void:
	if not lights_enabled or alpha<=0.0:return
	# A compact contact glow sits ON the existing frame, never a floating dot.
	draw_rect(Rect2(p-Vector2.ONE,Vector2(3,3)),Color(c,alpha*0.24))
	draw_rect(Rect2(p,Vector2.ONE),Color(c.lightened(0.35),alpha))

func _draw() -> void:
	if not active:return
	if key in PRESERVED:_draw_runtime()
	elif key=="enhancer":_draw_enhancer()
	elif key=="refractor":_draw_refractor()
	else:_draw_equipment()
