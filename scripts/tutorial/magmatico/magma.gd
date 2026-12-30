extends Node
signal returned(reveal: bool)
const Book := preload("res://scripts/ui/grimoire_motion.gd")
const Print := preload("res://scripts/tutorial/magmatico/pagina.gd")
const Record := preload("res://scripts/tutorial/lapidario/registro.gd")
const Board := preload("res://scenes/practice/practice_board.tscn")
const Catalog := preload("res://scripts/ui/grimoire_catalog.gd")
const ExitBook := preload("res://scripts/tutorial/lapidario/saida.gd")
const ID := "magmatico"
const NEXT := "cientista"
const SPEND_SCALE := 3.0
var meter
var consuming_face: RuneUI
const GOALS := [150,200,340]
var before_attempt := {}
const CELLS := [Vector2i(1,0),Vector2i(0,0),Vector2i(2,0)]
const NAMES := ["calor","labareda","lava"]
const PAGES := ["place0","place1","place2","hybrid","meter","seal","heat","bonus","crystal","trial"]
const ACTIONS := ["place0","place1","place2","seal","free"]
var copybook = preload("res://scripts/tutorial/magmatico/catalogo.gd").new()
var trail := []
var past := 0
var cues
var newly_opened := false
var quiet := false
var back: Button
var leaving_hint := false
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
var step := "place0"
var ready_page := false
var score := 0
var turns: Array = []
var level := 1
var goal := GOALS[0]
var reading := false
var last_wheel := -1000
var last_layout := ""
var stats
var bus
var locked := false
var heat := 0
var peak := 0
var values := {}
var context: BattleContext
var order := -1

func _ready() -> void:
	stats = get_node("/root/Stats")
	bus = get_node("/root/EventBus")
	bus.rune_activation_started.connect(_activation)
	_begin()

func _begin() -> void:
	var saved: Dictionary = record.restore(ID)
	step = saved.get("step","place0")
	trail = saved.get("trail",[]).duplicate()
	values = saved.get("values",{}).duplicate()
	past = 0
	quiet = false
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
	meter = board.get_node("UI/GameUI/HeatPressure")
	meter.discharge_seconds = meter.DISCHARGE_SECONDS * SPEND_SCALE
	meter.discharge_progress.connect(_on_discharge)
	game.read_allowed = _can_read
	game.reading_finished.connect(_finished)
	board.reader.sequence_started.connect(_started)
	board.reader.reading_pace = null
	board.reader.step_delay = 0.69
	board.enter_shop_button.disabled = true
	board.enter_shop_button.hide()
	board.get_node("UI/GameUI/CrystalInfo").show()
	game.phase_changed.connect(_phase)
	tips = board.get_node("UI/TooltipManager")
	tips.hide()
	targets = PracticeTargets.new()
	targets.board = board
	runes.clear()
	for i in NAMES.size():
		var rune := RuneInstance.new(Catalog.RUNES[1][i])
		var id: String = rune.data.id
		var previous: Dictionary = saved.get("runes",{}).get(id,{})
		rune.permanent_buffs = previous.get("buffs",{}).duplicate(true)
		rune.history_by_level.assign(previous.get("history",[]))
		runes[id] = rune
		if previous.has("pos"):
			board.grid_manager.place_rune_instance(rune,previous.pos)
			if previous.get("fixed",false): board.grid_manager.get_slot(previous.pos).slot.petrify()
		else:
			board.inventory_manager.add_rune_at(rune,previous.get("slot",i))
	cues = preload("res://scripts/tutorial/magmatico/luz.gd").new()
	cues.lesson = self
	board.get_node("UI").add_child(cues)
	newly_opened = false
	book = Book.new()
	board.get_node("UI").add_child(book)
	book.z_index = 180
	for buf in book._buffers: buf.add_child(Print.new())
	back = ExitBook.new()
	board.get_node("UI").add_child(back)
	back.mouse_entered.connect(_back_hint.bind(true))
	back.mouse_exited.connect(_back_hint.bind(false))
	back.pressed.connect(_return.call_deferred)
	_round(level)
	if score > 0: board.score_label.set_value(score)
	_page(step)

func _phase(_p: int) -> void:
	board.enter_shop_button.hide()
	board.enter_shop_button.disabled = true

