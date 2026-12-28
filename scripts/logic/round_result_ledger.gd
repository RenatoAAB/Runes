class_name RoundResultLedger
extends RefCounted
## Observational ledger. Never changes gameplay state; snapshots are independent of cleanup.

var active := true
var summary: Dictionary = {"schema_version": 1, "complete": false, "round_number": 1,
	"total_score": 0, "target_score": 0, "victory": false, "unattributed_points": 0,
	"mana_net": 0, "mana_gained": 0, "mana_spent": 0,
	"heat_generated": 0, "heat_consumed": 0,
	"modifier_events": [], "runes": [], "panels": [], "relics": [], "created": [], "destroyed": [], "residues_produced": {}, "residues_consumed": {}}
var _rows: Dictionary = {}
var _runes: Dictionary = {}
# Panel cleanup releases live observers. Keep each participant until the battle
# closes so aborted battles never publish a partial level to a rune's book.
var _participants: Dictionary = {}
var _relics_by_row: Dictionary[int, RelicInstance] = {}
var _level := 0
var _states: Dictionary = {}
var _occupants: Dictionary = {}
var _residues: Dictionary = {}
var _sources: Array = []
var _executions: Array[Dictionary] = []
var _grid: GridManager
var _panel := 0
var _sequence := 0
var _enhancer_pending: Dictionary = {}

func register_grid(grid: GridManager, panel_index: int) -> void:
	_grid = grid
	_panel = panel_index
	_occupants.clear()
	_residues.clear()
	if not grid:
		return
	if _level == 0 and grid.is_inside_tree():
		var game := grid.get_tree().get_first_node_in_group("game_manager") as GameManager
		if game:
			_level = game.current_level
	for slot in grid.grid:
		_occupants[slot.grid_position] = slot.rune
		_residues[slot.grid_position] = slot.slot.get_residue_ids().duplicate()
		if slot.rune:
			_register(slot.rune, slot)
			_states[slot.rune.get_instance_id()] = _state(slot.rune)

func _identity(rune: RuneInstance) -> Dictionary:
	var icon: Texture2D = null
	if not rune.data.textures.is_empty():
		icon = rune.data.textures[mini(int(rune.data.tier), rune.data.textures.size() - 1)]
	return {"instance_id": rune.get_instance_id(), "rune_id": rune.data.id,
		"name": rune.data.rune_name, "icon": icon}

func _register(rune: RuneInstance, slot: GridSlot = null) -> Dictionary:
	var rid := rune.get_instance_id()
	if not _rows.has(rid):
		var row := _identity(rune)
		# Freeze the definition for inspection even if the rune is destroyed,
		# generated at runtime, or changed again during the next planning phase.
		# Effects and their definitions are shared resources. Mutable instance
		# values (life, elements, charges) are captured separately below.
		row.notebook_definition = rune.data.duplicate(false)
		row.merge({"panel_index": _panel, "slot_coord": slot.grid_position if slot else Vector2i(-1,-1),
			"points": 0, "passive_points": 0, "activations": 0, "charges_consumed": 0,
			"charges_remaining": maxi(0, rune.get_max_activations() - rune.current_activations),
			"heat_generated": 0, "heat_consumed": 0, "history": [], "permanent_gains": {}, "buffs_received": [], "modifiers": [],
			"residues_produced": {}, "residues_consumed": {}, "created": [], "destroyed": []})
		_rows[rid] = row
		_participants[rid] = rune
		_states[rid] = _state(rune)
		summary.runes.append(row)
	_runes[rid] = rune
	if not _states.has(rid):
		_states[rid] = _state(rune)
	return _rows[rid]

func _state(rune: RuneInstance) -> Dictionary:
	return {"permanent": rune.permanent_buffs.duplicate(true), "round": rune.stat_modifiers.duplicate(true)}

func _source() -> RuneInstance:
	if not _sources.is_empty():
		return _sources.back() as RuneInstance if _sources.back() is RuneInstance else null
	if not _executions.is_empty():
		return _runes.get(_executions.back().instance_id) as RuneInstance
	return null

func begin_effect(source: RuneInstance) -> void:
	if not active:
		return
	observe()
	_sources.append(source)

func end_effect() -> void:
	if not active:
		return
	observe()
	_sources.pop_back()
	_enhancer_pending.clear()

