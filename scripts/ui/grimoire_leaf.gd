extends Node2D
## One physical leaf, in the open book's 347 × 267 coordinate system.
## Keep the same start side and textures when reversing a turn.

const COLUMNS := 40
const ROWS := 28
const PROFILE := [
	0.0, 4.3, 7.8, 11.0, 13.0, 14.9, 15.8, 16.6, 16.8,
	16.5, 16.1, 15.6, 14.8, 14.2, 13.4, 12.5, 10.0,
]

# The 73 rows above the book let the corner rise past its top edge.
const BUFFER_SIZE := Vector2i(347, 301)
const BUFFER_OFFSET := Vector2(0, -73)
const PAPER_SHADER := """
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D front_ink : source_color, filter_nearest, repeat_disable, hint_default_transparent;
uniform sampler2D back_ink : source_color, filter_nearest, repeat_disable, hint_default_transparent;
uniform float side;
uniform float pitch;
varying vec2 rest;
varying vec2 projected;
varying float slope;

void vertex() {
	rest = VERTEX;
	float i = UV.x * 40.0;
	float curl = sin(pitch);
	float angle = pitch + curl * (-0.56 + 0.72 * (UV.y - 0.48) + 0.16 * cos(pitch));
	float delta = curl * 1.12 / 40.0;
	slope = cos(angle + (i - 0.5) * delta);

	// Summing i equally spaced strip directions gives a chord along their mean.
	float chord = rest.x;
	if (i > 0.0 && abs(delta) > 0.00001) {
		chord *= sin(i * delta * 0.5) / (i * sin(delta * 0.5));
	}
	float mean_angle = angle + i * delta * 0.5;
	projected = vec2(173.0 + side * chord * cos(mean_angle),
	                 73.0 + rest.y - 0.415 * chord * sin(mean_angle));
	VERTEX = projected + vec2(0.5);
}

void fragment() {
	// Comparing both Jacobians cancels the renderer's screen Y convention.
	float winding = determinant(mat2(dFdx(UV), dFdy(UV)));
	float view = determinant(mat2(dFdx(projected), dFdy(projected)));
	bool fore = winding * view * side > 0.0;
	float dir = fore ? side : -side;
	vec2 origin = vec2(dir < 0.0 ? 30.0 : 189.0, 19.0);
	vec2 pos = vec2(173.0 + dir * rest.x, rest.y) - origin;
	vec2 ink_uv = (floor(pos + 0.5) + 0.5) / vec2(134.0, 184.0);
	vec2 cell = UV * vec2(40.0, 28.0);
	vec3 tone = abs(slope) < 0.33 || cell.x < 0.8
		? vec3(252.0, 167.0, 144.0) : vec3(253.0, 203.0, 176.0);
	COLOR = vec4(tone / 255.0, 1.0);
	if (all(greaterThan(ink_uv, vec2(0.0))) && all(lessThan(ink_uv, vec2(1.0)))) {
		vec4 ink = fore ? texture(front_ink, ink_uv) : texture(back_ink, ink_uv);
		if (ink.a > 105.0 / 255.0) {
			COLOR = ink;
		}
	}
	if (cell.x > 39.73 || cell.x < 0.12 || cell.y < 0.13 || cell.y > 27.87) {
		COLOR = vec4(150.0, 108.0, 108.0, 255.0) / 255.0;
	}
}
"""

const OUTLINE_SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D paper : source_color, filter_nearest, repeat_disable;
uniform sampler2D rest_ink : filter_nearest, repeat_disable, hint_default_transparent;
uniform vec2 shadow_offset;
uniform float rest_origin;

