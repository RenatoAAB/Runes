extends Node
signal returned(reveal: bool)
const Book := preload("res://scripts/ui/grimoire_motion.gd")
const Print := preload("res://scripts/tutorial/lapidario/pagina.gd")
const Record := preload("res://scripts/tutorial/lapidario/registro.gd")
const Board := preload("res://scenes/practice/practice_board.tscn")
const Catalog := preload("res://scripts/ui/grimoire_catalog.gd")
const ExitBook := preload("res://scripts/tutorial/lapidario/saida.gd")
const GOALS := [100,200,360]
const Anatomy := preload("res://scripts/tutorial/lapidario/ficha.gd")
const FIELDS := ["name","element","elements","charge","effect"]
var copybook = preload("res://scripts/tutorial/lapidario/catalogo.gd").new()
var trail := []
var past := 0
var first_bonus := {}
var cues
var newly_opened := false
var field := 0
var quiet := false
var remaining := 1
var back: Button
var leaving_hint := false
const ID := "lapidario"
const NEXT := "magmatico"
const CELLS := [Vector2i(0,0), Vector2i(1,0), Vector2i(2,0), Vector2i(1,1)]
const NAMES := ["quartzo","ametista","rocha","topazio"]
const STEPS := ["painel","runa","quartzo","formacao","rocha","topazio","meta","ritual","rocha_bonus","permanente","releitura","comparar","livre","fim","liberar"]
var record: Record
var world := 0
var pause_menu
var board
var game
var targets: PracticeTargets
var book
var guide
var tips
var runes := {}
var step := 0
var ready_page := false
var score := 0
var turns: Array = []
var level := 1
var goal := 100
var reading := false
var last_wheel := -1000
var last_layout := ""
var saved := {}
var stats
var bus
var locked := false

func _ready() -> void:
	stats = get_node("/root/Stats")
	bus = get_node("/root/EventBus")
	bus.rune_activation_started.connect(_activation)
	_begin()

func _begin() -> void:
	saved = record.restore(ID)
	step = saved.get("step",0)
	trail = saved.get("trail",[]).duplicate(true)
	first_bonus = saved.get("first_bonus",{}).duplicate(true)
	past = 0
	field = clampi(saved.get("field",0),0,FIELDS.size()-1)
	quiet = false
	ready_page = saved.get("ok",false)
	level = saved.get("level",1)
	turns = saved.get("scores",[]).duplicate()
	score = turns.back() if not turns.is_empty() else 0
	reading = false
	leaving_hint = false
	last_layout = ""
	stats.begin_practice()
	bus.reset_session()
	stats.reset_practice(0)
	bus.current_money = 0
	board = Board.instantiate()
	add_child(board)
	game = board.game_manager
	game.read_allowed = _can_read
	game.reading_finished.connect(_finished)
	board.reader.sequence_started.connect(_started)
	board.reader.reading_pace = null
	board.reader.step_delay = 0.48
	board.enter_shop_button.disabled = true
	board.enter_shop_button.hide()
	board.get_node("UI/GameUI/CrystalInfo").show()
	game.phase_changed.connect(_phase)
	tips = board.get_node("UI/TooltipManager")
	tips.hide()
	tips.rune_inspected.connect(_hovered)
	targets = PracticeTargets.new()
	targets.board = board
	runes.clear()
	for i in 4:
		var rune := RuneInstance.new(Catalog.RUNES[0][i])
		var id: String = rune.data.id
		var previous: Dictionary = saved.get("runes",{}).get(id,{})
		rune.permanent_buffs = previous.get("buffs",{}).duplicate(true)
		rune.history_by_level.assign(previous.get("history",[]))
		runes[id] = rune
		if previous.has("pos"):
			board.grid_manager.place_rune_instance(rune,previous.pos)
		else:
			board.inventory_manager.add_rune_at(rune,previous.get("slot",i))
	cues = preload("res://scripts/tutorial/lapidario/luz.gd").new()
	cues.lesson = self
	board.get_node("UI").add_child(cues)
	newly_opened = false
	book = Book.new()
	board.get_node("UI").add_child(book)
	book.z_index = 180
	for buf in book._buffers:
		buf.add_child(Print.new())
		buf.add_child(Anatomy.new())
		buf.get_child(1).hide()
	back = ExitBook.new()
	board.get_node("UI").add_child(back)
	back.mouse_entered.connect(_back_hint.bind(true))
	back.mouse_exited.connect(_back_hint.bind(false))
	back.pressed.connect(_return.call_deferred)
	_round(level)
	if score > 0: board.score_label.set_value(score)
	_show()
	_checkpoint()

