extends Node2D

## Local feedback for the active board. The reader owns the timing and the
## existing orb, residue shaders and soul sprites remain the primary cues.
signal presented(kind: StringName, coord: Vector2i)

const ResourceInk := preload("res://scripts/ui/rune_resource_ink.gd")
const CopyPresentation := preload("res://scripts/ui/copy_presentation.gd")
const ELEMENTS := [&"read_fire", &"read_water", &"read_earth", &"read_air", &"read_soul"]
const MANA := 1
const ANOMALY := 2
const SOUL := 4
const BLUE := Color("#4d65b4")
const SEA := Color("#8fd3ff")
const PLUM := Color("#6b3e75")
const VIOLET := Color("#a884f3")
const ASH := Color("#625565")
const EMBER := Color("#ea4f36")
const PALE := Color("#c7dcd0")

# Route related effects to one short accent per family per frame. The
# reader already voices money, creation, destruction and elemental attacks.
const ACCENTS := {
	&"charge_permanent": &"charge_shift", &"charge_transfer": &"charge_shift",
	&"charge_reserved": &"charge_shift", &"charge_refund": &"charge_shift",
	&"return_bonus": &"charge_shift", &"score_permanent": &"charge_shift",
	&"rune_swap": &"rune_shift", &"rune_rotate": &"rune_shift", &"rune_reappear": &"rune_shift",
	&"rune_duplicate": &"rune_copy", &"soul_missing": &"condition_miss",
	&"target_missing": &"condition_miss", &"mark_missing": &"condition_miss",
	&"anomaly_unpaid": &"condition_miss",
}
const SPECIAL := [&"machine_awake", &"condition_miss", &"mark_restore", &"rune_copy",
		&"rune_shift", &"charge_shift", &"rune_rebirth", &"read_back", &"soul_take",
		&"soul_release", &"oil_burn", &"residue_set", &"residue_take", &"anomaly_set",
		&"anomaly_clear"] # A paid drain is voiced once by the economy event.
const NONE := Vector2i(-1, -1)

var _birth_textures := {}
var _packet := 0
var _heat := 0
var _unpaid := NONE
var _reader: Reader
var _context: BattleContext
var _cells: Dictionary[Vector2i, int] = {}
var _strokes: Array[Dictionary] = []
var _payment: GridSlot
var _copy_target: GridSlot
var flight := preload("res://scripts/ui/mana_flight.gd").new()
var _visit := Vector2i(-1, -1)
var _audio_frame := -1
var _heard: Array[StringName] = []

func _ready() -> void:
	flight.name = "ManaFlight"
	add_child(flight)
	set_process(false)

func is_bound_to(reader: Reader) -> bool:
	return _reader == reader and _context == reader.battle_context

func begin(reader: Reader) -> void:
	clear()
	_reader = reader
	_context = reader.battle_context
	for cell in reader.grid_manager.grid:
		_cells[cell.grid_position] = _state(cell)
	reader.grid_manager.slot_changed.connect(_changed)
	_context.rune_activation_finished.connect(_after_activation)
	_reader.rune_skipped.connect(_skipped)
	_context.rune_activation_queued.connect(_queued)
	_context.rune_created.connect(_formed)
	_context.rune_destroyed.connect(_shattered)
	_context.effect_resolved.connect(_resolved)
	_heat = _context.heat
	_context.heat_balance_changed.connect(_heat_changed)

func clear(finish_pickups := false) -> void:
	if not finish_pickups:
		flight.cancel()
	if is_instance_valid(_reader):
		if _reader.rune_skipped.is_connected(_skipped):
			_reader.rune_skipped.disconnect(_skipped)
		if is_instance_valid(_reader.grid_manager) and _reader.grid_manager.slot_changed.is_connected(_changed):
			_reader.grid_manager.slot_changed.disconnect(_changed)
	if _context and _context.rune_activation_finished.is_connected(_after_activation):
		_context.rune_activation_finished.disconnect(_after_activation)
		_context.rune_activation_queued.disconnect(_queued)
		_context.rune_created.disconnect(_formed)
		_context.rune_destroyed.disconnect(_shattered)
		_context.effect_resolved.disconnect(_resolved)
		_context.heat_balance_changed.disconnect(_heat_changed)
	_unpaid = NONE
	_payment = null
	_copy_target = null
	if is_inside_tree() and _reader:
		get_parent().light.show()
	_context = null
	_reader = null
	_visit = Vector2i(-1, -1)
	_cells.clear()
	for stroke in _strokes:
		_finish_stroke(stroke)
	_birth_textures.clear()
	_strokes.clear()
	set_process(false)
	queue_redraw()

