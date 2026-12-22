shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D captured_screen : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec2 viewport_extent = vec2(640.0, 360.0);
uniform vec2 crystal_uv;
uniform vec2 facet_uv;
uniform float charge = 0.0;
uniform float facet_flash = 0.0;

float falloff(vec2 uv, vec2 source, vec2 radius) {
	vec2 distance_to_source = (uv - source) * viewport_extent / radius;
	return 1.0 / (1.0 + dot(distance_to_source, distance_to_source));
}

void fragment() {
	vec4 scene = texture(captured_screen, SCREEN_UV);
	// All physical samples inside a native pixel share the same light.
	// Keep the scene sample untouched so text and input stay independent.
	vec2 light_uv = (floor(SCREEN_UV * viewport_extent) + 0.5) / viewport_extent;
	float mineral = falloff(light_uv, crystal_uv, vec2(310.0, 200.0));
	float facet = falloff(light_uv, facet_uv, vec2(240.0, 100.0));
	float stops = charge * (0.52 + 0.88 * mineral) + facet_flash * (0.29 + 0.84 * facet);
	vec3 gain = exp2(stops * vec3(0.85, 1.08, 1.16));
	// Raise material midtones while preserving the black outlines, white
	// highlights and glyph contrast of the original pixel art.
	vec3 exposed = scene.rgb * gain / (vec3(1.0) + scene.rgb * (gain - 1.0));
	COLOR = vec4(exposed, scene.a);
}
