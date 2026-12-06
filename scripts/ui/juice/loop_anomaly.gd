extends Node2D

## The three phases overlap: an unstable pocket opens, rune scanlines shear
## inward, and the remaining blue core blinks out. All coordinates are native pixels.
const IMPACT_SECONDS := 0.60
const ORIGINAL_IMPACT_SECONDS := 0.22
const ORIGINAL_DURATION := 1.28
const DURATION := ORIGINAL_DURATION + IMPACT_SECONDS - ORIGINAL_IMPACT_SECONDS
const DEEP := Color("#28223e")
const INDIGO := Color("#473969")
const BLUE := Color("#6a91df")
const ICE := Color("#b9f1ff")
const PINK := Color("#f561ac")
const GREEN := Color("#75e5ae")

var sources: Array[Dictionary] = []
var focus_cell: Vector2i
var age := 0.0
var core_scale := 1.0

func start(entries: Array[Dictionary], participant_count: int) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 6
	core_scale = clampf(sqrt(float(participant_count)/3.0), 0.85, 1.80)
	var centroid := Vector2.ZERO
	for entry in entries:
		centroid += Vector2(entry.center)
	centroid /= entries.size()
	var nearest := INF
	for entry in entries:
		var distance := centroid.distance_squared_to(entry.center)
		if distance < nearest:
			nearest = distance
			position = entry.center
			focus_cell = entry.coord
	for entry in entries:
		sources.append({"coord":entry.coord, "texture":_incandescent_copy(entry.texture),
			"offset":Vector2(entry.center) - position})

func _incandescent_copy(texture: Texture2D) -> Texture2D:
	var image := texture.get_image()
	if image == null:
		return texture
	if image.is_compressed():
		image.decompress()
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var original := image.get_pixel(x,y)
			if original.a > 0:
				var v := original.r*0.30 + original.g*0.56 + original.b*0.14
				var copper := Color(0.24,0.035,0.045).lerp(Color(1,0.40,0.12),smoothstep(0.05,0.52,v))
				var hot := copper.lerp(Color(1,0.95,0.7),smoothstep(0.36,0.78,v))
				image.set_pixel(x,y,Color(original.lerp(hot,0.88),original.a))
	return ImageTexture.create_from_image(image)

func _process(delta: float) -> void:
	age += delta
	if age >= DURATION:
		queue_free()
	else:
		queue_redraw()

func impact_active() -> bool:
	return age + 0.000001 < IMPACT_SECONDS

## Stretch the impact without compressing the established suction and closing.
func visual_phase() -> float:
	var authored_age := minf(age,IMPACT_SECONDS)*ORIGINAL_IMPACT_SECONDS/IMPACT_SECONDS + maxf(0.0,age-IMPACT_SECONDS)
	return clampf(authored_age/ORIGINAL_DURATION,0.0,1.0)

func core_strength() -> float:
	return 1.0-smoothstep(0.73,0.88,visual_phase())

func core_visible() -> bool:
	return core_strength() >= 0.01

func _draw() -> void:
	var t := visual_phase()
	for source in sources:
		_draw_infall(source, t)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * core_scale)
	_draw_core(t)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_infall(source: Dictionary, t: float) -> void:
	var offset: Vector2 = source.offset
	var texture: Texture2D = source.texture
	var dims := texture.get_size()
	var lead := smoothstep(0.12,0.76,t)
	var inward := -offset.normalized()
	var bend := inward.orthogonal() * sin(PI * lead) * minf(offset.length()*0.18,11)
	var center := offset * (1.0 - lead) + bend
	# Mana threads flow ahead of the displaced sprite toward the same location.
	for i in range(5):
		var p := fposmod(t*2.9+i*0.19,1.0)
		var piece := center * (1.0 - p) + inward.orthogonal()*sin(PI*p)*(i-2)*1.6
		var alpha := sin(PI*p) * sin(PI*smoothstep(0.04,0.81,t))
		if alpha > 0.01:
			var color := ICE if i%3 else PINK
			draw_line((piece-inward*2).round(), (piece+inward*2).round(),Color(color,alpha*0.90),1.0)
	# A few bands arrive ahead of the others, stretching the authored silhouette
	# into a legible flowing ribbon before the center consumes the last pixels.
	for y in range(0,int(dims.y),2):
		var band := y >> 1
		var stagger := 0.055*sin(band*0.75+offset.x*0.03)
		var local := smoothstep(0.13+stagger,0.77+stagger,t)
		if local >= 0.995:
			continue
		var wave := sin(t*15+band*0.58) * sin(local*PI)
		var path := offset*(1.0-local) + bend
		path += inward.orthogonal()*wave*2.8
		var squash := 1.0 - local*0.96
		var width := maxf(1.0,roundf(dims.x*squash*(1.0+0.32*sin(local*PI))))
		var vertical := (y - dims.y*0.5) * squash
		var x_slip := roundf(wave * (2.0+3.0*local))
		var top := (path + Vector2(-width*0.5+x_slip,vertical)).round()
		var dest := Rect2(top, Vector2(width,maxf(1.0,ceilf(2.0*squash))))
		var shade := Color.WHITE.lerp(ICE, local*0.46)
		draw_texture_rect_region(texture, dest, Rect2(0,y,dims.x,minf(2,dims.y-y)),shade)

