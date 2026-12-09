extends Node2D

const HOUSING := preload("res://sprites/ui/heat_pressure/base.png")
const LAVA := preload("res://sprites/ui/heat_pressure/lava.png")
const DISCHARGE := preload("res://sprites/ui/heat_pressure/descarga.png")
const DIGITS := preload("res://sprites/ui/heat_pressure/algarismos.png")
const FRAME_SIZE := Vector2(51, 260)
const APERTURE_TOPS := [74, 118, 162, 206]
# The inventory's diagonal covers the bottom of the fourth window. Local
# y=226 is its last exposed fluid pixel, so the visible gauge begins at 227.
const VISIBLE_BOTTOM := 227.0
const DISPLAY_CAPACITY := 100
const FIRST_UNIT_FILL := 0.10
const CHARGE_SECONDS := 1.44
const DISCHARGE_SECONDS := 0.24

@onready var _warm_light: ColorRect = $WarmLight
@onready var _light_material: ShaderMaterial = _warm_light.material
@onready var _oil_bonus: Label = $OilBonus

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


func _ready() -> void:
	set_process(false)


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
	set_balance(context.heat, context.next_heat_multiplier)


func _on_sequence_finished(_score: int) -> void:
	reset()


func reset() -> void:
	if _context:
		_context.heat_balance_changed.disconnect(set_balance)
		_context = null
	heat = 0
	multiplier = 1
	fill_level = 0.0
	_target_level = 0.0
	_duration = 0.0
	discharge_remaining = 0.0
	_oil_bonus.hide()
	_warm_light.hide()
	set_process(false)
	queue_redraw()


func set_balance(value: int, bonus: int) -> void:
	if multiplier != bonus:
		multiplier = bonus
		_oil_bonus.visible = bonus > 1
		if bonus > 1:
			_oil_bonus.text = "×%d" % bonus
			_oil_bonus.reset_size()
			_oil_bonus.position = Vector2(26.0 - floorf(_oil_bonus.size.x / 2.0), 35.0)
	if value == heat:
		return
	var spent := value < heat
	_start_level = fill_level
	if spent:
		# A chain can earn and spend heat in a single engine frame.
		# Keep the impact visible without first jumping to a full gauge.
		_start_level = maxf(_start_level, minf(_target_level, 0.18))
		discharge_remaining = DISCHARGE_SECONDS
	_duration = DISCHARGE_SECONDS if spent else CHARGE_SECONDS
	_elapsed = 0.0
	heat = value
	_target_level = 0.0
	if heat > 0:
		var units := clampi(heat, 1, DISPLAY_CAPACITY)
		_target_level = remap(units, 1, DISPLAY_CAPACITY, FIRST_UNIT_FILL, 1.0)
	fill_level = _start_level
	set_process(true)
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
	var surge := 0.0
	if discharge_remaining > 0.0:
		var progress := 1.0 - discharge_remaining / DISCHARGE_SECONDS
		surge = sin(PI * progress)
	_warm_light.visible = fill_level > 0.0 or surge > 0.0
	_light_material.set_shader_parameter("fill_level", fill_level)
	_light_material.set_shader_parameter("surface_y", float(_surface_y()))
	_light_material.set_shader_parameter("surge", surge)
	queue_redraw()


func _draw() -> void:
	draw_texture(HOUSING, Vector2.ZERO)
	if fill_level > 0.0:
		_draw_lava()
	if discharge_remaining > 0.0:
		var frame := mini(5, floori((1.0 - discharge_remaining / DISCHARGE_SECONDS) * 6.0))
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
				draw_rect(Rect2(x, y, 1, 1), Color("#fbff86") if x <= 16 else Color("#f9c22b"))


func _draw_balance() -> void:
	var text := str(heat)
	# Use native glyphs through four places, then smaller native-pixel rows
	# for exceptional balances so the inscription stays on the ruby face.
	var compact := text.length() > 4
	var advance := 5 if compact else 9
	var cell := Vector2(6, 10) if compact else Vector2(10, 16)
	var per_row := 8 if compact else 4
	var rows := ceili(float(text.length()) / per_row)
	for i in text.length():
		@warning_ignore("integer_division")
		var row := i / per_row
		var count := mini(per_row, text.length() - row * per_row)
		var x := 26 - floori((count * advance - 1) / 2.0) + (i % per_row) * advance
		var y := 17 + floori((16.0 - rows * cell.y) / 2.0) + row * cell.y
		var src := Rect2(int(text[i]) * 10, 0, 10, 16)
		draw_texture_rect_region(DIGITS, Rect2(Vector2(x, y), cell), src)
