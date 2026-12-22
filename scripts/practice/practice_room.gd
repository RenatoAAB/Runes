extends Control

const Intro := preload("res://scripts/practice/practice_intro.gd")
var intro: Intro

const Motion := preload("res://scripts/ui/book_motion.gd")
const Lessons := preload("res://scripts/practice/practice_lessons.gd")
const PauseTab := preload("res://scripts/ui/reading_pause.gd")
const BOARD := preload("res://scenes/practice/practice_board.tscn")
const IGNITER := preload("res://resources/slot_modifiers/slot_igniter.tres")
const SINGLE := preload("res://resources/slot_pieces/piece_single.tres")
const INFERNO := preload("res://resources/relics/relic_inferno.tres")
const NONE := PracticeTargets.NONE

@onready var display: SubViewport = $Layout/BoardView/Board
@onready var journal := $Layout/BoardView/Board/Guide
@onready var marks := journal.get_node("Marks")
@onready var action: Button = journal.action
@onready var hint: Button = journal.hint
@onready var stats := get_node("/root/Stats")
@onready var bus := get_node("/root/EventBus")

var board: MainController
var pause_tab: PauseTab
var game: PracticeGame
var shop: ShopManager
var panel: PanelInstance
var reading: PracticeReading
var targets: PracticeTargets
var lesson_index := 0
var step_index := 0
var lesson: Dictionary
var completed := {}
var index_open := false
var _observed := {}
var _explained := {}
var _cue := {}
var _queued_cues: Array[Dictionary] = []
var _hint_time := 0.0
var _hint_shown := false
var _poll_time := 0.0
var _last_shop := false
var _inspected_face: RuneUI
var _leaving := false

func _ready() -> void:
	get_viewport().size_changed.connect(_fit_board)
	$Layout.item_rect_changed.connect(_fit_board)
	_fit_board()
	stats.begin_practice()
	journal.index_button.pressed.connect(_toggle_index)
	journal.close_button.pressed.connect(_toggle_index)
	journal.get_node("BookBackdrop").gui_input.connect(_index_backdrop_input)
	journal.reset_button.pressed.connect(_repeat)
	journal.back_button.pressed.connect(_leave.bind("res://scenes/entrance.tscn"))
	action.pressed.connect(_action)
	hint.pressed.connect(_hint_pressed)
	journal.details_changed.connect(_update_action)
	journal.continue_requested.connect(_continue_reading)
	bus.drag_ended.connect(_drag_ended)
	journal.build_index(Lessons.ALL, _choose_lesson)
	open_lesson(0)

func _fit_board() -> void:
	var layout: Control = $Layout
	var board_view: SubViewportContainer = $Layout/BoardView
	var to_pixels := layout.get_viewport_transform() * layout.get_global_transform()
	var pixels := Vector2i((layout.size * to_pixels.get_scale()).round()).maxi(1)
	display.size = pixels
	board_view.size = Vector2(pixels)
	board_view.scale = layout.size / Vector2(pixels)

func _exit_tree() -> void:
	_leaving = true
	if is_instance_valid(board) and is_instance_valid(board.reader) and board.reader.is_running:
		board.reader.stop_sequence()
	if is_instance_valid(stats):
		stats.end_practice()
	if is_instance_valid(bus):
		_clear_bus()
		bus.current_money = stats.get_money()

func _clear_bus() -> void:
	bus.set_battle_references(null, null)
	bus.is_battle_active = false
	bus.round_ledger = null
	bus.current_score = 0
	bus.current_panel_index = 0
	bus.current_battle_events.clear()
	bus.current_panel_slot_events.clear()
	bus.current_planning_events.clear()

func _leave(path: String) -> void:
	if not _leaving:
		_leaving = true
		if path == "res://scenes/main.tscn":
			get_node("/root/SoundManager").play_detail(&"run_open")
		get_tree().change_scene_to_file.call_deferred(path)

func _repeat() -> void:
	open_lesson(lesson_index)