func _queued(cell: GridSlot) -> void:
	if cell and not cell.is_empty():
		_add(&"charge_queued", cell.grid_position)

func _skipped(coord: Vector2i, _rune: RuneInstance, reason: StringName) -> void:
	_add(reason, coord, 0.20)

func _formed(cell: GridSlot, rune: RuneInstance) -> void:
	if not cell or not rune or not rune.data:
		return
	if rune.data.id == "the_machine":
		_add(&"machine_awake", cell.grid_position, 0.45)
	elif rune.rebirths_this_round > 0:
		_add(&"rune_rebirth", cell.grid_position, 0.38)
	else:
		_add(&"rune_form", cell.grid_position, 0.23)

func _shattered(cell: GridSlot, rune: RuneInstance) -> void:
	if cell and rune and rune.data.id == "vacuo" and not rune.data.textures.is_empty():
		_birth_textures[cell.grid_position] = rune.data.textures[0]
		return
	if cell:
		_add(&"rune_shatter", cell.grid_position, 0.24)

# Stay inside the reader's beat. Very fast chords still need a few frames
# of contrast, and a slow reader should not leave a trail over the next rune.
func _resource_seconds() -> float:
	return clampf(_reader.current_step_seconds, 0.19, 0.52)

func _heat_changed(balance: int, _multiplier: int) -> void:
	# The multiplier shares this signal, including when no heat was spent.
	var delta := balance - _heat
	_heat = balance
	var source := _context.current_slot
	if delta and _reader.is_running and source and not source.is_empty():
		_add(&"heat_gain" if delta > 0 else &"heat_spend", source.grid_position, _resource_seconds())

func _resolved(kind: StringName, origin: GridSlot, target: GridSlot) -> void:
	if not origin or not target:
		return
	if kind == &"anomaly_unpaid":
		_unpaid = target.grid_position
	var start := origin.grid_position
	var finish := target.grid_position
	if kind == &"mana_deposit":
		_packet += 1
		_add(kind, start, 0.85, finish, _packet)
	elif kind == &"transform_copy":
		# The sacrifice identifies the soul. The following duplicate carries
		# the actual model, which can itself be Vida.
		_payment = origin
		_copy_target = target
		_add(kind, start, _resource_seconds(), finish)
	elif kind == &"rune_duplicate":
		var payment := _payment if _copy_target == target else null
		_payment = null
		_copy_target = null
		var copy: CopyPresentation
		if origin.rune and target.rune and not target.rune.data.textures.is_empty() and (payment or origin.rune.data.id == "vida"):
			copy = CopyPresentation.new(origin, target, payment)
		_add(kind, start, clampf(_reader.current_step_seconds, 0.21, 1.0), finish, 0, true, copy)
	elif kind in [&"mana_collect", &"mana_debit"]:
		var board := get_parent()
		var bag: Control = board.main.money_label
		if bag and bag.is_visible_in_tree() and board.main.grid_container.is_visible_in_tree() and board.main.grid_ui_slots.has(start):
			flight.launch(bag, board.center_at(start), kind == &"mana_debit")
			presented.emit(kind, start)
	elif start != finish and kind in [&"rune_swap", &"rune_shift", &"rune_rotate",
			&"charge_transfer", &"rune_reappear", &"soul_offering", &"mark_paid"]:
		_add(kind, start, clampf(_reader.current_step_seconds, 0.17, 0.32), finish)
	else:
		_add(kind, finish)

func visit(coord: Vector2i) -> void:
	# A condenser restores a consumed residue before slot_changed. Remember
	# the actual held state, so a restoration still has a pickup cue.
	if not _reader:
		return
	var cell := _reader.grid_manager.get_slot(coord)
	if cell and (_state(cell) & MANA) and get_parent().main.grid_ui_slots.has(coord):
		get_parent().main.grid_ui_slots[coord].residue_visual.prepare_pickup()
	_visit = coord if cell and (_state(cell) & (MANA | ANOMALY)) else Vector2i(-1, -1)

func depart(source: Vector2i, destination: Vector2i, seconds: float) -> void:
	if not _reader or source == destination:
		return
	var context := _reader.battle_context
	var target := context.find_reader_index(destination)
	if target > context.current_step_index + 1:
		_add(&"reader_jump", source, minf(seconds, 0.40), destination)
	elif target >= 0 and target < context.current_step_index:
		_add(&"read_back", source, minf(seconds, 0.40), destination)

