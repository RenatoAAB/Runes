extends Node
## Presentation only. The slot and inventory remain the sole owners of input.
const Lesson := preload("res://scripts/tutorial/lapidario/ficha.gd")
const INK := """
shader_type canvas_item;
render_mode unshaded;
uniform float span;
uniform float progress = -1.0;
uniform int shape;
varying vec2 at;
void vertex() { at = VERTEX; }
void fragment() {
	vec2 p = floor(at);
	float beat = smoothstep(0.,.18,progress)*(1.-smoothstep(.64,1.,progress));
	float value = dot(COLOR.rgb,vec3(0.27,0.59,0.14));
	vec3 sea = vec3(.05,.61,.56);
	vec3 mint = vec3(.67,1.,.87);
	if (shape == 0) {
		// Two reflected glints run along the inner bevel, clear of the occupant.
		vec2 c = p-vec2(18.5);
		vec2 q = abs(c);
		float edge = max(q.x,q.y);
		float d = min(18.5-edge,34.-q.x-q.y);
		float angle = atan(c.y,c.x);
		float run = fract(angle/3.14159265-progress+.5);
		float arc = floor(4.*smoothstep(.44,.98,run))*.25;
		float rim = step(0.,d)*(1.-step(2.,d));
		float core = step(.9,d)*(1.-step(3.,d));
		float intensity = (rim*.62+core*.24) * (.52+.48*arc);
		COLOR = vec4(mix(sea,mint,arc),intensity*beat);
	} else if (shape == 3) {
		// The ruby catches a warm reflection on its facets.
		float d = abs(p.x+floor(.46*p.y)-floor(mix(3.,80.,progress)));
		float light = (1.-step(11.,d))*.17+(1.-step(6.,d))*.24+(1.-step(2.,d))*.33;
		COLOR = vec4(mix(vec3(1.,.35,.20),vec3(1.,.83,.37),light),light*beat);
	} else if (shape == 1) {
		float mask = 0.;
		if (span > 100.) {
			// Trace only the existing carved disk and the inner seal.
			vec2 q = p-vec2(61.,64.);
			float r = length(q);
			float d = abs(r-floor(mix(-5.,68.,progress)));
			float ring = (1.-step(7.,d))*.26+(1.-step(3.,d))*.42;
			mask = ring*smoothstep(.19,.41,value)*(1.-step(62.,r));
		} else {
			float y = abs(p.y-floor(mix(246.,48.,progress)));
			mask = ((1.-step(38.,y))*.40+(1.-step(12.,y))*.47)*smoothstep(.12,.27,value);
		}
		COLOR.rgb = mix(sea,mint,smoothstep(.29,.53,value));
		if(span < 100.) COLOR.rgb = mix(vec3(1.,.36,.15),vec3(1.,.84,.41),smoothstep(.20,.50,value));
		COLOR.a *= mask * beat;
	} else {
		float d = abs(p.x-floor(progress*span));
		float glint = (1.-step(11.,d))*.4+(1.-step(5.,d))*.6;
		COLOR.rgb = mix(COLOR.rgb,mint,glint*beat);
	}
}
"""
var shader := Shader.new()
var lesson
var key := ""
var phase := 0.0
var drag := false
var face_light: RuneUI
var primary: Node2D
var destination: Node2D
var number: Control
var number_ink: ShaderMaterial
var _source: String
var _delay := 0.0

func _ready() -> void:
	shader.code = INK
	set_process(false)

func _exit_tree() -> void:
	_clear()

func _clear() -> void:
	if is_instance_valid(face_light): face_light.set_lesson_light(-1.)
	face_light = null
	for mark in [primary,destination]:
		if is_instance_valid(mark):
			mark.hide()
			mark.queue_free()
	primary = null
	destination = null
	if is_instance_valid(number) and number.material == number_ink:
		number.material = null
	number = null
	number_ink = null
	_source = ""