func _round(n: int) -> void:
	level = n
	game.current_level = level
	goal = GOALS[n-1]
	if n == 3:
		# Labareda with two neighbours scores 200. Lava scores 50 plus its prior bonus.
		goal = mini(goal, 250 + int(runes.lava.permanent_buffs.get("score_bonus",0)))
	game.current_target_score = goal
	bus.begin_planning()
	game.level_started.emit(n,goal)
	board.enter_shop_button.hide()

func _checkpoint() -> void:
	if not is_instance_valid(board) or reading or step=="next" or get_viewport().gui_is_dragging(): return
	var state := {}
	for id in NAMES:
		var rune = runes[id]
		var pos := targets.rune_at(id)
		var data := {"buffs":rune.permanent_buffs.duplicate(true),"history":rune.history_by_level.duplicate(true)}
		if pos != PracticeTargets.NONE:
			data.pos = pos
			data.fixed = board.grid_manager.get_slot(pos).slot.is_petrified()
		else:
			var slot: int = board.inventory_manager.slots.find(rune)
			if slot < 0: return
			data.slot = slot
		state[id] = data
	record.store(ID,{"step":step,"trail":trail,"level":level,"scores":turns,"runes":state,"values":values},step if ready_page else "")

func _correct(n: int) -> bool:
	for i in n:
		if targets.rune_at(NAMES[i]) != CELLS[i]: return false
	return true

func _can_read() -> bool:
	if reading or past or quiet or locked: return false
	return step=="free" or (step=="seal" and _correct(3))

func _page(id: String) -> void:
	step = id
	ready_page = not step in ACTIONS
	if step.begins_with("place"): ready_page = _correct(step.right(1).to_int()+1)
	if step!="free" and (trail.is_empty() or trail.back()!=step):
		if step in trail: trail.resize(trail.find(step))
		trail.append(step)
	_show()
	_checkpoint()

func _process(delta: float) -> void:
	if not is_instance_valid(board) or locked or reading or quiet: return
	if past or get_viewport().gui_is_dragging(): return
	var layout := ""
	for id in NAMES:
		layout += str(targets.rune_at(id)) + str(board.inventory_manager.slots.find(runes[id]))
	if layout == last_layout: return
	last_layout = layout
	if step.begins_with("place"):
		for i in range(step.right(1).to_int()+1):
			if targets.rune_at(NAMES[i]) != CELLS[i]:
				step = PAGES[i]
				break
		_page(step)
	else: _checkpoint()

func _started(ctx: BattleContext) -> void:
	reading = true
	leaving_hint = false
	score = 0
	heat = 0
	peak = 0
	order = -1
	context = ctx
	ctx.heat_balance_changed.connect(_heat)
	cues.focus("")
	if level==3:
		# Retrying replays the same round. Failed attempts must not farm permanent points.
		before_attempt.clear()
		for id in NAMES:
			before_attempt[id] = {"buffs":runes[id].permanent_buffs.duplicate(true),
				"history":runes[id].history_by_level.duplicate(true)}
	if level >= 2:
		quiet = true
		tips.hide()
		back.hide()
		book.cancel()
	else:
		_page("heat")

func _on_discharge(progress:float) -> void:
	if is_instance_valid(consuming_face):
		consuming_face.set_ember(progress)
	if progress<0.0: consuming_face = null

func _heat(amount:int,_multiplier:int) -> void:
	if reading and amount < heat and context and context.current_slot:
		var slot = targets.cell_at(context.current_slot.grid_position)
		if is_instance_valid(slot):
			if slot._mana_group: slot._mana_group.afterheat_scale = SPEND_SCALE
			_on_discharge(-1.0)
			consuming_face = slot.rune_ui
			_on_discharge(0.0)
	heat = amount
	peak = maxi(peak,heat)
	if reading and not quiet: guide.track(heat,order)

func _activation(slot,rune,_batch) -> void:
	if not reading or quiet or not rune: return
	order = targets.rune_at(rune.data.id).x
	guide.track(heat,order)

func _disconnect_heat() -> void:
	_on_discharge(-1.0)
	if context and context.heat_balance_changed.is_connected(_heat): context.heat_balance_changed.disconnect(_heat)
	context = null