func open_lesson(index: int, panel_number := 0) -> void:
	if _leaving or index < 0 or index >= Lessons.ALL.size():
		return
	var entering := not is_instance_valid(board)
	var resetting := not entering and index == lesson_index and panel_number == 0
	_queued_cues.clear()
	_cue = {}
	if is_instance_valid(board):
		if display.gui_is_dragging():
			display.gui_cancel_drag()
		if board.reader.is_running:
			board.reader.stop_sequence()
		journal.reparent(display, false)
		board.free()
	_clear_bus()
	intro = null
	lesson_index = index
	step_index = 0
	_observed.clear()
	_explained.clear()
	lesson = Lessons.ALL[index].duplicate(true)
	_inspected_face = null
	_hint_time = 0
	_hint_shown = false
	index_open = false
	stats.reset_practice(lesson.get("mana", 35 if lesson.get("shop", false) else 0))
	bus.current_money = stats.get_money()

	board = BOARD.instantiate() as MainController
	board.process_mode = Node.PROCESS_MODE_PAUSABLE
	display.add_child(board)
	journal.reparent(board.get_node("UI"), false)
	pause_tab = board.get_node("ReadingTools/Pause")
	pause_tab.pause_changed.connect(_pause_changed)
	board.get_node("UI/GameUI/PanelInscription/ReaderLight").absorption_changed.connect(_crystal_changed)
	journal.bind_shop_notes.call_deferred(weakref(board.shop_ui))
	game = board.game_manager as PracticeGame
	shop = board.get_shop_manager()
	board.shop_ui.enter_panel_button.text = "Voltar"
	board.shop_ui.enter_panel_button.accessibility_name = "Voltar ao painel"
	panel = game.reader.panel_instance
	targets = PracticeTargets.new()
	targets.board = board
	if lesson.get("intro", false):
		intro = Intro.new(panel_number, targets)
		lesson.merge(intro.spec, true)
		game.read_allowed = _can_read_intro
		board.enter_shop_button.disabled = true
		board.enter_shop_button.hide()
	board.get_node("UI/TooltipManager").rune_inspected.connect(_inspection_changed)
	reading = PracticeReading.new()
	board.add_child(reading)
	reading.bind(board)
	reading.finding.connect(_finding)
	game.reading_finished.connect(_read_finished)
	board.reader.sequence_started.connect(_read_started)
	board.reader.step_started.connect(_follow_contact)
	board.shop_ui.rune_purchased.connect(_purchased_rune)
	board.shop_ui.modifier_purchased.connect(_purchased_modifier)
	board.shop_ui.relic_purchased.connect(_purchased_relic)
	board.shop_ui.sell_area.rune_sold.connect(_sold)
	shop.transaction_completed.connect(_transaction)
	shop.shop_updated.connect(_offers_changed, CONNECT_DEFERRED)
	shop.insufficient_funds.connect(_short_funds)
	panel.slot_unlocked.connect(_unlocked)
	board.reader.reading_pace = null
	board.reader.step_delay = 0.78
	var crystal_info := board.get_node("UI/GameUI/CrystalInfo") as Control
	crystal_info.hide()
	stock_bench()
	for coord: Vector2i in lesson.get("grid", {}):
		board.grid_manager.place_rune(Lessons.RUNES[lesson.grid[coord]], coord)
	for id: String in lesson.get("bag", []):
		board.inventory_manager.add_rune(RuneInstance.new(Lessons.RUNES[id]))
	if lesson.get("piece", false):
		board._extra_inventory.add_slot_piece_from_data(SINGLE)
	board._update_money_display()
	if lesson.get("shop", false):
		board._on_enter_shop_pressed()
	elif goal() == "free":
		board._on_view_panel_requested()
	_last_shop = board.shop_ui.visible
	journal.start_lesson(lesson)
	_refresh()
	Motion.turn(journal.page)
	var audio := get_node("/root/SoundManager")
	if entering:
		audio.play_detail(&"practice_open")
	elif resetting:
		audio.play_detail(&"lesson_reset")
	elif goal() == "free":
		audio.play_detail(&"practice_free")
	else:
		audio.play_cue(&"turn_page")
	match goal():
		"sell": journal.tell("A fonte devolve Mana em troca de runas. Arraste Chuva da bolsa até a água.", 0.0)
		"buy_mod": journal.tell("Na fornalha se forjam modificadores. Compre o Igniter na prateleira de cima. Ele triplica os pontos das runas de Fogo na casa gravada.", 0.0)
		"buy_relic": journal.tell("O altar guarda relíquias. Compre O Inferno. A cada runa de Fogo que desperta, seu multiplicador cresce.", 0.0)

