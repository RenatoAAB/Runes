shader_type canvas_item;
render_mode unshaded;
uniform sampler2D captured_screen : hint_screen_texture, repeat_disable, filter_nearest;
uniform bool opening_mode = false;
uniform bool impact_active = false;
uniform bool core_visible = false;
uniform float phase = 0.0;
uniform float elapsed = 0.0;
uniform vec2 corners[18];
uniform ivec3 corner_counts = ivec3(0);
uniform int colour_state = 0;
uniform float refraction_phase = 0.0;
uniform int giant_shape = -1;
uniform vec2 giant_center;
uniform bool cuts_enabled = false;
uniform float cut_strength = 0.0;
uniform float cut_seed = 0.0;
uniform float impact_strength = 0.0;
uniform float impact_key = 0.0;

float cut_random(float n) {
	return fract(sin(n*37.41+1.19)*19284.23);
}

vec3 chromatic_cuts(vec3 source,vec2 uv,vec2 pixel) {
	float bands = 1.0+floor(cut_strength*5.01);
	for (int i=0;i<6;i++) {
		if (float(i)>=bands) { break; }
		float key = cut_seed+float(i)*19.0;
		float y = (float(i)+0.18+0.64*cut_random(key+7.0))/bands;
		float x = 0.12+0.76*cut_random(key+1.0);
		if (cut_seed<1.5) {
			x = 0.475; y = 0.469;
		} else if (bands==1.0) {
			x = mix(0.33,0.67,cut_random(key)); y = mix(0.34,0.61,cut_random(key+3.0));
		}
		vec2 relative = floor(uv/pixel)-floor(vec2(x,y)/pixel);
		float height = 1.0+floor(cut_strength*(5.0+cut_random(key+8.0)));
		float width = 25.0+cut_strength*(214.0+cut_random(key+9.0)*65.0);
		if (abs(relative.x)>width*0.5 || relative.y<0.0 || relative.y>=height) { continue; }
		float dir = cut_random(key+5.0)>0.5 ? 1.0 : -1.0;
		float shift = dir*round(1.0+cut_strength*(5.0+cut_random(key+2.0)*2.5));
		float fringe = dir*floor(cut_strength*3.5);
		vec2 displaced = uv+vec2(shift,0.0)*pixel;
		vec3 cut = texture(captured_screen,displaced).rgb;
		cut.r = texture(captured_screen,displaced+vec2(fringe,0.0)*pixel).r;
		cut.b = texture(captured_screen,displaced-vec2(fringe,0.0)*pixel).b;
		if (relative.y<1.0 || relative.y>=height-1.0) {
			vec3 tint = dir>0.0 ? vec3(0.67,0.89,0.96) : vec3(0.88,0.42,0.75);
			cut = mix(cut,tint,0.035+cut_strength*0.19);
		}
		return mix(source,cut,min(1.0,0.72+cut_strength*0.8));
	}
	return source;
}

bool in_polygon(vec2 p, int shape) {
	int first = shape * 6;
	int corner_count = corner_counts[shape];
	bool inside = false;
	vec2 a = corners[first + max(corner_count-1,0)];
	for (int i=0;i<6;i++) {
		if (i >= corner_count) { break; }
		vec2 b = corners[first+i];
		if ((a.y>p.y)!=(b.y>p.y)) {
			float edge_x = a.x+(p.y-a.y)*(b.x-a.x)/(b.y-a.y);
			if (p.x<edge_x) { inside = !inside; }
		}
		a = b;
	}
	return inside;
}

vec3 refracted_colour(vec2 uv, vec2 pixel, int shape) {
	vec2 local = floor((uv-corners[shape*6])/pixel);
	float ridge = local.y + floor(local.x*0.32) + refraction_phase*3.2;
	float band = floor(ridge/7.0);
	float direction = mod(band,2.0)*2.0 - 1.0;
	float drift = sin(band*1.8 + float(shape)*0.93 + refraction_phase*1.7);
	vec2 bend = round(vec2(direction*(3.0+3.5*refraction_phase) + drift*2.0, drift*1.8));
	vec3 bent = texture(captured_screen,uv+bend*pixel).rgb;
	float value = dot(bent,vec3(0.27,0.56,0.17));
	vec3 teal = vec3(0.06,0.36,0.43);
	vec3 cyan = vec3(0.31,0.84,0.91);
	vec3 ice = vec3(0.88,0.98,1.00);
	vec3 light = mix(teal,cyan,smoothstep(0.035,0.43,value));
	light = mix(light,ice,smoothstep(0.32,0.80,value));
	// Thin specular ridges cross the refracted picture. The warmest pixels
	// sit on bright edges; darker detail remains visible between the folds.
	float seam = 1.0-step(1.0,mod(ridge,7.0));
	float gold = smoothstep(0.58,0.89,value) * (0.32+0.53*seam);
	light = mix(light,vec3(1.0,0.98,0.72),gold);
	return mix(light,vec3(1.0,1.0,0.91),seam*(0.38+0.35*value));
}

