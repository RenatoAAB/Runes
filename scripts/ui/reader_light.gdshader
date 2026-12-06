shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/ui/shaders/reader_element_field.gdshaderinc"

uniform vec2 heading = vec2(1.0, 0.0);
uniform float speed = 0.0;
uniform float pull = 0.0;
uniform float impact = 0.0;
uniform float strength = 1.0;
uniform float breath = 0.0;

void fragment() {
	vec2 p = floor(UV * 54.0) - vec2(27.0);
	float u = dot(p, heading);
	float v = dot(p, vec2(-heading.y, heading.x));
	float width = 7.0 + breath;
	float along = u < 0.0 ? width + min(17.0, speed * (0.22 + 0.46 * pull)) : width + min(2.0, speed * 0.13);
	float side = width - 0.8 - min(2.4, speed * 0.085);
	if (impact > 0.0) {
		along = 11.0 + 3.0 * impact;
		side = 12.0 + 3.0 * impact;
	}
	vec2 ellipse = vec2(u / along, v / side);
	float r = dot(ellipse, ellipse);
	vec4 ink = vec4(0.0);
	if (r < 0.082) { ink = vec4(255., 255., 255., 255.); }
	else if (r < 0.22) { ink = vec4(143., 248., 226., 250.); }
	else if (r < 0.39) { ink = vec4(48., 225., 185., 245.); }
	else if (r < 0.56) { ink = vec4(11., 138., 143., 224.); }
	else if (r < 0.74) { ink = vec4(77., 101., 180., 170.); }
	else if (r < 0.88) { ink = vec4(77., 101., 180., 112.); }
	else if (r < 1.0) { ink = vec4(77., 155., 230., 55.); }
	COLOR = ink / 255.0;
	if (r < 1.0) {
		// Sample the same soft field on the smaller scale of the moving light.
		vec3 tint;
		float amount;
		elemental_field(vec2(0.5) + p / 48.0, tint, amount);
		float value = max(COLOR.r, max(COLOR.g, COLOR.b));
		float core = 1.0 - smoothstep(0.02, 0.22, r);
		vec3 emission = value * mix(tint, vec3(1.0), 0.08 + 0.20 * core);
		COLOR.rgb = mix(COLOR.rgb, emission, 1.0 - exp(-2.9 * amount));
		// Lift the core and its colored halo with the very same beat envelope.
		float flare = amount * (0.70 + 0.30 * core);
		COLOR.rgb += (vec3(1.0) - COLOR.rgb) * flare * (0.30 + 0.52 * tint);
		COLOR.a += (1.0 - COLOR.a) * flare * 0.40;
	}
	COLOR.a *= strength;
}
