extends CanvasLayer
## The crystal atlas is drawn at the ReaderLight origin. The six flash peaks
## follow the atlas' facet groups from the base to the tip, two frames after
## each group starts gathering light.
const FACET_STARTS := [24.0, 27.0, 30.0, 34.0, 38.0, 42.0]
const FACET_HEIGHTS := [275.0, 228.0, 181.0, 134.0, 80.0, 30.0]
const LAST_LIT_FRAME := 48.0

@onready var _world: Node2D = get_parent()
@onready var _light: ShaderMaterial = $Exposure.material

func _ready() -> void:
	_world.visibility_changed.connect(_sync_visibility)

func _sync_visibility() -> void:
	if not _world.is_visible_in_tree():
		clear()

func set_crystal_frame(age: float) -> void:
	if age <= 0.0 or age >= LAST_LIT_FRAME or not _world.is_visible_in_tree():
		clear()
		return
	var charge := smoothstep(0.0, 24.0, age) * (1.0 - smoothstep(24.0, LAST_LIT_FRAME, age))
	var flash := 0.0
	var source_y := 121.0
	for i in FACET_STARTS.size():
		var t: float = age - FACET_STARTS[i]
		if t >= 0.0 and t < 6.0:
			var pulse := smoothstep(0.0, 2.0, t) * (1.0 - smoothstep(2.0, 6.0, t))
			if pulse > flash:
				flash = pulse
				source_y = FACET_HEIGHTS[i]
	# Coordinates in viewport space keep the source attached to the crystal
	# with expanded aspect ratios, integer scaling and SubViewport fixtures.
	var facet_uv := (_world.get_global_transform_with_canvas() * Vector2(66.0, source_y)) / _world.get_viewport_rect().size
	var crystal_uv := (_world.get_global_transform_with_canvas() * Vector2(66.0, 121.0)) / _world.get_viewport_rect().size
	_light.set_shader_parameter("viewport_extent", _world.get_viewport_rect().size)
	_light.set_shader_parameter("crystal_uv", crystal_uv)
	_light.set_shader_parameter("facet_uv", facet_uv)
	_light.set_shader_parameter("charge", charge)
	_light.set_shader_parameter("facet_flash", flash)
	show()

func clear() -> void:
	hide()