vec3 fractured_scene(vec2 uv,vec2 pixel) {
	vec2 p = (uv-giant_center)/pixel;
	float movement = refraction_phase;
	// Intersect two oblique fracture families, creating broad, uneven facets.
	float seam = p.y*0.86 + p.x*0.37 + 9.0*sin(p.x*0.024 - p.y*0.017) + 9.0*movement;
	float side = p.x*0.82 - p.y*0.49 + 12.0*sin(p.y*0.022) - 8.0*movement;
	float row = floor(seam/37.0);
	float column = floor(side/82.0);
	float key = row*1.71+column*2.34;
	float sign_x = mod(row+column,2.0)*2.0-1.0;
	float twist = sign_x*(0.36+0.16*sin(key)+0.16*movement);
	mat2 rotation = mat2(vec2(cos(twist),sin(twist)),vec2(-sin(twist),cos(twist)));
	vec2 piece = rotation*p*(0.86+0.22*cos(key+movement));
	// Each piece looks far enough across the framebuffer to dislocate real
	// symbols, lettering and architectural edges from their neighbours.
	piece += vec2(sign_x*(35.0+21.0*sin(key+movement*1.4)),23.0*cos(key*1.3-movement));
	vec2 source_uv = giant_center + round(piece)*pixel;
	vec3 image = texture(captured_screen,source_uv).rgb;
	float value = dot(image,vec3(0.27,0.56,0.17));
	value = clamp((value-0.42)*(1.05+0.15*sin(key))+0.41+0.045*cos(key),0.0,1.0);
	vec3 ink = vec3(0.025,0.12,0.19);
	vec3 teal = vec3(0.095,0.46,0.53);
	vec3 colour = mix(ink,teal,smoothstep(0.045,0.37,value));
	colour = mix(colour,vec3(0.46,0.86,0.91),smoothstep(0.28,0.69,value));
	colour = mix(colour,vec3(0.91,0.98,1.0),smoothstep(0.63,0.90,value));
	float lip = max(1.0-step(1.25,mod(seam,37.0)),1.0-step(1.0,mod(side,82.0)));
	float glint = smoothstep(0.67,0.94,value)*(0.35+0.55*lip);
	colour = mix(colour,vec3(1.0,0.97,0.70),glint);
	return mix(colour,vec3(0.94,1.0,1.0),lip*(0.26+0.38*value));
}

float hash(float value) {
	return fract(sin(value*37.19+2.71)*18456.17);
}

vec3 opening_colour(vec2 screen_uv,vec2 pixel) {
	// Express movement in the authored 640x360 canvas, including on a scaled window.
	
	float opening = 1.0-smoothstep(0.0,0.46,phase);
	float pull = 1.0-smoothstep(0.0,0.22,abs(phase-0.51));
	float closing = 1.0-smoothstep(0.0,0.11,abs(phase-0.79));
	float energy = impact_active ? 3.0 : opening*3.0 + pull*1.1 + closing*1.4;
	float beat = impact_active ? floor(elapsed*24.0) : floor(phase*32.0);
	vec2 shake = round(vec2(sin(beat*2.18+1.6),cos(beat*2.57+1.3))*energy);
	float row = floor(screen_uv.y/pixel.y/10.0);
	float noise = hash(row+floor(phase*17.0)*13.0);
	float band = step(0.68,noise);
	float strength = opening + 0.82*pull + 0.66*closing;
	float displacement = round((noise-0.75)*52.0*band*strength);
	vec2 uv = screen_uv + (shake+vec2(displacement,0.0))*pixel;
	vec3 view = texture(captured_screen,uv).rgb;
	float split = round((1.0+band*2.0)*strength);
	view.r = texture(captured_screen,uv+vec2(split*pixel.x,0.0)).r;
	view.b = texture(captured_screen,uv-vec2(split*pixel.x,0.0)).b;
	// Use exactly the visibility predicate that draws the local core.
	if (core_visible) {
		view = vec3(1.0) - view;
	}
	return view;
}

vec3 warning_colour(vec2 screen_uv,vec2 pixel) {
	vec2 uv = screen_uv;
	float split = 0.0;
	if (impact_strength > 0.0) {
		float beat = floor((1.0-impact_strength)*5.0);
		vec2 shake = vec2(cos(beat*2.7+impact_key),sin(beat*2.4+impact_key));
		float row = floor(uv.y/pixel.y/13.0);
		float noise = cut_random(row+beat*11.0+impact_key*5.0);
		float band = step(0.72,noise);
		uv += round(impact_strength*(shake*2.0+vec2(band*(noise-0.83)*55.0,0.0)))*pixel;
		split = round(impact_strength*(1.0+band));
	}
	vec3 source = texture(captured_screen,uv).rgb;
	if (split > 0.0) {
		source.r = texture(captured_screen,uv+vec2(pixel.x*split,0.0)).r;
		source.b = texture(captured_screen,uv-vec2(pixel.x*split,0.0)).b;
	}
	vec3 shown = cuts_enabled ? chromatic_cuts(source,uv,pixel) : source;
	if (colour_state != 0) {
		for (int shape=0;shape<3;shape++) {
			if (in_polygon(screen_uv,shape)) {
				if (colour_state == 1) {
					shown = vec3(1.0)-source;
				} else if (shape == giant_shape) {
					shown = fractured_scene(screen_uv,pixel);
				} else {
					shown = refracted_colour(screen_uv,pixel,shape);
				}
				break;
			}
		}
	}
	return shown;
}

void fragment() {
	vec2 pixel = SCREEN_PIXEL_SIZE * max(1.0,floor(1.0/(360.0*SCREEN_PIXEL_SIZE.y)+0.5));
	if (opening_mode) {
		COLOR = vec4(opening_colour(SCREEN_UV,pixel),1.0);
	} else {
		COLOR = vec4(warning_colour(SCREEN_UV,pixel),1.0);
	}
}
