shader_type canvas_item;
render_mode unshaded, blend_add;
#include "res://scripts/ui/shaders/reader_element_field.gdshaderinc"

void fragment() {
	vec3 tint;
	float amount;
	elemental_field(UV, tint, amount);
	COLOR = vec4(0.15 * tint * amount, 1.0);
}
