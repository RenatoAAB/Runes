extends Node2D
## The pool hardens beneath the rune. A change of occupant or a repaint
## of the same slot must not restart the front or lose the solid surface.
signal gesture(kind: StringName)
const FORM := 0.52
const BREAK := 0.70
const RESIST := 0.19
# The original cooling front and the opening left by a fracture are
# independent. A reversal must not freeze water the front never reached.
var _layer := 0.0
var _opening := 0.0
var _start_layer := 0.0
var _start_opening := 0.0
var _fill := 0.0
var _rune: RuneUI
var _surface: ShaderMaterial
var _base: Sprite2D
var _still: ShaderMaterial
var locked := false
var _model: SlotInstance
var _elapsed := 0.0
var _duration := 0.0
var _motion: StringName

func _init() -> void:
	name = "StoneCasing"
	z_index = 5
	set_process(false)

func bind_slot(cell: GridSlot) -> void:
	var next: SlotInstance = cell.slot if cell else null
	if _model == next:
		return
	if _model:
		_model.petrification_changed.disconnect(_transition)
	_model = next
	if _model:
		_model.petrification_changed.connect(_transition)
	locked = _model != null and _model.is_petrified()
	_stop()

## The shared field can be rebuilt several times in one reading step.
## A modifier has its own sprite; only its original liquid pixels can set.
func bind_surface(base: Sprite2D, flow: ShaderMaterial) -> void:
	if _still and is_instance_valid(_base) and _base.material == _still:
		_base.material = null
	_still = null
	_base = base
	_surface = flow
	_sync_surface()

func bind_rune(face: RuneUI) -> void:
	_rune = face
	_sync_surface()

func _sync_surface() -> void:
	if not is_instance_valid(_base):
		if is_instance_valid(_rune):
			_rune.set_mineral_contact(Vector2.ZERO)
		return
	if not _surface and (_fill > 0.0 or locked) and not _base.material:
		_still = ShaderMaterial.new()
		_still.shader = SlotUI.MANA_SHADER
		_still.set_shader_parameter("enabled", false)
		_still.set_shader_parameter("cell_pixels", Vector2(get_parent().grid_coord) * 40.0)
		_base.material = _still
	if _still and _fill <= 0.0 and not locked:
		if _base.material == _still:
			_base.material = null
		_still = null
	var stress := 0.0
	if _motion == &"stone_resist":
		stress = sin(PI * clampf(_elapsed / _duration, 0.0, 1.0))
	if is_instance_valid(_rune):
		# A replacement (such as a reborn Phoenix) must not inherit the
		# grip while the unbound surface finishes breaking underneath.
		_rune.set_mineral_contact(Vector2(_fill, stress) if locked else Vector2.ZERO)
	var mat := _surface if _surface else _still
	if mat:
		mat.set_shader_parameter("stone_fill", _layer if _fill > 0.0 else 0.0)
		mat.set_shader_parameter("stone_break", _opening)
		mat.set_shader_parameter("stone_stress", stress)

func _transition(active: bool) -> void:
	if active == locked:
		return
	locked = active
	if not is_visible_in_tree() or not get_parent().is_unlocked:
		_stop()
		return
	_begin(&"petrify_set" if locked else &"petrify_break", FORM if locked else BREAK)

func resist() -> void:
	if locked and _motion != &"stone_resist":
		_begin(&"stone_resist", RESIST)

func _begin(id: StringName, seconds: float) -> void:
	_start_layer = _layer
	_start_opening = _opening
	_motion = id
	_duration = seconds
	_elapsed = 0.0
	_sync_surface()
	set_process(true)
	queue_redraw()
	gesture.emit(id)
	get_node("/root/SoundManager").play_detail(id)

func _stop() -> void:
	_motion = &""
	_fill = 1.0 if locked else 0.0
	_layer = _fill
	_opening = 0.0
	_sync_surface()
	set_process(false)
	queue_redraw()

func _exit_tree() -> void:
	_rune = null
	bind_surface(null, null)
	bind_slot(null)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= _duration or not is_visible_in_tree():
		_stop()
		return
	var t := _elapsed / _duration
	var progress := smoothstep(0.0, 0.89, t) if locked else t
	if locked:
		_layer = lerpf(_start_layer, 1.0, progress)
		_opening = lerpf(_start_opening, 0.0, progress)
	else:
		_opening = lerpf(_start_opening, 1.0, progress)
	_fill = _layer * (1.0 - _opening)
	_sync_surface()
	queue_redraw()

func _draw() -> void:
	if not _base or _motion == &"":
		return
	# Only a blocked drag sheds grit. The pool itself carries the fracture.
	var t := _elapsed / _duration
	if _motion == &"petrify_set" or _motion == &"petrify_break":
		return
	for i in 4:
		var age := (t - float(i % 3) * 0.065) * 1.17
		if age <= 0.0 or age >= 1.0:
			continue
		var ray := Vector2.from_angle(2.4 * i + 0.3)
		var pt := _base.position + ray * (15.0 + age * 4.0)
		pt.y += age * age * 12.0 - age * 8.0
		var chip := Vector2(2, 1) if i % 2 and age < 0.6 else Vector2.ONE
		draw_rect(Rect2(pt.round(), chip), Color("#d5f2e9") if i % 3 else Color("#5c7f9b"))
