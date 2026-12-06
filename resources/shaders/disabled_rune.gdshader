shader_type canvas_item;
// Exhausted presentation: spent charge stays spent, but the solid rune never becomes water.
void fragment() {
    vec4 tex = texture(TEXTURE, UV);
    float luminance = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
    COLOR = vec4(mix(tex.rgb, vec3(luminance), 0.12) * 0.90, tex.a);
}
