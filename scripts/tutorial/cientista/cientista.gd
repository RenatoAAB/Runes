extends Node
const Shelf := preload("res://scripts/tutorial/cientista/estante.gd")
const Book := preload("res://scripts/ui/grimoire_motion.gd")
const Print := preload("res://scripts/tutorial/cientista/pagina.gd")
const Record := preload("res://scripts/tutorial/lapidario/registro.gd")
const Board := preload("res://scenes/practice/practice_board.tscn")
const Catalog := preload("res://scripts/ui/grimoire_catalog.gd")
const ID := "cientista"
const NAMES := ["queimadura","sopro","fluxo","tempo"]
const TEMPO := preload("res://resources/runes/common/rune_tempo.tres")
const CELLS := [Vector2i(1,0),Vector2i(2,0)]
const LOCKED := ["seal","read","passage","buy","return","free"]
const SHOP := ["passage","shop","fountain","buy","return"]
const CUT := Rect2(0,312,63,48)
const SEAL := Rect2(482,60,132,137)
var record = Record.new()
var pause_menu = preload("res://scripts/ui/pause/flow.gd").new()
var lesson
var newly_opened := false
var world := Shelf.choose_world()
var copybook = preload("res://scripts/tutorial/cientista/catalogo.gd").new()
var stats
var bus
var board
var game
var shelf
var targets: PracticeTargets
var book
var tips
var guide
var cues
var loja
var back: Button
var runes := {}
var step := "place0"
var trail := []
var values := {}
var past := 0
var turns := []
var goal := 200
var level := 1
var score := 0
var ready_page := false
var locked := false
var reading := false
var quiet := false
var leaving_hint := false
var last_layout := ""
var last_wheel := -1000
var boosted := false
var visited := []
var attempts := 0
var shop_page := "shop"
var survey := 0.0
var unveiling := false
var final_puzzle := false

func _ready() -> void:
	stats = get_node("/root/Stats")
	bus = get_node("/root/EventBus")
	if get_tree().has_meta(&"tutorial_world"):
		world = get_tree().get_meta(&"tutorial_world")
		get_tree().remove_meta(&"tutorial_world")
	get_viewport().size_changed.connect(_center)
	add_child(pause_menu)
	_shelf()
	pause_menu.intro(self)
	if pause_menu.splash:
		await pause_menu.splash.tree_exited
	shelf.reveal_pending()

func _center() -> void:
	if is_instance_valid(shelf):
		shelf.position = ((get_viewport().get_visible_rect().size - shelf.size) * 0.5).floor()

func _selected(index: int) -> void:
	pause_menu.index = index

func _returned(reveal: bool) -> void:
	lesson = null
	_shelf(reveal)

func _shelf(reveal := false) -> void:
	shelf = Shelf.new(world)
	shelf.available = 3 if record.is_open(ID) else (2 if record.is_open("magmatico") else 1)
	shelf.record = record
	shelf.winter = record.is_open("invernal")
	shelf.reveal = reveal
	add_child(shelf)
	_center()
	shelf.selected.connect(_selected)
	move_child(pause_menu, -1)
	shelf._exit.accessibility_name = "Começar"
	if not reveal and shelf.unlocked(pause_menu.index): shelf._select(pause_menu.index)
	pause_menu.index = shelf._selected
	shelf.confirmed.connect(_enter)
	locked = false

func _enter() -> void:
	var index: int = shelf.choice().x
	if not shelf.unlocked(index): return
	pause_menu.index = index
	if pause_menu.guided(index):
		_choose(index)
	else:
		_launch_run()

func _launch_run() -> void:
	var tree = get_tree()
	pause_menu.world = world
	tree.set_meta(Catalog.CHOICE,Vector2i(pause_menu.index, world))
	if tree.change_scene_to_file("res://scenes/grimoire_game.tscn")!=OK:
		tree.remove_meta(Catalog.CHOICE)
		shelf.resume()

func _choose(index:int) -> void:
	if locked: return
	locked = true
	await get_tree().create_timer(0.16, false).timeout
	shelf.queue_free()
	shelf = null
	newly_opened = false
	if index < 2:
		lesson = preload("res://scripts/tutorial/lapidario/terra.gd").new() if index == 0 else preload("res://scripts/tutorial/magmatico/magma.gd").new()
		lesson.world = world
		lesson.pause_menu = pause_menu
		lesson.record = record
		lesson.returned.connect(_returned, CONNECT_DEFERRED)
		add_child(lesson)
		move_child(pause_menu,-1)
		return
	locked = false
	_begin()

