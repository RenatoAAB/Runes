extends Node2D
## The two original buttons own input. This node only paints their shared shadow.

const HIT := Rect2(0, 312, 63, 48)
const CORNER := Vector2(0, 360)
const HOVER_TIME := 0.190
const CROSS_TIME := 0.320

var _to_shop: Button
var _to_panel: Button
var _shade := GradientTexture2D.new()
var _hover := 0.0
var _cross := 1.0


func attach(to_shop: Button, to_panel: Button = null) -> void:
	_to_shop = to_shop
	_to_panel = to_panel
	name = "ShopPassage"
	z_index = 100
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.42, 0.72, 1.0])
	ramp.colors = PackedColorArray([
		Color.BLACK, Color(0, 0, 0, 0.82), Color(0, 0, 0, 0.40), Color(0, 0, 0, 0)
	])
	_shade.width = 256
	_shade.height = 256
	_shade.fill = GradientTexture2D.FILL_RADIAL
	_shade.fill_from = Vector2(0, 1)
	_shade.fill_to = Vector2(1, 1)
	_shade.gradient = ramp
	_prepare(to_shop, "Ir à Loja")
	if to_panel:
		_prepare(to_panel, "Voltar ao Painel")
	_sync_visibility()


func _prepare(button: Button, destination: String) -> void:
	# Keep the original translated text, focus, shortcut and pressed connections.
	button.self_modulate.a = 0.0
	button.clip_text = true
	button.position = HIT.position
	button.size = HIT.size
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if button.accessibility_name.is_empty():
		button.accessibility_name = destination
	button.visibility_changed.connect(_sync_visibility)
	# Connected after the controller. Only respond to a successful change of view.
	button.pressed.connect(_crossed.bind(button))


func _sync_visibility() -> void:
	visible = _to_shop.is_visible_in_tree() or (_to_panel and _to_panel.is_visible_in_tree())
	set_process(visible)
	if not visible:
		_hover = 0.0
		_cross = 1.0
	queue_redraw()


func _crossed(source: Button) -> void:
	if visible and not source.is_visible_in_tree():
		cross()


func cross() -> void:
	_cross = 0.0
	_hover = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	var button := _to_shop if _to_shop.is_visible_in_tree() else _to_panel
	var active := button != null and not button.disabled and (button.is_hovered() or button.has_focus())
	var target := 1.0 if active else 0.0
	if _hover == target and _cross >= 1.0:
		return
	_hover = move_toward(_hover, target, delta / HOVER_TIME)
	_cross = minf(1.0, _cross + delta / CROSS_TIME)
	queue_redraw()


func _fog(extent: Vector2, opacity: float) -> void:
	draw_texture_rect(_shade, Rect2(CORNER - Vector2(0, extent.y), extent),
		false, Color(1, 1, 1, opacity))


func _draw() -> void:
	var amount := smoothstep(0.0, 1.0, _hover)
	if _cross < 1.0:
		_fog(Vector2(775, 595), 0.88 * sin(PI * smoothstep(0.0, 1.0, _cross)))
		amount = 1.0
	_fog(Vector2(53 + 11 * amount, 51 + 14 * amount), 0.94)
	_fog(Vector2(37 + 16 * amount, 38 + 12 * amount), 0.83 + 0.17 * amount)