func activate(cell: GridSlot, rune: RuneInstance, elements: Array[GameEnums.Element]) -> void:
	if not _reader:
		return
	# A fast chain may read a newborn before its visual beat is over.
	for stroke in _strokes:
		var copy: CopyPresentation = stroke.get("copy")
		if copy and (cell == copy.target or cell == copy.origin):
			_finish_stroke(stroke)
			stroke.age = stroke.duration
	var coord := cell.grid_position
	if rune.activation_depth > 0 and not rune.paid_current_charge:
		_add(&"charge_free", coord)
	if rune.activation_depth > 1 or coord != get_parent().step:
		_add(&"charge_extra", coord)
	if GameEnums.Element.EARTH in elements:
		for member in _reader.grid_manager.get_earth_formation(coord):
			_add(&"formation", member.grid_position, 0.25)
	if rune.data.id == "oleo" and _reader.battle_context.heat > 0:
		_add(&"oil_burn", coord, 0.32)
		return
	# For multi-element runes the existing filter already carries the blend.
	# Offset the two motifs and give each chord just one attack per element.
	for i in mini(2, elements.size()):
		_add(ELEMENTS[elements[i]], coord, minf(0.29, _reader.current_step_seconds), Vector2i(-1, -1), i)

func _state(cell: GridSlot) -> int:
	var flags := MANA if cell.slot.has_state("residue:mana_residue") else 0
	if cell.slot.has_state("residue:mana_anomaly"):
		flags |= ANOMALY
	return flags + cell.loose_souls * SOUL

func _after_activation(_cell: GridSlot, _rune: RuneInstance, _batch: int) -> void:
	# A sacrifice or a copied rune may consume another cell's loose soul
	# without rebuilding its view. Sample after the rules have settled.
	if _reader:
		for cell in _reader.grid_manager.grid:
			if _state(cell) != _cells.get(cell.grid_position, 0):
				_changed(cell.grid_position)

func _changed(coord: Vector2i) -> void:
	if not _reader or not _reader.is_running or not _cells.has(coord):
		return
	var cell := _reader.grid_manager.get_slot(coord)
	if not cell:
		return
	var before := _cells[coord]
	var after := _state(cell)
	_cells[coord] = after
	var collected := coord == _visit
	if collected:
		_visit = Vector2i(-1, -1)
	if (before & ANOMALY) and (collected or not (after & ANOMALY)):
		var purified := cell.slot.under_anomaly_aura() or (not cell.is_empty() and cell.slot.data and cell.slot.data.id == "slot_purifier")
		if _unpaid == coord:
			_unpaid = NONE
		else:
			_add(&"anomaly_take" if collected and not purified else &"anomaly_clear", coord)
	elif (after & ANOMALY) and not (before & ANOMALY):
		_add(&"anomaly_set", coord)
	if (before & MANA) and (collected or not (after & MANA)):
		_add(&"residue_take", coord, 0.26, NONE, 0, not collected)
	elif (after & MANA) and not (before & MANA):
		_add(&"residue_set", coord)
	if (after & ~(MANA | ANOMALY)) != (before & ~(MANA | ANOMALY)):
		if after > before:
			_add(&"soul_release", coord, 1.46 if _birth_textures.has(coord) else 0.6)
		else:
			_add(&"soul_take", coord, 0.35)

