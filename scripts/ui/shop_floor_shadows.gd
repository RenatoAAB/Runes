extends RefCounted
## Separate floor/water receivers and object-specific 2.5D projections.
## No source textures are edited; invalid geometry safely disables all shadows.
const FLOOR_COLOR := Color8(50,51,83,255)
const FLOOR_POLYGON := [Vector2(18,92),Vector2(74,74),Vector2(220,74),Vector2(230,49),Vector2(357,49),Vector2(402,61),Vector2(585,83),Vector2(623,118),Vector2(640,274),Vector2(618,295),Vector2(32,295),Vector2(0,269)]
const FOOTPRINTS := [
	Vector4(317,208,96,54), # bowl; never blocks its own blue emitter
	Vector4(106,181,56,7), Vector4(100,230,61,7), # workbenches
	Vector4(495,101,18,6), Vector4(558,131,18,6), # crystal pedestals
	Vector4(526,194,43,22), # round relic altar in perspective
	Vector4(319,108,16,6), Vector4(239,137,16,6), Vector4(402,139,16,6),
	Vector4(241,228,16,6), Vector4(396,229,16,6), Vector4(319,270,16,6)
]
const LENGTHS := [34.0,40.0,44.0,22.0,24.0,14.0,22.0,22.0,22.0,22.0,22.0,22.0]

# Snapshot on the main thread. The worker owns only images and value types,
# never nodes, GPU textures or materials from a board that may already be gone.
var source: Image
var images: Array[Image] = []
var water_index := -1
var water_transform: Transform2D
var silhouettes: Array[Image] = []
var placements: Array[Transform2D] = []
var floor_mask: Image
var water_mask: Image
var foreground_mask: Image

func capture(art: Node2D) -> bool:
	var background := art.get_node_or_null("Background") as Sprite2D
	if not background or not background.texture or not art.has_node("RelicAltar"):
		return false
	source = background.texture.get_image()
	if not source or source.get_size() != Vector2i(640,360):
		return false
	var water := art.get_node_or_null("FountainWater") as AnimatedSprite2D
	if water and water.sprite_frames:
		var frames := water.sprite_frames
		for frame in frames.get_frame_count(water.animation):
			var image := frames.get_frame_texture(water.animation,frame).get_image()
			if not image or image.get_size() != Vector2i(184,131):
				images.clear()
				break
			images.append(image)
		water_transform = art.global_transform.affine_inverse() * water.global_transform
		water_transform = water_transform.translated_local(water.offset - (Vector2(92,65.5) if water.centered else Vector2.ZERO))
	_capture_art(art, art, background, water)
	return true

func _capture_art(node: Node, art: Node2D, background: Sprite2D, water: AnimatedSprite2D) -> void:
	if node == background:
		return
	var texture: Texture2D
	var origin := Vector2.ZERO
	if node is Sprite2D:
		texture = node.texture
		origin = node.get_rect().position
	elif node is AnimatedSprite2D:
		texture = node.sprite_frames.get_frame_texture(node.animation,node.frame)
		origin = node.offset - (texture.get_size()*0.5 if node.centered else Vector2.ZERO)
	if texture:
		var image: Image
		if node == water and not images.is_empty():
			image = images[water.frame]
		else:
			image = texture.get_image()
		if node is Sprite2D and (node.hframes > 1 or node.vframes > 1):
			var size := Vector2i(image.get_width()/node.hframes,image.get_height()/node.vframes)
			image = image.get_region(Rect2i(node.frame_coords*size,size))
		var transform: Transform2D = art.global_transform.affine_inverse()*node.global_transform
		silhouettes.append(image)
		placements.append(transform.translated_local(origin))
		if node == water:
			water_index = silhouettes.size() - 1
	for child in node.get_children():
		_capture_art(child, art, background, water)

func build() -> void:
	source.convert(Image.FORMAT_RGBA8)
	floor_mask = _floor()
	water_mask = _water()
	foreground_mask = _foreground()
	# A single pass removes the same artwork from both receivers. Water
	# excludes itself from the floor only.
	for i in silhouettes.size():
		var image := silhouettes[i]
		var transform := placements[i]
		image.convert(Image.FORMAT_RGBA8)
		var exclude_water := water_mask != null and i != water_index
		for y in image.get_height():
			for x in image.get_width():
				if image.get_pixel(x,y).a > 0.0:
					var point := Vector2i((transform * Vector2(x,y)).round())
					if Rect2i(0,0,640,360).has_point(point):
						floor_mask.set_pixelv(point,Color.TRANSPARENT)
						if exclude_water:
							water_mask.set_pixelv(point,Color.TRANSPARENT)

func _floor() -> Image:
	var mask := Image.create(640,360,false,Image.FORMAT_RGBA8)
	mask.fill(Color.TRANSPARENT)
	var polygon := PackedVector2Array(FLOOR_POLYGON)
	for y in range(49,296):
		for x in 640:
			if source.get_pixel(x,y) == FLOOR_COLOR and Geometry2D.is_point_in_polygon(Vector2(x+0.5,y+0.5),polygon):
				mask.set_pixel(x,y,Color.WHITE)
	return mask

func _water() -> Image:
	if images.is_empty():
		return null
	var first := images[0]
	var mask := Image.create(640,360,false,Image.FORMAT_RGBA8)
	mask.fill(Color.TRANSPARENT)
	# Intersect all frames so shadows stay within the moving water.
	for y in first.get_height():
		for x in first.get_width():
			var opaque := true
			for image in images:
				if image.get_pixel(x,y).a < 1.0:
					opaque = false
					break
			if opaque:
				var point := Vector2i((water_transform * Vector2(x,y)).round())
				if Rect2i(0,0,640,360).has_point(point):
					mask.set_pixelv(point,Color.WHITE)
	return mask

func _foreground() -> Image:
	# Native-pixel silhouettes of the elevated front rail and inventory chest.
	var rail := PackedVector2Array([Vector2(0,260),Vector2(34,283),Vector2(54,283),Vector2(55,293),Vector2(91,293),Vector2(93,284),Vector2(113,284),Vector2(115,293),Vector2(229,293),Vector2(232,284),Vector2(252,284),Vector2(253,293),Vector2(388,293),Vector2(388,360),Vector2(0,360)])
	var chest := PackedVector2Array([Vector2(417,220),Vector2(635,257),Vector2(640,274),Vector2(640,360),Vector2(383,360),Vector2(383,315)])
	var mask := Image.create(640,360,false,Image.FORMAT_RGBA8)
	mask.fill(Color.TRANSPARENT)
	for y in range(220,360):
		for x in 640:
			var point := Vector2(x+0.5,y+0.5)
			if source.get_pixel(x,y) != FLOOR_COLOR and (Geometry2D.is_point_in_polygon(point,rail) or Geometry2D.is_point_in_polygon(point,chest)):
				mask.set_pixel(x,y,Color.WHITE)
	return mask
