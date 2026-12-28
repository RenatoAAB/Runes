extends Node2D
## One opaque replacement per painted crystal pixel. The rest of the panel,
## its text and every input target remain in their original scene layers.
const Shadow := preload("res://scripts/ui/crystal_shadow.gd")
const Release := preload("res://scripts/ui/crystal_release.gd")
const ReaderLight := preload("res://scripts/ui/reader_light.gd")
const REFLECTIONS := preload("res://sprites/ui/crystal_entity/reflections.png")
const FACETS := preload("res://sprites/ui/crystal_entity/facets.png")
const SIZE := Vector2i(136, 320)
const RETURN_SECONDS := 0.47
# x, y, period and peak time on the artist's native grid.
const STARS := [
	Vector4(30,19,8.1,1.1), Vector4(87,38,11.3,6.7), Vector4(52,65,9.5,3.2),
	Vector4(101,77,12.5,8.4), Vector4(33,118,10,6), Vector4(85,90,13,3.8),
	Vector4(94,158,8.2,2.8), Vector4(42,180,10.1,8.3), Vector4(67,208,12.3,5.5),
	Vector4(20,214,9.8,0.7), Vector4(109,196,12,10), Vector4(51,271,9.3,5.4),
	Vector4(23,254,11.7,9.1), Vector4(88,263,10.2,1.8), Vector4(103,235,12.3,4.4)
]

enum Phase { INSIDE, LEAVING, READING, RETURNING }

@onready var _layer: CanvasLayer = $"../../.."
@onready var _board: Control = $"../../GridContainer"
@onready var _tips: TooltipManager = $"../../../TooltipManager"
var phase := Phase.INSIDE
var shadow := Shadow.new()
var _release := Release.new()
var _facet_task := -1
var _flight := Node2D.new()
var _atlas: Image
var _surface: ImageTexture
var _time := 0.0
var _last_paint := -1.0
var _seconds := 0.0
var _offset := Vector2.ZERO
var _entrance: Tween
var _captured := false
var _pointer := Vector2(-1, -1)

func _ready() -> void:
	_atlas = REFLECTIONS.get_image()
	_atlas.convert(Image.FORMAT_RGBA8)
	var ground := FACETS.get_image()
	ground.convert(Image.FORMAT_RGBA8)
	shadow.setup(ground)
	# The release only needs its connected facets once a reading starts.
	_facet_task = WorkerThreadPool.add_task(_release.setup.bind(ground))
	_flight.name = "Fragments"
	_flight.z_index = get_parent().z_index
	add_child(_flight)
	_flight.draw.connect(_draw_flight)
	_board.visibility_changed.connect(_sync_board)
	_sync_board()

func _sync_board() -> void:
	visible = _board.is_visible_in_tree()
	set_process(visible)
	if visible:
		_paint()
	else:
		shadow.clear_hover()
		_shake(Vector2.ZERO)

func _finish_facets() -> void:
	if _facet_task != -1:
		WorkerThreadPool.wait_for_task_completion(_facet_task)
		_facet_task = -1

func _exit_tree() -> void:
	_finish_facets()
	_shake(Vector2.ZERO)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		_pointer = event.position

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pointer = Vector2(-1, -1)

func _process(delta: float) -> void:
	if _facet_task != -1 and WorkerThreadPool.is_task_completed(_facet_task):
		_finish_facets()
	_time += delta
	match phase:
		Phase.INSIDE:
			var point := get_global_transform_with_canvas().affine_inverse() * _pointer
			var key := ""
			var exposed := float(SIZE.y)
			if not get_viewport().gui_is_dragging():
				key = _tips.inspection_key()
				if not key.is_empty():
					var panel := _tips.panel
					var page := panel.get_global_rect()
					point = to_local(page.get_center())
					if page.position.x < 25 and page.end.x > 110:
						exposed = clampf(to_local(page.position).y, 0.0, SIZE.y)
				elif shadow.is_crystal(point):
					key = "crystal"
			shadow.tick(delta, key, point, exposed)
		Phase.LEAVING:
			# Keep the fused light at the first socket through the final tween
			# frame. The Reader takes over on its next process pass.
			if _entrance and not _entrance.is_valid():
				_handoff()
			return
		Phase.RETURNING:
			_seconds += delta
			shadow.set_return(_seconds / RETURN_SECONDS)
			if _seconds >= RETURN_SECONDS:
				shadow.reset()
				phase = Phase.INSIDE
	# The silhouette undulates at 16 Hz, the reflections advance every 80 ms.
	if _time - _last_paint >= 1.0 / 32.0 or _frame(_time) != _frame(_last_paint):
		_paint()

