extends Button
## Alpha-aware furnace activation; the existing ShopUI signal owns the purchase.
const OUTLINE := preload("res://resources/shaders/outline_hover.gdshader")
@export_group("Overclock presentation")
@export var dim_color := Color("#a14a3f")
@export var bright_color := Color("#ffcf6b")
@export_range(0.2,5.0,0.1) var pulse_period := 1.6
var furnace: Sprite2D
var source_image: Image
var outline: ShaderMaterial
var markers: Array[Sprite2D] = []
var hovered := false
var elapsed := 0.0
var shop: ShopUI
var _tooltip: TooltipManager
var _page: Dictionary
var _page_state: Array = []

func _ready() -> void:
	shop = get_parent() as ShopUI
	mouse_entered.connect(_entered)
	mouse_exited.connect(_exited)
	shop.visibility_changed.connect(_visibility_changed)
	_setup_art.call_deferred()

func _setup_art() -> void:
	_tooltip = get_tree().get_first_node_in_group("tooltip_manager")
	furnace = shop.get_node("FountainArt/Furnace")
	source_image = furnace.texture.get_image()
	source_image.convert(Image.FORMAT_RGBA8)
	position = furnace.position
	size = source_image.get_size()
	text = ""
	for state in ["normal","hover","pressed","focus","disabled","hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var padded := Image.create(source_image.get_width()+4, source_image.get_height()+4, false, Image.FORMAT_RGBA8)
	padded.fill(Color.TRANSPARENT)
	padded.blit_rect(source_image, Rect2i(Vector2i.ZERO,source_image.get_size()),Vector2i(2,2))
	furnace.texture = ImageTexture.create_from_image(padded)
	furnace.position -= Vector2(2,2)
	outline = ShaderMaterial.new()
	outline.shader = OUTLINE
	outline.set_shader_parameter("outline_width",1.0)
	outline.set_shader_parameter("outline_color",bright_color)
	outline.set_shader_parameter("show_outline",false)
	furnace.material = outline
	for point in [Vector2(128,157),Vector2(128,200)]:
		var marker := Sprite2D.new()
		marker.texture = load("res://sprites/scenes/shop/furnace-benches/overclock-sigil.png")
		marker.centered = false
		marker.position = point
		marker.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		marker.visible = false
		shop.add_child(marker)
		markers.append(marker)

func _has_point(point: Vector2) -> bool:
	if not source_image:
		return false
	var pixel := Vector2i(point.floor())
	return Rect2i(Vector2i.ZERO,source_image.get_size()).has_point(pixel) and source_image.get_pixelv(pixel).a > 0.08

func _entered() -> void:
	hovered = true
	elapsed = 0.0
	_update_tooltip()

func _exited() -> void:
	hovered = false
	_clear_tooltip()

func _visibility_changed() -> void:
	if not shop.is_visible_in_tree():
		hovered = false
		_clear_tooltip()

func _update_tooltip() -> void:
	if not _tooltip or not shop.shop_manager:
		return
	var used := shop.shop_manager.overclock_purchased_this_round
	var state := [used, disabled]
	if _page_state != state:
		_page_state = state
		_page = NotebookContent.overclock(used, disabled)
	_tooltip.show_shop_action(self, _page)

func _clear_tooltip() -> void:
	if _tooltip:
		_tooltip.clear_shop_action(self)

func _process(delta: float) -> void:
	if not outline:
		return
	elapsed += delta
	var active := hovered and shop.is_visible_in_tree() and not disabled
	outline.set_shader_parameter("show_outline",active)
	var color := dim_color.lerp(bright_color,0.5-0.5*cos(TAU*elapsed/pulse_period))
	for marker in markers:
		marker.visible = active
		marker.modulate = color
	if hovered:
		_update_tooltip()
