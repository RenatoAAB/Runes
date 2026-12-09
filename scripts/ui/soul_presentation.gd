extends Sprite2D

## Owns the visual clock of one board cell. The occupant's TextureRect may be
## rebuilt while a rune is held here; the clock follows the rune instance.
const IDLE := preload("res://sprites/ui/souls/soul_idle.png")
const ABSORB := preload("res://sprites/ui/souls/soul_absorb.png")
const ABSORB_END_MS := [65, 135, 195, 250, 300, 345, 390, 450]
const FRAME_SECONDS := 0.260
const CONTACT_DELAY := 0.070
const RIPPLE_SECONDS := 0.38
const PULSE_SECONDS := CONTACT_DELAY + RIPPLE_SECONDS

var pulse_time := 0.0
var absorb_time := -1.0
var _living: RuneInstance
var _cell: SlotUI
var _bound_slot: GridSlot
var _loose := false
var _loose_time := 0.0
var _beat := 0
var _phase_seed := 0
var _wave_age := -1.0


func _init() -> void:
	texture = IDLE
	hframes = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 4
	hide()
	set_process(false)


func refresh(occupant: RuneInstance, loose: bool) -> void:
	_cell = get_parent() as SlotUI
	_loose = loose
	if _living != occupant or _bound_slot != _cell.current_slot_data:
		if _living:
			_living.soul_absorbed.disconnect(_on_soul_absorbed)
		if absorb_time >= 0.0:
			_show_idle()
		_clear_contact()
		_bound_slot = _cell.current_slot_data
		_living = occupant
		if _living:
			_living.soul_absorbed.connect(_on_soul_absorbed)
			_beat = 0
			_phase_seed = hash([_cell.grid_coord, _living.data.id])
			_start_rest()
	if absorb_time < 0.0:
		if visible != loose:
			_show_idle()
		position = (_cell.size * 0.5).floor()
	set_process(loose or _living != null)


func _show_idle() -> void:
	absorb_time = -1.0
	texture = IDLE
	hframes = 4
	frame = 0
	_loose_time = 0.0
	position = (_cell.size * 0.5).floor()
	visible = _loose


func _on_soul_absorbed(slot: GridSlot) -> void:
	# The model has paid the soul and refreshed its cell before this signal.
	# A view appearing later reads the balance without replaying an old contact.
	var body := _cell.rune_ui
	if slot != _bound_slot or slot.rune != _living or not _cell.is_visible_in_tree():
		return
	if not is_instance_valid(body) or body.rune_instance != _living or body.is_dragging_rune() or not body.is_visible_in_tree():
		return
	texture = ABSORB
	hframes = ABSORB_END_MS.size()
	frame = 0
	absorb_time = 0.0
	position = (_cell.size * 0.5).floor()
	show()


func _advance_absorption(delta: float) -> void:
	var body := _cell.rune_ui
	if not _living or not _living.alive or not is_instance_valid(body) or body.rune_instance != _living or body.is_dragging_rune() or not body.is_visible_in_tree():
		_show_idle()
		return
	absorb_time += delta
	var elapsed_ms := roundi(absorb_time * 1000.0)
	if elapsed_ms >= ABSORB_END_MS[-1]:
		_show_idle()
		return
	while frame < hframes - 1 and elapsed_ms >= ABSORB_END_MS[frame]:
		frame += 1
	# The Reader lifts the drawn glyph by two pixels while its hitbox stays put.
	# Start at the loose soul's center and let the last eye land on that glyph.
	position = (_cell.size * 0.5).floor()
	if body.read_focus_active and body.read_focus_lift:
		position.y -= roundf(2.0 * minf(1.0, absorb_time / 0.30))


func _start_rest() -> void:
	# A deterministic visual-only interval. No calls to the battle RNG.
	pulse_time = -(3.35 + posmod(hash([_phase_seed, _beat]), 2950) * 0.001)
	_beat += 1


func _clear_contact() -> void:
	if is_instance_valid(_cell.rune_ui):
		_cell.rune_ui.soul_offset = Vector2.ZERO
	if _wave_age >= 0.0 and _cell._mana_material:
		_cell._mana_material.set_shader_parameter("soul_wave_age", -1.0)
	_wave_age = -1.0


func _process(delta: float) -> void:
	if not _cell.is_visible_in_tree():
		if absorb_time >= 0.0:
			_show_idle()
		if _living and pulse_time >= 0.0:
			_clear_contact()
			_start_rest()
		return
	if absorb_time >= 0.0:
		_advance_absorption(delta)
		return
	if visible:
		_loose_time = fmod(_loose_time + delta, FRAME_SECONDS * hframes)
		frame = floori(_loose_time / FRAME_SECONDS)
	if not _living:
		return
	var body := _cell.rune_ui
	if not _living.alive or not is_instance_valid(body) or body.rune_instance != _living:
		refresh(null, visible)
		return
	if body.is_dragging_rune() or body.read_focus_active or body.loop_heat > 0.0 or not body.is_visible_in_tree():
		if pulse_time >= 0.0:
			_clear_contact()
			_start_rest()
		return
	pulse_time += delta
	if pulse_time < 0.0:
		return
	if pulse_time >= PULSE_SECONDS:
		_clear_contact()
		_start_rest()
		return
	var direction := 1.0 if (_beat + _phase_seed) % 2 == 0 else -1.0
	var offset := 0.0
	if pulse_time < 0.045:
		offset = direction
	elif pulse_time < 0.095:
		offset = -direction
	elif pulse_time < 0.135:
		offset = direction
	body.soul_offset = Vector2(offset, 0.0)
	if _cell._mana_material and pulse_time >= CONTACT_DELAY:
		_wave_age = pulse_time - CONTACT_DELAY
		_cell._mana_material.set_shader_parameter("soul_wave_age", _wave_age)
