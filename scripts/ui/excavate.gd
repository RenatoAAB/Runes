extends Node2D
## The face breaks along irregular seams. Each band is sampled from the locked tile.
## Clearing a band uncovers the actual moving ManaPieceVisual underneath.
const DARK := Color("#45293f")
const SHADE := Color("#cd683d")
const LIP := Color("#fca790")
const LIGHT := Color("#ffffff")
const GLINT := Color("#8ff8e2")
const MID := Vector2(20,20)
var marble: Texture2D
var t := 0.0
var strips: Array[Dictionary]=[]
var chips: Array[Dictionary]=[]
var seams: Array[PackedVector2Array]=[]
var rng:=RandomNumberGenerator.new()

func setup(slot:SlotUI,index:int):
	marble=slot.texture_panel_locked
	rng.seed=997+index*43
	# Shared stepped fault lines partition all forty scanlines without cracks at rest.
	var edges:Array=[]
	for column in 7:
		var edge:=PackedInt32Array()
		var dx:=0
		for y in 40:
			if y%2==0: dx=clampi(dx+rng.randi_range(-1,1),-2,2)
			edge.append(0 if column==0 else (40 if column==6 else roundi(column*6.66)+dx))
		edges.append(edge)
	for column in 6:
		var y:=0
		while y<40:
			var end:=mini(40,y+rng.randi_range(4,9))
			if end>36:end=40
			var pos:=Vector2((column+0.5)*6.66,(y+end)*0.5)
			var d:=pos-MID
			var f:=d.length()/26.0
			var when:float=0.115+f*0.235+rng.randf_range(-0.026,0.025)
			var rows:Array[Rect2]=[]
			for py in range(y,end):
				var x:int=edges[column][py]
				rows.append(Rect2(x,py,edges[column+1][py]-x,1))
			var away:=d.normalized()
			strips.append({"rows":rows,"at":when,"dir":away,"pos":pos})
			if rng.randf()<0.51:
				chips.append({"p":pos.floor(),"dir":away*rng.randf_range(16,47)+Vector2(rng.randf_range(-19,19),-rng.randf_range(26,70)),"at":when,"len":rng.randf_range(0.19,0.32),"w":rng.randi_range(1,3)})
			y=end
	for i in 7:
		var path:=PackedVector2Array()
		var angle:=i*TAU/7.0+rng.randf_range(-0.25,0.25)
		var v:=Vector2.RIGHT.rotated(angle)
		var start:=MID
		var p:=start
		for step in 8:
			p=start+v*float(step)*3.45+v.orthogonal()*rng.randf_range(-1.65,1.65)
			path.append(p.round().clamp(Vector2(1,1),Vector2(38,38)))
		seams.append(path)

func seek(age:float):
	t=age
	queue_redraw()

func _draw():
	if t<0.0:
		draw_texture(marble,Vector2.ZERO)
		return
	# Leave a recessed channel until the bronze rails rise flush with the face.
	_rails()
	for block in strips:
		var age:float=t-block.at
		if age>0.08:continue
		var lift:=clampf(age/0.08,0,1)
		var offset:Vector2=(block.dir*lift*3.0-Vector2(0,3.0*lift)).round()
		var rows:Array=block.rows
		for row:Rect2 in rows:
			var r:=row
			if age>0.0:
				r=r.grow_individual(-floorf(r.size.x*lift*0.46),0,-floorf(r.size.x*lift*0.46),0)
				if absf(row.position.y-block.pos.y)>(1.0-lift)*4.4:continue
			var face:=Rect2(r.position+offset,r.size)
			if age > -0.038:
				draw_rect(Rect2(face.position+Vector2(0,1),face.size+Vector2(0,1)),DARK)
				draw_rect(Rect2(face.position+Vector2(0,1),face.size),SHADE)
			draw_texture_rect_region(marble,face,r)
			if age > -0.047:
				draw_rect(Rect2(face.position,Vector2(1,1)),LIP if age<0 else LIGHT)
	if t<0.24:
		for path in seams:
			for k in range(1,mini(8,1+int(t*64.0))):
				if t>0.12+k*0.016:continue
				draw_line(path[k-1]+Vector2.DOWN,path[k]+Vector2.DOWN,LIGHT,1)
				draw_line(path[k-1],path[k],DARK,1)
	for chip in chips:
		var age:float=t-chip.at
		if age<=0 or age>=chip.len:continue
		var life:float=age/chip.len
		var p:Vector2=(chip.p+chip.dir*age+Vector2(0,220*age*age)).round()
		var w:=maxi(1,ceili(chip.w*(1.0-life)))
		if w>1:draw_rect(Rect2(p+Vector2.DOWN,Vector2(w,1)),DARK)
		draw_rect(Rect2(p,Vector2(w,1)),LIGHT if life<0.45 else SHADE)
		if w>1:draw_rect(Rect2(p+Vector2.RIGHT,Vector2(1,1)),LIP)

func _rails():
	var start:float=0.39
	for side in 4:
		var direction:=Vector2.RIGHT.rotated(side*PI*0.5).round()
		var normal:=Vector2(-direction.y,direction.x)
		for i in 8:
			var delay:=absf(i-3.5)*0.026
			var age:=t-start-delay
			if age>=0.135:continue
			var from:=MID+direction*(i*5.0-20.0)-normal*20
			var thickness:=3-clampi(floori(age/0.034),0,3)
			if thickness>0:
				var area:=Rect2(from,direction*5+normal*thickness).abs()
				draw_rect(area,DARK)
				draw_rect(Rect2(from+normal*(thickness-1),direction*5+normal).abs(),SHADE)
			if age>=-0.106 and age<0.004:
				# Short bronze sections rise inside the cut and snap out to the rim.
				var u:=clampf(1.0+age/0.106,0,1)
				var foot:=from+normal*roundf(2.0+5.0*(1.0-u*u))+direction*roundf((1.0-u)*2.0)
				draw_rect(Rect2(foot+normal,direction*5+normal*2).abs(),DARK)
				draw_rect(Rect2(foot,direction*4+normal*2).abs(),SHADE)
				draw_rect(Rect2(foot,direction*4+normal).abs(),LIP)
				draw_rect(Rect2(foot+direction,direction+normal).abs(),LIGHT)
			if age>=0:
				var head:=from+normal*thickness
				draw_rect(Rect2(head,direction*5+normal).abs(),LIGHT if age<0.074 else LIP)
				if age<0.06:
					draw_rect(Rect2((head+direction*2+normal*3).round(),Vector2(1,1)),GLINT)

