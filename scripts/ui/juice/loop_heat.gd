extends Node2D

## A heated seam runs along the stone's inner rim. The rune's own material
## handles the heat on its glyph, including when the reader lifts it.
const COPPER := Color("#a83c25")
const ORANGE := Color("#ff833e")
const IVORY := Color("#ffe7a1")

var heat := 0.0
var target := 0.0
var phase := 0.0
var cell_seed := 0
func _ready() -> void:
	z_index = 3

func update_heat(repeats: int, coord: Vector2i) -> void:
	target = clampf(float(repeats - 1) / (InfiniteLoopDetector.MIN_REPETITIONS - 2), 0.0, 1.0)
	cell_seed = coord.x * 3 + coord.y * 7

func _process(delta: float) -> void:
	heat = move_toward(heat, target, delta * 3.5)
	phase += delta
	var slot := get_parent() as SlotUI
	if slot and slot.rune_ui:
		slot.rune_ui.loop_heat = heat
		if slot._mana_material:
			slot._mana_material.set_shader_parameter("loop_churn", heat)
	queue_redraw()

func _draw() -> void:
	var hot := COPPER.lerp(ORANGE, heat)
	var edge := hot.lerp(IVORY, heat * heat)
	var pulse := 0.90 + 0.10 * sin(phase * 7.0 + cell_seed)
	for i in range(4):
		var inset := 2 + i
		var extent := 40 - 2 * inset
		var tint := hot
		tint.a = heat * (0.96 - i * 0.16) * pulse
		draw_rect(Rect2(-20 + inset, -20 + inset, extent, extent), tint, false, 1.0)
	draw_rect(Rect2(-17,-17,34,34),Color(edge,heat * heat * pulse * 0.83),false,1.0)
	# Individual incandescent motes lift from the lower and side edges.
	for i in range(floori(heat * 8.0)):
		var life := fposmod(phase * (0.8 + i * 0.06) + i * 0.43 + cell_seed * 0.11, 1.0)
		var x := -15 + posmod(i * 11 + cell_seed, 31)
		var y := 17 - floori(life * (10 + i * 2))
		draw_rect(Rect2(x, y, 1, 1 + int(heat > 0.75 and i % 3 == 0)), Color(edge, (1.0 - life) * heat))