func begin_activation(rune: RuneInstance, slot: GridSlot, batch_id: int) -> void:
	if not active:
		return
	observe()
	var row := _register(rune, slot)
	_sequence += 1
	var entry := {"score": 0, "batch_id": batch_id, "sequence": _sequence}
	row.history.append(entry)
	row.activations += 1
	_executions.append({"instance_id": rune.get_instance_id(), "entry": entry})
	if not _sources.is_empty() and _sources.back() is Dictionary:
		var origin: Dictionary = _sources.back()
		if origin.rune_id == "slot_conector":
			record_modifier(rune, origin.slot, "connected", 1)
	# A slot factor is evidence only for a non-neutral factor actually used.
	if slot and not is_equal_approx(slot.get_multiplier(), 1.0):
		record_modifier(rune, slot, "slot_multiplier", slot.get_multiplier())

func end_activation() -> void:
	if not active:
		return
	observe()
	_executions.pop_back()

## Only a resolved rune effect generates or spends heat. A panel reset has
## no rune source, and changing a banked score multiplier costs no extra heat.
func record_heat_change(delta: int) -> void:
	if not active:
		return
	var source := _source()
	if source == null:
		return
	var row := _register(source)
	var field := "heat_generated" if delta > 0 else "heat_consumed"
	var amount := absi(delta)
	row[field] += amount
	summary[field] += amount

func record_score(amount: int, source: RuneInstance) -> void:
	if not active:
		return
	if not source:
		source = _source()
	if not source:
		summary.unattributed_points += amount
		return
	var row := _register(source)
	row.points += amount
	for i in range(_executions.size() - 1, -1, -1):
		if _executions[i].instance_id == source.get_instance_id():
			_executions[i].entry.score += amount
			return
	# Reactive/round hooks can score without consuming an activation.
	row.passive_points += amount

## Explicit slot scopes prevent nested rune actions inheriting the wrong source.
func begin_slot_effect(slot: GridSlot) -> void:
	if not active: return
	observe()
	var identity := _slot_identity(slot)
	identity.slot = slot
	_sources.append(identity)

func _slot_identity(slot: GridSlot) -> Dictionary:
	var modifier = slot.slot.get_applied_modifier_data()
	return {"rune_id": modifier.id if modifier else slot.slot.data.id,
		"notebook_definition": modifier.duplicate(false) if modifier else null,
		"name": modifier.display_name if modifier else slot.slot.data.slot_name,
		"icon": modifier.icon if modifier else slot.slot.data.modifier_overlay_texture}

## Called only after the engine has performed the operation. Amount is a factor
## for multipliers, a delta for additions, and the realized count for operations.
func record_modifier(rune: RuneInstance, slot: GridSlot, kind: String, amount: float, detail := "") -> void:
	if not active or not slot: return
	var identity := _slot_identity(slot)
	if kind == "slot_multiplier":
		identity = {"rune_id":"slot_factor", "name":"Slot", "icon":slot.slot.data.texture}
	var entries: Array = _register(rune, slot).modifiers if rune else summary.modifier_events
	for item in entries:
		if item.id == identity.rune_id and item.kind == kind and is_equal_approx(item.amount, amount) and item.detail == detail:
			item.count += 1
			return
	entries.append({"id":identity.rune_id,"name":identity.name,"icon":identity.icon,"notebook_definition":identity.get("notebook_definition"),
		"kind":kind,"amount":amount,"detail":detail,"count":1,
		"multiplier":amount if kind in ["score_multiplier","slot_multiplier"] else 1,
		"buff_multiplier":amount if kind=="buff_multiplier" else 1})

## Synchronize only fields restored by a known technical cleanup; unrelated
## changes, including genuine negative buffs, continue through observe().
func sync_restored(rune: RuneInstance, duration: String, attribute := "") -> void:
	if not active or not rune: return
	_register(rune)
	var current := _state(rune)
	if attribute.is_empty(): _states[rune.get_instance_id()][duration] = current[duration]
	else:
		var fallback := 1.0 if attribute.ends_with("multiplier") else 0.0
		_states[rune.get_instance_id()][duration][attribute] = current[duration].get(attribute, fallback)

func prepare_created_rune_bonus(rune: RuneInstance, slot: GridSlot, enhanced: bool) -> void:
	if not active: return
	_register(rune, slot)
	if enhanced: _enhancer_pending[rune.get_instance_id()] = slot

func mark_enhancer(slot: GridSlot) -> void:
	if active and not _sources.is_empty() and _sources.back() is RuneInstance:
		_enhancer_pending[slot.rune.get_instance_id()] = slot

func restored_residue(slot: GridSlot, id: String, recipient: RuneInstance = null) -> void:
	if not active: return
	# Restoration is not production. Removal was already observed independently.
	_residues[slot.grid_position] = slot.slot.get_residue_ids().duplicate()
	if recipient == null: recipient = slot.rune
	record_modifier(recipient, slot, "restored_residue", 1, id)

