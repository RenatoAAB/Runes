extends CanvasLayer

enum Mode { IDLE, WARNING, OPENING }
const REGISTRY_KEY := &"runes_loop_screen"
var mode := Mode.IDLE
var screen_shader: Shader = preload("res://scripts/ui/shaders/loop_screen.gdshader")
var glass := ShaderMaterial.new()
var capture: BackBufferCopy
var screen: ColorRect
var opening: Node2D

## The viewport registry is weak. The game UI owns the node's lifetime.
static func for_canvas(world: CanvasItem) -> CanvasLayer:
	var viewport := world.get_viewport()
	var reference: WeakRef = viewport.get_meta(REGISTRY_KEY,null) if viewport.has_meta(REGISTRY_KEY) else null
	if reference and is_instance_valid(reference.get_ref()):
		var existing: CanvasLayer = reference.get_ref()
		if existing.get_parent() != world:
			existing._idle()
			existing.get_parent().visibility_changed.disconnect(existing._sync_visibility)
			existing.reparent(world,false)
			viewport.set_meta(REGISTRY_KEY,reference)
			world.visibility_changed.connect(existing._sync_visibility)
		return existing
	var renderer: CanvasLayer = (load("res://scripts/ui/juice/loop_screen.gd") as GDScript).new()
	viewport.set_meta(REGISTRY_KEY,weakref(renderer))
	world.add_child(renderer)
	return renderer

## Three disjoint regions share an exposure. Their clock is independent
## of the estimated repetition, the reader's pace and the opening.
const FIRST_POLYGON_LAP := 10
const IMPACT_DURATION := 0.16
const INTERVAL := 1.65
const NEGATIVE_DURATION := 0.20
const REMAP_DURATION := 0.14
const SHAPES := 3
const MAX_CORNERS := 6

var layout_seed := -1
var polygon_serial := 0
var polygon_state := 0
var polygon_centers := PackedVector2Array()
var vertices := PackedVector2Array()
var vertex_counts := Vector3i.ZERO
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _next := 0.0
var _remap := true
var _quadrant := 0
var giant_shape := -1
var _giant_left := true
var _giant_high := true
var repetitions := 0
var pulse_number := 0
var pulse_progress := 0.0
var _lap_age := 0.0
var _lap_duration := 0.5
var _cut_phase := 0.0
var cut_remaining := 0.0
var impact_strength := 0.0

func _init() -> void:
	# A private generator avoids advancing any game RNG, including on teardown.
	_rng.randomize()

func _begin_warning() -> void:
	if layout_seed >= 0:
		_rng.seed = layout_seed
	_quadrant = _rng.randi_range(0,3)
	_giant_left = _rng.randf() < 0.5
	mode = Mode.WARNING
	_giant_high = true
	set_process(true)

func _ready() -> void:
	layer = 90
	capture = BackBufferCopy.new()
	capture.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(capture)
	screen = ColorRect.new()
	screen.name = "LoopScreen"
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glass.shader = screen_shader
	screen.material = glass
	add_child(screen)
	var world := get_parent() as CanvasItem
	world.visibility_changed.connect(_sync_visibility)
	set_process(false)
	_sync_visibility()

func _exit_tree() -> void:
	var viewport := get_viewport()
	if viewport and viewport.has_meta(REGISTRY_KEY):
		var reference: WeakRef = viewport.get_meta(REGISTRY_KEY)
		if reference.get_ref() == self:
			viewport.remove_meta(REGISTRY_KEY)