func _begin() -> void:
	var saved:Dictionary = record.restore(ID)
	step = saved.get("step","place0")
	level = saved.get("level",1)
	final_puzzle=saved.get("final_puzzle",false)
	unveiling=false
	trail = saved.get("trail",[]).duplicate()
	turns = saved.get("scores",[]).duplicate()
	score = turns.back() if not turns.is_empty() else 0
	values = saved.get("values",{}).duplicate(true)
	attempts = saved.get("attempts",0)
	shop_page = saved.get("shop_page","shop")
	survey = 0.0
	last_layout = ""
	past = 0
	leaving_hint = false
	reading = false
	quiet = false
	stats.begin_practice()
	bus.reset_session()
	stats.reset_practice(saved.get("mana",0))
	bus.current_money = stats.get_money()
	board = Board.instantiate()
	add_child(board)
	game = board.game_manager
	game.read_allowed = _can_read
	game.reading_finished.connect(_finished)
	board.reader.sequence_started.connect(_started)
	board.reader.step_started.connect(_visit)
	board.reader.reading_pace = null
	board.reader.step_delay = 0.69
	board.get_node("UI/GameUI/CrystalInfo").show()
	tips = board.get_node("UI/TooltipManager")
	tips.hide()
	targets = PracticeTargets.new()
	targets.board = board
	runes.clear()
	for i in NAMES.size():
		var id:String = NAMES[i]
		if i>=2 and not saved.get("runes",{}).has(id): continue
		var rune = RuneInstance.new(TEMPO if id=="tempo" else Catalog.RUNES[2][(i+1)%3])
		var data:Dictionary = saved.get("runes",{}).get(id,{})
		runes[id] = rune
		rune.history_by_level.assign(data.get("history",[]))
		if data.has("pos"):
			board.grid_manager.place_rune_instance(rune,data.pos)
		else:
			board.inventory_manager.add_rune_at(rune,data.get("slot",i))
	for pos in saved.get("marks",[]):
		board.grid_manager.get_slot(pos).slot.apply_residue("mana_anomaly")
		board.grid_manager.slot_changed.emit(pos)
	cues = preload("res://scripts/tutorial/cientista/luz.gd").new()
	cues.lesson = self
	board.get_node("UI").add_child(cues)
	book = Book.new()
	board.get_node("UI").add_child(book)
	book.z_index = 180
	for buf in book._buffers: buf.add_child(Print.new())
	back = preload("res://scripts/tutorial/cientista/saida.gd").new()
	board.get_node("UI").add_child(back)
	back.mouse_entered.connect(_back_hint.bind(true))
	back.mouse_exited.connect(_back_hint.bind(false))
	back.pressed.connect(_return.call_deferred)
	_round(level)
	if score>0: board.score_label.set_value(score)
	loja = preload("res://scripts/tutorial/cientista/loja.gd").new()
	board.add_child(loja)
	loja.attach(self)
	if step in SHOP and step!="passage":
		loja.allow(true)
		loja.restore_inside()
	loja.bought.connect(_bought)
	loja.crossed.connect(_crossed)
	_page(step)

func _round(n:int) -> void:
	level=n
	goal=600 if final_puzzle else (200 if n==1 else 400)
	game.current_level=level
	game.current_target_score=goal
	bus.begin_planning()
	game.level_started.emit(n,goal)

func _marks() -> Array:
	var marks:=[]
	for c in board.grid_manager.grid:
		if c.slot and c.slot.has_specific_residue("mana_anomaly"): marks.append(c.grid_position)
	return marks

func _checkpoint() -> void:
	if not is_instance_valid(board) or reading or quiet or step=="win" or get_viewport().gui_is_dragging():return
	var state:={}
	for id in runes:
		var r = runes[id]
		var pos := targets.rune_at(id)
		var data := {"history":r.history_by_level.duplicate(true)}
		if pos!=PracticeTargets.NONE: data.pos = pos
		else:
			data.slot = board.inventory_manager.slots.find(r)
			if data.slot<0:return
		state[id] = data
	record.store(ID,{"step":step,"trail":trail,"level":level,"scores":turns,"runes":state,"values":values,
		"mana":stats.get_money(),"marks":_marks(),"attempts":attempts,"shop_page":shop_page,"final_puzzle":final_puzzle},step if ready_page else "")

