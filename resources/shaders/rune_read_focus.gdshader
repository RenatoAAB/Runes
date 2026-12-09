shader_type canvas_item;
// One-pixel warm outline inside the authored transparent margin.
// Original UV and scale keep every opaque body pixel unchanged.
uniform float focus_time = 0.0;
uniform float lift_pixels = 0.0;
uniform vec2 soul_offset = vec2(0.0);
uniform bool spent = false;
uniform bool outline = true;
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
    COLOR = outline ? mix(edge, body, body.a) : body;
    if (soul_offset != vec2(0.0) && !outline && loop_heat <= 0.0 && !spent) {
        COLOR *= body_modulation;
    }
}
