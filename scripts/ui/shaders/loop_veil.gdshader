shader_type canvas_item;
render_mode unshaded;
// Pulls the captured screen into the hole. The page behind it is authored in
// negative, because the opening pass inverts the final image.
uniform sampler2D captured_screen : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D page : repeat_enable, filter_nearest;
uniform vec2 page_size = vec2(2048.0,360.0);
uniform vec2 logical = vec2(640.0,360.0);
uniform vec2 hole = vec2(320.0,180.0);
uniform float pull = 0.0;
uniform float spin = 0.0;

vec2 funnel(vec2 p) {
	vec2 d = p-hole;
	// Twist before measuring the border, so no piece detaches from the hole.
	float twist = 0.22*pull*(1.0-0.75*smoothstep(0.0,1.0,length(d)/(logical.x*0.61)));
	d = mat2(vec2(cos(twist),sin(twist)),vec2(-sin(twist),cos(twist)))*d;
	vec2 reach = max(vec2(d.x > 0.0 ? logical.x-hole.x : hole.x,d.y > 0.0 ? logical.y-hole.y : hole.y),vec2(1.0));
	vec2 n = abs(d)/reach;
	// Distance relative to the border: all four sides reach the hole together.
	float u = pow(pow(n.x,3.0)+pow(n.y,3.0),1.0/3.0);
	float k = 1.30*pull;
	float q = k*(1.0-smoothstep(0.05,0.45+k*4.5,u));
	return hole+d*(u+q)/max(u,0.002);
}

vec3 column(vec2 p) {
	vec2 d = p-logical*0.5;
	float radius = page_size.x/6.2831853;
	float u = clamp(d.x/radius,-0.985,0.985);
	float angle = asin(u);
	float bulge = 0.30*(1.0-cos(angle));
	float fade = smoothstep(0.55,0.97,abs(u));
	vec2 place = vec2((angle+spin)*radius,d.y*(1.0+bulge)+page_size.y*0.5);
	vec3 ink = vec3(0.0);
	if (place.y >= 0.0 && place.y < page_size.y) {
		// Where the curve compresses the page, gather the texels sharing a pixel.
		vec2 gather = vec2(min(1.0/cos(angle)-1.0,2.0),bulge);
		for (int i=0;i<6;i++) {
			vec2 texel = floor(place+gather*vec2(float(i/2)*0.5,float(i%2)));
			ink = max(ink,texture(page,(texel+0.5)/page_size).rgb);
		}
	}
	// Stepped shade at the rim shows the curve and keeps the middle white.
	float shade = floor(fade*4.0)/4.0*0.16;
	return max(ink*(1.0-fade*0.75),shade*vec3(1.05,0.80,0.72));
}

void fragment() {
	vec2 p = floor(UV*logical)+0.5;
	vec2 s = funnel(p);
	bool inside = s.x >= 0.0 && s.y >= 0.0 && s.x < logical.x && s.y < logical.y;
	COLOR = vec4(inside ? texture(captured_screen,(floor(s)+0.5)/logical).rgb : column(p),1.0);
}