func stock_bench() -> void:
	shop.set_seed(813 + lesson_index)
	shop.refresh_shop(1)
	if goal() != "free":
		shop.available_modifiers.assign([IGNITER])
		shop.available_pieces.assign([SINGLE])
		shop.available_relics.assign([INFERNO])
		shop.shop_updated.emit()

func goal() -> String:
	if intro:
		return intro.goal()
	if lesson.is_empty() or lesson.steps.is_empty():
		return "free"
	if step_index < lesson.steps.size():
		for gesture: String in lesson.steps[step_index][1]:
			if not _observed.has(gesture):
				return gesture
	return ""

func _teaches(gesture: String) -> bool:
	for row: Array in lesson.steps:
		if gesture in row[1]:
			return true
	return false

func _record(gesture: String, message: String) -> void:
	if _observed.has(gesture) or not _teaches(gesture):
		return
	_observed[gesture] = true
	while step_index < lesson.steps.size() and goal() == "":
		step_index += 1
	if step_index == lesson.steps.size():
		completed[lesson_index] = true
	_hint_time = 0.0
	_hint_shown = false
	if _cue.is_empty():
		journal.tell(message, 0.0 if goal() != "" else 5.0)
	_refresh()

func _can_read_intro() -> bool:
	return intro != null and not index_open and not get_tree().paused and not display.gui_is_dragging() and intro.goal() == "read_panel"


func _sync_intro() -> void:
	var g := intro.goal()
	reading.goal = g
	board.enter_shop_button.hide()
	if game.current_phase == GameEnums.GamePhase.PLANNING:
		board.activator_node.set_phase(GameEnums.GamePhase.PLANNING if _can_read_intro() else GameEnums.GamePhase.RESOLUTION)
	if not board.reader.is_running and _cue.is_empty() and not index_open:
		journal.focus_crystal(intro.spec.has("elements"))
		journal.tell(intro.prompt(), 0.0)
	_update_action()
	_update_marks()


func _refresh() -> void:
	if intro:
		_sync_intro()
		return
	reading.goal = goal()
	journal.mark_steps(step_index)
	_update_action()
	_update_marks()

func _update_action() -> void:
	if _leaving or not is_instance_valid(board):
		return
	var g := goal()
	if intro:
		hint.hide()
		action.visible = g in ["next_panel", ""] and not get_tree().paused and not board.reader.is_running
		action.disabled = not action.visible
		action.text = "Avançar" if g == "next_panel" else "Próxima"
		action.accessibility_name = action.text
		marks.emphasize(not _cue.is_empty())
		journal.set_location(false, false, lesson)
		return
	var change_view := PracticeTargets.SHOP_GOALS.has(g) != board.shop_ui.visible
	hint.visible = _cue.is_empty() and g not in ["", "free"]
	hint.text = "Fechar" if journal.details_open else "Dica"
	hint.accessibility_name = "Fechar dica" if journal.details_open else "Dica da lição"
	var guided_action: bool = not board.reader.is_running and (change_view or g in PracticeTargets.READ)
	action.visible = not get_tree().paused and (g in ["", "free"] or guided_action)
	action.disabled = get_tree().paused or (board.reader.is_running and g != "free")
	action.accessibility_name = ""
	if g == "":
		action.text = "Próxima"
	elif g == "free":
		action.text = "Jogar"
		action.accessibility_name = "Iniciar partida"
	elif change_view:
		action.text = "Painel" if board.shop_ui.visible else "Loja"
		action.accessibility_name = "Voltar ao painel" if board.shop_ui.visible else "Abrir loja"
	else:
		action.text = "Ler"
		action.accessibility_name = "Ler painel"
	marks.emphasize(get_tree().paused or journal.details_open)
	journal.set_location(board.shop_ui.visible, g == "buy_relic", lesson)