func _add(kind: StringName, coord: Vector2i, seconds := 0.26, destination := Vector2i(-1,-1), layer := 0, play_sound := true, copy: CopyPresentation = null) -> void:
	var board := get_parent()
	if not board.main.grid_ui_slots.has(coord) or not board.main.grid_container.is_visible_in_tree():
		return
	if destination != NONE and not board.main.grid_ui_slots.has(destination):
		return
	var p: Vector2 = board.center_at(coord)
	var end: Vector2 = board.center_at(destination) if destination.x >= 0 else p
	if _strokes.size() >= 48:
		_finish_stroke(_strokes.pop_front())
	_strokes.append({"kind":kind, "p":p, "end":end, "age":0.0, "duration":maxf(0.08, seconds), "layer":layer})
	var stroke := _strokes.back() as Dictionary
	if copy and copy.sync(board):
		stroke["copy"] = copy
	elif kind == &"transform_copy":
		stroke["quiet"] = true
	elif kind in [&"rune_form", &"soul_take"]:
		# Creation and payment still emit their normal events and audio.
		# Only the extra geometric overlay is replaced by the copy itself.
		for other in _strokes:
			var active: CopyPresentation = other.get("copy")
			if active and ((kind == &"rune_form" and active.target.grid_position == coord) or (kind == &"soul_take" and active.soul and active.soul.grid_position == coord)):
				stroke["quiet"] = true
				active.sync(board)
	if kind in [&"heat_gain", &"heat_spend", &"mana_deposit", &"soul_release"]:
		board.light.hide()
		for other in _strokes:
			if other.p == p and other.kind in [&"read_soul", &"read_fire", &"read_water"]:
				other["quiet"] = true
	if kind == &"heat_spend":
		# The mana itself carries the effect from the instant heat is spent.
		var basin: ManaPieceVisual = board.main.grid_ui_slots[coord]._mana_group
		if basin:
			basin.warm_after_spend(coord)
	if kind == &"soul_release" and _birth_textures.has(coord):
		var stone: Texture2D = _birth_textures[coord]
		_birth_textures.erase(coord)
		stroke["stone"] = stone
		stroke["pixels"] = stone.get_image()
		stroke["socket"] = board.main.grid_ui_slots[coord]
		_pose_soul(stroke,0.0)
	set_process(true)
	queue_redraw()
	presented.emit(kind, destination if kind == &"mana_deposit" else coord)
	# Preserve the cell animation when the pouch already voices the credit.
	if not play_sound:
		return
	if _audio_frame != Engine.get_process_frames():
		_audio_frame = Engine.get_process_frames()
		_heard.clear()
	var tone: StringName = ACCENTS.get(kind, kind)
	if layer == 0 and tone not in _heard and (tone in ELEMENTS or tone in SPECIAL):
		_heard.append(tone)
		get_node("/root/SoundManager").play_detail(tone)

func _pose_soul(stroke: Dictionary, t: float) -> void:
	if not is_instance_valid(stroke.get("socket")):
		return
	var sprite := stroke.socket.get_node_or_null("LooseSoul") as Sprite2D
	if not sprite or not sprite.visible or sprite.get("absorb_time") >= 0:
		return
	var rise := smoothstep(0.79,0.99,t)
	sprite.self_modulate.a = rise
	sprite.scale = Vector2.ONE
	sprite.offset = Vector2.ZERO

func _finish_stroke(stroke: Dictionary) -> void:
	if stroke.has("copy"):
		stroke.copy.release()
		stroke.erase("copy")
		stroke["quiet"] = true
	if not is_instance_valid(stroke.get("socket")):
		return
	var sprite := stroke.socket.get_node_or_null("LooseSoul") as Sprite2D
	if sprite:
		sprite.self_modulate.a = 1.0
		sprite.offset = Vector2.ZERO
		sprite.scale = Vector2.ONE

func _process(delta: float) -> void:
	for i in range(_strokes.size()-1, -1, -1):
		var stroke := _strokes[i]
		stroke.age += delta
		if stroke.has("copy") and not stroke.copy.sync(get_parent()):
			stroke.age = stroke.duration
		if stroke.has("stone"):
			var cell: GridSlot = stroke.socket.current_slot_data if is_instance_valid(stroke.socket) else null
			if not cell or cell.loose_souls == 0:
				stroke.age = stroke.duration
			else:
				_pose_soul(stroke,stroke.age / stroke.duration)
		if stroke.age >= stroke.duration:
			_finish_stroke(stroke)
			_strokes.remove_at(i)
	if _strokes.is_empty():
		set_process(false)
	queue_redraw()

func _line(a: Vector2, b: Vector2, ink: Color) -> void:
	draw_line(a.round(), b.round(), ink, 1.0, false)

