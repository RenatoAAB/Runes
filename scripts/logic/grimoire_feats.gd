extends Node
## One observer per free run. Only completed achievements reach the profile.
signal achieved(id: String)

var _earned := {}
var _has_mana := false
var _has_anomaly := false
var _has_crystal := false
var _first_by_batch := {}
var _reading: BattleContext
var _cells: Array[SlotInstance] = []


func attach(board: MainController) -> void:
	bind_reader(board.reader)


func bind_reader(reader: Reader) -> void:
	reader.sequence_started.connect(_begin)
	reader.sequence_finished.connect(_end.unbind(1))
	reader.sequence_stopped.connect(_end)


func _begin(context: BattleContext) -> void:
	_end()
	_reading = context
	context.rune_destroyed.connect(_destroyed)
	context.rune_activation_started.connect(_activated)
	context.effect_resolved.connect(_effect)
	for cell in context.grid.grid:
		if cell.slot and not cell.slot.petrification_changed.is_connected(_crystal):
			_cells.append(cell.slot)
			cell.slot.petrification_changed.connect(_crystal)


func _end() -> void:
	if not _reading:
		return
	# Some modifiers generate an anomaly without an anomaly_deposit effect.
	_has_anomaly = _has_anomaly or _reading.mana_anomalies_created_count > 0
	_reading.rune_destroyed.disconnect(_destroyed)
	_reading.rune_activation_started.disconnect(_activated)
	_reading.effect_resolved.disconnect(_effect)
	for slot in _cells:
		slot.petrification_changed.disconnect(_crystal)
	_cells.clear()
	_first_by_batch.clear()
	_reading = null
	_check_alchemy()


func _destroyed(_slot: GridSlot, rune: RuneInstance) -> void:
	if rune:
		_grant("cinzento")


func _activated(_slot: GridSlot, rune: RuneInstance, batch_id: int) -> void:
	if batch_id < 0 or not rune or _earned.has("tempestuoso"):
		return
	# A batch can have just one member, or revisit the very same copy.
	var copy := rune.get_instance_id()
	if _first_by_batch.get(batch_id, copy) != copy:
		_grant("tempestuoso")
	else:
		_first_by_batch[batch_id] = copy


func _effect(kind: StringName, _origin: GridSlot, target: GridSlot) -> void:
	match kind:
		&"mana_deposit":
			_has_mana = true
		&"anomaly_deposit":
			_has_anomaly = true
		&"mark_convert":
			if target and target.slot and target.slot.mana_residue_count() > 0:
				_has_mana = true
		_:
			return
	_check_alchemy()


func _crystal(active: bool) -> void:
	if active:
		_has_crystal = true
		_check_alchemy()


func _check_alchemy() -> void:
	if _has_mana and _has_anomaly and _has_crystal:
		_grant("alquimico")


func _grant(id: String) -> void:
	if not _earned.has(id):
		_earned[id] = true
		achieved.emit(id)