func _action() -> void:
	if get_tree().paused:
		return
	var g := goal()
	if g == "next_panel":
		open_lesson(0, intro.index + 1)
	elif g == "":
		open_lesson(lesson_index + 1)
	elif g == "free":
		_leave("res://scenes/main.tscn")
	elif board.reader.is_running:
		return
	elif PracticeTargets.SHOP_GOALS.has(g) != board.shop_ui.visible:
		if board.shop_ui.visible:
			board._on_view_panel_requested()
		else:
			board._on_enter_shop_pressed()
		_sync_view()
	elif g in PracticeTargets.READ:
		game.start_battle()

func _process(delta: float) -> void:
	if _leaving or not is_instance_valid(board):
		return
	if get_tree().paused:
		# Shop offers and the paper finish laying out even while the reader is held.
		if not _cue.is_empty():
			_update_marks()
		return
	if intro:
		if not index_open and not board.reader.is_running and not display.gui_is_dragging():
			var previous: int = intro.seen.size()
			if goal() in ["inspect", "elements"]:
				intro.inspect(board.get_node("UI/TooltipManager"), delta)
			if previous != intro.seen.size() or reading.goal != goal():
				_sync_intro()
			elif not intro.finished:
				_update_marks()
		return
	_poll_time += delta
	if _poll_time < 0.10:
		return
	var elapsed := _poll_time
	_poll_time = 0
	_sync_view()
	if index_open or board.reader.is_running or goal() in ["", "free"]:
		return
	_check_planning()
	_update_marks()
	_hint_time += elapsed
	if _hint_time >= 12.0 and not _hint_shown:
		_show_hint()

func _sync_view() -> void:
	if _last_shop != board.shop_ui.visible:
		_last_shop = board.shop_ui.visible
		_hint_time = 0
		_refresh()
		if goal() in Lessons.TIPS and PracticeTargets.SHOP_GOALS.has(goal()) == _last_shop:
			journal.tell(Lessons.TIPS[goal()], 0.0)

func _show_hint() -> void:
	var g := goal()
	if g in Lessons.TIPS and _cue.is_empty():
		journal.tell(Lessons.TIPS[g], 0.0)
		_hint_time = 0
		_hint_shown = true

func _hint_pressed() -> void:
	if goal() not in Lessons.TIPS or not _cue.is_empty():
		return
	get_node("/root/SoundManager").play_cue(&"turn_page")
	if not journal.details_open and board.reader.is_running:
		pause_tab.pause_for_reading()
	journal.show_details(lesson.rule, Lessons.TIPS[goal()])
	Motion.turn(journal.annotation if journal.details_open and journal.in_shop else journal.page)
	_hint_time = 0
	_hint_shown = true

func _drag_ended(success: bool) -> void:
	if intro:
		# The slot updates its rune face just after the drop event.
		_sync_drop.call_deferred(board)
		return
	if not success and is_instance_valid(board) and not index_open and not board.reader.is_running:
		_show_hint()

func _sync_drop(source: MainController) -> void:
	if not _leaving and is_instance_valid(source) and source == board and not board.reader.is_running:
		_sync_intro()


func _check_planning() -> void:
	if _teaches("install_mod") and not _observed.has("fire_mod"):
		var installed := targets.igniter_at()
		if installed != NONE and installed == targets.rune_at("queimadura"):
			_record("install_mod", "O Igniter está sob Queimadura. Clique no disco para testar o multiplicador.")
		elif _observed.erase("install_mod"):
			_refresh()
		elif installed != NONE and goal() == "install_mod":
			journal.tell("Mova Queimadura até a casa que recebeu o Igniter.")
	if _teaches("equip") and not _observed.has("multiply"):
		if panel.attached_relics.any(func(relic: RelicInstance) -> bool: return relic.data == INFERNO):
			_record("equip", "O Inferno está equipado. Acione o disco para ver seu efeito.")
		elif _observed.erase("equip"):
			step_index = 0
			_refresh()

