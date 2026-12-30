extends Node2D

signal heat_sent(stored: bool)
signal discharge_progress(phase: float)

const HOUSING := preload("res://sprites/ui/heat_pressure/base.png")
const LAVA := preload("res://sprites/ui/heat_pressure/lava.png")
const DISCHARGE := preload("res://sprites/ui/heat_pressure/descarga.png")
const FRAME_SIZE := Vector2(51, 260)
const APERTURE_TOPS := [74, 118, 162, 206]
# The inventory's diagonal covers the bottom of the fourth window. Local
# y=226 is its last exposed fluid pixel, so the visible gauge begins at 227.
const VISIBLE_BOTTOM := 227.0
const DISPLAY_CAPACITY := 100
const FIRST_UNIT_FILL := 0.30
const CHARGE_SECONDS := 1.44
const DISCHARGE_SECONDS := 0.24
var discharge_seconds := DISCHARGE_SECONDS

@onready var _glass: ShaderMaterial = material

var heat := 0
var multiplier := 1
var fill_level := 0.0
var discharge_remaining := 0.0
var _start_level := 0.0
var _target_level := 0.0
var _elapsed := 0.0
var _duration := 0.0
var _reader: Reader
var _context: BattleContext


var _flame_time := 0.0
var _flame_frame := 0


func _physics_process(delta: float) -> void:
	_flame_time = fmod(_flame_time + delta, 60.0)
	var frame := floori(_flame_time * 15.0)
	if frame != _flame_frame:
		_flame_frame = frame
		_glass.set_shader_parameter("flame_time", frame / 15.0)
		queue_redraw()


func _sync_flame() -> void:
	set_physics_process(heat > 0)
	if heat == 0:
		_flame_time = 0.0
		_flame_frame = 0
	_glass.set_shader_parameter("flame_time", _flame_frame / 15.0 if heat > 0 else -1.0)


func _ready() -> void:
	set_process(false)
	_sync_flame()


func bind_reader(next: Reader) -> void:
	if _reader == next:
		return
	if is_instance_valid(_reader):
		_reader.sequence_started.disconnect(_on_sequence_started)
		_reader.sequence_stopped.disconnect(reset)
		_reader.sequence_finished.disconnect(_on_sequence_finished)
	reset()
	_reader = next
	if _reader:
		_reader.sequence_started.connect(_on_sequence_started)
		_reader.sequence_stopped.connect(reset)
		_reader.sequence_finished.connect(_on_sequence_finished)
		if _reader.is_running and _reader.battle_context:
			_on_sequence_started(_reader.battle_context)


func _on_sequence_started(context: BattleContext) -> void:
	reset()
	_context = context
	_context.heat_balance_changed.connect(set_balance)
	_context.heat_score_multiplied.connect(_on_heat_score)
	_context.heat_stored.connect(_on_heat_stored)
	set_balance(context.heat, context.next_heat_multiplier)


func _on_sequence_finished(_score: int) -> void:
	reset()


func reset() -> void:
	if _context:
		_context.heat_balance_changed.disconnect(set_balance)
		_context.heat_score_multiplied.disconnect(_on_heat_score)
		_context.heat_stored.disconnect(_on_heat_stored)
		_context = null
	heat = 0
	_sync_flame()
	multiplier = 1
	fill_level = 0.0
	_target_level = 0.0
	_duration = 0.0
	discharge_remaining = 0.0
	_glass.set_shader_parameter("surface_y", FRAME_SIZE.y)
	set_process(false)
	queue_redraw()


func _on_heat_stored() -> void:
	heat_sent.emit(true)
	get_node("/root/SoundManager").play_detail(&"heat_store")


func _on_heat_score() -> void:
	heat_sent.emit(false)
	get_node("/root/SoundManager").play_detail(&"heat_bonus")


