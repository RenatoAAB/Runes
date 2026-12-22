extends Node2D
## Small travelling motes link the physical source to the existing engravings.
## No labels, timers on the Reader, or extra scoring events.
signal presented(kind: StringName)
const FIRE := [Color("#ae2d3d"), Color("#ea4f36"), Color("#ffad47"), Color("#fff1ab")]
const ETHER := [Color("#735183"), Color("#9970ae"), Color("#caa3d4"), Color("#fce4d9")]
var _trails: Array[Dictionary] = []
var _gauge: Node2D
var _score: Control

func setup(gauge: Node2D, score: Control) -> void:
	name = "ScoreTrails"
	z_index = 12
	_gauge = gauge
	_score = score
	gauge.heat_sent.connect(_heat)
	gauge.visibility_changed.connect(_reset_if_hidden)
	set_process(false)

func _reset_if_hidden() -> void:
	if not _gauge.is_visible_in_tree():
		clear()

func clear() -> void:
	_trails.clear()
	queue_redraw()
	set_process(false)

func _target() -> Vector2:
	return to_local(_score.get_global_transform() * Vector2(_score.size.x * 0.5, _score.size.y - 3.0))

func _heat(stored: bool) -> void:
	var source := to_local(_gauge.to_global(Vector2(16, 79)))
	var gem := to_local(_gauge.to_global(Vector2(25, 33)))
	if stored:
		_launch(&"store", source, gem, Vector2(-3, 0), 0.21)
	else:
		_launch(&"heat", gem, _target(), Vector2(-10, 13), 0.30)

func relic(slot: Control, duration: float) -> void:
	var p := to_local(slot.get_global_transform() * Vector2(0.5 * slot.size.x, 2.0))
	_launch(&"relic", p, _target(), Vector2(-50, -15), clampf(duration, 0.18, 0.43))

func _launch(id: StringName, origin: Vector2, target: Vector2, bend: Vector2, span: float) -> void:
	if not is_visible_in_tree() or not _score.is_visible_in_tree():
		return
	for trail in _trails:
		if trail.id == id and trail.source == origin and trail.age < 0.11:
			return
	if _trails.size() >= 5:
		_trails.pop_front()
	_trails.append({"id":id, "source":origin, "target":target, "bend":bend, "span":span, "age":0.0})
	presented.emit(id)
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	for i in range(_trails.size()-1, -1, -1):
		_trails[i].age += delta
		if _trails[i].age >= _trails[i].span + 0.062:
			_trails.remove_at(i)
	queue_redraw()
	if _trails.is_empty():
		set_process(false)

func _draw() -> void:
	for trail in _trails:
		var palette := ETHER if trail.id == &"relic" else FIRE
		var source: Vector2 = trail.source
		for j in range(8, -1, -1):
			var t := float(trail.age - 0.0075 * j) / float(trail.span)
			if t < 0.0 or t > 1.0:
				continue
			var p: Vector2 = source.lerp(trail.target, t) + trail.bend * (4.0*t*(1.0-t))
			var px := Vector2.ONE if j > 2 else Vector2(2,2)
			draw_rect(Rect2(p.round(),px),palette[3-mini(3,ceili(j / 2.5))])
			if j == 0:
				draw_rect(Rect2(p.round()-Vector2(1,0),Vector2(4,1)),palette[2])
				draw_rect(Rect2(p.round()-Vector2(0,1),Vector2(1,4)),palette[3])