func _purchased_rune(rune: RuneInstance) -> void:
	if _observed.has("pedestal"):
		_record("buy_rune", "%s foi para a bolsa." % rune.data.rune_name)
	elif _teaches("pedestal"):
		journal.tell("A runa é sua. Escolha um pedestal para chamar novas runas à fonte.")

func _purchased_modifier(modifier: SlotModifierData) -> void:
	if modifier == IGNITER:
		_record("buy_mod", "O Igniter e a peça de expansão estão na bolsa. Volte ao painel.")

func _purchased_relic(relic: RelicInstance) -> void:
	if relic.data == INFERNO:
		_record("buy_relic", "O Inferno está na bolsa. Volte ao painel para equipá-lo.")

func _sold(rune: RuneInstance, price: int) -> void:
	if rune.data.id == "chuva":
		var message := "A fonte devolveu %d de Mana." % price
		if not _observed.has("pedestal"):
			message += " Ofereça 1 de Mana a um pedestal elemental para atrair novas runas."
		_record("sell", message)

func _unlocked(_coord: Vector2i) -> void:
	var message := "O leitor já pode passar pela nova casa."
	if not _observed.has("install_mod"):
		message += " Arraste o Igniter até Queimadura."
	_record("expand", message)

func _transaction(ok: bool, message: String) -> void:
	if not ok:
		if not message.to_lower().contains("mana"):
			_show_hint()
		return
	if _teaches("pedestal") and not _observed.has("pedestal"):
		for element: int in shop.elemental_weights:
			if shop.elemental_weights[element] > 0.201:
				_record("pedestal", "O pedestal favorece %s. Escolha uma das três ofertas." % NotebookContent.ELEMENT_NAMES[element])
				break
		if goal() == "pedestal":
			journal.tell("O pedestal neutro mantém as chances. Escolha um elemento.")

func _offers_changed() -> void:
	if not _leaving and _teaches("overclock") and shop.overclock_purchased_this_round and not _observed.has("overclock"):
		_record("overclock", "A fornalha revelou duas ofertas extras.")
		_finding("extras", "A fornalha arde em overclock. Acima, um modificador que cria Anomalia. Abaixo, uma expansão que não aceita modificadores.", NONE)

func _short_funds(cost: int, balance: int) -> void:
	journal.tell("Custa %d de Mana. Você tem %d. Recomece a lição para repor o saldo." % [cost, balance])
	_hint_shown = true

func _read_started(_context: BattleContext) -> void:
	_check_planning()
	_hint_time = 0
	journal.dismiss_note()
	journal.focus_crystal(intro != null)
	_refresh()

func _finding(id: String, message: String, coord: Vector2i) -> void:
	if _leaving or goal() == "free" or _explained.has(id):
		return
	_explained[id] = true
	_queued_cues.append({"id": id, "message": message, "coord": coord})
	if _cue.is_empty():
		_present_cue()

func _present_cue() -> void:
	_cue = _queued_cues.pop_front()
	if _cue.id in ["reserva", "calor"]:
		board.get_node("UI/GameUI/HeatPressure").finish_transition()
	if _cue.id in ["vizinha", "calor", "igniter", "recuo", "reliquia"]:
		board.score_label.finish_inscription()
	pause_tab.pause_for_reading(false, journal)
	_order_guide()
	journal.focus_crystal(intro != null)
	journal.show_cue(_cue.message)
	_update_action()
	_update_marks()

func _continue_reading() -> void:
	if not index_open and not _cue.is_empty():
		pause_tab.resume_reading()

func _read_finished(points: int) -> void:
	match goal():
		"read_panel":
			intro.finished = true
			journal.focus_crystal(false)
			match intro.index:
				0: intro.result = "Chuva rendeu 1 de Mana. Agora você tem %d." % stats.get_money()
				2: intro.result = "Labareda e Queimadura somaram %d pontos." % points
				3: intro.result = "Com o Calor, Incêndio marcou %d pontos." % points
				4: intro.result = "Restou %d de Mana na bolsa." % stats.get_money()
				5:
					intro.result = "Queimadura ativou duas vezes e marcou %d pontos." % points
					completed[lesson_index] = true
		"fire_mod":
			if reading.ignited:
				_record("fire_mod", "Com o Igniter, o painel marcou %d pontos. Volte à fornalha." % points)
		"multiply":
			if reading.relic_factor > 1.0:
				_record("multiply", "O Inferno levou o painel de %d a %d pontos." % [reading.subtotal, points])
		"free":
			journal.tell("Leitura concluída com %d pontos. A loja recebeu novas ofertas." % points)
			shop.refresh_shop(1)
		_: _show_hint()
	_refresh()

