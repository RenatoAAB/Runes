shader_type canvas_item;
render_mode unshaded;

// Print on transparent paper. Local canvas units lock the hatching to the
// portrait when the page scrolls or the game is enlarged by an integer scale.
uniform vec4 ink : source_color = vec4(0.1804, 0.1333, 0.1843, 1.0);
varying vec2 print_position;

void vertex() {
	print_position = VERTEX;
}

float tone(vec3 c) {
	return dot(c, vec3(0.26, 0.59, 0.15));
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	vec2 dx = vec2(TEXTURE_PIXEL_SIZE.x, 0.0);
	vec2 dy = vec2(0.0, TEXTURE_PIXEL_SIZE.y);
	vec4 left = texture(TEXTURE, UV - dx);
	vec4 right = texture(TEXTURE, UV + dx);
	vec4 above = texture(TEXTURE, UV - dy);
	vec4 below = texture(TEXTURE, UV + dy);
	float value = tone(source.rgb);
	float surround = min(min(left.a, right.a), min(above.a, below.a));
	float neighbor = max(max(tone(left.rgb), tone(right.rgb)), max(tone(above.rgb), tone(below.rgb)));
	// Draw on the darker side of internal edges only, preserving fine counters.
	float edge = max(1.0 - surround, smoothstep(0.08, 0.30, neighbor - value));
	vec2 p = floor(print_position);
	float hatch = 1.0 - step(1.0, mod(p.x + p.y, 3.0));
	float cross_line = 1.0 - step(1.0, mod(p.x - p.y, 4.0));
	float dark = 1.0 - smoothstep(0.12, 0.62, value);
	float coverage = 0.025 + 0.12 * dark;
	coverage += hatch * (0.18 + 0.34 * dark) + cross_line * dark * 0.24;
	coverage = max(coverage, (1.0 - smoothstep(0.125, 0.225, value)) * 0.88);
	coverage = max(coverage, 0.96 * edge);
	COLOR = vec4(ink.rgb, ink.a * COLOR.a * min(1.0, coverage));
}
