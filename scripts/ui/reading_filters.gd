extends CanvasLayer
## Optional reading-only effects. Persistent gains are per scene instance.
## Use accent() for a short event override that cannot outlive this reading.
const FILTER := preload("res://resources/shaders/reading_filters.gdshader")
const RunePulse := preload("res://scripts/ui/reading_rune_pulse.gd")
const CHANNELS := [&"pulse", &"fracture", &"lighting", &"stop_motion", &"ritual", &"rune_pulse", &"score_pulse"]
const STAGE := Vector2(640, 360)
# Packed for exports, from sprites/scenes/shop/palette-source.gpl.
const PALETTE := "2e222f3e3546625565966c6cab947a694f627f708a9babb2c7dcd0ffffff6e2727b33831ea4f36f57d4aae2334e83b3bfb6b1df79617f9c22b7a30459e4539cd683de6904efbb9544c3e24676633a2a947d5e04bfbff86165a4c2390631ebc7391db69cddf6c313638374e4a547e6492a984b2ba900b5e650b8a8f0eaf9b30e1b98ff8e2323353484a774d65b44d9be68fd3ff45293f6b3e75905ea9a884f3eaaded753c54a24b6fcf657fed8099831c5dc32454f04f78f68181fca790fdcbb0"

@export_group("Scene")
@export_range(0, 1, 0.01) var pulse := 0.0:
	set(value):
		pulse = _gain(value)
		_refresh()
@export_range(0, 1, 0.01) var fracture := 0.0:
	set(value):
		fracture = _gain(value)
		_refresh()
@export_range(0, 1, 0.01) var lighting := 0.0:
	set(value):
		lighting = _gain(value)
		_refresh()
@export_range(0, 1, 0.01) var stop_motion := 0.0:
	set(value):
		stop_motion = _gain(value)
		_refresh()
## Blends all four scene effects without changing their individual values.
@export_range(0, 1, 0.01) var ritual := 0.0:
	set(value):
		ritual = _gain(value)
		_refresh()

@export_group("Runes only")
## Constant, subtle relief on every surviving activated rune.
@export_range(0, 1, 0.01) var rune_pulse := 0.0:
	set(value):
		rune_pulse = _gain(value)
		_refresh()
## Additional relief based on this activation's net positive score.
@export_range(0, 1, 0.01) var score_pulse := 0.0:
	set(value):
		score_pulse = _gain(value)
		_refresh()
## Score at which the local pulse reaches its configured maximum.
@export_range(1, 100000, 1, "or_greater") var full_pulse_points := 200

var _reader: Reader
var _reading: BattleContext
var _context: BattleContext
var _scopes: Array[Dictionary] = []
var _accents: Dictionary = {}
var _runes: RunePulse
var _copy: BackBufferCopy
var _surface: ColorRect
var _fx: ShaderMaterial
var _history: SubViewport
var _history_valid := false
var _new_pose := true
var _hold_left := 0.0
var _elapsed := 0.0
var _age := 0.0
var _note := 0
var _center := STAGE * 0.5
var _elements := PackedColorArray()
var _batch := -1
var _chord_size := 0
var _bass := 0.0
var _charge := 0.0
var _phase_paused := false
@onready var _main: Node = get_parent()
@onready var _world: Control = _main.get_node("UI/GameUI")
@onready var _panel: Node2D = _world.get_node("PanelInscription")
@onready var _light: Node2D = _panel.get_node("ReaderLight")

static func _gain(value: float) -> float:
	return clampf(value, 0.0, 1.0) if is_finite(value) else 0.0

func _ready() -> void:
	hide()
	set_process(false)
	_main.grid_container.visibility_changed.connect(_refresh)
	_light.absorption_changed.connect(_on_absorption)
	_light.crystal_progress.connect(_on_charge)
	_main.get_node("ReadingTools/Pause").pause_changed.connect(_on_pause)

func bind_reader(next: Reader) -> void:
	if _reader == next:
		return
	_end()
	if is_instance_valid(_reader):
		_reader.sequence_started.disconnect(_begin)
		_reader.sequence_stopped.disconnect(_end)
		_reader.sequence_finished.disconnect(_end)
	_reader = next
	if _reader:
		_reader.sequence_started.connect(_begin)
		_reader.sequence_stopped.connect(_end)
		_reader.sequence_finished.connect(_end)
		if _reader.is_running and _reader.battle_context:
			_begin(_reader.battle_context)

func _begin(context: BattleContext) -> void:
	_end()
	_reading = context
	_refresh()

func _end(_score := 0) -> void:
	_reading = null
	_accents.clear()
	_reset_effects()

