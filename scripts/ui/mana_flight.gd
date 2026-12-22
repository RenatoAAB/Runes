extends Node2D

## The ledger pays immediately. These motes keep their own clock so the
## final pickup can land while the reader is already leaving for the crystal.
const Pouch := preload("res://scripts/ui/mana_pouch.gd")
const SHADE := Color("#304b92")
const BLUE := Color("#4d9be6")
const LIT := Color("#8fd3ff")
const CORE := Color("#c1fff2")
const PURPLE := Color("#a884f3")

class Mote:
	var start: Vector2
	var finish: Vector2
	var debit: bool
	var age := 0.0
	var duration: float

	func _init(socket: Vector2, mouth: Vector2, from_bag: bool) -> void:
		debit = from_bag
		start = mouth if debit else socket
		finish = socket if debit else mouth
		duration = clampf(0.38 + start.distance_to(finish) / 900.0, 0.49, 0.78)

	func point(at: float) -> Vector2:
		var t := clampf(at, 0.0, 1.0)
		# A quick lift, then a curved fall into the mouth of the pouch.
		# An Anomaly pulls the same path back toward the affected cell.
		var from := finish if debit else start
		var to := start if debit else finish
		var height := clampf(from.distance_to(to) * 0.23, 31.0, 74.0)
		var bend := Vector2(lerpf(from.x, to.x, 0.80), minf(from.y, to.y) - height)
		var u := 1.0 - t if debit else t
		return from.lerp(bend, u).lerp(bend.lerp(to, u), u)

var live: Array[Mote] = []
var _pouch: Pouch

func _ready() -> void:
	set_process(false)

func _mouth() -> Vector2:
	var world := _pouch.get_global_transform_with_canvas() * _pouch.intake_point()
	return get_global_transform_with_canvas().affine_inverse() * world

func launch(pouch: Pouch, socket: Vector2, debit: bool) -> void:
	_pouch = pouch
	live.append(Mote.new(socket, _mouth(), debit))
	set_process(true)
	queue_redraw()

func cancel() -> void:
	if is_instance_valid(_pouch):
		_pouch.clear_receipt()
	_pouch = null
	live.clear()
	set_process(false)
	queue_redraw()

func _process(delta: float) -> void:
	if not is_instance_valid(_pouch) or not _pouch.is_visible_in_tree():
		cancel()
		return
	var mouth := _mouth()
	for i in range(live.size()-1, -1, -1):
		var mote := live[i]
		mote.age += delta
		if not mote.debit:
			mote.finish = mouth
		if mote.age >= mote.duration:
			if not mote.debit:
				_pouch.receive_mana()
			live.remove_at(i)
	set_process(not live.is_empty())
	queue_redraw()

func _draw() -> void:
	for mote in live:
		var t := mote.age / mote.duration
		var head := mote.point(t).round()
		# Limit the tail by distance, not by frame count. A long diagonal
		# still leaves the numbers, charges and reader behind it legible.
		var speed := mote.point(t + 0.01).distance_to(mote.point(t - 0.01)) / 0.02
		var span := minf(0.18, 35.0 / maxf(1.0, speed))
		var tip := head
		for i in range(1, 9):
			var u := t - span * i / 8.0
			if u < 0.0:
				break
			var behind := mote.point(u).round()
			var ink := LIT if i < 3 else (BLUE if i < 6 else SHADE)
			if mote.debit and i > 4:
				ink = PURPLE
			draw_line(tip, behind, ink, 2.0 if i < 4 else 1.0, false)
			tip = behind
		for i in 6:
			var fall := fposmod(mote.age * 4.5 + i * 0.37, 1.0)
			var u := t - span * (0.25 + 1.1 * fall)
			if u < 0.0:
				continue
			var spread := Vector2((-1 if i % 2 else 1) * (1.0 + 4.0*fall), (i-3)*fall + 5*fall*fall)
			var dust := (mote.point(u) + spread).round()
			draw_rect(Rect2(dust, Vector2.ONE), LIT if fall < 0.47 else BLUE)
		# Flat four-point scintillation, with the same blue as the loose
		# powder in the bag. No halo over the rest of the board.
		var ray := 4 if sin(mote.age * 27.0) > 0 else 3
		draw_rect(Rect2(head - Vector2(2, 2), Vector2(5, 5)), SHADE)
		draw_rect(Rect2(head - Vector2(3, 1), Vector2(7, 3)), BLUE)
		draw_rect(Rect2(head - Vector2(1, 3), Vector2(3, 7)), BLUE)
		draw_rect(Rect2(head - Vector2(1, 1), Vector2(3, 3)), LIT)
		draw_rect(Rect2(head - Vector2(ray, 0), Vector2(2*ray+1, 1)), CORE)
		draw_rect(Rect2(head - Vector2(0, ray+1), Vector2(1, 2*ray+3)), CORE)
