extends RefCounted

## One confirmed creation. The grid owns the real clone throughout the motion;
## a removed, moved or activated rune immediately recovers its normal view.
const SOUL := preload("res://sprites/ui/souls/soul_idle.png")
const ORE := [Color("#ac6343"), Color("#d98e48"), Color("#f5b880"), Color("#ffd797")]
const VIOLET := [Color("#b665bb"), Color("#d888fd"), Color("#f69ff5"), Color("#ffd6ff")]

var origin: GridSlot
var target: GridSlot
var soul: GridSlot
var _model: RuneInstance
var _clone: RuneInstance
var _texture: Texture2D
var _hidden: Array[RuneUI] = []
var _soul_start: Vector2
var _center: Vector2


func _init(source: GridSlot, destination: GridSlot, payment: GridSlot) -> void:
	origin = source
	target = destination
	soul = payment
	_model = source.rune
	_clone = destination.rune
	_texture = _clone.data.textures[0]


func _cover(socket: SlotUI, rune: RuneInstance) -> void:
	var face := socket.rune_ui
	if is_instance_valid(face) and face.rune_instance == rune and face.visible:
		_hidden.append(face)
		face.hide()


func sync(board: Node) -> bool:
	if target.rune != _clone or origin.rune != _model or not board.main.grid_container.is_visible_in_tree():
		return false
	var slots: Dictionary = board.main.grid_ui_slots
	if not slots.has(target.grid_position) or not slots.has(origin.grid_position):
		return false
	if soul:
		var lab := target.grid_position + Vector2i.UP
		if not slots.has(soul.grid_position) or not slots.has(lab):
			return false
		_soul_start = board.center_at(soul.grid_position)
		_center = board.center_at(lab)
	else:
		_cover(slots[origin.grid_position], _model)
	_cover(slots[target.grid_position], _clone)
	return true


func release() -> void:
	for face in _hidden:
		if is_instance_valid(face) and not face.is_queued_for_deletion() and not face.has_meta("modifier_hidden_by_hold"):
			face.show()
	_hidden.clear()


func paint(canvas: CanvasItem, start: Vector2, finish: Vector2, phase: float) -> void:
	if soul:
		_transfer(canvas, start, finish, phase * 1063.0)
	else:
		_divide(canvas, start, finish, phase * 990.0)


func _divide(canvas: CanvasItem, start: Vector2, finish: Vector2, t: float) -> void:
	# Keep the engraving upright for all four possible adjacent destinations.
	var axis := (finish - start).normalized()
	var across := axis.orthogonal()
	var pulse := smoothstep(0.0, 220.0, t) * (1.0 - smoothstep(220.0, 690.0, t))
	var part := smoothstep(190.0, 870.0, t)
	var lean := sin(PI * smoothstep(106.0, 818.0, t))
	var mother := start - axis * roundf(4.0 * lean) - Vector2.DOWN * roundf(5.0 * (1.0 - smoothstep(0.0, 184.0, t)) + 4.0 * pulse)
	var daughter := start.lerp(finish, part).round() - Vector2.DOWN * roundf(7.0 * sin(part * PI) + 4.0 * pulse)
	var neck := roundi(7.0 * (1.0 - smoothstep(420.0, 730.0, t)))
	var distance := roundi((daughter - mother).dot(axis))
	if part > 0.1 and neck > 0:
		for i in range(4, distance - 3):
			var f := float(i) / distance
			var point := mother.lerp(daughter, f).round()
			var radius := roundf(neck * (0.60 + 2.42 * absf(f - 0.5)))
			var outer := across * radius
			canvas.draw_line(point - outer, point + outer, Color("#201a2e"))
			canvas.draw_line(point - outer + across, point + outer - across, Color("#13755c"))
			if radius >= 3.0:
				canvas.draw_line(point - across, point + across, Color("#38b685"))
	var bud := Vector2.ONE * roundf(16.0 * smoothstep(166.0, 860.0, t))
	if bud.x > 0.0:
		var shine := sin(PI * smoothstep(510.0, 990.0, t))
		canvas.draw_texture_rect(_texture, Rect2(daughter - bud, bud * 2.0), false, Color(1.0, 1.0 + shine * 0.4, 1.0))
	var half := Vector2(16.0 + pulse, 16.0 + pulse) + axis.abs() * (pulse - 2.0 * lean)
	half = half.round()
	canvas.draw_texture_rect(_texture, Rect2(mother - half, half * 2.0), false)


func _grains(canvas: CanvasItem, start: Vector2, finish: Vector2, phase: float) -> void:
	for i in 10:
		var u := phase * 1.6 - fmod(i * 0.37, 0.6)
		if u <= 0.0 or u >= 1.0:
			continue
		var pos := start.lerp(finish, u)
		pos.x += sin(i * 3.74 + u * 4.0) * 8.0 * sin(u * PI)
		canvas.draw_rect(Rect2(pos.round(), Vector2(1, 1 + i % 2)), ORE[i % 4])


func _transfer(canvas: CanvasItem, model: Vector2, finish: Vector2, t: float) -> void:
	var paid := smoothstep(55.0, 375.0, t)
	if paid < 1.0:
		var spirit := _soul_start.lerp(_center, paid) + Vector2.UP * 10.0 * sin(PI * paid)
		var frame := floori(t / 100.0) % 4
		canvas.draw_texture_rect_region(SOUL, Rect2(spirit.round() - Vector2(11,11), Vector2(22,21)), Rect2(22 * frame,0,22,21), Color(1,1,1,1.0-paid))
	var scan := smoothstep(155.0, 515.0, t)
	if scan > 0.0 and scan < 1.0:
		var row := roundf(30.0 * scan)
		canvas.draw_texture_rect_region(_texture, Rect2(model + Vector2(-16,row-16),Vector2(32,2)), Rect2(0,row,32,2), Color(2,2,2,0.76))
	_grains(canvas, model, _center, (t - 168.0) / 390.0)
	var react := smoothstep(222.0, 465.0, t) * (1.0 - smoothstep(465.0, 718.0, t))
	if react > 0.0:
		for i in 5:
			var angle := (t - 265.0) * 0.013 + i * TAU / 5.0
			var pos := _center + Vector2.from_angle(angle) * (5.0 + 2.0 * cos(angle + t * 0.01))
			canvas.draw_rect(Rect2(pos.round(), Vector2.ONE), Color(VIOLET[i % 4], react))
	_grains(canvas, _center, finish, (t - 428.0) / 530.0)
	var rows := roundi(32.0 * smoothstep(548.0, 1063.0, t))
	if rows > 0:
		canvas.draw_texture_rect_region(_texture, Rect2(finish - Vector2(16,16), Vector2(32,rows)), Rect2(0,0,32,rows))
		if rows < 32:
			for i in 7:
				var dx := roundf(10.0 * sin(5.29 * i + t * 0.026))
				canvas.draw_rect(Rect2(finish + Vector2(dx, rows - 17 - i % 4), Vector2.ONE), ORE[i % 4])
