extends Sprite2D
## The stone carries the rarity lights. The existing water sprite keeps its
## Aseprite animation and receives palette changes through its shadow shader.

const ELEMENTS := [GameEnums.Element.WATER, GameEnums.Element.EARTH,
	GameEnums.Element.SPIRIT, GameEnums.Element.AIR, GameEnums.Element.FIRE]
const RARITIES := [GameEnums.Rarity.COMMON, GameEnums.Rarity.UNCOMMON,
	GameEnums.Rarity.RARE, GameEnums.Rarity.EPIC, GameEnums.Rarity.LEGENDARY]
const GEMS := [Color("#c7dcd0"), Color("#91db69"), Color("#4d9be6"), Color("#a884f3"), Color("#f79617")]
const STONES := ["water", "earth", "soul", "air", "fire", "neutral"]
const START_RADIUS := [32.0, 18.0, 19.0, 20.0, 32.0, 47.0]
const TRAVEL := [211.0, 188.0, 197.0, 186.0, 212.0, 215.0]
const SPEED := 123.0
const MAX_WAVES := 16
const SYNC_ONLY := -2
# Each row maps the fill, fine ripple and dark edge of the original sheet.
const CLEAR := [Color("#8ff8e2"), Color("#c7dcd0"), Color("#0b8a8f")]
const TINTS := [
	[Color("#8fd3ff"), Color("#c7dcd0"), Color("#4d65b4")],
	[Color("#e6904e"), Color("#fbb954"), Color("#7a3045")],
	[Color("#a884f3"), Color("#eaaded"), Color("#6b3e75")],
	[Color("#c7dcd0"), Color("#ffffff"), Color("#7f708a")],
	[Color("#fca790"), Color("#fdcbb0"), Color("#e83b3b")],
]
const STRONG := [Color("#4d9be6"), Color("#9e4539"), Color("#905ea9"), Color("#b2cbe0"), Color("#f68181")]

class Wave:
	var center: Vector2
	var stone: int
	var distance := 0.0
	var colors: Array

@onready var water: AnimatedSprite2D = $"../FountainWater"
var last_pedestal := ""
var _waves: Array[Wave] = []
var _rarity := {}
var _weights := {}
var _settled := CLEAR
var _geometry := PackedVector4Array()
var _palette := PackedColorArray()

var _flash := Sprite2D.new()
var _highlights := {}
var _flash_time := 0.0

func _ready() -> void:
	_flash.centered = false
	_flash.z_index = 2
	_flash.hide()
	add_child(_flash)
	_geometry.resize(MAX_WAVES)
	_palette.resize(3 * (MAX_WAVES + 1))
	visibility_changed.connect(_visibility_changed)
	set_process(is_visible_in_tree())

func active_wave_count() -> int:
	return _waves.size()

func _visibility_changed() -> void:
	if not is_visible_in_tree():
		if not _waves.is_empty():
			_settled = _waves.back().colors
		_waves.clear()
		_flash.hide()
		last_pedestal = ""
	set_process(is_visible_in_tree())
	_upload()

func sync(manager: ShopManager, element: int = SYNC_ONLY) -> void:
	_rarity = manager.get_current_rarity_probabilities()
	queue_redraw()
	var changed := _weights != manager.elemental_weights
	_weights = manager.elemental_weights.duplicate()
	if element == SYNC_ONLY or not is_visible_in_tree():
		if changed:
			_waves.clear()
			_settled = _mix()
	else:
		var wave := Wave.new()
		wave.stone = 5 if element == -1 else ELEMENTS.find(element)
		last_pedestal = STONES[wave.stone]
		# Use the physical stone center. The hover shader pads it symmetrically.
		var panel := get_node("../Panels/" + last_pedestal) as Sprite2D
		wave.center = panel.position + panel.get_rect().get_center()
		_flash_stone(panel)
		wave.colors = _mix()
		if _waves.size() == MAX_WAVES:
			_settled = _waves.pop_front().colors
		_waves.append(wave)
		set_process(true)
	_upload()

func _flash_stone(panel: Sprite2D) -> void:
	# Only the three highlighted colors of the approved stone change on payment.
	# Keep the panel texture, hover outline and input geometry untouched.
	if not _highlights.has(panel.name):
		var image := panel.texture.get_image()
		image.convert(Image.FORMAT_RGBA8)
		const FLASH := {0xfca790ff: Color("#fdcbb0"), 0xfdcbb0ff: Color.WHITE, 0xe83b3bff: Color.WHITE}
		for y in image.get_height():
			for x in image.get_width():
				var pixel := image.get_pixel(x, y).to_rgba32()
				image.set_pixel(x, y, FLASH.get(pixel, Color.TRANSPARENT))
		_highlights[panel.name] = ImageTexture.create_from_image(image)
	_flash.texture = _highlights[panel.name]
	_flash.position = panel.position + panel.get_rect().position
	_flash_time = 0.30
	_flash.show()

func _mix() -> Array:
	if _weights.is_empty():
		return CLEAR
	var minimum: float = _weights.values().min()
	var excess := 1.0 - 5.0 * minimum
	if excess <= 0.000001:
		return CLEAR
	var result := []
	var strength := maxf(0.0, (excess - 0.25) / 0.75)
	for channel in 3:
		var pigment := Color(0, 0, 0, 0)
		for i in ELEMENTS.size():
			var tint: Color = TINTS[i][channel]
			if channel == 0:
				tint = tint.lerp(STRONG[i], strength)
			pigment += tint * ((_weights[ELEMENTS[i]] - minimum) / excess)
		result.append(CLEAR[channel].lerp(pigment, minf(1.0, excess * 4.0)))
	return result

func _process(delta: float) -> void:
	if _flash.visible:
		_flash_time -= delta
		if _flash_time <= 0.0:
			_flash.hide()
	for wave in _waves:
		wave.distance += SPEED * delta
	# A fully propagated newer click supersedes all older ones.
	for i in range(_waves.size() - 1, -1, -1):
		if _waves[i].distance >= TRAVEL[_waves[i].stone]:
			_settled = _waves[i].colors
			_waves = _waves.slice(i + 1)
			break
	if _upload() and _waves.is_empty():
		set_process(false)

func _upload() -> bool:
	# RoomLighting builds its water mask after the first two frames.
	if not is_instance_valid(water) or not water.material is ShaderMaterial:
		return false
	var receiver := water.material as ShaderMaterial
	for j in 3:
		_palette[j] = _settled[j]
	for i in _waves.size():
		var wave := _waves[i]
		_geometry[i] = Vector4(wave.center.x, wave.center.y, START_RADIUS[wave.stone] + wave.distance, 0.0)
		for j in 3:
			_palette[3 * (i + 1) + j] = wave.colors[j]
	receiver.set_shader_parameter("mana_palette", _palette)
	receiver.set_shader_parameter("mana_waves", _geometry)
	receiver.set_shader_parameter("mana_count", _waves.size())
	return true

func _draw() -> void:
	for i in RARITIES.size():
		var probability: float = _rarity.get(RARITIES[i], 0.0)
		if probability <= 0.0:
			continue
		var radius := 1 + int(probability >= 0.10) + int(probability >= 0.20) + int(probability >= 0.35)
		for dy in range(-radius, radius + 1):
			var half_width := radius - absi(dy)
			draw_rect(Rect2(296 + i * 12 - half_width, 40 + dy, 2 * half_width + 1, 1), GEMS[i])
