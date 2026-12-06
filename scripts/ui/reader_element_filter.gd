extends Node2D
## Local screen filter that travels with the reader. Each element keeps its
## current weight when a new note arrives, so successive hues crossfade.
## The remaining fraction of the same step is the release.
@export_range(0.05, 0.9, 0.05) var sustain_fraction := 0.4
const RESPONSE_PER_STEP := 10.0

var _step_seconds: float
var elements: Array[GameEnums.Element] = []
var reader: Reader
var elapsed_steps := 0.0
var _batch := -1
var _frame := -1
# One pair per palette entry: current weight and center along the diagonal.
var _lobes := PackedVector2Array()
@onready var _passes: Array[ShaderMaterial] = [$Grade.material, $Scatter.material, $"../Orb".material]

func _ready() -> void:
	_lobes.resize(GameEnums.BASE_ELEMENTS.size())

func play(note: Array[GameEnums.Element], batch: int) -> void:
	if not is_instance_valid(reader):
		return
	_step_seconds = reader.current_step_seconds if reader.is_running else reader._get_dynamic_step_delay()
	var frame := Engine.get_process_frames()
	if frame != _frame and (batch < 0 or batch != _batch):
		elements.clear()
	elements = GameEnums.normalize_elements(elements + note)
	_batch = batch
	_frame = frame
	elapsed_steps = 0.0
	var palette := ElementVisuals.colors_for(GameEnums.BASE_ELEMENTS, JuiceManager.config.element_colors)
	for material in _passes:
		material.set_shader_parameter("palette", palette)
	if not elements.is_empty():
		show()

func advance(delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(reader):
		clear()
		return
	var steps := delta / maxf(_step_seconds, 0.001)
	elapsed_steps += steps
	if elapsed_steps >= 1.0:
		clear()
		return
	var envelope := 1.0 - smoothstep(sustain_fraction, 1.0, elapsed_steps)
	var response := 1.0 - exp(-RESPONSE_PER_STEP * steps)
	for i in GameEnums.BASE_ELEMENTS.size():
		var rank := elements.find(GameEnums.BASE_ELEMENTS[i])
		var target := _lobes[i]
		target.x = envelope if rank >= 0 else 0.0
		if rank >= 0:
			# Each half of a hybrid has its own soft center.
			target.y = 0.0 if elements.size() == 1 else lerpf(-15.0, 15.0, float(rank) / (elements.size() - 1))
		var lobe := _lobes[i].lerp(target, response)
		lobe.x = minf(lobe.x, envelope)
		_lobes[i] = lobe
	for material in _passes:
		material.set_shader_parameter("lobes", _lobes)

func clear() -> void:
	hide()
	elements.clear()
	elapsed_steps = 0.0
	_batch = -1
	_frame = -1
	_lobes.fill(Vector2.ZERO)
	for material in _passes:
		material.set_shader_parameter("lobes", _lobes)
