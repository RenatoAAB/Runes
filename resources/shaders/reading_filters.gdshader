shader_type canvas_item;
render_mode unshaded, blend_disabled;

// History textures contain the last composed viewport, in back-buffer UVs.
// Reuse held poses verbatim. Never feed them through the effects again.
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D palette_tex : filter_nearest, repeat_disable;
uniform sampler2D echo_tex : filter_nearest, repeat_disable;
uniform sampler2D pose_tex : filter_nearest, repeat_disable;
uniform bool has_echo = false;
uniform bool has_pose = false;
uniform vec4 stage_rect = vec4(0.0, 0.0, 1.0, 1.0);

uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float fracture : hint_range(0.0, 1.0) = 0.0;
uniform float lighting : hint_range(0.0, 1.0) = 0.0;
uniform float stop_motion : hint_range(0.0, 1.0) = 0.0;

// The controller supplies actual contact and reader coordinates in stage pixels.
// No score, turn duration or number of notes is baked into this pass.
uniform vec2 focus = vec2(320.0, 180.0);
uniform vec2 note_center = vec2(320.0, 180.0);
uniform vec3 hue = vec3(0.30, 0.62, 0.78);
uniform float elapsed = 0.0;
uniform float age_s = 0.0;
uniform float strength = 0.0;
uniform int note_id = 0;
uniform float disturbance : hint_range(0.0, 1.0) = 0.0;
uniform float absorption : hint_range(0.0, 1.0) = 0.0;

const vec2 SIZE = vec2(640.0, 360.0);
const vec2 DIAL = vec2(547.0, 129.0);
const vec2 MID = vec2(315.0, 168.0);
const vec2 BOARD = vec2(304.0, 169.0);
const vec3 INK = vec3(.115, .080, .178);
const vec3 GOLD = vec3(1., .77, .32);
const vec3 CREAM = vec3(1., .94, .67);
const vec3 CYAN = vec3(.36, 1., .91);
const vec3 ROSE = vec3(1., .20, .42);

float sq(float a) { return a * a; }
float luma(vec3 v) { return dot(v, vec3(.262, .611, .127)); }
float hash(float x) { return fract(sin(x * 43.31 + 1.52) * 1973.951); }
float line(float d, float w) { return 1. - smoothstep(w - .65, w + .35, abs(d)); }

