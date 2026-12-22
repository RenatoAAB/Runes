shader_type canvas_item;
uniform float amount : hint_range(0., 1.) = 0.0;

void fragment() {
	vec2 cell = floor(UV / TEXTURE_PIXEL_SIZE);
	float grain = fract(0.06711056 * cell.x + 0.00583715 * cell.y);
	float step_at = fract(52.982 * grain) * 0.86;
	if (amount < step_at) {
		COLOR.a = 0.0;
	} else if (amount - step_at < 0.12) {
		COLOR.rgb = vec3(0.63, 0.98, 0.86);
	}
}
