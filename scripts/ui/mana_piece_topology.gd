class_name ManaPieceTopology
extends RefCounted
## Approved light-brown low-wall topology. One immutable map per actual piece.
static func build(g: ManaPieceVisual) -> Dictionary:
	var joint_records: Array=[]
	var size:=g.field_size*2
	var im:=Image.create(size.x,size.y,false,Image.FORMAT_RGBA8)
	var src: Image=load("res://sprites/slots/construido.png").get_image()
	var all_cells: Dictionary={}
	for c in g.cells:all_cells[c]=true
	for cell in g.cells:
		var local: Vector2i=(cell-g.origin_cell)*40
		var outside_left:=not all_cells.has(cell+Vector2i.LEFT)
		var outside_right:=not all_cells.has(cell+Vector2i.RIGHT)
		var outside_up:=not all_cells.has(cell+Vector2i.UP)
		var outside_down:=not all_cells.has(cell+Vector2i.DOWN)
		for y in range(40):
			for x in range(40):
				var color:=src.get_pixel(x,y)
				if color.is_equal_approx(Color("c7dcd0")):continue
				# Retain exact original two-pixel rails at every true exterior side.
				var keep: bool=(x<2 and outside_left)or(x>=38 and outside_right)or(y<2 and outside_up)or(y>=38 and outside_down)
				# Corner ornaments belong only to real convex piece corners.
				if x<10 and y<10 and outside_left and outside_up:keep=true
				if x>=30 and y<10 and outside_right and outside_up:keep=true
				if x<10 and y>=30 and outside_left and outside_down:keep=true
				if x>=30 and y>=30 and outside_right and outside_down:keep=true
				# A missing/different diagonal is a concave boundary, not open water.
				if (x<2 or x>=38) and (y<2 or y>=38):
					var diagonal:=Vector2i(-1 if x<2 else 1,-1 if y<2 else 1)
					if not all_cells.has(cell+diagonal):keep=true
				if not keep:
					var ridge: bool=(x==39 and not outside_right)or(y==39 and not outside_down)
					var detail:=0.0
					if (x==39 and not outside_right)or(y==39 and not outside_down):detail=2.0/3.0
					if (x==0 and not outside_left)or(y==0 and not outside_up):detail=1.0/3.0
					# Small3x3 caps only where all four quadrants are this same piece.
					if (x>=38 or x==0)and(y>=38 or y==0):
						var vertex:=cell+Vector2i(1 if x>=38 else 0,1 if y>=38 else 0)
						var complete:=true
						for offset in [Vector2i(-1,-1),Vector2i(0,-1),Vector2i(-1,0),Vector2i.ZERO]:
							if not all_cells.has(vertex+offset):complete=false
						if complete:
							var dx:=x-39 if x>=38 else 1
							var dy:=y-39 if y>=38 else 1
							detail=1.0 if dx==0 and dy==0 else (1.0/3.0 if dx==1 or dy==1 else 2.0/3.0)
					im.set_pixelv(local+Vector2i(x,y),Color(1.0,1.0 if ridge else 0.0,detail,0.0))
	add_joints(im,g,all_cells,joint_records)
	return {"texture":ImageTexture.create_from_image(im),"joints":joint_records}

static func add_joints(im: Image,g: ManaPieceVisual,cells: Dictionary,joint_records: Array) -> void:
	# Collect real small-wall segments at each vertex, never inter-piece boundaries.
	var src: Image=load("res://sprites/slots/construido.png").get_image()
	var vertices: Dictionary={}
	for c in g.cells:
		for neighbor in [Vector2i.RIGHT,Vector2i.DOWN]:
			if not cells.has(c+neighbor):continue
			var start:=c+(Vector2i.RIGHT if neighbor==Vector2i.RIGHT else Vector2i.DOWN)
			var along:=Vector2i.DOWN if neighbor==Vector2i.RIGHT else Vector2i.RIGHT
			for pair in [[start,along],[start+along,-along]]:
				if not vertices.has(pair[0]):vertices[pair[0]]=[]
				vertices[pair[0]].append(pair[1])
	for vertex in vertices:
		var placed:=false
		var directions: Array=vertices[vertex]
		var base: Vector2i=(vertex-g.origin_cell)*40-Vector2i.ONE
		var candidates: Array=[base] if directions.size()==4 else []
		var inward:=Vector2i.ZERO
		for direction in directions:inward+=direction
		if inward!=Vector2i.ZERO:
			for distance in [3,4,5,6]:candidates.append(base+inward*distance)
		for direction in directions:
			for distance in [3,4,5,6]:candidates.append(base+direction*distance)
		for center in candidates:
			var fits:=true
			for dy in range(-1,2):
				for dx in range(-1,2):
					var q: Vector2i=center+Vector2i(dx,dy)
					if q.x<0 or q.y<0 or q.x>=im.get_width() or q.y>=im.get_height():fits=false
					elif not cells.has(g.origin_cell+Vector2i(q.x/40,q.y/40)):fits=false
					elif im.get_pixelv(q).r<0.5 and not src.get_pixel(q.x%40,q.y%40).is_equal_approx(Color("c7dcd0")):fits=false
			if not fits:continue
			# At concave two-segment meetings, the inward cap needs short arms
			# back to BOTH original low ridges, otherwise it floats in the mana.
			if directions.size()==2:
				for direction in directions:
					var target: Vector2i=Vector2i(center.x,base.y+1) if direction.x!=0 else Vector2i(base.x+1,center.y)
					if target.x==center.x:
						for yy in range(mini(center.y,target.y),maxi(center.y,target.y)+1):
							paint_joint_pixel(im,src,Vector2i(center.x-1,yy),0.5)
							paint_joint_pixel(im,src,Vector2i(center.x,yy),1.0)
					else:
						for xx in range(mini(center.x,target.x),maxi(center.x,target.x)+1):
							paint_joint_pixel(im,src,Vector2i(xx,center.y-1),0.5)
							paint_joint_pixel(im,src,Vector2i(xx,center.y),1.0)
			for dy in range(-1,2):
				for dx in range(-1,2):
					var q: Vector2i=center+Vector2i(dx,dy)
					var color:=im.get_pixelv(q)
					color.r=1.0
					color.a=1.0 if dx==0 or dy==0 else 0.5
					im.set_pixelv(q,color)
			joint_records.append({"piece":g.identity,"vertex":[vertex.x,vertex.y],"segments":directions.size(),"center_local":[center.x,center.y],"complete":true})
			placed=true
			break
		if not placed:joint_records.append({"piece":g.identity,"vertex":[vertex.x,vertex.y],"segments":directions.size(),"complete":false})

static func paint_joint_pixel(im: Image,src: Image,q: Vector2i,material: float) -> void:
	if q.x<0 or q.y<0 or q.x>=im.get_width() or q.y>=im.get_height():return
	var color:=im.get_pixelv(q)
	if color.r<0.5 and not src.get_pixel(q.x%40,q.y%40).is_equal_approx(Color("c7dcd0")):return
	color.r=1.0;color.a=material
	im.set_pixelv(q,color)
