shader_type canvas_item;

// Lighting is painted into the same pixels as the tube. The upper left
// faces the panel, the lower right shares the garnet side of its frame.
uniform float surface_y = 260.0;
uniform float flame_time = -1.0;
varying vec4 ink;

void vertex() {
	ink = COLOR;
}

const vec3 LINE = vec3(46.,34.,47.) / 255.;
const vec3 SIDE = vec3(131.,28.,93.) / 255.;
const vec3 FACE = vec3(195.,36.,84.) / 255.;
const vec3 EDGE = vec3(240.,79.,120.) / 255.;
const vec3 TOP = vec3(252.,167.,144.) / 255.;
const vec3 MOLTEN = vec3(251.,107.,29.) / 255.;
const vec3 LIT = vec3(249.,194.,43.) / 255.;

void fragment() {
	// The atlas for the ruby digits and the discharge are separate draws.
	ivec2 size = textureSize(TEXTURE, 0);
	if (size == ivec2(51,260)) {
		vec4 pigment = texture(TEXTURE, UV);
		vec2 p = floor(UV * vec2(size));
		float row = mod(p.y - 65., 44.);
		bool hot = p.y >= surface_y;
		vec3 paint;
		if (pigment.g > 0.56 && pigment.r > 0.94) {
			// The hot face stays broad. A single line catches the crystal light.
			paint = p.x == 12. || p.y == surface_y ? LIT : MOLTEN;
			if (flame_time >= 0.0 && hot && p.x > 12. && p.y > surface_y) {
				// Two streams of gold rise through the lava, clipped by its painted alpha.
				float t = flame_time;
				float y = p.y + 23.0 * t;
				float x = p.x - 15.5 + 0.85 * sin(y * 0.29 - t * 2.0);
				float tongues = sin(x * 1.34 + 0.65 * sin(y * 0.37) + t * 3.0);
				float roll = sin(y * 0.41 + tongues * 1.5) + 0.6 * sin(0.23 * y - x * 1.25 + 2.0 * t);
				float fire = roll + 0.62 * tongues - 0.17 * abs(x);
				float core = smoothstep(-0.45, 0.45, fire);
				paint = mix(MOLTEN, LIT, core);
			}
		} else if (row < 7.) {
			// The joint shares the panel's colour breaks, no glossy metal rings.
			paint = row < 1. || row >= 6. || p.x < 9. || p.x > 21. ? LINE :
				(row == 1. ? EDGE : (row < 4. && p.x < 20. ? FACE : SIDE));
		} else {
			paint = p.x <= 10. ? EDGE : (p.x == 11. ? FACE : SIDE);
			if (p.x >= 20. || row == 7.) { paint = LINE; }
			if (hot && p.x == 11.) { paint = TOP; }
		}
		COLOR = vec4(paint, pigment.a) * ink;
	}
}