func _select_polygons() -> void:
	polygon_serial += 1
	var logical := get_viewport().get_visible_rect().size
	polygon_centers.resize(SHAPES)
	vertices.resize(SHAPES*MAX_CORNERS)
	# The size mix alternates independently of the detected repetition or speed.
	giant_shape = 0 if polygon_serial % 2 == 1 else -1
	for shape in range(SHAPES):
		var bounds := _shape_bounds(shape)
		_write_polygon(shape,bounds,logical)
	if giant_shape >= 0:
		_giant_left = not _giant_left
		_giant_high = not _giant_high
	glass.set_shader_parameter("corners",vertices)
	glass.set_shader_parameter("corner_counts",vertex_counts)
	glass.set_shader_parameter("giant_shape",giant_shape)
	glass.set_shader_parameter("giant_center",polygon_centers[0])
	# Some negative exposures return directly to the original colours.
	_remap = giant_shape >= 0 or polygon_serial % 3 != 2

func _shape_bounds(shape: int) -> Rect2:
	var region: Rect2
	var span: Vector2
	if giant_shape >= 0:
		var left := 0.025 if _giant_left else 0.275
		if shape == giant_shape:
			var top := 0.025 if _giant_high else 0.315
			region = Rect2(left,top,0.70,0.66)
			span = Vector2(_rng.randf_range(0.53,0.65),_rng.randf_range(0.46,0.58))
		else:
			var flank := 0.755 if _giant_left else 0.025
			region = Rect2(flank,0.04 if shape == 1 else 0.53,0.22,0.43)
			span = Vector2(_rng.randf_range(0.085,0.16),_rng.randf_range(0.075,0.17))
	else:
		region = Rect2(0.035 + (_quadrant%2)*0.49,0.035+floori(_quadrant/2.0)*0.49,0.44,0.44)
		_quadrant = posmod(_quadrant + 1,4)
		var width := _rng.randf_range(0.14,0.22) if shape == 0 else _rng.randf_range(0.07,0.14)
		span = Vector2(width,_rng.randf_range(0.085,0.18))
	var slack := region.size-span
	return Rect2(region.position+Vector2(_rng.randf()*slack.x,_rng.randf()*slack.y),span)

func _write_polygon(shape: int,bounds: Rect2,logical: Vector2) -> void:
	var rotation := _rng.randf_range(0,TAU)
	var count := _rng.randi_range(5 if shape == giant_shape else 4,MAX_CORNERS)
	vertex_counts[shape] = count
	var sample := PackedVector2Array()
	for i in range(count):
		var angle := rotation + TAU*(i+_rng.randf_range(-0.14,0.14))/count
		sample.append(Vector2.from_angle(angle)*_rng.randf_range(0.65,1.0))
	var extents := Rect2(sample[0],Vector2.ZERO)
	for point in sample:
		extents = extents.expand(point)
	var centroid := Vector2.ZERO
	for i in range(count):
		var relative := (sample[i]-extents.position)/extents.size
		var p := ((bounds.position+relative*bounds.size)*logical).round()/logical
		vertices[shape*MAX_CORNERS+i] = p
		centroid += p
	polygon_centers[shape] = centroid/count

func show_lap(value: int, predicted_duration: float) -> void:
	if mode == Mode.OPENING:
		return
	if mode == Mode.IDLE:
		_begin_warning()
	if value == repetitions:
		return
	var new_candidate := repetitions == 0 or value < repetitions
	if value < repetitions:
		polygon_serial = 0
		_update_polygons()
	_lap_duration = maxf(0.03,predicted_duration if new_candidate else _lap_age)
	_lap_age = 0.0
	repetitions = value
	if repetitions >= FIRST_POLYGON_LAP and polygon_serial == 0:
		_start_exposure()
		_update_polygons()
	if new_candidate:
		_cut_phase = 0.0
		_pulse(0.0)

func _pulse(progress: float) -> void:
	pulse_number += 1
	pulse_progress = progress
	cut_remaining = lerpf(0.060,0.073,progress)
	glass.set_shader_parameter("cut_strength",pow(progress,1.85))
	glass.set_shader_parameter("cut_seed",float(pulse_number))