func _finished(total:int) -> void:
	if not is_instance_valid(board) or not reading: return
	_disconnect_heat()
	reading = false
	score = total
	turns.append(total)
	var gain := int(runes.lava.permanent_buffs.get("score_bonus",0))
	if level==1:
		values["heat"] = peak
		values["bonus"] = gain
		_page("bonus")
		return
	var active_board = board
	await get_tree().create_timer(1.0, false).timeout
	if not is_instance_valid(active_board) or board!=active_board or locked: return
	quiet = false
	back.show()
	if level==2:
		# The first free reading is exploratory, including when it falls short of 200.
		var result := "hint" if _correct(3) else "final"
		_round(3)
		values[result] = {"pontos":total, "meta":goal}
		_page(result)
		return
	if total < goal:
		for id in before_attempt:
			runes[id].permanent_buffs = before_attempt[id].buffs
			runes[id].history_by_level.assign(before_attempt[id].history)
		values["retry"] = {"pontos":total, "meta":goal}
		_page("retry")
		return
	newly_opened = not record.is_open(NEXT)
	record.finish(ID,NEXT,{"scores":turns,"bonus":gain})
	_page("next")

func _advance() -> void:
	if locked or quiet or leaving_hint or not ready_page or reading or get_viewport().gui_is_dragging(): return
	if step=="next":
		_return()
		return
	if step=="crystal": _round(2)
	if step in ["trial","hint","final","retry"]:
		if step=="retry": _round(3)
		_page("free")
		return
	_page(PAGES[PAGES.find(step)+1])

func _input(e: InputEvent) -> void:
	if pause_menu.owns_pointer(e): return
	if e.is_action_pressed("ui_cancel"):return
	if not is_instance_valid(board) or locked or quiet: return
	if not e.is_pressed() or e.is_echo(): return
	if e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
		get_viewport().set_input_as_handled()
		if reading or leaving_hint or get_viewport().gui_is_dragging(): return
		if Time.get_ticks_msec()-last_wheel < 230: return
		last_wheel = Time.get_ticks_msec()
		if e.button_index==MOUSE_BUTTON_WHEEL_UP:
			if past < trail.size() - (0 if step=="free" else 1):
				past += 1
				_show(-1)
		elif past>0:
			past -= 1
			_show(1)
		else: _advance()
		return
	if e is InputEventMouseButton:
		if back.get_global_rect().has_point(e.position): return
		if past or (not reading and not ((step.begins_with("place") or step=="free") and not ready_page) and not Rect2(482,60,132,137).has_point(e.position)):
			get_viewport().set_input_as_handled()

func _back_hint(active: bool) -> void:
	if reading or locked or quiet or not is_instance_valid(board) or get_viewport().gui_is_dragging(): return
	leaving_hint = active
	_show()

func _show(direction := 1) -> void:
	if quiet or not is_instance_valid(book): return
	if not reading:
		board.activator_node.set_phase(GameEnums.GamePhase.PLANNING if _can_read() else GameEnums.GamePhase.RESOLUTION)
	var key := step
	if leaving_hint: key = "exit"
	elif past: key = trail[trail.size()-past-(0 if step=="free" else 1)]
	var active := not past and not leaving_hint
	var cue := ""
	if active and not ready_page and not reading: cue = key
	if active and key in ["hybrid","bonus"]: cue="lava"
	if active and key=="crystal": cue="crystal"
	if active and key in ["trial","hint","final"]: cue="meta"
	if active and key=="meter": cue="meter"
	cues.focus(cue if cue!="free" else "")
	if key=="free":
		book.release_entry()
		tips.show()
		return
	tips.hide()
	var right := key in ["heat","bonus","crystal","trial","hint","final","retry","next"]
	var buf = book.inspect(key,Vector2(58,150) if right else Vector2(547,128),direction)
	book.recycling = true
	guide = buf.get_child(0)
	var unlocked := past>0 or (ready_page and not leaving_hint and not reading)
	copybook.render(key,guide,unlocked,values.get(key,0))
	if reading: guide.track(heat,order)

func _return() -> void:
	if not is_instance_valid(board) or locked or quiet: return
	_checkpoint()
	locked = true
	if step=="next":
		book.release_entry()
		await get_tree().create_timer(Book.WAIT+Book.DOWN+0.04, false).timeout
	_disconnect_heat()
	if board.reader.is_running: board.reader.stop_sequence()
	reading = false
	board.queue_free()
	board = null
	await get_tree().process_frame
	stats.end_practice()
	bus.reset_session()
	returned.emit(newly_opened)
	queue_free()