void fragment() {
	vec2 pixel = floor(UV / TEXTURE_PIXEL_SIZE);
	vec2 uv = (pixel + 0.5) * TEXTURE_PIXEL_SIZE;
	vec2 dx = vec2(TEXTURE_PIXEL_SIZE.x, 0.0);
	vec2 dy = vec2(0.0, TEXTURE_PIXEL_SIZE.y);
	vec2 pos = pixel - vec2(0.0, 73.0);
	if (COLOR.a > 0.0) {
		if (texture(TEXTURE, uv + dx).a == 0.0 || texture(TEXTURE, uv - dx).a == 0.0 ||
		    texture(TEXTURE, uv + dy).a == 0.0 || texture(TEXTURE, uv - dy).a == 0.0) {
			COLOR = vec4(150.0, 108.0, 108.0, 255.0) / 255.0;
		}
	} else if (shadow_offset.y > 0.0 && pos.x >= 14.0 && pos.x < 333.0 &&
	           pos.y >= 6.0 && pos.y <= 221.0) {
		vec2 offset = shadow_offset * vec2(pos.x < 173.0 ? 1.0 : -1.0, -1.0);
		float cover = texture(TEXTURE, uv + offset * TEXTURE_PIXEL_SIZE).a;
		vec4 base = texture(paper, (pos + 0.5) / vec2(347.0, 267.0));
		vec2 ink_uv = (pos + 0.5 - vec2(rest_origin, 19.0)) / vec2(134.0, 184.0);
		bool printed = all(greaterThan(ink_uv, vec2(0.0))) && all(lessThan(ink_uv, vec2(1.0)))
			&& texture(rest_ink, ink_uv).a > 0.0;
		if (cover > 0.0 && !printed && distance(base, vec4(253.0, 203.0, 176.0, 255.0) / 255.0) < 0.002) {
			COLOR = vec4(252.0, 167.0, 144.0, 255.0) / 255.0;
		}
	}
}
"""

var paper: Texture2D
var rest_ink: Texture2D
var _buffer: SubViewport
var _leaf: ShaderMaterial
var _outline: ShaderMaterial


func show_fold(progress: float, start_left: bool, front: Texture2D, back: Texture2D) -> void:
	if _buffer == null:
		_build_renderer()
	var t := clampf(progress, 0.0, 1.0)
	var q := lerpf(t, smoothstep(0.0, 1.0, t), 0.52)
	if (front == null) != (back == null):
		q += (0.066 if front == null else -0.066) * sin(PI * t)
	_leaf.set_shader_parameter("pitch", PI * q)
	_leaf.set_shader_parameter("side", -1.0 if start_left else 1.0)
	_leaf.set_shader_parameter("front_ink", front)
	_leaf.set_shader_parameter("back_ink", back)
	var rest_left := start_left if front != null else not start_left
	_outline.set_shader_parameter("paper", paper)
	_outline.set_shader_parameter("rest_ink", rest_ink)
	_outline.set_shader_parameter("rest_origin", 30.0 if rest_left else 189.0)
	_outline.set_shader_parameter("shadow_offset", (Vector2(5, 7) * sin(PI * q)).round())
	show()
	_buffer.render_target_update_mode = SubViewport.UPDATE_ONCE


func _build_renderer() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_buffer = SubViewport.new()
	_buffer.size = BUFFER_SIZE
	_buffer.transparent_bg = true
	_buffer.disable_3d = true
	_buffer.gui_disable_input = true
	_buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_buffer)
	var page := MeshInstance2D.new()
	page.mesh = _build_grid()
	_leaf = _make_material(PAPER_SHADER)
	page.material = _leaf
	_buffer.add_child(page)
	var surface := Sprite2D.new()
	surface.centered = false
	surface.position = BUFFER_OFFSET
	surface.texture = _buffer.get_texture()
	_outline = _make_material(OUTLINE_SHADER)
	surface.material = _outline
	add_child(surface)
	visibility_changed.connect(_on_visibility_changed)


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _make_material(code: String) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = Shader.new()
	result.shader.code = code
	return result


func _build_grid() -> ArrayMesh:
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	# Draw spine to tip. Where the projection overlaps, the outer strip is nearer.
	for i in range(COLUMNS + 1):
		var u := float(i) / COLUMNS
		var f := 16.0 * u
		var k := floori(f)
		var bow := lerpf(PROFILE[k], PROFILE[mini(k + 1, 16)], f - k)
		for j in range(ROWS + 1):
			var v := float(j) / ROWS
			var y := 22.0 + 200.0 * v - bow * (1.0 + 0.126 * v) - 2.3 * v * u
			y += smoothstep(0.967, 1.0, u) * (2.4 - 4.4 * v)
			points.append(Vector2(u * (151.0 + 8.9 * v), y))
			uvs.append(Vector2(u, v))
			if i < COLUMNS and j < ROWS:
				var a := i * (ROWS + 1) + j
				var b := a + ROWS + 1
				indices.append_array(PackedInt32Array([a, b, a + 1, b + 1, a + 1, b]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var grid := ArrayMesh.new()
	grid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return grid
