shader_type canvas_item;
// One-pixel warm outline inside the authored transparent margin.
// A petrified pool can grip the existing silhouette, independently of focus.
uniform vec2 mineral_contact = vec2(0.0); // fill, stress
uniform float focus_time = 0.0;
uniform float lift_pixels = 0.0;
uniform vec2 soul_offset = vec2(0.0);
uniform bool spent = false;
uniform bool outline = true;
uniform float lesson_light = -1.0;
uniform float ember = -1.0;
uniform float loop_heat = 0.0;
varying vec4 body_modulation;
void vertex() {
    body_modulation = COLOR;
    VERTEX += soul_offset;
    VERTEX.y -= lift_pixels;
}
float in_bounds(vec2 uv) {
    return float(all(greaterThanEqual(uv, vec2(0.0))) && all(lessThanEqual(uv, vec2(1.0))));
}
// A handful of tapered tongues cross the silhouette, rather than a border
// around the texture's rectangular extent. Keep the central sigil uncovered.
vec4 grip(vec2 p, vec2 axis, float across, float height, float depth, vec4 ink) {
    if (depth > 6.0) return ink;
    float wave = mineral_contact.x * 71. - 6. - ((p.x + 4.) * .56 + 36. - p.y);
    float rise = smoothstep(0., 13., wave);
    float flank = across + floor((depth + 1.) * .38) * (axis.x - axis.y);
    float tip = floor((height + 1.) * rise - abs(flank) * .95) - depth;
    if (rise < .12 || tip < .0 || depth < -2. || abs(flank) > height + 1.) return ink;
    // A dark contact, pale crest and a shaded side give each tongue a
    // raised edge where it grips the rock. It fades back into the basin.
    vec3 glaze = vec3(166., 209., 222.);
    if (tip < 1.) glaze = vec3(65., 77., 110.);
    else if (flank > 1.5) glaze = vec3(92., 127., 155.);
    else if (flank > .5) glaze = vec3(126., 175., 202.);
    else if (flank == 0. || tip < 2.) glaze = vec3(220., 249., 238.);
    if (depth <= 0. && tip < 1.) return ink;
    if (depth == -2.) {
        if (abs(flank) > 1.) return ink;
        glaze = flank > 0. ? vec3(126., 175., 202.) : vec3(179., 216., 222.);
    }
    glaze += vec3(51., 34., 31.) * mineral_contact.y;
    return vec4(glaze / 255., 1.);
}

void fragment() {
    vec2 uv = UV;
    vec4 body = texture(TEXTURE, clamp(uv, vec2(0.0), vec2(1.0))) * in_bounds(uv);
    if (spent) {
        float luminance = dot(body.rgb, vec3(0.299, 0.587, 0.114));
        body.rgb = mix(body.rgb, vec3(luminance), 0.12) * 0.90;
    }
    vec2 east = uv + vec2(TEXTURE_PIXEL_SIZE.x,0.0);
    vec2 west = uv - vec2(TEXTURE_PIXEL_SIZE.x,0.0);
    vec2 south = uv + vec2(0.0,TEXTURE_PIXEL_SIZE.y);
    vec2 north = uv - vec2(0.0,TEXTURE_PIXEL_SIZE.y);
    float neighbors = max(max(texture(TEXTURE,east).a*in_bounds(east),texture(TEXTURE,west).a*in_bounds(west)),max(texture(TEXTURE,south).a*in_bounds(south),texture(TEXTURE,north).a*in_bounds(north)));
    float light = 0.86 + 0.14 * (0.5 + 0.5 * cos(focus_time * 12.56637));
    vec4 edge = vec4(vec3(1.0,0.95,0.80)*light, neighbors);
    if (loop_heat > 0.0) {
        float value = dot(body.rgb, vec3(0.30, 0.56, 0.14));
        vec3 copper = mix(vec3(0.24, 0.035, 0.045), vec3(1.0, 0.40, 0.12), smoothstep(0.05, 0.52, value));
        vec3 incandescent = mix(copper, vec3(1.0, 0.95, 0.70), smoothstep(0.36, 0.78, value) * loop_heat);
        body.rgb = mix(body.rgb, incandescent, 0.88 * loop_heat);
    }
    if ((lesson_light >= 0. || ember >= 0.) && body.a > .5) {
        vec2 p = floor(uv / TEXTURE_PIXEL_SIZE);
        vec3 raw = texture(TEXTURE,uv).rgb;
        float v = dot(raw, vec3(.28,.56,.16));
        float relief = smoothstep(.20,.39,v);
        float paint = smoothstep(.22,.59,max(raw.r,raw.g));
        if (lesson_light >= 0.) {
            float x = p.x + floor(p.y*.38);
            float d = abs(x - floor(mix(-6.,50.,lesson_light)));
            float sweep = (1.-step(7.,d))*.20 + (1.-step(4.,d))*.33 + (1.-step(2.,d))*.37;
            vec3 mint = mix(vec3(.25,.89,.78),vec3(.95,1.,.85),smoothstep(.40,.68,v));
            float incision = max(step(.5,v),step(.75,raw.r)*step(raw.g,.30));
            body.rgb = mix(body.rgb, mint, sweep*relief*(.36+.53*incision));
        }
        if (ember >= 0.) {
            // A low red glow gathers in the cut as the reservoir empties.
            float band = abs(p.y - floor(mix(30.,-2.,ember)) + floor((p.x-14.)*.2));
            float wave = (1.-step(8.,band))*.28 + (1.-step(4.,band))*.42 + (1.-step(2.,band))*.27;
            float envelope = smoothstep(.0,.13,ember)*(1.-smoothstep(.53,1.,ember));
            float cut = step(.64,raw.r)*step(raw.g,.39);
            vec3 coal = mix(vec3(.96,.33,.09),vec3(1.,.76,.17),cut);
            vec3 hot = mix(coal,vec3(1.,.98,.60),cut*wave);
            body.rgb = mix(body.rgb, hot, paint*envelope*(.20+.56*cut+wave*.47));
        }
    }
    COLOR = outline ? mix(edge, body, body.a) : body;
    if (mineral_contact.x > 0.) {
        vec2 p = floor(uv / TEXTURE_PIXEL_SIZE) + .5;
        vec2 d = p - .5 / TEXTURE_PIXEL_SIZE;
        vec2 axis;
        float across;
        float height;
        if (abs(d.x) > abs(d.y)) {
            axis = vec2(sign(d.x), 0.);
            across = p.y - (d.x < 0. ? 18.5 : 14.5);
            height = d.x < 0. ? 3.3 : 2.8;
        } else {
            axis = vec2(0., sign(d.y));
            across = p.x - (d.y < 0. ? 11.5 : (p.x < 16. ? 10.5 : 20.5));
            height = d.y < 0. ? 1.3 : (p.x < 16. ? 3.8 : 2.5);
        }
        if (abs(across) <= 5. && max(abs(d.x), abs(d.y)) >= 7.) {
            bool inside = body.a > .5;
            float depth = 8.0;
            for (int i = 1; i <= 6; i++) {
                vec2 seek = uv + axis * TEXTURE_PIXEL_SIZE * float(i) * (inside ? 1. : -1.);
                bool solid = in_bounds(seek) > .5 && texture(TEXTURE, seek).a > .5;
                if (solid != inside) {
                    depth = inside ? float(i) : 1. - float(i);
                    break;
                }
            }
            COLOR = grip(p, axis, across, height, depth, COLOR);
        }
    }
    if (soul_offset != vec2(0.0) && !outline && loop_heat <= 0.0 && !spent) {
        COLOR *= body_modulation;
    }
}