func _correct(n:int) -> bool:
	for i in n:
		if targets.rune_at(NAMES[i])!=CELLS[i]:return false
	return true

func _can_read() -> bool:
	if reading or past or quiet or locked or leaving_hint:return false
	return step=="free" or (step=="seal" and _correct(2))

func _crossed(inside:bool) -> void:
	survey = 0.0
	if inside and shop_page == "shop":
		# Leave the whole room visible before the first illustration.
		survey = 1.35
		book.cancel()
	_page(shop_page if inside else ("tempo" if runes.has("tempo") else "passage"))

func _bought(rune:RuneInstance) -> void:
	runes.tempo=rune
	_page("return")

func _discover_fluxo() -> void:
	# Only advancing from the first result grants a rune. Reviewing a page
	# or resuming this chapter never creates a second instance.
	if runes.has("fluxo"):return
	var rune := RuneInstance.new(Catalog.RUNES[2][0])
	if not board.inventory_manager.add_rune_at(rune,2):return
	runes.fluxo=rune
	_round(2)
	unveiling=true
	_page("charges")
	var slot=targets.bag("fluxo")
	if slot and slot.rune_ui:
		var tween:Tween=cues.reveal(slot.rune_ui)
		tween.finished.connect(_revealed)
	else:
		_revealed()

func _revealed() -> void:
	if locked or not is_instance_valid(board):return
	unveiling=false
	ready_page=true
	_show()
	_checkpoint()

func _page(id:String) -> void:
	step=id
	if step in ["shop","fountain","buy"]:
		shop_page=step
		# The player can leave before buying and return to the same page.
		for id_before in ["shop","fountain"]:
			if step==id_before:break
			if not id_before in trail:trail.append(id_before)
	ready_page=step not in LOCKED and not unveiling
	if step.begins_with("place"):ready_page=_correct(step.right(1).to_int()+1)
	if step!="free" and (trail.is_empty() or trail.back()!=step):
		if step in trail: trail.resize(trail.find(step))
		trail.append(step)
	_show()
	_checkpoint()

func _process(delta:float) -> void:
	if not is_instance_valid(board) or locked or reading or quiet:return
	if survey>0.0:
		survey=maxf(0.0,survey-delta)
		if survey==0.0:_show()
		return
	if past or get_viewport().gui_is_dragging():return
	var layout:=""
	for id in runes: layout+=str(targets.rune_at(id))+str(board.inventory_manager.slots.find(runes[id]))
	if layout==last_layout:return
	last_layout=layout
	if step.begins_with("place"):
		if targets.rune_at("queimadura")!=CELLS[0]:step="place0"
		_page(step)
	else:_checkpoint()

func _started(_ctx:BattleContext) -> void:
	reading=true
	leaving_hint=false
	score=0
	visited.clear()
	boosted=false
	cues.focus("")
	if level==1:
		board.reader.guided_return=CELLS[0]
		_page("read")
	else:
		quiet=true
		back.hide()
		tips.hide()
		book.cancel()

func _visit(pos:Vector2i) -> void:
	if not reading:return
	visited.append(pos)
	if level==1:
		if pos in CELLS:guide.track(0,CELLS.find(pos))
	elif targets.rune_at("queimadura")==pos:
		boosted=boosted or runes.queimadura.get_max_activations()>1

func _finished(total:int) -> void:
	if not reading or not is_instance_valid(board):return
	reading=false
	score=total
	turns.append(total)
	if level==1:
		board.reader.guided_return=PracticeTargets.NONE
		_page("spent")
		return
	await get_tree().create_timer(0.85, false).timeout
	quiet=false
	back.show()
	if total>=goal and not final_puzzle:
		attempts=0
		_page("solved")
		return
	if total>=goal:
		newly_opened = not record.is_open("invernal")
		record.finish(ID,"invernal",{"scores":turns})
		_page("win")
		return
	attempts+=1
	var key:="retry" if attempts>1 else ("hint_sopro" if boosted else "hint_fluxo")
	if final_puzzle:key="left" if attempts==1 else ("again_sopro" if attempts==2 else "solution")
	values[key]={"pontos":total,"meta":goal}
	_page(key)