func _draw() -> void:
	for stroke in _strokes:
		if stroke.get("quiet",false) or stroke.kind in [&"residue_set", &"residue_take", &"anomaly_set", &"anomaly_deposit"]:
			continue
		var t: float = stroke.age / stroke.duration
		var p: Vector2 = stroke.p
		if stroke.has("copy"):
			stroke.copy.paint(self, p, stroke.end, t)
			continue
		var side := -1.0 if int(stroke.layer) else 1.0
		var d := sin(t * PI)
		match stroke.kind:
			&"soul_release":
				if stroke.has("stone"):
					ResourceInk.birth(self, p, stroke.pixels, t)
				else:
					for j in 5:
						var q := p + Vector2(12*sin(j*5.14), 8-23*t)
						_line(q,q+Vector2.UP,ResourceInk.LILAC if j%2==0 else VIOLET)
			&"heat_spend":
				continue
			&"heat_gain", &"mana_deposit":
				ResourceInk.paint(self, stroke.kind, p, stroke.end, t, stroke.layer)
			&"read_fire", &"oil_burn":
				for j in 3:
					var spark := p + Vector2(side*(10+j*2 + sin(5*t+j)), 7-j*3-16*t)
					_line(spark, spark + Vector2.DOWN*(1+j%2), EMBER if t < 0.63 else ASH)
				if stroke.kind == &"oil_burn":
					_line(p+Vector2(-14,14),p+Vector2(lerpf(-13,14,t),14),ASH)
			&"read_water":
				draw_arc(p, 9+8*t, 0.15, TAU-0.15, 20, BLUE if t < 0.43 else SEA, 1.0, false)
			&"read_air":
				draw_arc(p, 15, PI*t, PI*t+1.9, 12, PALE, 1.0, false)
				draw_arc(p, 12, PI*t+0.4, PI*t+1.5, 8, ASH, 1.0, false)
			&"read_earth":
				_line(p+Vector2(-9,14+d), p+Vector2(9,14+d), ASH)
				for j in [-1, 1]:
					var grain := p+Vector2(j*(10+6*t), 13-4*d)
					_line(grain,grain+Vector2.RIGHT,ASH)
			&"read_soul", &"soul_take":
				var q := p + Vector2(11*side, -5-9*d)
				if stroke.kind == &"soul_take":
					q = p + Vector2.from_angle(t*TAU)*14*(1-t)
				draw_arc(q.round(), 2+2*d, 0, TAU, 4, VIOLET if t < 0.65 else PLUM, 1.0, false)
			&"read_back", &"reader_jump":
				var dest: Vector2 = stroke.end
				var axis := (dest - p).normalized()
				var tip := p.lerp(dest, t)
				for j in [-1, 1]:
					_line(tip-axis*4 + j*axis.orthogonal()*2, tip, BLUE)
			&"residue_take", &"residue_set", &"anomaly_set", &"anomaly_clear", &"anomaly_take":
				var mana: bool = stroke.kind in [&"residue_set", &"residue_take"]
				var opening: bool = stroke.kind in [&"residue_set", &"anomaly_clear"]
				var radius := lerpf(3, 16, t if opening else 1-t)
				for j in 4:
					var axis := Vector2.from_angle(j*PI/2 + t*(1.0 if mana else -1.4))
					var q := p+axis*radius
					_line(q, q + axis.orthogonal()*(2 if mana else 4), BLUE if mana else PLUM)
					if not mana:
						_line(q, q-axis*3, VIOLET)
			_:
				_draw_reaction(stroke.kind, p, stroke.end, t, d)

# Each mote is one or two bright pixels between short, four-point glints.
# The deposit tightens into the socket, leaving the actual residue visible.
func _glint(point: Vector2, ink: Color, height: float) -> void:
	var p := point.round()
	if height > 0.65:
		_line(p - Vector2.RIGHT, p + Vector2.RIGHT, ink)
		_line(p - Vector2.UP * 2, p + Vector2.UP * 2, ink)
	else:
		draw_rect(Rect2(p, Vector2.ONE), ink)

