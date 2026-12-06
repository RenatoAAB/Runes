extends Node2D
## Real simultaneous activations arrive synchronously. Collect their positions
## before drawing, so every destination is reached on the same rendered frame.
var _pending: Dictionary[Vector2, Array] = {}
var _origin := Vector2.ZERO
var _elapsed := 0.0
var _duration := 0.0
var _count := 0
var _touched := false

class Fragment extends Node2D:
	var target := Vector2.ZERO
	var field: Node2D
	var orb: ColorRect

	func setup(source_orb: ColorRect, source_field: Node2D) -> void:
		orb = source_orb.duplicate()
		orb.material = source_orb.material.duplicate()
		orb.position = -orb.size * 0.5
		orb.show()
		add_child(orb)
		field = source_field.duplicate()
		field.position = Vector2.ZERO
		field.scale = Vector2.ONE
		for pass_node in field.get_children():
			pass_node.material = pass_node.material.duplicate()
		add_child(field)

	func launch(at: Vector2, destination: Vector2, elements: Array[GameEnums.Element], reader: Reader) -> void:
		position = at
		target = destination
		field.reader = reader
		field.clear()
		field.play(elements, -1)
		var material := orb.material as ShaderMaterial
		material.set_shader_parameter("strength", 1.0)
		material.set_shader_parameter("pull", 0.0)
		material.set_shader_parameter("speed", 3.0)
		material.set_shader_parameter("heading", at.direction_to(destination) if at != destination else Vector2.RIGHT)
		show()

func collect(destination: Vector2, elements: Array[GameEnums.Element], origin: Vector2, step_seconds: float) -> void:
	if _pending.is_empty():
		_origin = origin
		_duration = clampf(step_seconds * 0.82, 0.001, 0.40)
	if not _pending.has(destination):
		_pending[destination] = elements.duplicate()
	else:
		for element in elements:
			if element not in _pending[destination]:
				_pending[destination].append(element)

func advance(delta: float, head: Vector2, orb: ColorRect, field: Node2D) -> void:
	if not _pending.is_empty():
		_recycle()
		for target in _pending:
			if _count == get_child_count():
				var new_part := Fragment.new()
				new_part.setup(orb, field)
				add_child(new_part)
			var part := get_child(_count) as Fragment
			part.launch(_origin, target, _pending[target], field.reader)
			_count += 1
		_pending.clear()
		_elapsed = 0.0
		_touched = false
	if _count == 0:
		return
	_elapsed += delta
	var phase := _elapsed / _duration
	# At maximum reading speed, reserve a visible frame for actual contact.
	if phase >= 0.36 and not _touched:
		phase = 0.36
		_touched = true
	if phase >= 1.0:
		clear(orb, field)
		return
	var reach := smoothstep(0.0, 0.36, phase)
	var gather := smoothstep(0.53, 1.0, phase)
	var separation := reach * (1.0 - gather)
	orb.material.set_shader_parameter("strength", 1.0 - separation)
	field.scale = Vector2.ONE * maxf(0.01, 1.0 - separation)
	for i in _count:
		var part := get_child(i) as Fragment
		var start := _origin if phase < 0.53 else part.target
		var end := part.target if phase < 0.53 else head
		var t := reach if phase < 0.53 else gather
		var chord := end - start
		var bow := chord.orthogonal().normalized() * minf(chord.length() * 0.19, 12.0)
		part.position = (start.lerp(end, t) + bow * sin(PI * t)).round()
		part.scale = Vector2.ONE * lerpf(0.30, 0.73 if _count > 1 else 0.94, separation)
		part.field.advance(delta)

func _recycle() -> void:
	for i in _count:
		var part := get_child(i) as Fragment
		part.hide()
		part.field.clear()
	_count = 0

func clear(orb: ColorRect, field: Node2D) -> void:
	_pending.clear()
	_recycle()
	orb.material.set_shader_parameter("strength", 1.0)
	field.scale = Vector2.ONE
