extends RuneNotebookPage
## Keep the native typesetting, icons and keyword effects under the teaching ink.
var lines := []
var px := 13
const PERIOD := 2.0
const SWEEP_TIME := 0.81
const GLINT := """
shader_type canvas_item;
render_mode unshaded;
uniform vec4 bounds;
uniform float progress = -1.0;
varying vec2 at;
void vertex() {
	at = VERTEX;
}
void fragment() {
	if (at.x >= bounds.x && at.x < bounds.z && at.y >= bounds.y && at.y < bounds.w) {
		float width = max(1.0, bounds.z - bounds.x);
		float beam = mix(-18.0, width + 18.0, progress);
		float distance_to_beam = abs(at.x - bounds.x - beam + 0.10 * (at.y - bounds.y));
		float light = 1.0 - smoothstep(2.0, 16.0, distance_to_beam);
		vec3 accent = mix(vec3(0.01,0.43,0.42), vec3(0.12,0.82,0.69), light);
		COLOR.rgb = mix(COLOR.rgb, accent, light * 0.91);
	}
}
"""
var _glint := ShaderMaterial.new()
var _lit: RichTextLabel
var _sweep: Tween
var _part := ""


func _ready() -> void:
	super()
	_glint.shader = Shader.new()
	_glint.shader.code = GLINT


func reset_lesson() -> void:
	if _sweep:
		_sweep.kill()
	if _lit:
		_lit.material = null
	_lit = null
	_part = ""
	queue_redraw()


func teach(rune: RuneInstance, part: String, notes: Array, point_size: int) -> void:
	reset_lesson()
	lines = notes
	px = point_size
	present(NotebookContent.rune(rune, []))
	_part = part
	var area: Rect2
	match part:
		"name":
			_lit = header
			area = Rect2(Vector2.ZERO, header.size)
		"element", "charge":
			_lit = meta
			# The charge icon starts at the first tab on the second line.
			var split := meta.tab_stops[0]
			var top := meta.get_line_offset(1)
			var start := 0.0 if part == "element" else split
			var end := split if part == "element" else meta.size.x
			area = Rect2(start, top, end - start, meta.size.y - top)
		"effect":
			_lit = label
			area = Rect2(Vector2.ZERO, label.size)
		_:
			return
	_lit.material = _glint
	_glint.set_shader_parameter("bounds", Vector4(area.position.x, area.position.y, area.end.x, area.end.y))
	_glint.set_shader_parameter("progress", -1.0)
	_sweep = create_tween().set_loops()
	_sweep.tween_interval(Motion.TURN)
	_sweep.tween_method(_shine, 0.0, 1.0, SWEEP_TIME)
	_sweep.tween_interval(PERIOD - SWEEP_TIME - Motion.TURN)
	queue_redraw()


func _shine(t: float) -> void:
	_glint.set_shader_parameter("progress", t)


func _draw() -> void:
	if _part.is_empty():
		return
	var line_top := 114 if lines.size() == 3 else 124
	draw_line(Vector2(18,line_top), Vector2(116,line_top), RULE)
	for i in lines.size():
		var baseline := 154 - (lines.size() - 1 - i) * (13 if lines.size()==3 else 15)
		draw_string(BODY_FONT, Vector2(MARGIN, baseline), lines[i], HORIZONTAL_ALIGNMENT_CENTER, COLUMN, px, RUBRIC)