func _phase(_p: int) -> void:
	board.enter_shop_button.hide()
	board.enter_shop_button.disabled = true

func _round(n: int) -> void:
	level = n
	remaining = _charges()
	game.current_level = level
	goal = GOALS[n-1]
	game.current_target_score = goal
	bus.begin_planning()
	game.level_started.emit(n,goal)
	board.enter_shop_button.hide()

func _layout() -> Dictionary:
	var result := {}
	for id in NAMES:
		var rune = runes[id]
		var pos := targets.rune_at(id)
		var state := {"buffs":rune.permanent_buffs.duplicate(true),"history":rune.history_by_level.duplicate(true)}
		if pos != PracticeTargets.NONE:
			state.pos = pos
		else:
			var slot: int = board.inventory_manager.slots.find(rune)
			if slot < 0: return {}
			state.slot = slot
		result[id] = state
	return result

func _checkpoint() -> void:
	if not is_instance_valid(board) or reading or step == 14 or get_viewport().gui_is_dragging(): return
	var state := _layout()
	if state.size() != 4: return
	saved = {"step":step,"trail":trail.duplicate(true),"field":field,"ok":ready_page,"level":level,"scores":turns.duplicate(),"runes":state}
	saved.first_bonus = first_bonus.duplicate(true)
	record.store(ID,saved,STEPS[step] if ready_page else "")

func _hovered(face) -> void:
	if past or leaving_hint or not is_instance_valid(face) or face.rune_instance == null: return
	var id: String = face.rune_instance.data.id
	if (step == 1 and id == "quartzo") or (step == 8 and id == "rocha"):
		_complete()

func _can_read() -> bool:
	return past == 0 and not reading and not ready_page and step in [7,10,12] and (step == 12 or _correct(4))

func _correct(n: int) -> bool:
	for i in n:
		if targets.rune_at(NAMES[i]) != CELLS[i]: return false
	return true

func _complete() -> void:
	if ready_page or reading: return
	ready_page = true
	_show()
	_checkpoint()

func _process(delta: float) -> void:
	if past: return
	if not is_instance_valid(board) or locked: return
	if reading: return
	if get_viewport().gui_is_dragging(): return
	var layout := ""
	for id in NAMES:
		layout += str(targets.rune_at(id)) + str(board.inventory_manager.slots.find(runes[id]))
	if layout != last_layout:
		last_layout = layout
		if step >= 2 and step <= 5:
			for i in mini(step-1,4):
				if targets.rune_at(NAMES[i]) != CELLS[i]:
					step = 2+i
					break
			ready_page = _correct(step-1)
			_show()
		_checkpoint()

func _charges() -> int:
	return maxi(0, runes.quartzo.get_max_activations() - runes.quartzo.current_activations)

func _activation(_slot, rune, _batch) -> void:
	if not reading or level == 3 or rune != runes.quartzo: return
	remaining = _charges()
	if is_instance_valid(guide) and not leaving_hint:
		guide.set_charge(remaining,true)

func _started(_ctx) -> void:
	reading = true
	leaving_hint = false
	score = 0
	remaining = _charges()
	if level == GOALS.size():
		quiet = true
		cues.focus("")
		tips.hide()
		back.hide()
		book.cancel()
		return
	# Reader only finishes after the crystal has absorbed the returning light.
	_show()

func _finished(total: int) -> void:
	if not is_instance_valid(board) or not reading: return
	reading = false
	score = total
	turns.append(total)
	record.mark(ID,STEPS[step])
	if level == GOALS.size() or total < goal:
		trail.erase("free")
		step = 13
		ready_page = true
		if quiet:
			_checkpoint()
			var active_board = board
			await get_tree().create_timer(1.0, false).timeout
			if not is_instance_valid(active_board) or active_board != board or locked: return
			quiet = false
			back.show()
		if total >= goal:
			_advance()
			return
	elif step == 7:
		first_bonus = runes.rocha.permanent_buffs.duplicate(true)
		step = 8
		ready_page = false
	elif step == 10:
		step = 11
		ready_page = true
	_show()
	_checkpoint()

func _gain() -> int:
	return int(runes.rocha.permanent_buffs.get("score_bonus",0))

func _bonuses() -> Array:
	var results := []
	for id in NAMES: results.append(runes[id].permanent_buffs)
	return results

