extends ColorRect
## Folhas desenhadas sob os grimórios. A sombra cobre a sala, mas não o livro aberto.
const SHEET := preload("res://sprites/ui/grimoire_shelf/luar.res")
const SOUND := preload("res://scripts/tutorial/cientista/eclipse_05a.res")
const TILE := Vector2(288, 110)
const FPS := 20
# Meia largura da abertura em pixels, medida na arte de cada quadro.
const GAP := [0, 0, 1, 2, 4, 6, 8, 11, 14, 18, 21, 25, 29, 34, 38, 43, 48, 53, 58, 63, 69, 74, 78, 82, 86, 89, 93, 97, 101, 105, 109, 113, 117, 120, 123, 125, 128, 130, 132, 134, 136, 138, 139, 141, 142, 143, 143, 144, 144]
const SHADE := """
shader_type canvas_item;
render_mode unshaded;
uniform float amount = 0.0;
void fragment(){
	float d = abs(UV.x - .5);
	float r = amount * (.32 + UV.y * .48);
	float fade = smoothstep(.48, 1., amount);
	float front = 1. - smoothstep(r - .08, r + .06, d);
	float depth = mix(.19, .26, smoothstep(.44, .94, UV.y));
	float light = front * smoothstep(.02, .62, amount);
	COLOR = vec4(.047, .037, .108, depth * (1. - fade) * (1. - .85 * light));
}
"""
var frame := 0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = get_parent().size
	var shade := ShaderMaterial.new()
	shade.shader = Shader.new()
	shade.shader.code = SHADE
	material = shade

func draw_panels(shelf: Control) -> void:
	var origin := Vector2(frame % 7, frame / 7) * TILE
	shelf.draw_texture_rect_region(SHEET, Rect2(Vector2(176, 0), TILE), Rect2(origin, TILE))

func open() -> void:
	var sound := AudioStreamPlayer.new()
	sound.stream = SOUND
	sound.bus = &"SFX"
	add_child(sound)
	sound.play()
	var motion := create_tween()
	motion.tween_method(_advance, 0.0, float(GAP.size() - 1), SOUND.get_length())
	await motion.finished

func _advance(value: float) -> void:
	var next := floori(value)
	if next == frame:
		return
	frame = next
	material.set_shader_parameter("amount", GAP[frame] / 144.0)
	get_parent().queue_redraw()
