shader_type canvas_item;
render_mode unshaded, blend_mul;
#include "res://scripts/ui/shaders/reader_element_field.gdshaderinc"

void fragment() {
	vec3 tint;
	float amount;
	elemental_field(UV, tint, amount);
	vec3 transmission = mix(vec3(1.0), 0.76 + 0.16 * tint, amount);
	COLOR = vec4(transmission, 1.0);
}
