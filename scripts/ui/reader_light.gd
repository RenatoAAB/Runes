extends Node2D
signal absorption_changed(active: bool)
## Only the lit atlas advances the charge. The orb's flight precedes it.
var spell := preload("res://resources/audio/relic_bordao/bordao.gd").new()

func _ready() -> void:
	add_child(spell)

signal crystal_progress(fraction: float)
## The orbit remains the return path for fragments of a simultaneous chord.
# One golden angle per reference beat. The clock keeps running through every contact.
const PHI := 1.61803398875
const ORBIT_RATE := TAU / (PHI * PHI) / 0.50
const ORBIT_RADIUS := 12.0

const CRYSTAL_CENTER := Vector2(66, 121)
const PULL_SECONDS := 0.7
const CRYSTAL_FPS := 20.0

@onready var orb: ColorRect = $Orb
@onready var crystal: Sprite2D = $Crystal
@onready var bass: AudioStreamPlayer = $Absorption
@onready var ink: ShaderMaterial = orb.material

var head := Vector2.ZERO
var _start := Vector2.ZERO
var _end := Vector2.ZERO
var _flight_time := 0.0
var _flight_duration := 0.0
var _orbit_center := Vector2.ZERO
var _bend := Vector2.ZERO
var _age := 0.0
var _finale: Tween
var absorbing := false

@onready var element_filter := $ElementFilter
@onready var split := $Split

func flash_elements(elements: Array[GameEnums.Element], batch := -1) -> void:
	element_filter.play(elements, batch)

func _orbit_offset() -> Vector2:
	var angle := _age * ORBIT_RATE - PI * 0.5
	return Vector2(cos(angle), sin(angle) / PHI) * ORBIT_RADIUS

func touch(contact: Vector2) -> void:
	_flight_duration = 0.0
	_orbit_center = contact
	_place(contact + _orbit_offset())
	orb.show()
	set_process(true)

func fly_to(destination: Vector2, seconds: float) -> void:
	if not orb.visible or destination.is_equal_approx(_orbit_center):
		return
	_start = _orbit_center
	_end = destination
	_flight_time = 0.0
	_flight_duration = maxf(seconds, 0.001)
	var chord := _end - _start
	# Bow toward the same side as the orbit at mid-flight. Wide jumps stay on the board.
	var mid_angle := (_age + seconds * 0.5) * ORBIT_RATE - PI * 0.5
	var normal := chord.orthogonal().normalized()
	var side := normal.dot(Vector2(cos(mid_angle), sin(mid_angle)))
	_bend = normal * side * minf(chord.length() / (PHI * PHI), 22.0)

func _process(delta: float) -> void:
	if orb.visible:
		element_filter.advance(delta)
	if orb.visible and (_finale and _finale.is_valid()):
		split.advance(delta, head, orb, element_filter)
		return
	if not orb.visible:
		return
	_age += delta
	ink.set_shader_parameter("breath", 0.45 * sin(_age * ORBIT_RATE))
	if _flight_duration > 0.0:
		_flight_time += delta
		var t := minf(_flight_time / _flight_duration, 1.0)
		var travel := (1.0 - cos(PI * t)) * 0.5
		var arc := sin(PI * t)
		# Both translation and bend have zero slope at each end, leaving the
		# continuing orbital tangent to carry the light across the next note.
		_orbit_center = _start.lerp(_end, travel) + _bend * arc * arc
		if t >= 1.0:
			_flight_duration = 0.0
	_place(_orbit_center + _orbit_offset(), delta)
	split.advance(delta, head, orb, element_filter)

func _place(point: Vector2, delta := 0.0) -> void:
	var movement := point - head
	if delta > 0.0:
		var speed := movement.length() / delta
		ink.set_shader_parameter("speed", minf(22.0, speed / CRYSTAL_FPS))
		if speed > 0.1:
			ink.set_shader_parameter("heading", movement.normalized())
	element_filter.position = point.round()
	head = point
	orb.position = point.round() - orb.size * 0.5

func absorb() -> Tween:
	if not orb.visible or not is_visible_in_tree():
		return null
	if _finale and _finale.is_valid():
		return _finale
	_start = head
	_flight_duration = 0.0
	var frames := crystal.hframes * crystal.vframes
	_finale = create_tween()
	_finale.tween_method(_crystal_time, 0.0, PULL_SECONDS + frames / CRYSTAL_FPS, PULL_SECONDS + frames / CRYSTAL_FPS)
	_finale.tween_callback(_finish_discharge)
	absorbing = true
	absorption_changed.emit(true)
	return _finale

func _crystal_time(seconds: float) -> void:
	if seconds < PULL_SECONDS:
		var t := seconds / PULL_SECONDS
		var travel := t * (0.65 + 0.35 * t)
		var span := CRYSTAL_CENTER - _start
		var p1 := _start + Vector2(span.x * 0.33, span.y * 0.5 - 21)
		var p2 := CRYSTAL_CENTER + Vector2(-span.x * 0.21, -21)
		ink.set_shader_parameter("pull", t)
		_place(_start.bezier_interpolate(p1, p2, CRYSTAL_CENTER, travel), get_process_delta_time())
		return
	var age := (seconds - PULL_SECONDS) * CRYSTAL_FPS
	crystal.frame = mini(int(age), crystal.hframes * crystal.vframes - 1)
	$SceneExposure.set_crystal_frame(age)
	crystal.show()
	crystal_progress.emit(clampf(age / (crystal.hframes * crystal.vframes), 0.0, 1.0))
	# At contact the animated facets take over the entire glow.
	if orb.visible:
		spell.crystal()
		split.clear(orb, element_filter)
		element_filter.clear()
	orb.hide()

func _finish_discharge() -> void:
	split.clear(orb, element_filter)
	$SceneExposure.clear()
	element_filter.clear()
	orb.hide()
	crystal.hide()
	set_process(false)
	if absorbing:
		absorbing = false
		absorption_changed.emit(false)

func clear() -> void:
	if _finale:
		_finale.kill()
		_finale = null
	spell.clear()
	_finish_discharge()
	_age = 0.0
	_flight_duration = 0.0
	ink.set_shader_parameter("impact", 0.0)
	ink.set_shader_parameter("strength", 1.0)
	ink.set_shader_parameter("pull", 0.0)
	ink.set_shader_parameter("speed", 0.0)