vec2 rotate_point(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

float octagon(vec2 v) {
	vec2 a = abs(v);
	return max(max(a.x, a.y), dot(a, vec2(.7071068)));
}

float box(vec2 v, vec2 b) {
	vec2 d = abs(v) - b;
	return max(d.x, d.y);
}

float border(vec2 p) {
	return min(min(p.x, 639. - p.x), min(p.y, 359. - p.y));
}

vec2 stage_uv(vec2 p) {
	vec2 local_uv = (clamp(floor(p), vec2(0.), SIZE - 1.) + .5) / SIZE;
	return stage_rect.xy + local_uv * stage_rect.zw;
}

vec3 pixel_at(vec2 p) {
	return texture(screen_tex, stage_uv(p)).rgb;
}

// Keep the level target, points and heat digits stable during the three
// spatial effects. Luminance protection avoids rectangular holes in lighting.
float protect(vec2 p) {
	float score = 1. - smoothstep(0., 9., box(p - vec2(303., 26.), vec2(74., 12.)));
	float target = 1. - smoothstep(0., 6., box(p - vec2(63., 150.), vec2(22., 9.)));
	float heat = 1. - smoothstep(0., 6., box(p - vec2(426., 43.), vec2(16., 12.)));
	return max(heat, max(score, target));
}

vec2 strike(vec2 p, float mask) {
	float kick = strength * (1. - smoothstep(.018, .125, age_s) - .38 * exp(-sq((age_s - .151) * 20.)));
	vec2 d = p - note_center;
	float r = length(d);
	float wave = exp(-sq((r - 880. * age_s) * .022)) * exp(-age_s * 3.) * strength;
	vec2 v = -(p - MID) * vec2(.009, .015) * kick;
	v += vec2(0., -1.8 * kick) - d / max(1., r) * (3.1 * wave);
	return round(v * pulse * smoothstep(1., 15., border(p)) * mask);
}

vec3 music(vec3 c, vec2 p, float mask) {
	vec2 delta = p - note_center;
	float r = length(delta);
	float v = octagon(delta);
	float y = luma(c);
	float dec = exp(-5.2 * age_s) * strength;
	float radius = 14. + age_s * 837.;
	float spread = (1. - smoothstep(.25, .55, age_s)) * strength;
	float ring = exp(-sq((r - radius) / 25.));
	float edge = max(0., y - luma(pixel_at(p + sign(delta) * 2.)));
	float counter = length(p - DIAL);
	float ripple = exp(-sq((counter - 19. - age_s * 249.) / 6.));
	float nearby = 1. - smoothstep(16., 71., r);
	float spark = 0.;
	if (r < 86. && dec > .01) {
		for (int j = 0; j < 8; j++) {
			float angle = float(j) * .785398 + float(note_id) * .47;
			vec2 q = rotate_point(delta, angle);
			float pos = 19. + float(j % 3) * 4. + 48. * (1. - exp(-age_s * 9.));
			spark += line(q.y, .7) * line(q.x - pos, 1. + 6. * exp(-age_s * 13.));
		}
	}
	float accents = (line(v - 17. - 60. * age_s, .83) + .38 * line(v - 21. - 60. * age_s, .7)) * dec;
	float relief = ring * (.05 + edge * 1.1) + .25 * ripple + .26 * line(r - radius, .82);
	float toll = exp(-sq((counter - 40.) * .045)) * dec;
	float glint = accents * .82 + min(spark, 1.) * dec * 1.4 + relief * spread + .27 * toll;
	float envelope = strength * (1. - smoothstep(.17, .65, age_s));
	vec3 warm = mix(GOLD, CREAM, .4 + .6 * y);
	vec3 res = c * (1. - .13 * envelope + .11 * dec + .09 * ring * spread);
	res += warm * (nearby * (.04 * envelope + .25 * dec) + (.012 + .055 * (1. - y)) * dec);
	res = mix(res, CREAM, clamp(glint, 0., 1.) * (.42 + .58 * smoothstep(.045, .26, y)));
	if (absorption > 0.) {
		float rr = octagon(p - focus);
		float bass = .22 * exp(-rr / 134.) + .7 * edge * exp(-rr / 240.);
		res += vec3(.34, .93, .83) * bass * absorption;
	}
	return mix(c, res, pulse * mask * (.38 + .62 * smoothstep(.18, .58, y)));
}

vec2 fracture_offset(vec2 p, float amount, float mask, out float crack, out float ghost) {
	float f = floor(elapsed * 16.);
	float band = floor((p.y + .37 * p.x) / 39.);
	float row = floor((p.x - .62 * p.y) / 73.);
	float h = hash(row * 10.1 + band * 19.2);
	float s = hash(f + band * 2.17 + row * .31);
	float island = step(.66, h) * smoothstep(.14, .93, disturbance);
	float seam = mod(p.y + .37 * p.x, 39.);
	float edge = mod(p.x - .62 * p.y, 73.);
	float tiny = floor((p.y + hash(f) * 6.) / 4.);
	float shear = step(.91, hash(tiny + f * 101.)) * (hash(tiny * 5.31 - f) - .5) * 36.;
	float drift = sin(elapsed * 4.032 + 81. * h) * 15.;
	float shutter = smoothstep(.15, .75, disturbance) * step(.68, hash(band * 1.63 + f * .15));
	vec2 shard = vec2((h - .5) * 19. + drift, (s - .5) * 6.);
	float throat = abs(length(p - BOARD) - 68. - disturbance * 252.);
	crack = mask * amount * (island * (1. - step(1., min(seam, edge))) * .85 + line(throat, 1.) * step(.67, h) * .32);
	ghost = mask * island * step(.37, s);
	return round((shard * island + vec2(shear + shutter * (s - .5) * 9., 0.)) * mask * amount);
}

vec3 unstable(vec3 c, vec2 p, float amount, float mask, float crack, float ghost, vec2 slip) {
	float sep = round((1.5 + 6. * amount) * mask * amount);
	float l = luma(c);
	vec3 col = mix(c, vec3(l) * vec3(.53, .61, .99) + vec3(.08, .0, .12), amount * .35);
	if (sep > 0.) {
		vec2 shift = vec2(sep, 0.);
		float left = luma(pixel_at(p - shift));
		float right = luma(pixel_at(p + shift));
		col += CYAN * max(0., left - l) * amount * .86 + ROSE * max(0., right - l) * amount;
	}
	col += vec3(.08, .01, .16) * amount * mask;
	if (has_echo && ghost > 0.) {
		vec2 echo_uv = stage_uv(p + vec2(1. + round(13. * amount), -2.5));
		vec3 prev = texture(echo_tex, echo_uv).rgb;
		col = mix(col, vec3(.6, .95, 1.) * prev.bgr, ghost * amount * .19);
		col += abs(luma(prev) - l) * amount * ghost * .09 * vec3(.59, .93, 1.);
	}
	return mix(col, mix(CYAN, ROSE, step(0., slip.x)), clamp(crack, 0., .88));
}

float dither4(vec2 p) {
	ivec2 q = ivec2(mod(floor(p), vec2(4.)));
	int k = (q.x & 1) * 2 + (q.y & 1) * 3;
	int l = ((q.x >> 1) & 1) * 2 + ((q.y >> 1) & 1) * 3;
	return (float((k % 4) * 4 + (l % 4)) + .5) / 16. - .5;
}

// Use the exact palette held by the scene. This search only runs with lighting on.
vec3 nearest_ink(vec3 c) {
	vec3 result = vec3(0.);
	float best = 8.;
	for (int i = 0; i < 64; i++) {
		vec3 col = texelFetch(palette_tex, ivec2(i, 0), 0).rgb;
		vec3 e = c - col;
		float d = dot(e * e, vec3(1., 1.18, .86)) + .38 * sq(luma(e));
		if (d < best) {
			best = d;
			result = col;
		}
	}
	return result;
}

vec3 illuminate(vec3 c, vec2 p, float protected_area) {
	vec2 v = p - focus;
	float r = octagon(v);
	vec2 n = v / max(length(v), 1.);
	float l = luma(c);
	float power = strength * exp(-age_s * 4.);
	float radius = 116. + 14. * sin(elapsed * 3.072) + power * 52.;
	float pool = 1. - smoothstep(9., radius * 1.55, r);
	float nearby = 1. - smoothstep(5., radius * .62, r);
	float noise = dither4(p);
	float facet = floor((pool + .017 * noise) * 5. + .5) / 5.;
	if (p.x < 112. && focus.x > 145.) { facet = 0.; }
	float on_dial = 1. - smoothstep(22., 72., length(p - DIAL));
	float crystal = 1. - smoothstep(47., 113., octagon((p - vec2(63., 141.)) * vec2(1., .57)));
	float emissive = max(on_dial, crystal);
	float dark = 1. - smoothstep(0., .44, l);
	float occlusion = smoothstep(.14, .54, l - luma(pixel_at(p - n * 3.)));
	float bevel = smoothstep(.09, .57, l - luma(pixel_at(p + n * 2.)));
	vec3 warm = mix(vec3(.41, .26, .52), hue, .50);
	vec3 ambient = c * vec3(.44, .33, .56) + vec3(.13, .09, .20) * .27 + warm * l * .19;
	ambient += .36 * emissive * c + hue * .086 * emissive;
	ambient += smoothstep(.50, .98, disturbance) * vec3(.16, .025, .0) * (.29 + l);
	vec3 lamp = c * (vec3(.67) + hue * .22) + hue * .125 + vec3(.048, .03, .015);
	vec3 col = mix(ambient, lamp, clamp(.04 + facet * .96, 0., 1.));
	col += hue * facet * (.084 + .09 * power) * (1. - l * .5);
	col += mix(hue, vec3(1.), .38) * nearby * (.06 + power * .07);
	col += hue * emissive * power * .20;
	col += bevel * (.07 + facet * .18) * mix(hue, vec3(.99, .93, .77), .26);
	col *= 1. - occlusion * (.23 + .19 * pool);
	col = mix(col, c * vec3(.84, .73, .92) + INK * .16, dark * .76);
	col = mix(col, c + .10 * hue, (1. - smoothstep(10., 24., r)) * .46);
	col = mix(col, c, protected_area * dark);
	col += noise * (.009 + .015 * facet) * smoothstep(.11, .54, l);
	return mix(c, nearest_ink(clamp(col, 0., 1.)), lighting);
}

// Integer offsets and a changing light angle, independent of physics and input.
vec2 puppet_offset(vec2 p, float mask) {
	float k = floor(elapsed * 10.);
	float t = k * .1;
	float tap = exp(-age_s * 8.) * strength;
	vec2 q = p - MID;
	vec2 tilt = vec2((hash(k + 9.) - .5) * 1.1, (hash(k + 7.) - .5) * 1.15);
	vec2 w = tilt + vec2(-q.y, q.x) * (.0031 * sin(t * 4.8) + .0025 * (hash(k) - .5));
	vec2 z = p - DIAL;
	w += (rotate_point(z, .041 * sin(t * 2.3) + tap * .092) - z) * (1. - smoothstep(58., 69., length(z)));
	vec2 tray = p - vec2(506., 303.);
	w += (rotate_point(tray, -.010 * cos(t * 4.) - .019 * tap) - tray + vec2(0., 1.3 * tap)) *
		(1. - smoothstep(53., 97., octagon(tray * vec2(.52, 1.))));
	w += vec2(1.45 * tap, 2.25 * tap);
	if (box(p - BOARD, vec2(100.)) < 0.) {
		vec2 cell = mod(p - vec2(204., 69.), 40.) - 20.;
		float a = age_s - distance(p - cell, note_center) * .0023;
		float spring = a >= 0. ? exp(-a * 8.) * cos(a * 20.) * strength : 0.;
		float hinge = sin(dot(p - cell, vec2(.35, .17)) + floor(t * 4.));
		vec2 motion = rotate_point(cell, .115 * spring + .023 * hinge) - cell + vec2(hinge * .74, 3. * spring);
		w += motion * (1. - smoothstep(13., 19., max(abs(cell.x), abs(cell.y))));
	}
	return round(w * stop_motion * mask * smoothstep(0., 12., border(p)));
}

vec3 paper(vec3 c, vec2 p, float mask) {
	float l = luma(c);
	vec2 ray = vec2(3. + round(1.1 * sin(floor(elapsed * 10.) * .35)), 4.);
	float under = smoothstep(.08, .4, l - luma(pixel_at(p - ray)));
	float raised = smoothstep(.1, .55, l - luma(pixel_at(p + vec2(1., 2.))));
	vec3 col = (c - .34) * 1.08 + .34;
	col *= vec3(1., .94, .83);
	col += vec3(.024, .009, .027) + .03 * dither4(p) * (.4 + l);
	col = mix(col, vec3(.20, .11, .17), under * .46);
	col += vec3(1., .83, .56) * raised * .142;
	col *= 1. - .20 * smoothstep(215., 385., length(p - MID));
	return mix(c, col, stop_motion * mask);
}

void fragment() {
	vec2 local = (SCREEN_UV - stage_rect.xy) / max(stage_rect.zw, vec2(.000001));
	bool inside = all(greaterThanEqual(local, vec2(0.))) && all(lessThan(local, vec2(1.)));
	bool hit = pulse > 0. && ((age_s < 1.25 && strength > 0.) || absorption > 0.);
	float amount = fracture * disturbance;
	if (!inside || (!hit && amount <= 0. && lighting <= 0. && stop_motion <= 0.)) {
		COLOR = texture(screen_tex, SCREEN_UV);
	} else if (stop_motion > 0. && has_pose) {
		COLOR = texture(pose_tex, SCREEN_UV);
	} else {
		vec2 p = floor(local * SIZE);
		float protected_area = protect(p);
		float mask = 1. - protected_area;
		vec2 pos = p;
		if (hit) { pos += strike(p, mask); }
		if (stop_motion > 0.) { pos += puppet_offset(p, mask); }
		vec2 slip = vec2(0.);
		float crack = 0.;
		float ghost = 0.;
		float coverage = 0.;
		if (amount > 0.) {
			float board = 1. - smoothstep(-3., 16., box(p - BOARD, vec2(100.)));
			coverage = mask * (1. - .83 * board) * smoothstep(2., 18., border(p));
			slip = fracture_offset(p, amount, coverage, crack, ghost);
			pos += slip;
		}
		vec3 c = pixel_at(pos);
		if (stop_motion > 0.) { c = paper(c, pos, mask); }
		if (lighting > 0.) { c = illuminate(c, pos, protected_area); }
		if (hit) { c = music(c, pos, mask); }
		if (amount > 0.) { c = unstable(c, pos, amount * mask, coverage, crack, ghost, slip); }
		COLOR = vec4(clamp(c, 0., 1.), 1.);
	}
}