func _reset_effects() -> void:
	if _context:
		_context.rune_activation_started.disconnect(_on_activation)
		_context.rune_activation_finished.disconnect(_on_finish)
		_context.score_event.disconnect(_on_score)
		_context = null
	_scopes.clear()
	if is_instance_valid(_runes):
		_runes.clear()
	_note = 0
	_batch = -1
	_center = STAGE * 0.5
	_elements.clear()
	_elapsed = 0.0
	_age = 0.0
	_bass = 0.0
	_charge = 0.0
	_disable_screen()
	set_process(false)

func _exit_tree() -> void:
	bind_reader(null)
	if is_instance_valid(_runes) and not _main.is_queued_for_deletion():
		_runes.queue_free()

## Trigger a temporary envelope, e.g. accent(&"lighting", 0.7, 0.5).
## The persistent gain remains a floor and is never overwritten.
func accent(channel: StringName, peak: float, seconds: float) -> bool:
	if not _reading or channel not in CHANNELS or not is_finite(seconds) or seconds <= 0.0 or _gain(peak) == 0.0:
		return false
	_accents[channel] = Vector2(_gain(peak), seconds)
	_refresh()
	return true

func intensity(channel: StringName) -> float:
	if channel not in CHANNELS:
		return 0.0
	var envelope: Vector2 = _accents.get(channel, Vector2.ZERO)
	return maxf(get(channel), envelope.x)

func clear_accents() -> void:
	_accents.clear()
	_refresh()

func reset() -> void:
	_accents.clear()
	for channel in CHANNELS:
		if get(channel) != 0.0:
			set(channel, 0.0)
	_refresh()

func _screen_gains() -> Vector4:
	var mix_gain := intensity(&"ritual")
	return Vector4(maxf(intensity(&"pulse"), mix_gain * 0.80),
		maxf(intensity(&"fracture"), mix_gain * 0.44),
		maxf(intensity(&"lighting"), mix_gain * 0.79),
		maxf(intensity(&"stop_motion"), mix_gain * 0.37))

func _refresh() -> void:
	if not is_node_ready() or not _reading:
		return
	var screen := _screen_gains()
	var local := intensity(&"rune_pulse") > 0.0 or intensity(&"score_pulse") > 0.0
	if not _main.grid_container.is_visible_in_tree() or (not local and screen == Vector4.ZERO):
		_reset_effects()
		return
	if not _context:
		_context = _reading
		_context.rune_activation_started.connect(_on_activation)
		_context.rune_activation_finished.connect(_on_finish)
		_context.score_event.connect(_on_score)
	if local and not _runes:
		_runes = RunePulse.new()
		_runes.name = "ReadingRunePulse"
		_world.add_child(_runes)
		_runes.setup(_main)
	if not local and _runes:
		_runes.clear()
	if screen == Vector4.ZERO or _phase_paused:
		_disable_screen()
	else:
		_enable_screen()
		_new_pose = true
		_hold_left = 0.0
		_render(screen, 0.0)
	set_process(visible or not _accents.is_empty())

func _on_activation(slot: GridSlot, rune: RuneInstance, batch: int) -> void:
	if not slot or not rune or not _main.grid_ui_slots.has(slot.grid_position) or slot.grid_manager != _main.grid_manager:
		return
	_scopes.append({"rune": rune, "batch": batch, "points": 0})
	var center: Vector2 = _panel.center_at(slot.grid_position)
	var colors := ElementVisuals.colors_for(rune.get_elements())
	if batch >= 0 and batch == _batch:
		_chord_size += 1
		_center = _center.lerp(center, 1.0 / _chord_size)
		_elements.append_array(colors)
	else:
		_batch = batch
		_chord_size = 1
		_note += 1
		_center = center
		_elements = colors
		_age = 0.0
		_hold_left = 0.0

func _on_score(amount: int, source: RuneInstance) -> void:
	if not source:
		return
	for i in range(_scopes.size() - 1, -1, -1):
		if _scopes[i].rune == source:
			_scopes[i].points += amount
			return

func local_power(points: int) -> float:
	var fraction := clampf(float(points) / maxi(1, full_pulse_points), 0.0, 1.0)
	return minf(1.0, intensity(&"rune_pulse") + intensity(&"score_pulse") * sqrt(fraction))

func _on_finish(slot: GridSlot, rune: RuneInstance, batch: int) -> void:
	for i in range(_scopes.size() - 1, -1, -1):
		var scope := _scopes[i]
		if scope.rune == rune and scope.batch == batch:
			_scopes.remove_at(i)
			if _runes:
				_runes.trigger(slot, rune, local_power(scope.points))
			return

func _on_absorption(started: bool) -> void:
	if _context:
		_bass = 1.0 if started else 0.0
		_charge = 0.0
		_hold_left = 0.0

func _on_charge(progress: float) -> void:
	if _context:
		_charge = progress

func _on_pause(paused: bool) -> void:
	_phase_paused = paused
	_refresh()