func _advance_cuts(delta: float) -> void:
	if repetitions < 2:
		return
	_lap_age += delta
	var fraction := minf(_lap_age/_lap_duration,0.96)
	var progress := clampf((repetitions-2.0+fraction)/(InfiniteLoopDetector.MIN_REPETITIONS-2.0),0.0,1.0)
	cut_remaining = maxf(0.0,cut_remaining-delta)
	_cut_phase += delta*(0.45+8.90*pow(progress,2.80))
	if _cut_phase >= 1.0:
		_cut_phase = fposmod(_cut_phase,1.0)
		_pulse(progress)

func _start_exposure() -> void:
	_select_polygons()
	_next = _clock + INTERVAL

func _sync_visibility() -> void:
	var active := mode == Mode.OPENING or (mode == Mode.WARNING and (polygon_state != 0 or cut_remaining > 0.0))
	visible = active and get_parent().is_visible_in_tree()
	capture.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if visible else BackBufferCopy.COPY_MODE_DISABLED

func clear_warning() -> void:
	if mode == Mode.WARNING:
		_idle()

func _idle() -> void:
	mode = Mode.IDLE
	if is_instance_valid(opening):
		opening.visibility_changed.disconnect(_opening_visibility_changed)
		opening.tree_exiting.disconnect(_idle)
	opening = null
	repetitions = 0
	polygon_serial = 0
	polygon_state = 0
	giant_shape = -1
	pulse_number = 0
	cut_remaining = 0.0
	impact_strength = 0.0
	_clock = 0.0
	glass.set_shader_parameter("colour_state",0)
	glass.set_shader_parameter("cuts_enabled",false)
	glass.set_shader_parameter("impact_strength",0.0)
	glass.set_shader_parameter("opening_mode",false)
	glass.set_shader_parameter("impact_active",false)
	glass.set_shader_parameter("core_visible",false)
	process_priority = 0
	set_process(false)
	_sync_visibility()

func present_anomaly(anomaly: Node2D) -> void:
	_idle()
	opening = anomaly
	mode = Mode.OPENING
	# Sample after the local anomaly advances, before either object draws.
	process_priority = 1
	opening.visibility_changed.connect(_opening_visibility_changed)
	opening.tree_exiting.connect(_idle)
	glass.set_shader_parameter("opening_mode",true)
	_update_opening()
	set_process(true)
	_sync_visibility()

func _opening_visibility_changed() -> void:
	if not opening.is_visible_in_tree():
		_idle()

func _update_opening() -> void:
	glass.set_shader_parameter("elapsed",opening.age)
	glass.set_shader_parameter("phase",opening.visual_phase())
	glass.set_shader_parameter("impact_active",opening.impact_active())
	glass.set_shader_parameter("core_visible",opening.core_visible())

func _process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	if mode == Mode.OPENING:
		if is_instance_valid(opening) and not opening.is_queued_for_deletion():
			_update_opening()
		else:
			_idle()
		return
	_clock += delta
	_advance_cuts(delta)
	if polygon_serial > 0 and _clock + 0.00001 >= _next:
		_select_polygons()
		_next += INTERVAL
	_update_polygons()

func _update_polygons() -> void:
	var since := _clock - (_next - INTERVAL)
	var next_state := 0
	if polygon_serial > 0:
		if since < NEGATIVE_DURATION:
			next_state = 1
		elif _remap and since < NEGATIVE_DURATION + REMAP_DURATION:
			next_state = 2
			glass.set_shader_parameter("refraction_phase",clampf((since-NEGATIVE_DURATION)/REMAP_DURATION,0.0,1.0))
	if next_state != polygon_state:
		polygon_state = next_state
		glass.set_shader_parameter("colour_state",next_state)
	impact_strength = clampf(1.0 - since / IMPACT_DURATION,0.0,1.0) if polygon_serial > 0 else 0.0
	glass.set_shader_parameter("impact_strength",impact_strength)
	glass.set_shader_parameter("impact_key",float(polygon_serial))
	glass.set_shader_parameter("cuts_enabled",cut_remaining > 0.0)
	_sync_visibility()
