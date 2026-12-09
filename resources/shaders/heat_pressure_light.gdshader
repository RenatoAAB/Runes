shader_type canvas_item;
render_mode unshaded, blend_add;

uniform float fill_level : hint_range(0.0, 1.0) = 0.0;
uniform float surface_y = 227.0;
uniform float surge : hint_range(0.0, 1.0) = 0.0;
uniform vec4 gold : source_color = vec4(1.0, 0.66, 0.18, 1.0);
uniform vec4 amber : source_color = vec4(1.0, 0.40, 0.055, 1.0);

// As in the shop furnace, light falls in pixel-aligned bands on the scenery.
// Each aperture radiates only over its submerged length.
float aperture(vec2 p, float upper, float lower, float surface) {
    float height = max(0.0, lower - max(upper, surface));
    vec2 nearest = vec2(16.0, clamp(p.y, lower - height, lower));
    vec2 d = (p - nearest) / vec2(36.0, 30.0);
    return smoothstep(0.0, 8.0, height) * exp(-2.2 * dot(d, d));
}

void fragment() {
    vec2 p = floor(UV * vec2(104.0, 244.0)) + vec2(-34.5, 36.5);
    float warm = max(max(aperture(p, 74.0, 106.0, surface_y),
                         aperture(p, 118.0, 150.0, surface_y)),
                     max(aperture(p, 162.0, 194.0, surface_y),
                         aperture(p, 206.0, 238.0, surface_y)));
    // The first submerged pixels sit behind the inventory. Ease the light in
    // as lava appears over its edge and keep an empty discharge flash isolated.
    warm *= smoothstep(0.0, 0.06, fill_level);
    warm = floor(warm * 9.0 + 0.5) / 9.0;
    vec2 vent = (p - vec2(22.0, 206.0)) / vec2(43.0, 30.0);
    float flash = floor(exp(-2.0 * dot(vent, vent)) * 9.0 + 0.5) / 9.0;
    float flicker = 0.97 + 0.03 * sin(TIME * 6.0);
    vec3 light = gold.rgb * warm * (0.24 + 0.16 * fill_level) * flicker
        + amber.rgb * flash * surge * 0.62;
    COLOR = vec4(light, COLOR.a);
}
