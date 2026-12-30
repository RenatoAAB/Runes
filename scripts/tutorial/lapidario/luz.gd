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
	float beam = mix(-18.,span+18.,progress);
	float d = abs(p.x - beam + 0.10 * (p.y - span*0.5));
	float shine = 1.0 - smoothstep(2.0,16.0,d);
	float value = dot(COLOR.rgb,vec3(0.27,0.59,0.14));
	vec3 accent = mix(vec3(0.01,0.43,0.42),vec3(0.12,0.82,0.69),shine);
	if (shape == 0) {
		// Follow the hollow, one-pixel lip of the destination socket.
		vec2 q = min(p,vec2(span-1.)-p);
		float bevel = min(min(q.x,q.y),q.x+q.y-3.);
		float rim = step(0.,bevel)*(1.-step(2.,bevel));
		vec3 ice = mix(vec3(.03,.52,.49),vec3(.73,1.,.87),rim);
		COLOR = vec4(ice,step(0.,bevel)*shine*(0.45+rim*.55));
	} else if (shape == 1) {
		// Keep the sprite alpha and dark contour, including the cut of the glyph.
		COLOR.rgb = mix(accent*0.58, vec3(.75,1.,.91), smoothstep(.1,.59,value));
		COLOR.a *= shine * .90;
	} else {
		// Numerals stay in their own drawing pass.
		COLOR.rgb = mix(COLOR.rgb, vec3(.72,1.,.92),shine*.96);
	}
}
"""
var shader := Shader.new()
var lesson
var key := ""
var phase := 0.0
var drag := false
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
	var face: RuneUI = slot.rune_ui
	var size := face.texture.get_size()
	primary = _mark(face,Rect2(((face.size-size)*0.5).floor(),size),face.texture)

func focus(id: String) -> void:
	_clear()
	key = id
	drag = false
	_delay = 0.35
	var board = lesson.board
	match id:
		"panel":
			primary = _cell(Vector2i(1,1))
		"quartzo","rocha":
			_source = id
		"place0","place1","place2","place3":
			var i := id.right(1).to_int()
			_source = lesson.NAMES[i]
			destination = _cell(lesson.CELLS[i])
		"meta","path":
			number = board.target_value_label if id=="meta" else board.score_label
			if number.material == null:
				number_ink = _ink(2,number.size.x)
				number.material = number_ink
			_delay = 0.44 if id=="meta" else 0.78
		"seal","again":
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
	if moving != drag and is_instance_valid(destination):
		drag = moving
		phase = 0.0
	if not moving and _source != "" and not is_instance_valid(primary): _rune()
	phase += delta
	if phase >= Lesson.PERIOD: phase = fmod(phase,Lesson.PERIOD)
	_sweep(primary,-1.0 if moving else phase)
	_sweep(destination,phase if moving else phase-0.87)
	if number_ink:
		number_ink.set_shader_parameter("progress",phase/Lesson.SWEEP_TIME if phase >= 0.0 and phase < Lesson.SWEEP_TIME else -1.0)
