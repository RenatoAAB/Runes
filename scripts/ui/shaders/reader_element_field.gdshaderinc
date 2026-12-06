uniform vec4 palette[5];
uniform vec2 lobes[5];

void elemental_field(vec2 uv, out vec3 tint, out float amount) {
	vec2 pixel = (uv - 0.5) * 144.0;
	vec2 diagonal = vec2(0.80, 0.60);
	vec2 axes = vec2(dot(pixel, diagonal), dot(pixel, vec2(-diagonal.y, diagonal.x)));
	float weight = 0.0;
	vec3 tint_sum = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		float offset = lobes[i].y;
		vec2 sigma = vec2(mix(21.0, 12.0, min(abs(offset) / 15.0, 1.0)), 18.0);
		vec2 d = (axes - vec2(offset, 0.0)) / sigma;
		float gaussian = exp(-0.5 * dot(d, d));
		float contribution = lobes[i].x * gaussian;
		weight += contribution;
		tint_sum += palette[i].rgb * contribution;
	}
	tint = tint_sum / max(weight, 0.0001);
	float edge = 1.0 - smoothstep(59.0, 71.0, max(abs(pixel.x), abs(pixel.y)));
	amount = min(weight, 1.0) * edge;
}