func _update_marks() -> void:
	if not is_instance_valid(board):
		return
	var show_balance := intro != null and intro.finished and intro.index in [0, 4]
	board.money_label.set_guided(not index_open and (show_balance or _cue.get("id", "") == "anomalia"))
	if index_open or journal.crystal_presenting:
		marks.point_to([] as Array[Rect2], false)
	elif not _cue.is_empty():
		var caption: String = PracticeTargets.CUE_CAPTIONS[_cue.id]
		var contributions := {}
		if _cue.id == "reserva":
			caption = "%d de Calor" % reading.stored_heat
			for source in reading.fire_sources:
				contributions[targets.rect(targets.cell_at(source))] = reading.points_per_fire
		marks.point_to(targets.for_finding(_cue.id, _cue.coord), false, caption, contributions)
	elif intro and not board.reader.is_running:
		intro.show_marks(marks)
	elif goal() in ["", "free"]:
		marks.point_to([] as Array[Rect2], false)
	elif get_tree().paused and is_instance_valid(_inspected_face) and _inspected_face.is_visible_in_tree() and _inspected_face.rune_instance:
		marks.point_to([targets.rect(_inspected_face)] as Array[Rect2], false, _inspected_face.rune_instance.data.rune_name)
	elif board.reader.is_running:
		marks.point_to([] as Array[Rect2], false)
	else:
		var boxes := targets.for_goal(goal())
		marks.point_to(boxes, targets.linked, targets.caption(goal()))

func _follow_contact(coord: Vector2i) -> void:
	if not index_open and _cue.is_empty() and goal() in PracticeTargets.READ and board.reader.has_light_contact(board.grid_manager.get_slot(coord)):
		marks.point_to([targets.rect(targets.cell_at(coord))] as Array[Rect2], false)

func _inspection_changed(face: RuneUI) -> void:
	_inspected_face = face
	if get_tree().paused and not _leaving:
		_update_marks()

func _pause_changed(active: bool) -> void:
	if not active and index_open and not _cue.is_empty():
		pause_tab.pause_for_reading(false, journal)
		return
	if not active and not _cue.is_empty():
		_cue = {}
		journal.dismiss_cue()
		_order_guide()
		if not _queued_cues.is_empty():
			_present_cue()
			return
	_update_action()
	_update_marks()

func _crystal_changed(active: bool) -> void:
	if _leaving or not is_instance_valid(journal) or not journal.is_inside_tree():
		return
	journal.set_crystal_presenting(active)
	_order_guide()
	_update_marks()

func _order_guide() -> void:
	var above_shop: bool = not _cue.is_empty() and board.shop_ui.visible
	var layer := board.get_node("ReadingTools" if journal.crystal_presenting or above_shop else "UI")
	if journal.get_parent() != layer:
		journal.reparent(layer, false)

func _choose_lesson(index: int) -> void:
	if index == lesson_index:
		_toggle_index()
	else:
		open_lesson(index)

func _index_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		journal.get_node("BookBackdrop").accept_event()
		_toggle_index()

func _toggle_index() -> void:
	get_node("/root/SoundManager").play_cue(&"turn_page")
	index_open = not index_open
	if index_open and board.reader.is_running:
		pause_tab.pause_for_reading()
	journal.show_index(index_open, lesson_index, completed)
	Motion.turn(journal.book if index_open else journal.page)
	if not index_open and not _cue.is_empty():
		journal.show_cue(_cue.message)
	_update_action()
	_update_marks()
	if intro and not index_open and not board.reader.is_running:
		_sync_intro()