func _draw_reaction(kind: StringName, p: Vector2, end: Vector2, t: float, d: float) -> void:
	match kind:
		&"charge_transfer", &"mark_paid", &"soul_offering", &"transform_copy":
			var ink := SEA if kind == &"mark_paid" else VIOLET
			if kind == &"charge_transfer":
				ink = PALE
			for j in 4:
				var u := t * 1.3 - j * 0.10
				if u < 0.0 or u > 1.0:
					continue
				var bow := Vector2(3 * sin(j * 3.5), -minf(38.0, 6 + p.distance_to(end) * 0.16))
				var grain := p.lerp(end, u) + bow * sin(u * PI)
				_glint(grain, ink if j % 2 == 0 else ASH, 1.0 if j == 0 else 0.0)
		&"anomaly_deposit", &"mark_convert", &"mark_restore", &"anomaly_purified", &"anomaly_aura":
			var dark := kind == &"anomaly_deposit" or (kind in [&"mark_convert", &"anomaly_aura"] and t < 0.48)
			var restoring := kind == &"mark_restore"
			for j in 6:
				var a := j * TAU / 6.0 + t * (1.45 if dark else -1.15)
				var r := 5.0 + 13.0 * (1.0 - t) * (1.0 - t)
				if restoring:
					r = 8.0 + 6.0 * d
				var point := p + Vector2.from_angle(a) * (r + (j % 3) * (1.0-t))
				_glint(point, VIOLET if dark else (SEA if j % 2 == 0 else BLUE), sin(t * TAU + j))
			if t > 0.68:
				_glint(p, VIOLET if dark else SEA, 1.0)
		&"rune_shift", &"rune_swap", &"rune_rotate", &"rune_reappear", &"rune_duplicate":
			var axis := (end-p).normalized()
			for j in (2 if kind == &"rune_swap" else 1):
				var start := p if j == 0 else end
				var finish := end if j == 0 else p
				var point := start.lerp(finish, t) + axis.orthogonal() * d * (5.0 if j == 0 else -5.0)
				var ink := VIOLET if kind in [&"rune_reappear", &"rune_duplicate"] else PALE
				draw_arc(point.round(), 2 + d * 2, PI*t, PI*t + PI*1.5, 3, ink, 1.0, false)
		&"machine_awake", &"rune_rebirth", &"soul_bind", &"resurrection_mark", &"rune_form", &"rune_copy":
			var machine := kind == &"machine_awake"
			var ink := SEA if machine or kind == &"rune_copy" else VIOLET
			if kind == &"rune_rebirth" or kind == &"resurrection_mark":
				ink = EMBER
			if kind == &"rune_form":
				ink = PALE
			var segments := 6 if machine else 3
			for j in segments:
				var a := TAU * j / float(segments) + (t * PI if machine else t)
				var r := 16 - t * 5
				draw_arc(p, r, a, a + 2.5/segments, 5, ink, 1.0, false)
				if machine:
					draw_arc(p, r+2, -a, -a+0.23, 3, ASH, 1.0, false)
		&"rune_shatter":
			for j in 4:
				var axis := Vector2.from_angle(j*PI*0.5+0.6)
				var chip := p + axis*(8+t*8) + Vector2.DOWN*(4*t*t)
				_line(chip, chip+axis*2, ASH)
		&"formation":
			# Low seams keep both rune faces and the reader clear.
			for j in [-1, 1]:
				var foot := p + Vector2(j*(14 - 4*d), 15)
				_line(foot, foot + Vector2(j*3, -3), ASH)
				_line(foot, foot + Vector2(-j*4, 0), PALE)
		&"condition_miss", &"mark_missing", &"target_missing", &"soul_missing", &"anomaly_unpaid", &"disabled", &"exhausted", &"residue_skip", &"charge_spent":
			var ink := PLUM if kind in [&"soul_missing", &"mark_missing", &"anomaly_unpaid"] else ASH
			for j in [-1, 1]:
				var point := p + Vector2(j * (1 + 3*t), 13 + d*2)
				_line(point, point + Vector2(j * 4, 0), ink)
		&"score_multiplied":
			var count := p + Vector2(-13, 10 - 3*d)
			for j in [-1, 1]:
				_line(count + Vector2(j*2, 2), count - Vector2(j*2, 2), PALE)
		&"condition_met", &"condition_bypass":
			var point := p + Vector2(-12, 10 - d*2)
			_line(point-Vector2(2,2), point, PALE)
			_line(point, point+Vector2(4,-4), SEA if kind == &"condition_bypass" else PALE)
		&"charge_free", &"charge_extra", &"charge_reserved", &"charge_queued", &"charge_refund", &"charge_permanent", &"score_permanent", &"charge_shift", &"return_bonus":
			var point := p + Vector2(12, 12-5*d)
			if kind in [&"charge_free", &"charge_reserved", &"charge_queued"]:
				draw_arc(point.round(), 2+ d, -PI*t, -PI*t+1.65*PI, 8, SEA, 1.0, false)
			elif kind in [&"return_bonus", &"charge_refund"]:
				_line(point+Vector2(2,-2), point+Vector2.LEFT, PALE)
				_line(point+Vector2(2,2), point+Vector2.LEFT, PALE)
			else:
				_glint(point, PALE, 1.0)
				if kind in [&"charge_permanent", &"score_permanent"]:
					_line(point+Vector2(-2,4), point+Vector2(2,4), SEA)