func set_balance(value: int, bonus: int) -> void:
	# Oil remains available to the score calculation without a second inscription.
	multiplier = bonus
	if value == heat:
		return
	var spent := value < heat
	if _context and is_visible_in_tree():
		var audio := get_node("/root/SoundManager")
		if spent:
			audio.play_detail(&"heat_release")
		elif heat == 0:
			audio.play_detail(&"heat_ignite")
		elif floori(heat / 10.0) < floori(value / 10.0):
			audio.play_detail(&"heat_rise")
	_start_level = fill_level
	if spent:
		# A chain can earn and spend heat in a single engine frame.
		# Keep the impact visible without first jumping to a full gauge.
		_start_level = maxf(_start_level, minf(_target_level, 0.18))
		discharge_remaining = discharge_seconds
	_duration = discharge_seconds if spent else CHARGE_SECONDS
	_elapsed = 0.0
	heat = value
	_sync_flame()
	_target_level = 0.0
	if heat > 0:
		var units := clampi(heat, 1, DISPLAY_CAPACITY)
		_target_level = remap(units, 1, DISPLAY_CAPACITY, FIRST_UNIT_FILL, 1.0)
	fill_level = _start_level
	set_process(true)
	_refresh()


## A teaching pause can arrive on the exact frame that changed the balance.
## Finish this presentation only, without changing the simulation or its pace.
func finish_transition() -> void:
	fill_level = _target_level
	discharge_remaining = 0.0
	set_process(false)
	_refresh()


func _process(delta: float) -> void:
	_elapsed = minf(_elapsed + delta, _duration)
	discharge_remaining = maxf(0.0, discharge_remaining - delta)
	var progress := _elapsed / _duration
	var amount := 1.0 - pow(1.0 - progress, 2.0) if _start_level > _target_level else smoothstep(0.0, 1.0, progress)
	fill_level = lerpf(_start_level, _target_level, amount)
	_refresh()
	if _elapsed >= _duration and discharge_remaining <= 0.0:
		set_process(false)


func _refresh() -> void:
	discharge_progress.emit(1.0-discharge_remaining/discharge_seconds if discharge_remaining>0.0 else -1.0)
	_glass.set_shader_parameter("surface_y", float(_surface_y()) if fill_level > 0.0 else FRAME_SIZE.y)
	queue_redraw()


func _draw() -> void:
	draw_texture(HOUSING, Vector2.ZERO)
	if fill_level > 0.0:
		_draw_lava()
	if discharge_remaining > 0.0:
		var frame := mini(5, floori((1.0 - discharge_remaining / discharge_seconds) * 6.0))
		draw_texture_rect_region(DISCHARGE, Rect2(Vector2.ZERO, FRAME_SIZE), Rect2(Vector2(frame * FRAME_SIZE.x, 0), FRAME_SIZE))
	if _context:
		_draw_balance()


func _surface_y() -> int:
	return ceili(lerpf(VISIBLE_BOTTOM, APERTURE_TOPS[0], fill_level))


func _draw_lava() -> void:
	var surface := _surface_y()
	var reservoir := Rect2(0, surface, FRAME_SIZE.x, FRAME_SIZE.y - surface)
	draw_texture_rect_region(LAVA, reservoir, reservoir)
	for top: int in APERTURE_TOPS:
		# The shoulders of each window are narrower by one or two pixels.
		for x in range(12, 20):
			var y := surface - 1 if x >= 14 and x <= 16 else surface
			var inset := maxi(0, 2 - mini(y - top, top + 32 - y))
			if y >= top and y <= top + 32 and x >= 12 + inset and x <= 19 - inset:
				draw_rect(Rect2(x, y, 1, 1), Color("#f9c22b"))