func _enable_screen() -> void:
	if not _surface:
		_copy = BackBufferCopy.new()
		add_child(_copy)
		_surface = ColorRect.new()
		_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_fx = ShaderMaterial.new()
		_fx.shader = FILTER
		var palette := Image.create_from_data(64, 1, false, Image.FORMAT_RGB8, PALETTE.hex_decode())
		_fx.set_shader_parameter("palette_tex", ImageTexture.create_from_image(palette))
		_surface.material = _fx
		add_child(_surface)
	_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	show()

func _disable_screen() -> void:
	hide()
	if _copy:
		_copy.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
	_drop_history()

func _drop_history() -> void:
	if _history:
		_fx.set_shader_parameter("has_echo", false)
		_fx.set_shader_parameter("has_pose", false)
		_fx.set_shader_parameter("echo_tex", null)
		_fx.set_shader_parameter("pose_tex", null)
		_history.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_history.queue_free()
		_history = null
	_history_valid = false
	_new_pose = true
	_hold_left = 0.0

# A child viewport draws before its parent. Sample the previous presentation
# entirely on the GPU, and retain it unchanged between stop-motion exposures.
func _update_history(gains: Vector4, delta: float) -> void:
	if gains.y <= 0.0 and gains.w <= 0.0:
		if _history:
			_drop_history()
		return
	var size := Vector2i(get_viewport().get_visible_rect().size)
	if not _history:
		_history = SubViewport.new()
		_history.disable_3d = true
		_history.gui_disable_input = true
		_history.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_history)
		var image := TextureRect.new()
		image.texture = get_viewport().get_texture()
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_history.add_child(image)
		_fx.set_shader_parameter("echo_tex", _history.get_texture())
		_fx.set_shader_parameter("pose_tex", _history.get_texture())
	if _history.size != size:
		_history.size = size
		_history_valid = false
		_hold_left = 0.0
	if _history_valid and _new_pose:
		_history.render_target_update_mode = SubViewport.UPDATE_ONCE
	_hold_left -= delta
	var hold := gains.w > 0.0 and _history_valid and _hold_left > 0.0
	if not hold:
		_hold_left = maxf(0.0, _hold_left + lerpf(1.0 / 60.0, 0.10, gains.w))
	_new_pose = not hold
	_fx.set_shader_parameter("has_pose", hold)
	_fx.set_shader_parameter("has_echo", _history_valid and gains.y > 0.0)
	if delta > 0.0:
		_history_valid = true

func _process(delta: float) -> void:
	for key in _accents.keys():
		var pair: Vector2 = _accents[key]
		if pair.y <= delta:
			_accents.erase(key)
			_refresh()
		else:
			_accents[key] = Vector2(pair.x * (1.0 - delta / pair.y), pair.y - delta)
	if not visible or not _context:
		return
	_render(_screen_gains(), delta)
	_elapsed += delta
	_age += delta
	_bass = maxf(0.0, _bass - delta * 0.65)

func _render(gains: Vector4, delta: float) -> void:
	var world := _world.get_global_transform_with_canvas()
	var extent := get_viewport().get_visible_rect().size
	var offset := world.origin / extent
	var rect := world.basis_xform(STAGE) / extent
	_fx.set_shader_parameter("stage_rect", Vector4(offset.x, offset.y, rect.x, rect.y))
	_fx.set_shader_parameter("pulse", gains.x)
	_fx.set_shader_parameter("fracture", gains.y)
	_fx.set_shader_parameter("lighting", gains.z)
	_fx.set_shader_parameter("stop_motion", gains.w)
	_fx.set_shader_parameter("elapsed", _elapsed)
	_fx.set_shader_parameter("age_s", _age)
	_fx.set_shader_parameter("strength", 1.0 if _note > 0 else 0.0)
	_fx.set_shader_parameter("note_id", _note)
	_fx.set_shader_parameter("note_center", _center)
	_fx.set_shader_parameter("absorption", _bass)
	var pos := _center
	var tint := Color("30e1b9")
	if _light.orb.visible:
		pos = _light.head
	if not _elements.is_empty():
		tint = _elements[mini(int(_age * 3.0), _elements.size() - 1)]
	if _light.absorbing:
		tint = Color("8ff8e2").lerp(Color("c794ff"), _charge)
		if not _light.orb.visible:
			pos = Vector2(66, lerpf(270.0, 28.0, smoothstep(0.43, 0.92, _charge)))
	_fx.set_shader_parameter("focus", pos)
	_fx.set_shader_parameter("hue", Vector3(tint.r, tint.g, tint.b))
	var heat := clampf(_context.heat / 2.0, 0.0, 1.0)
	var impact := exp(-_age * 6.0) if _note > 0 else 0.0
	_fx.set_shader_parameter("disturbance", minf(1.0, 0.36 + heat * 0.46 + impact * 0.44 + _bass * 0.3))
	_update_history(gains, delta)

