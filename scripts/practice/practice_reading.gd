class_name PracticeReading
extends Node
## Describe actual effects of this pass. The room owns presentation and acknowledgement.
signal finding(id: String, message: String, coord: Vector2i)
const NONE := Vector2i(-1, -1)

var board: MainController
var goal := ""
var last_coord := NONE
var mana_cell := NONE
var rewound := false
var ignited := false
var relic_factor := 1.0
var subtotal := 0
var fire_sources: Array[Vector2i] = []
var points_per_fire := 0
var stored_heat := 0
var _heated_rune: RuneInstance
var _anomaly_cell := NONE
var _scores := {}
var _visits := {}

func bind(main: MainController) -> void:
	board = main
	board.reader.sequence_started.connect(_started)
	board.reader.step_started.connect(_visit)
	board.reader.step_departing.connect(_before_contact)
	var bus := get_node("/root/EventBus")
	bus.economy_transaction.connect(_economy)
	bus.modifier_effect_applied.connect(_modifier)
	bus.relic_activated.connect(_relic)

func _started(context: BattleContext) -> void:
	last_coord = NONE
	mana_cell = NONE
	rewound = false
	ignited = false
	relic_factor = 1.0
	subtotal = 0
	fire_sources.clear()
	points_per_fire = 0
	stored_heat = 0
	_heated_rune = null
	_anomaly_cell = NONE
	_scores.clear()
	_visits.clear()
	context.score_event.connect(_score)
	context.rune_activation_finished.connect(_activated)

func _visit(coord: Vector2i) -> void:
	if last_coord != NONE and coord.y * GridManager.GRID_SIZE + coord.x < last_coord.y * GridManager.GRID_SIZE + last_coord.x:
		rewound = true
	last_coord = coord

func _score(amount: int, source: RuneInstance) -> void:
	if source:
		_scores[source] = _scores.get(source, 0) + amount

func _product(amount: int, factor: int, result: int) -> String:
	return "[b]%d × %d = %d[/b] pontos" % [amount, factor, result]

## Capture the inputs while they're still on the board, before the next
## activation spends the heat. Use the scoring action's own neighbour rule.
func _before_contact(destination: Vector2i, _delay: float) -> void:
	if goal != "read_panel" or _heated_rune or destination == NONE:
		return
	var battle := board.reader.battle_context
	var slot := board.grid_manager.get_slot(destination)
	if battle.heat <= 0 or not slot.rune or slot.rune.data.id != "incendio" or not slot.rune.can_activate():
		return
	for effect in slot.rune.data.effects:
		var action := effect.action as ActionHeatedScore
		if not action:
			continue
		var ctx := EffectContext.new(slot.rune, slot, battle)
		for neighbor in action.get_value_source_slots(ctx):
			fire_sources.append(neighbor.grid_position)
		if fire_sources.is_empty():
			return
		_heated_rune = slot.rune
		stored_heat = battle.heat
		points_per_fire = slot.rune.get_modified_score(action.points)
		var message := "Aquecimento gerou %d de Calor. Incêndio vai usar esse Calor para multiplicar seus pontos." % stored_heat
		finding.emit("reserva", message, destination)
		return

func _mark_below(start: Vector2i, residue: String) -> Vector2i:
	var pos := start + Vector2i.DOWN
	while board.grid_manager.is_valid_coord(pos):
		var cell := board.grid_manager.get_slot(pos)
		if not cell.is_void():
			return pos if cell.slot.has_specific_residue(residue) else NONE
		pos += Vector2i.DOWN
	return NONE

func _activated(slot: GridSlot, rune: RuneInstance, _batch: int) -> void:
	_visits[rune] = _visits.get(rune, 0) + 1
	if goal == "fire_mod" and ignited and rune.data.id == "queimadura":
		finding.emit("igniter", "Queimadura é de Fogo. O Igniter triplicou seus pontos para %d." % _scores.get(rune, 0), slot.grid_position)
	if goal != "read_panel":
		return
	match rune.data.id:
		"chuva":
			mana_cell = _mark_below(slot.grid_position, "mana_residue")
			if mana_cell != NONE:
				finding.emit("mana", "Chuva deixou Mana aqui. Quando a luz passar, você ganha 1 de Mana.", mana_cell)
		"borbulhar":
			_anomaly_cell = _mark_below(slot.grid_position, "mana_anomaly")
			if _anomaly_cell != NONE:
				finding.emit("origem", "Borbulhar deixou uma Anomalia aqui. Quando a luz passar, você perde 2 de Mana.", _anomaly_cell)
		"labareda":
			if not _heated_rune and _scores.get(rune, 0) > 0:
				finding.emit("vizinha", "Queimadura é de Fogo. Ao lado dela, Labareda marcou %d pontos e gerou 1 de Calor." % _scores[rune], slot.grid_position)
		"incendio":
			if rune == _heated_rune and _scores.get(rune, 0) > 0:
				var spent := stored_heat - board.reader.battle_context.heat
				var base := fire_sources.size() * points_per_fire
				var points: int = _scores[rune]
				var message := "Incêndio marcou %d pontos." % points
				if spent > 0 and base * spent == points:
					message = "Incêndio consumiu %d de Calor.\n\n" % spent
					message += _product(base, spent, points)
				finding.emit("calor", message, slot.grid_position)
		"queimadura":
			if rewound and _visits[rune] == 2:
				finding.emit("recuo", "Fluxo deu cargas extras a Queimadura. Brisa fez a luz voltar e ativá-la de novo.", slot.grid_position)

func _economy(event: EconomyEvent) -> void:
	if goal != "read_panel" or not board.reader.is_running:
		return
	if event.amount < 0 and last_coord == _anomaly_cell:
		var message := "A Anomalia consumiu %d de Mana. Seu saldo caiu de %d para %d." % [-event.amount, event.balance_before, event.balance_after]
		finding.emit("anomalia", message, last_coord)

func _modifier(_slot: GridSlot, id: String, _result: Dictionary) -> void:
	if id == "slot_igniter" and board.reader.is_running:
		ignited = true

func _relic(event: RelicActivatedEvent) -> void:
	if goal == "multiply" and board.reader.is_running and event.relic_id == &"relic_inferno":
		relic_factor = event.multiplier_value
		subtotal = board.reader.total_score
		if relic_factor > 1.0:
			finding.emit("reliquia", "Com %d pontos no painel, O Inferno desperta. Sua chama multiplica o total por %s." % [subtotal, String.num(relic_factor, 2).replace(".", ",")], NONE)