func _advance() -> void:
	if locked or quiet or leaving_hint or not ready_page or reading or get_viewport().gui_is_dragging(): return
	if step == 1:
		record.mark(ID,"quartzo_"+FIELDS[field])
		if field + 1 < FIELDS.size():
			field += 1
			_show()
			_checkpoint()
			return
	if step == 14:
		_return()
		return
	step += 1
	ready_page = step in [6,9,14]
	if step in [9,12]:
		_round(level+1)
	if step == 14:
		record.mark(ID,STEPS[step])
		newly_opened = not record.is_open(NEXT)
		record.finish(ID,NEXT,{"scores":turns,"bonuses":_bonuses()})
	if step >= 2 and step <= 5: ready_page = _correct(step-1)
	_show()
	_checkpoint()

func _input(e: InputEvent) -> void:
	if pause_menu.owns_pointer(e): return
	if e.is_action_pressed("ui_cancel"):return
	if not is_instance_valid(board) or locked: return
	if past == 0 and e is InputEventMouseMotion and step == 0 and not ready_page:
		if targets.rect(targets.cell_at(Vector2i(1,1))).has_point(e.position): _complete()
	if not e.is_pressed() or e.is_echo(): return
	if e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
		get_viewport().set_input_as_handled()
		if quiet or reading or leaving_hint or get_viewport().gui_is_dragging(): return
		if Time.get_ticks_msec()-last_wheel < 240: return
		last_wheel = Time.get_ticks_msec()
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			if past+1 < trail.size():
				past += 1
				_show(-1)
		elif past > 0:
			past -= 1
			_show(1)
			if past == 0 and not ready_page and step in [1,8]:
				_hovered(tips._rune_owner)
		else:
			_advance()
		return
	if past and e is InputEventMouseButton and not back.get_global_rect().has_point(e.position):
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if back.get_global_rect().has_point(e.position): return
		# The explanation stays on the current leaf until the physical action is complete.
		if not (step in [2,3,4,5,12] and not ready_page) and not Rect2(482,60,132,137).has_point(e.position):
			get_viewport().set_input_as_handled()

func _back_hint(active: bool) -> void:
	if reading or locked or quiet or not is_instance_valid(board) or get_viewport().gui_is_dragging(): return
	leaving_hint = active
	_show()

func _show(direction := 1) -> void:
	if quiet or not is_instance_valid(book): return
	if not reading:
		board.activator_node.set_phase(GameEnums.GamePhase.PLANNING if _can_read() else GameEnums.GamePhase.RESOLUTION)
	var key := _live_id()
	if leaving_hint:
		key = "exit"
	elif past > 0:
		key = trail[-1-past]
	elif trail.is_empty() or trail.back() != key:
		# A misplaced stone may reopen an earlier task. Keep a single route to it.
		if key in trail: trail.resize(trail.find(key))
		trail.append(key)
	var active := past == 0 and not leaving_hint and not quiet
	var show_target := key in ["path","meta"] or (not ready_page and key in ["panel","quartzo","rocha","seal","again","place0","place1","place2","place3"])
	cues.focus(key if active and show_target else "")
	if key == "free":
		book.release_entry()
		tips.show()
		return
	tips.hide()
	var show_crystal := key in ["path","growth","meta","rocha","bonus","restore","trial","loss","next"]
	var anchor := Vector2(58,150) if show_crystal else Vector2(547,128)
	var buf = book.inspect(key,anchor,direction)
	book.recycling = true
	guide = buf.get_child(0)
	var unlocked := past > 0 or (ready_page and not leaving_hint and not reading)
	var examples := runes
	var charge := remaining
	if past:
		# Review the printed examples, never rewind the actual board or its bonuses.
		examples = {"quartzo":RuneInstance.new(Catalog.RUNES[0][0]),"rocha":RuneInstance.new(Catalog.RUNES[0][2])}
		examples.rocha.permanent_buffs = first_bonus.duplicate(true)
		charge = 0 if key == "path" else examples.quartzo.get_max_activations()
	copybook.render(key,guide,buf.get_child(1),examples,unlocked,charge)

func _return() -> void:
	if not is_instance_valid(board) or locked: return
	_checkpoint()
	locked = true
	var reveal := step == 14
	if reveal:
		book.release_entry()
		await get_tree().create_timer(Book.WAIT + Book.DOWN + 0.04, false).timeout
	if board.reader.is_running:
		board.reader.stop_sequence()
	reading = false
	board.queue_free()
	board = null
	await get_tree().process_frame
	stats.end_practice()
	bus.reset_session()
	returned.emit(reveal and newly_opened)
	queue_free()


func _live_id() -> String:
	if reading: return "path" if level == 1 else "growth"
	if step == 1 and ready_page: return FIELDS[field]
	if step == 8 and ready_page: return "bonus"
	if step == 13: return "loss"
	return ["panel","quartzo","place0","place1","place2","place3","meta","seal","rocha","restore","again","trial","free","loss","next"][step]