func observe() -> void:
	if not active or not _grid:
		return
	var source := _source()
	# Compare board identities as sets: moving a rune never creates/destroys a copy.
	var old_ids: Dictionary = {}
	var new_ids: Dictionary = {}
	for old in _occupants.values():
		if old:
			old_ids[old.get_instance_id()] = old
	for slot in _grid.grid:
		if slot.rune:
			new_ids[slot.rune.get_instance_id()] = slot.rune
			_register(slot.rune, slot)
		_occupants[slot.grid_position] = slot.rune
		var before: Array = _residues.get(slot.grid_position, [])
		var after: Array = slot.slot.get_residue_ids()
		for id in after:
			if id not in before:
				_record_residue("residues_produced", id, source)
		for id in before:
			if id not in after:
				# Board removal alone does not prove a rune consumed this residue.
				_record_residue("residues_consumed", id, null)
		_residues[slot.grid_position] = after.duplicate()
	for id in new_ids:
		if not old_ids.has(id):
			_record_lifecycle("created", new_ids[id], source)
	for id in old_ids:
		if not new_ids.has(id):
			_record_lifecycle("destroyed", old_ids[id], source)
	for id in _runes:
		var rune: RuneInstance = _runes[id]
		var previous: Dictionary = _states[id]
		var current := _state(rune)
		for duration in current:
			var attributes: Dictionary = previous[duration].duplicate()
			attributes.merge(current[duration])
			for attribute in attributes:
				var default_value = 1.0 if attribute.ends_with("multiplier") else 0
				var delta = current[duration].get(attribute, default_value) - previous[duration].get(attribute, default_value)
				if not is_zero_approx(float(delta)):
					var multiplier: bool = attribute.ends_with("multiplier")
					var before: float = previous[duration].get(attribute, default_value)
					var after: float = current[duration].get(attribute, default_value)
					var operation := "multiply" if multiplier and not is_zero_approx(before) else ("set" if multiplier else "add")
					var amount: float = after / before if operation=="multiply" else (after if operation=="set" else delta)
					var slot_origin: Dictionary = _sources.back() if not _sources.is_empty() and _sources.back() is Dictionary else {}
					if not slot_origin.is_empty() and attribute in ["score_multiplier","score_bonus"]:
						record_modifier(rune, slot_origin.slot, attribute if operation!="set" else "score_set", amount)
					else:
						_record_buff(_rows[id], source, attribute, duration, amount, operation)
					if _enhancer_pending.has(id):
						_enhancer_pending.erase(id)
		_states[id] = current
		_rows[id].charges_consumed = rune.current_activations
		_rows[id].charges_remaining = maxi(0, rune.get_max_activations() - rune.current_activations)
		# Removed copies keep the state in which they were last seen on the board.
		# In particular a living Phoenix can give its soul to its successor.
		if new_ids.has(id) or not _rows[id].has("notebook_alive"):
			_rows[id].notebook_alive = rune.alive
		_rows[id].notebook_elements = rune.get_elements().duplicate()
		_rows[id].notebook_score_gain = int(rune.permanent_buffs.get("score_bonus", 0))
		_rows[id].notebook_charge_gain = int(rune.permanent_buffs.get("activation_bonus", 0))
		_rows[id].notebook_charge_extra = int(rune.stat_modifiers.get("activation_bonus", 0))
	_enhancer_pending.clear()

func _record_buff(row: Dictionary, source: RuneInstance, attribute: String, duration: String, amount: float, operation := "add") -> void:
	var amplification: Dictionary = {}
	if _enhancer_pending.has(row.instance_id):
		var slot: GridSlot = _enhancer_pending[row.instance_id]
		amplification = _slot_identity(slot)
		amplification.amount = 2
		record_modifier(_runes[row.instance_id], slot, "buff_multiplier", 2, attribute)
	var source_id := source.get_instance_id() if source else 0
	if source_id == row.instance_id and duration == "permanent" and operation == "add" and amplification.is_empty():
		row.permanent_gains[attribute] = row.permanent_gains.get(attribute, 0.0) + amount
		return
	var identity := _identity(source) if source else _environment_source(row)
	for item in row.buffs_received:
		if item.source_instance_id == source_id and item.source_id == identity.rune_id and item.attribute == attribute and item.duration == duration and item.get("amplification",{}).is_empty() == amplification.is_empty() and item.get("operation", "add") == operation and is_equal_approx(item.amount, amount):
			item.count += 1
			return
	row.buffs_received.append({"source_instance_id": source_id, "source_id": identity.rune_id,
		"source_name": identity.name, "source_icon": identity.icon, "attribute": attribute,
		"duration": duration, "amount": amount, "count": 1, "operation": operation, "amplification":amplification})