func _advance() -> void:
	if locked or quiet or leaving_hint or not ready_page or reading or get_viewport().gui_is_dragging():return
	match step:
		"place0":_page("place1")
		"place1":_page("seal")
		"spent":_discover_fluxo()
		"solved":
			final_puzzle=true
			_round(level+1)
			_page("limit")
		"limit":
			# Only continuing the 400-point win pays the lesson budget.
			game._grant_victory_money()
			_page("prize")
		"prize":_page("pouch")
		"pouch":_page("interest")
		"interest":_page("passage")
		"tempo":_page("try600")
		"try600":_page("free")
		"left","again_sopro","solution":_retry()
		"shop":_page("fountain")
		"fountain":_page("buy")
		"charges":_page("trial")
		"hint_sopro","hint_fluxo","retry":_retry()
		"trial":_page("free")
		"win":_return()

func _retry() -> void:
	_round(level+1)
	_page("free")

func _input(e:InputEvent) -> void:
	if pause_menu.owns_pointer(e): return
	if e.is_action_pressed("ui_cancel"):return
	if not is_instance_valid(board) or locked or quiet:return
	if not e.is_pressed() or e.is_echo():return
	if not e is InputEventMouseButton:return
	if e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
		get_viewport().set_input_as_handled()
		if reading or unveiling or leaving_hint or get_viewport().gui_is_dragging():return
		if Time.get_ticks_msec()-last_wheel<230:return
		last_wheel=Time.get_ticks_msec()
		if survey>0.0:
			survey=0.0
			_show()
			return
		if e.button_index==MOUSE_BUTTON_WHEEL_UP:
			if past<trail.size()-(0 if step=="free" else 1):
				past+=1
				_show(-1)
		elif past>0:
			past-=1
			_show(1)
		else:_advance()
		return
	if back.get_global_rect().has_point(e.position):return
	if not past and not reading and not leaving_hint:
		if step=="free" or (step.begins_with("place") and not ready_page):return
		if step=="seal" and SEAL.has_point(e.position):return
		if step in SHOP and CUT.has_point(e.position):return
		if step=="buy" and loja.offer_control().get_global_rect().has_point(e.position):return
	get_viewport().set_input_as_handled()

func _back_hint(active:bool) -> void:
	if reading or locked or quiet or not is_instance_valid(board) or get_viewport().gui_is_dragging():return
	leaving_hint=active
	_show()

func _show(direction:=1) -> void:
	if quiet or not is_instance_valid(book):return
	var key:=step
	if leaving_hint:key="exit"
	elif past:key=trail[trail.size()-past-(0 if step=="free" else 1)]
	var active:=not past and not leaving_hint
	loja.allow(step in SHOP)
	loja.set_reviewing(not active)
	loja.present_offer(step in ["fountain","buy"] and key!="shop",active and step=="buy")
	if survey>0.0 and not leaving_hint:
		cues.focus("")
		return
	if not reading:
		board.activator_node.set_phase(GameEnums.GamePhase.PLANNING if _can_read() else GameEnums.GamePhase.RESOLUTION)
	var cue:=""
	if active and not ready_page and not reading:cue=key
	if active and key in ["trial","hint_fluxo","hint_sopro","retry"]:cue="meta"
	if active and key=="spent":cue="queimadura"
	if active and key=="charges":cue="fluxo"
	if active and key=="tempo":cue="tempo"
	if active and key in ["limit","try600"]:cue="meta"
	if unveiling:cue=""
	if active and key in ["pouch","interest","fountain"]:cue=key
	cues.focus(cue if cue!="free" else "")
	if key=="free":
		book.release_entry()
		tips.show()
		return
	tips.hide()
	var right:=key in ["read","spent","trial","solved","limit","try600","left","again_sopro","solution","prize","pouch","interest","passage","shop","fountain","buy","hint_fluxo","hint_sopro","retry","win"]
	var buf=book.inspect(key,Vector2(58,150) if right else Vector2(547,128),direction)
	book.recycling=true
	guide=buf.get_child(0)
	var unlocked:=past>0 or (ready_page and not leaving_hint and not reading)
	copybook.render(key,guide,unlocked,values.get(key,0))

func _return() -> void:
	if not is_instance_valid(board) or locked or quiet:return
	_checkpoint()
	locked=true
	if step=="win":
		book.release_entry()
		await get_tree().create_timer(Book.WAIT+Book.DOWN+0.04, false).timeout
	if board.reader.is_running:board.reader.stop_sequence()
	reading=false
	board.queue_free()
	board=null
	await get_tree().process_frame
	stats.end_practice()
	bus.reset_session()
	_shelf(step=="win" and newly_opened)