func begin_reading(destination: Vector2) -> Tween:
	if not is_visible_in_tree() or phase == Phase.LEAVING or phase == Phase.READING:
		return null
	# ReaderLight.touch starts at the top of its orbit, not at the socket pivot.
	var target := destination - Vector2(0, ReaderLight.ORBIT_RADIUS / ReaderLight.PHI)
	_finish_facets()
	_release.begin(shadow.center, target)
	shadow.start_launch(_release.fusion_point())
	phase = Phase.LEAVING
	_captured = false
	_seconds = 0.0
	_entrance = create_tween()
	_entrance.tween_method(_advance_launch, 0.0, Release.DURATION, Release.DURATION)
	return _entrance

func _advance_launch(seconds: float) -> void:
	_seconds = minf(seconds, Release.DURATION)
	_shake(_release.camera(seconds))
	_flight.queue_redraw()
	_paint()

func _handoff() -> void:
	_entrance = null
	phase = Phase.READING
	_shake(Vector2.ZERO)
	_flight.queue_redraw()

func finish_reading() -> void:
	if phase == Phase.LEAVING:
		_handoff()
	if phase == Phase.READING:
		phase = Phase.RETURNING
		_seconds = 0.0
		shadow.set_return(0.0)

func cancel_reading() -> void:
	if _entrance and _entrance.is_valid():
		_entrance.kill()
	_entrance = null
	_shake(Vector2.ZERO)
	phase = Phase.INSIDE
	shadow.reset()
	_flight.queue_redraw()
	if is_visible_in_tree():
		_paint()

func _shake(displacement: Vector2) -> void:
	if displacement != _offset and is_instance_valid(_layer):
		_layer.offset += displacement - _offset
		_offset = displacement

func _draw_flight() -> void:
	if phase == Phase.LEAVING:
		_release.draw(_flight, _seconds)

func _draw() -> void:
	if _surface:
		draw_texture(_surface, Vector2.ZERO)

func _frame(seconds: float) -> int:
	return floori(seconds / 0.08) % 144

func _paint() -> void:
	_last_paint = _time
	var n := _frame(_time)
	var origin := Vector2i(n % 12, floori(n / 12.0)) * SIZE
	var surface := _atlas.get_region(Rect2i(origin, SIZE))
	if phase == Phase.LEAVING:
		if not _captured:
			shadow.advance_launch(minf(_seconds, Release.DISSOLVE))
			if _seconds < Release.DISSOLVE:
				shadow.paint(surface)
			else:
				# Capture at the exact dissolve boundary even on a skipped frame.
				var shaded := Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8, surface.get_data())
				shadow.paint(shaded)
				_release.capture(surface, shaded)
				_captured = true
	elif phase != Phase.READING:
		shadow.paint(surface)
	_twinkle(surface)
	if phase == Phase.LEAVING:
		_release.refract(surface, _seconds)
	if not _surface:
		_surface = ImageTexture.create_from_image(surface)
		queue_redraw()
	else:
		_surface.update(surface)

func _twinkle(surface: Image) -> void:
	var t := floorf(_time * 16.0) / 16.0
	for star: Vector4 in STARS:
		var distance := absf(fposmod(t + star.z * 1.5 - star.w, star.z) - star.z * 0.5)
		if distance >= 1.22:
			continue
		var strength := smoothstep(0.0, 1.0, 1.0 - distance / 1.22)
		for dy in range(-6, 7):
			for dx in range(-5, 6):
				var p := Vector2i(int(star.x) + dx, int(star.y) + dy)
				if not shadow.is_crystal(p):
					continue
				var d2 := float(dx * dx + dy * dy)
				var ray := 0.0
				if dx == 0 or dy == 0:
					var length := (6.0 if dx == 0 else 4.5) * strength
					ray = smoothstep(0.0, 1.0, 1.0 - sqrt(d2) / length)
				var amount := roundf(5.0 * minf(1.0, strength * (0.26 * exp(-d2 / 6.0) + 0.88 * ray))) / 5.0
				if amount > 0.0:
					surface.set_pixelv(p, surface.get_pixelv(p).lerp(Color("e9ffff"), amount))