func _ink(shape: int, span: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("shape",shape)
	mat.set_shader_parameter("span",span)
	return mat

func _mark(parent: CanvasItem, box: Rect2, texture: Texture2D = null, crop := Rect2()) -> Node2D:
	var mark := Node2D.new()
	mark.position = box.position
	mark.z_index = 3
	mark.hide()
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mark.material = _ink(1 if texture else 0,box.size.x)
	mark.draw.connect(func():
		var area := Rect2(Vector2.ZERO,box.size)
		if not texture: mark.draw_rect(area,Color.WHITE)
		elif crop.has_area(): mark.draw_texture_rect_region(texture,area,crop)
		else: mark.draw_texture_rect(texture,area,false))
	parent.add_child(mark)
	return mark

func _cell(pos: Vector2i) -> Node2D:
	var slot: Control = lesson.targets.cell_at(pos)
	return _mark(slot,Rect2((slot.size*0.5).floor()-Vector2(19,19),Vector2(38,38)))

func _rune() -> void:
	var pos: Vector2i = lesson.targets.rune_at(_source)
	var slot = lesson.targets.cell_at(pos) if pos != PracticeTargets.NONE else lesson.targets.bag(_source)
	if not is_instance_valid(slot) or not is_instance_valid(slot.rune_ui): return
	face_light = slot.rune_ui

func focus(id: String) -> void:
	_clear()
	key = id
	drag = false
	_delay = 0.35
	var board = lesson.board
	match id:
		"crystal":
			primary = _cell(lesson.CELLS[2])
			primary.z_index = 1
		"panel":
			primary = _cell(Vector2i(1,1))
		"lava","calor","labareda":
			_source = id
		"place0","place1","place2":
			var i := id.right(1).to_int()
			_source = lesson.NAMES[i]
			destination = _cell(lesson.CELLS[i])
		"meter":
			# Match the ruby above the four glass windows in the 640x360 artwork.
			var meter = board.get_node("UI/GameUI/HeatPressure")
			primary = Node2D.new()
			primary.position = Vector2(-4,2)
			primary.z_index = 4
			primary.hide()
			primary.material = _ink(3,58)
			var jewel := primary
			primary.draw.connect(func():
				jewel.draw_colored_polygon(PackedVector2Array([
					Vector2(5,36),Vector2(10,12),Vector2(25,0),Vector2(40,0),Vector2(49,9),
					Vector2(55,44),Vector2(24,57),Vector2(19,57)]), Color.WHITE))
			meter.add_child(primary)
			destination = _mark(meter,Rect2(0,0,51,260),meter.HOUSING)
		"meta","path":
			number = board.target_value_label if id=="meta" else board.score_label
			if number.material == null:
				number_ink = _ink(2,number.size.x)
				number.material = number_ink
			_delay = 0.44 if id=="meta" else 0.78
		"seal":
			var disk: Sprite2D = board.activator_node.get_node("Sprite2D")
			var crop := Rect2(486,64,123,130)
			primary = _mark(disk,Rect2(disk.get_rect().position+crop.position,crop.size),disk.texture,crop)
	phase = -_delay
	if _source != "": _rune()
	set_process(id != "")

func _sweep(mark: Node2D, elapsed: float) -> void:
	if not is_instance_valid(mark): return
	mark.visible = elapsed >= 0.0 and elapsed < Lesson.SWEEP_TIME
	if mark.visible:
		mark.material.set_shader_parameter("progress",elapsed/Lesson.SWEEP_TIME)

func _process(delta: float) -> void:
	var moving := get_viewport().gui_is_dragging()
	if moving != drag and is_instance_valid(destination) and key!="meter":
		drag = moving
		phase = 0.0
	if not moving and _source != "" and not is_instance_valid(face_light): _rune()
	phase += delta
	if phase >= Lesson.PERIOD: phase = fmod(phase,Lesson.PERIOD)
	if is_instance_valid(face_light):
		face_light.set_lesson_light(phase/Lesson.SWEEP_TIME if not moving and phase>=0.0 and phase<Lesson.SWEEP_TIME else -1.0)
	_sweep(primary,-1.0 if moving else phase)
	_sweep(destination,phase if moving else phase-0.87)
	if number_ink:
		number_ink.set_shader_parameter("progress",phase/Lesson.SWEEP_TIME if phase >= 0.0 and phase < Lesson.SWEEP_TIME else -1.0)
