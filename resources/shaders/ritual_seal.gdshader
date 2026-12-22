shader_type canvas_item;
render_mode unshaded;

// The artist's sprite is a full-stage layer. Sample its native pixel centres,
// keeping the outer stones and the click mask completely stationary.
uniform vec2 heart_px = vec2(547.5, 128.5);
uniform float beat = 0.0;
uniform float charge = 0.0;
uniform float wave = -1.0;
uniform float contraction = 0.0;
uniform float wake = 0.0;
uniform float eye_flash = 0.0;

varying vec4 modulation;
void vertex() {
	modulation = COLOR;
}

void fragment() {
	// One decision per source pixel at every integer window scale.
	ivec2 texel = ivec2(floor(UV / TEXTURE_PIXEL_SIZE));
	vec2 local = vec2(texel) + vec2(0.5) - heart_px;
	float d = length(local);
	float pull = 1.0 - smoothstep(16.0, 37.0, d);
	ivec2 offset = ivec2(round(local * contraction * pull * 0.145));
	vec4 ink = texelFetch(TEXTURE, texel + offset, 0);
	// Preserve the artist's turquoise inlays through the entire pulse.
	bool inlay = ink.g > ink.r + 0.23;
	if (!inlay && ink.a > 0.5 && d < 68.0) {
		float ripple = 1.0 - smoothstep(1.0, 8.0, abs(round(wave) - round(d)));
		// Mirror the right-hand pulse across the carved eye only.
		float phase_x = mix(abs(local.x), local.x, smoothstep(21.0, 25.0, d));
		float pulse = cos(beat - d * 0.119 + phase_x * 0.027);
		float flow = 0.5 + 0.5 * pulse;
		float strength = charge + flow * (0.29 + wake * 0.35) + ripple * 0.75;
		bool vein = ink.r > ink.g + 0.18;
		bool glyph = abs(ink.r - 98.0/255.0) < 0.007 && abs(ink.b - 101.0/255.0) < 0.007;
		if (vein || (glyph && wake + ripple > 0.48)) {
			// Keep the fastest change concentrated on the carved eye. The
			// outlying inscriptions answer more softly on the same beat.
			float eye = 1.0 - smoothstep(13.0, 21.0, d);
			float value = clamp(strength + eye * eye_flash * 0.55, 0.0, 1.0);
			vec3 red = vec3(96., 32., 44.) / 255.;
			if (value > 0.19) { red = vec3(130., 32., 49.) / 255.; }
			if (value > 0.40) { red = vec3(171., 31., 52.) / 255.; }
			if (value > 0.62) { red = vec3(211., 48., 57.) / 255.; }
			if (value > 0.88) { red = vec3(253., 96., 78.) / 255.; }
			ink.rgb = red;
		} else if (ripple > 0.3 && d < 39.0) {
			// A single cut of flat red crosses the inner plate.
			ink.rgb = mix(ink.rgb, vec3(0.93,0.24,0.21), 0.33);
		}
	}
	COLOR = ink * modulation;
}
