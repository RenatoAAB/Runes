extends RefCounted
## Ink plates for the upper half of a 134 px leaf.
const INK := Color("492716")
const WINE := Color("80314a")
const RUST := Color("9e4539")
const LIGHT := Color("c28263")
const PAPER := Color("fdcbb0")

static func draw(page: Control, art: String) -> void:
	match art:
		"shop": _shop(page)
		"fountain": _fountain(page, Vector2(67, 56), 1.0)
		"pouch","interest": _pouch(page,art=="interest")


static func _stroke(p: Control, xy: Array, ink := INK, fill := Color.TRANSPARENT) -> void:
	var path := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		path.append(Vector2(xy[i], xy[i + 1]))
	if fill.a > 0.0:
		p.draw_colored_polygon(path, fill)
		path.append(path[0])
	p.draw_polyline(path, ink)


static func _shop(p: Control) -> void:
	# Rear wall, inset bookcase, five lamps and vertical seams.
	_stroke(p, [6,62,8,40,16,34,26,31,104,31,117,35,126,42,128,63])
	_stroke(p, [8,55,19,45,44,43,48,39,84,39,94,43,114,45,127,56], LIGHT)
	p.draw_rect(Rect2(56,28,22,10), INK, false)
	for i in 5:
		p.draw_rect(Rect2(59 + i * 4,32,2,2), WINE)
	for x in [84,89,92,96,101]:
		_stroke(p,[x,32,x,37],RUST)
	_stroke(p,[83,33,104,33,104,39,83,39,83,33])
	for x in [14,16,18,46,48,106,109,112]:
		_stroke(p,[x,40,x+2,36],LIGHT)
	# Stepped furnace on the left. Leave the fire in reserve.
	_stroke(p,[18,54,18,44,23,40,23,31,30,31,30,39,37,42,37,54,28,57],INK,PAPER)
	_stroke(p,[18,44,27,46,37,42,37,54,28,57,27,46])
	_stroke(p,[23,40,27,41,30,39,30,31,27,32,23,31],RUST)
	_stroke(p,[30,53,30,48,33,45,35,47,35,52],INK,RUST)
	_stroke(p,[31,52,33,48,34,51],PAPER)
	for y in [45,48,51]:
		_stroke(p,[20,y,25,y+2],LIGHT)
	for y in [59,65]:
		p.draw_rect(Rect2(14,y,24,5),INK,false)
		for x in [21,29]:
			p.draw_line(Vector2(x,y),Vector2(x,y+5),LIGHT)
	# Sealing crystals and altar.
	_stroke(p,[96,55,100,51,113,51,119,56,119,60,114,63,100,63,96,60,96,55])
	_stroke(p,[96,55,101,59,114,59,119,56],RUST)
	for x in [100,114]:
		_stroke(p,[x-2,48,x,43,x+2,47,x,53],WINE,PAPER)
		_stroke(p,[x,46,x,51],LIGHT)
	_stroke(p,[103,55,107,52,111,55,107,57],RUST,PAPER)
	_fountain(p,Vector2(66,57),0.60)
	# Foreground parapet and two rows of four inventory slots.
	_stroke(p,[6,64,14,73,92,73,92,79,14,79,6,72])
	_stroke(p,[7,67,14,76,91,76],LIGHT)
	for x in [15,34,55,76]:
		p.draw_rect(Rect2(x,72,4,8),INK,false)
	_stroke(p,[93,64,127,70,123,84,89,78],INK,PAPER)
	_stroke(p,[91,71,125,77],RUST)
	for i in [1,2,3]:
		_stroke(p,[93+8*i,64+1.5*i,89+8*i,78+1.5*i],RUST)


static func _fountain(p: Control, center: Vector2, scale: float) -> void:
	# Six octagonal sockets around a foreshortened pool. Pen width stays fixed.
	var edge := [Vector2(-39,0),Vector2(-33,-15),Vector2(-19,-21),Vector2(0,-24),
		Vector2(19,-21),Vector2(33,-15),Vector2(39,0),Vector2(33,15),Vector2(19,21),
		Vector2(0,24),Vector2(-19,21),Vector2(-33,15)]
	for layer in [0,1,2]:
		var ring := PackedVector2Array()
		for a in edge:
			var offset: Vector2 = a * (0.86 if layer == 2 else 1.0)
			if layer == 0: offset.y += 3
			ring.append(center + (offset * scale).round())
		p.draw_colored_polygon(ring, LIGHT if layer==0 else PAPER)
		ring.append(ring[0])
		p.draw_polyline(ring, RUST if layer==2 else INK)
	for row in [[24,12,0.18,1.49],[24,12,1.88,2.92],[24,12,3.60,4.36],
		[24,12,4.61,5.78],[15,7,3.02,4.91],[15,7,5.17,6.19],[15,7,0.43,2.36]]:
		var arc := PackedVector2Array()
		for i in 9:
			var theta := lerpf(row[2],row[3],i / 8.0)
			arc.append(center + (Vector2(row[0]*cos(theta),row[1]*sin(theta))*scale).round())
		p.draw_polyline(arc, LIGHT if row[0]==24 else RUST)
	var socket_radius := 8.0 if scale==1.0 else 4.0
	for site in [1,3,5,7,9,11]:
		var point: Vector2 = center + (edge[site] * scale).round()
		var socket := PackedVector2Array()
		for i in 8:
			var delta := Vector2.from_angle(PI*(i+0.5)/4.0) * socket_radius
			delta.y *= 0.80
			socket.append(point + delta.round())
		p.draw_colored_polygon(socket,PAPER)
		socket.append(socket[0])
		p.draw_polyline(socket,INK)
		p.draw_circle(point,socket_radius*0.54,WINE)
		if scale==1.0:
			p.draw_line(point+Vector2(-2,1),point+Vector2(1,-2),PAPER)


static func _pouch(p: Control, interest: bool) -> void:
	# Asymmetric fold of the leather rim and its stitched inner seam.
	_stroke(p,[21,81,23,68,30,61,27,53,31,43,40,38,59,39,82,31,93,29,
		101,33,110,46,114,57,112,63,116,78,104,82,39,83],INK,PAPER)
	_stroke(p,[30,61,33,53,43,49,49,50,59,52,76,45,88,43,101,46,111,53,
		112,62,100,71,85,76,62,78,43,73],INK,INK)
	_stroke(p,[29,55,34,44,40,41,57,42,81,34,93,32,100,36,110,50],RUST)
	_stroke(p,[48,41,51,50,60,41,70,39,86,33,89,44],RUST)
	for x in range(34,101,6):
		var y := roundi(45.0-0.20*(x-52)) if x<90 else roundi(38.0+(x-90)*0.5)
		_stroke(p,[x,y,x+2,y+3],LIGHT)
	if interest:
		# One fixed star for the five Mana earned.
		for star in [Vector2(69,61)]:
			p.draw_rect(Rect2(star-Vector2(4,1),Vector2(9,3)),Color("8ff8e2"))
			p.draw_rect(Rect2(star-Vector2(1,4),Vector2(3,9)),Color("8ff8e2"))
			p.draw_rect(Rect2(star-Vector2.ONE,Vector2(3,3)),PAPER)
	_stroke(p,[24,67,42,76,63,80,85,78,101,73,113,64],WINE)
	for x in range(26,44,4):
		_stroke(p,[x,80,x+4,74+(x-26)*0.25],LIGHT)
	for x in range(99,113,4):
		_stroke(p,[x,79,x+3,76-(x-99)*0.45],LIGHT)
	_stroke(p,[15,81,22,81],LIGHT)
	_stroke(p,[114,80,122,80],LIGHT)
