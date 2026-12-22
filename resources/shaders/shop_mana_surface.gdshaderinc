// Palette zero is settled. Each following triplet belongs to one paid click.
uniform int mana_count = -1;
uniform vec4 mana_waves[16];
uniform vec4 mana_palette[51];

vec3 mana_surface(vec3 original, vec2 pixel) {
	if (mana_count < 0) { return original; }
	// The 12-frame sheet contains only the edge, ripples and fill.
	int channel = original.r < 0.25 ? 2 : (original.r > 0.68 ? 1 : 0);
	for (int i = mana_count - 1; i >= 0; i--) {
		vec3 wave = mana_waves[i].xyz;
		vec2 delta = (pixel - wave.xy) / vec2(1.0, 0.67);
		float dist = max(length(delta), 0.001);
		float width = 0.5 * max(abs(delta.x), abs(delta.y) / 0.67) / dist;
		float r = wave.z - dist;
		if (r < -width) { continue; }
		float phase = fract(atan(delta.y, delta.x) * 48.0 / TAU);
		bool dash = (abs(r) <= width && phase < 0.65)
			|| (abs(r - 11.5) <= width && fract(phase + 0.46) < 0.39)
			|| (abs(r - 23.0) <= width && fract(phase + 0.08) < 0.20);
		return mana_palette[(i + 1) * 3 + (dash && channel != 2 ? 1 : channel)].rgb;
	}
	return mana_palette[channel].rgb;
}
