extends Node2D
## One short relief per live board rune. Never owns the rune's material or input.
const DURATION := 0.22
const RIM := """
shader_type canvas_item;
render_mode unshaded, blend_add;
void fragment() {
	vec2 dx = vec2(TEXTURE_PIXEL_SIZE.x, 0.0);
	vec2 dy = vec2(0.0, TEXTURE_PIXEL_SIZE.y);
	float adjacent = min(min(texture(TEXTURE, UV-dx).a, texture(TEXTURE, UV+dx).a),
	                     min(texture(TEXTURE, UV-dy).a, texture(TEXTURE, UV+dy).a));
	// COLOR.a already contains the current sprite alpha and the per-draw envelope.
	COLOR = vec4(mix(vec3(1.0, 0.86, 0.49), vec3(0.24, 0.15, 0.06), adjacent), COLOR.a);
}
"""

class Pulse:
	var slot: GridSlot
	var power: float
	var age := 0.0

var _main: Node
var _pulses: Dictionary[RuneInstance, Pulse] = {}

func setup(main: Node) -> void:
	_main = main
	z_index = 2 # Same plane as the rune, below targets, souls and the reader.
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_process(false)

func trigger(slot: GridSlot, rune: RuneInstance, power: float) -> void:
	if not slot or not rune or not is_finite(power) or power <= 0.0 or not is_visible_in_tree():
		return
	var pulse := Pulse.new()
	pulse.slot = slot
	pulse.power = minf(power, 1.0)
	if not _resolve(pulse, rune):
		return
	if not material:
		var effect := ShaderMaterial.new()
		effect.shader = Shader.new()
		effect.shader.code = RIM
		material = effect
	_pulses[rune] = pulse
	set_process(true)
	queue_redraw()

func active_count() -> int:
	return _pulses.size()

func clear() -> void:
	_pulses.clear()
	set_process(false)
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree() and not _pulses.is_empty():
		clear()

func _resolve(pulse: Pulse, rune: RuneInstance) -> RuneUI:
	if not is_instance_valid(_main) or not is_instance_valid(_main.grid_manager):
		return null
	var grid: GridManager = _main.grid_manager
	if pulse.slot.grid_manager != grid:
		return null
	# A move may have rebuilt both RuneUIs within the activation. Find the same
	# instance, never the replacement or another rune of the same type.
	if pulse.slot.rune != rune:
		for cell in grid.grid:
			if cell.rune == rune:
				pulse.slot = cell
				break
	var holder: SlotUI = _main.grid_ui_slots.get(pulse.slot.grid_position)
	if pulse.slot.rune != rune or not is_instance_valid(holder) or holder.current_slot_data != pulse.slot:
		return null
	var body := holder.rune_ui
	if not is_instance_valid(body) or body.is_queued_for_deletion() or body.rune_instance != rune:
		return null
	if not body.texture or not body.is_visible_in_tree() or body.is_dragging_rune():
		return null
	return body

func _process(delta: float) -> void:
	for rune in _pulses.keys():
		var pulse := _pulses[rune]
		pulse.age += delta
		if pulse.age >= DURATION or not _resolve(pulse, rune):
			_pulses.erase(rune)
	set_process(not _pulses.is_empty())
	queue_redraw()

func _draw() -> void:
	for rune in _pulses:
		var pulse := _pulses[rune]
		var body := _resolve(pulse, rune)
		if not body:
			continue
		var energy := pulse.power * (1.0 - smoothstep(0.025, DURATION, pulse.age))
		var center := body.size * 0.5 + body.soul_offset
		if body.read_focus_active and body.read_focus_lift and body.material is ShaderMaterial:
			center.y -= float((body.material as ShaderMaterial).get_shader_parameter("lift_pixels"))
		# STRETCH_KEEP_CENTERED draws at native size, independent of the hitbox.
		var extent := body.texture.get_size() * (1.0 + 0.09 * energy)
		draw_set_transform_matrix(get_global_transform().affine_inverse() * body.get_global_transform())
		draw_texture_rect(body.texture, Rect2(center - extent * 0.5, extent), false,
			Color(1.0, 1.0, 1.0, energy * 0.84 * body.modulate.a * body.self_modulate.a))