func _environment_source(row: Dictionary) -> Dictionary:
	if not _sources.is_empty() and _sources.back() is Dictionary:
		return _sources.back()
	if _grid:
		var slot := _grid.get_slot(row.slot_coord)
		if slot and slot.slot:
			for id in ["gosmento", "vitrificado"]:
				if slot.has_state(id) or slot.slot.has_specific_residue(id):
					var info := TooltipTexts.get_residue_info(id)
					return {"rune_id": id, "name": info.get("name", id.capitalize()), "icon": null}
			var modifier = slot.slot.get_applied_modifier_data()
			if modifier:
				return {"rune_id": modifier.id, "name": modifier.display_name, "icon": modifier.icon}
			return {"rune_id": slot.slot.data.id, "name": slot.slot.data.slot_name, "icon": null}
	return {"rune_id": "environment", "name": "Efeito do painel", "icon": null}

func _record_lifecycle(key: String, rune: RuneInstance, source: RuneInstance, cause := "") -> void:
	var entry := _identity(rune)
	entry["source_instance_id"] = source.get_instance_id() if source else 0
	entry["cause"] = cause
	summary[key].append(entry)
	if source:
		_register(source)[key].append(entry.duplicate())
	elif key == "created" and not _sources.is_empty() and _sources.back() is Dictionary:
		record_modifier(rune, _sources.back().slot, "created", 1)

## The only observation allowed across cleanup: identities removed by Faminto.
## Buff expiry and charge resets must never be recorded as gameplay changes.
func capture_cleanup_removals(grid: GridManager) -> void:
	if not active:
		return
	for coord in _occupants:
		var old: RuneInstance = _occupants[coord]
		if old and grid.get_slot(coord).rune != old:
			_record_lifecycle("destroyed", old, null, "Faminto")
	_grid = null

func _record_residue(key: String, id: String, source: RuneInstance) -> void:
	summary[key][id] = summary[key].get(id, 0) + 1
	if source:
		var row := _register(source)
		row[key][id] = row[key].get(id, 0) + 1

## Only ActionConsumeResidue can attribute successful consumption to a rune.
## observe() owns aggregate removals, so this does not count the round twice.
func record_rune_consumption(id: String, source: RuneInstance) -> void:
	if not active or not source:
		return
	var row := _register(source)
	row.residues_consumed[id] = row.residues_consumed.get(id, 0) + 1

func record_economy(event: EconomyEvent) -> void:
	if not active:
		return
	var applied := event.balance_after - event.balance_before
	summary.mana_net += applied
	if applied > 0:
		summary.mana_gained += applied
	else:
		summary.mana_spent -= applied

func record_panel(event: PanelCompleteEvent) -> void:
	summary.panels.append({"panel_index": event.panel_index, "raw_score": event.raw_score,
		"final_score": event.final_score, "relic_multiplier": event.panel_multiplier})

func record_relic(event: RelicActivatedEvent) -> void:
	var data: RelicData = event.get_meta("relic_data", null)
	var copy: RelicInstance = event.get_meta("relic_instance", null)
	if copy:
		_relics_by_row[summary.relics.size()] = copy
	summary.relics.append({"units": event.get_meta("activation_units", 0),
		"relic_id": str(event.relic_id), "name": data.display_name if data else str(event.relic_id),
		"icon": data.icon if data else null, "notebook_definition": data, "panel_index": event.panel_index,
		"order_index": event.relic_order_index, "activations": 1, "multiplier": event.multiplier_value})

func finish_panel() -> void:
	observe()
	# Prevent a completed panel's reset from appearing as negative buffs on the next panel.
	_grid = null
	_runes.clear()
	_states.clear()
	_sources.clear()
	_executions.clear()

func finish(score: int, target: int, victory: bool) -> void:
	if not active:
		return
	finish_panel()
	# A standalone Reader has no GameManager. Its round number is the level.
	var level: int = _level if _level > 0 else summary.round_number
	for rid in _participants:
		var rune: RuneInstance = _participants[rid]
		var row: Dictionary = _rows[rid]
		rune.record_level_result(level, row.points, row.charges_consumed)
		row.notebook_history_by_level = rune.history_by_level.duplicate(true)
	_participants.clear()
	for index in _relics_by_row:
		var relic := _relics_by_row[index]
		var row: Dictionary = summary.relics[index]
		relic.record_level_result(level, row.units, row.multiplier)
		row.notebook_history_by_level = relic.history_by_level.duplicate(true)
	_relics_by_row.clear()
	summary.total_score = score
	summary.target_score = target
	summary.victory = victory
	summary.complete = true
	active = false

func snapshot() -> Dictionary:
	return summary.duplicate(true)