# The ruby narrows toward the lower edge, away from
# the viewer. Stroke endpoints follow Entalhe and snap only after projection.
const TURN := 14
const DEPTH := 0.92
const LEAN := 0.02
const INSET := 38
const RUBY_STROKES := [
	[[3,0,6,3,6,7,3,10,0,7,0,3,3,0]],
	[[0,3,3,0,3,10],[0,10,6,10]],
	[[0,3,3,0,6,3,6,4,0,10,6,10]],
	[[0,0,6,0,3,4,6,7,3,10,0,8]],
	[[5,10,5,0,0,7,7,7]],
	[[6,0,0,0,0,5,4,4,6,7,3,10,0,8]],
	[[5,0,0,5,0,7,3,10,6,7,6,5,4,4,0,6]],
	[[0,0,6,0,2,10],[1,6,6,4]],
	[[3,0,6,2.5,0,7.5,3,10,6,7.5,0,2.5,3,0]],
	[[1,10,6,6,6,3,3,0,0,3,0,5,2,6,6,4]]
]

func _ruby_point(uv: Vector2) -> Vector2:
	var shape := Vector2(uv.x * (1.0 - uv.y * 0.006) - LEAN * uv.y, uv.y * DEPTH)
	return Vector2(26, INSET) + shape.rotated(deg_to_rad(TURN))

func _cut_row(value: String, baseline: float, scale_px: float) -> void:
	var pixels: Dictionary[Vector2i, bool] = {}
	var advance := minf(10.0 * scale_px, 36.0 / value.length())
	for i in value.length():
		var key := int(value[i])
		for line: Array in RUBY_STROKES[key]:
			var prev := Vector2.ZERO
			for j in range(0,line.size(),2):
				var u := (i - (value.length() - 1) * 0.5) * advance + (float(line[j]) - 3.0) * minf(scale_px, advance / 9.0)
				var v := baseline + (float(line[j+1]) - 5.0) * scale_px
				var point := _ruby_point(Vector2(u, v))
				if j:
					var lo := (point.min(prev) - Vector2.ONE).floor()
					var hi := (point.max(prev) + Vector2.ONE).ceil()
					for y in range(int(lo.y), int(hi.y)+1):
						for x in range(int(lo.x), int(hi.x)+1):
							var at := Vector2(x, y)
							if at.distance_squared_to(Geometry2D.get_closest_point_to_segment(at, prev, point)) <= (0.82 if key == 8 else 0.92):
								pixels[Vector2i(x, y)] = true
				prev = point
	var offset := Vector2i(-1, -1)
	var face := Color("#9e4539")
	var edge := Color("#6e2727")
	var t := _flame_frame / 15.0
	var orange := Color("#fb6b1d")
	var gold := Color("#f9c22b")
	if heat > 0:
		var glow := Color(orange, 0.24 + 0.05 * sin(t * 13.0))
		var halo: Dictionary[Vector2i, bool] = {}
		for xy: Vector2i in pixels:
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var near := xy + d
				if not pixels.has(near) and not halo.has(near):
					halo[near] = true
					draw_rect(Rect2(Vector2(near), Vector2.ONE), glow)
	for xy: Vector2i in pixels:
		if not pixels.has(xy + offset):
			draw_rect(Rect2(Vector2(xy + offset), Vector2.ONE), orange if heat > 0 else edge)
	for xy: Vector2i in pixels:
		var ink := face
		if heat > 0:
			var wave := sin(xy.y * 0.56 + t * 10.0 + sin(xy.x * 0.84 + t * 4.0))
			var flicker := sin(xy.x * 1.25 - t * 7.0 + xy.y * 0.3)
			var core := smoothstep(-1.25, 0.4, wave + 0.45 * flicker + (xy.y - INSET) * 0.1)
			ink = orange.lerp(gold, core)
		draw_rect(Rect2(Vector2(xy), Vector2.ONE), ink)

func _draw_balance() -> void:
	var text := str(heat)
	if text.length() <= 4:
		_cut_row(text, 0, 1.17)
		return
	# A wide balance uses smaller rows without losing its tilt.
	var rows := ceili(text.length() / 7.0)
	for row in rows:
		_cut_row(text.substr(7*row, 7), (row - (rows - 1)*0.5) * 11.0 - 6.0, 0.74)