func _draw_core(t: float) -> void:
	# The first inverted frame already shows the full opening at this cycle's scale.
	if not core_visible():
		return
	var strength := core_strength()
	var beat := floori(age*16.0)
	var drift := floori(age*8.0)
	var rx := (15.0 + sin(beat * 1.61)*1.6) * strength
	var ry := (13.5 + sin(beat * 2.17)*1.1) * strength
	for y in range(-ceili(ry),ceili(ry)+1):
		var v := float(y)/maxf(ry,0.2)
		var width := roundi(rx*sqrt(maxf(0.0,1.0-v*v)))
		if width < 1:
			continue
		var row := floori(float(y)/3.0)
		var shear := roundi((2.2*sin(row*2.3+drift*0.90)+1.3*cos(row*0.7+drift*1.33))*strength)
		var ridge := BLUE if posmod(row+beat,5) != 1 else GREEN
		if posmod(row-beat,7) == 2:
			ridge = PINK
		draw_rect(Rect2(shear-width-1,y,width*2+3,1),INDIGO)
		draw_rect(Rect2(shear-width,y,width*2+1,1),ridge)
		var inside := maxi(0,width-2-int(absf(v)*1.5))
		if inside > 0:
			draw_rect(Rect2(shear-inside,y,inside*2+1,1),DEEP)
		# Bright broken bands curl around the dark interior. Their offsets jump
		# in 3-pixel rows, echoing the game's horizontal mana-anomaly glitches.
		var ridge_x := shear + roundi(sin(v*3.6 + t*7.0)*inside*0.72)
		if absf(v) < 0.78:
			draw_rect(Rect2(ridge_x,y,1+int(absf(v)<0.43),1),INDIGO.lerp(ridge,0.58))
		# Three pigmented folds occupy different depths of the opening.
		# Their lengths breathe independently while the dark middle stays visible.
		var stripe_color := Color.TRANSPARENT
		var side := -1
		var reach := 0.0
		if v > -0.66 and v < -0.41:
			stripe_color = PINK
			reach = 0.80
		elif v > -0.07 and v < 0.16:
			stripe_color = GREEN
			reach = 0.91
			side = 1
		elif v > 0.43 and v < 0.64:
			stripe_color = BLUE.lerp(PINK,0.45)
			reach = 0.75
		if reach > 0.0 and inside > 1:
			var ribbon := maxi(1,roundi(inside*reach*(0.89+0.16*sin(drift*0.79+row))))
			var shift := roundi(sin(v*4.4+drift*0.31)*2.0*strength)
			var start := shear + shift + (inside-ribbon if side > 0 else -inside)
			draw_rect(Rect2(start,y,ribbon,1),stripe_color)
			draw_rect(Rect2(start+(ribbon-2 if side < 0 else 0),y,mini(ribbon,2),1),stripe_color.lerp(ICE,0.54))
		if posmod(row + beat,6) == 0:
			draw_rect(Rect2(shear-width-1,y,mini(width,4),1),ICE)
	var core_span := ceili(3.0*strength)
	draw_rect(Rect2(-core_span,0,2*core_span,1),Color(ICE,0.85))
