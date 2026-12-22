shader_type canvas_item;
render_mode unshaded;

uniform vec4 shadow : source_color = vec4(0.075, 0.051, 0.094, 0.56);
uniform int area_count = 0;
uniform vec4 areas[8];
varying vec2 board_position;

void vertex() {
	board_position = VERTEX;
}

void fragment() {
	float outside = 1.0;
	for (int i = 0; i < area_count; i++) {
		vec2 delta = abs(board_position - areas[i].xy) - areas[i].zw;
		float distance_to_target = length(max(delta, vec2(0.0)));
		outside = min(outside, smoothstep(3.0, 15.0, distance_to_target));
	}
	COLOR = vec4(shadow.rgb, shadow.a * COLOR.a * outside);
}
