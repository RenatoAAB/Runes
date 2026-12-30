extends RefCounted

## One read-only snapshot per hover. The plan uses the same
## selectors as the book. No action executes, including on secondary activations.
const TransformCopy = preload("res://scripts/effects/actions/action_transform_copy.gd")
const STEP := 0.365
const BIND := 0.48
var _events: Array[Dictionary]
var _battle: BattleContext
var _grid: GridManager
var _seen: Dictionary
var _gone: Dictionary
var _stones: Dictionary
var _reserved: Dictionary
var _taken: Dictionary


func build(main: Node, rune: RuneInstance, slot: GridSlot) -> Array[Dictionary]:
	_events = []
	_seen = {}
	_gone = {}
	_stones = {}
	_reserved = {}
	_taken = {}
	if not rune or not slot or not rune.data or rune.data.id == "humano":
		return _events
	_grid = main.grid_manager
	_battle = main.grid_highlighter._preview_context
	if not _grid or not _battle or slot.is_void() or rune.is_disabled:
		return _events
	var source := _add("source", slot, slot, 0.0)
	if rune.data.growth_per_creation > 0:
		# The passive has no destination of its own. Trace eligible creators
		# and show their actual prospective copy, not a second solid occupant.
		for cell in _grid.grid:
			if cell.rune and cell.rune.data.id in ["vida", "instabilidade"] and cell.rune.can_activate():
				_creator(cell, slot)
	elif rune.can_activate():
		_read(rune, slot, 0.0, false)
		# Let the full component land together before the selected stone
		# rises on its own to express the actual effect.
		for cue in _events:
			if cue.kind == "formation" and cue.origin == slot.grid_position:
				source.delay = cue.duration + 0.05
				break
	return _events


func _add(kind: String, origin: GridSlot, target: GridSlot, delay: float) -> Dictionary:
	var event := {"kind": kind, "origin": origin.grid_position, "target": target.grid_position, "delay": delay}
	_events.append(event)
	return event


func _formation(slot: GridSlot, start: float) -> float:
	var group := _grid.get_earth_formation(slot.grid_position)
	if group.is_empty():
		return start
	var steps := {slot: 0}
	var last := 0
	# get_earth_formation returns the connected component in breadth-first order.
	for member in group:
		for neighbor in _grid.get_neighbors(member.grid_position):
			if neighbor in group and not steps.has(neighbor):
				steps[neighbor] = steps[member] + 1
				last = maxi(last, steps[neighbor])
	var landing := start + 0.4 + 0.06 * last
	for member in group:
		var cue := _add("formation", slot, member, start + 0.06 * steps[member])
		cue.duration = landing
	return landing + 0.05


func _read(rune: RuneInstance, slot: GridSlot, start: float, simultaneous: bool) -> void:
	if rune.data.id == "humano" or _seen.has(rune):
		return
	_seen[rune] = true
	var ctx := EffectContext.new(rune, slot, _battle)
	ctx.previewing_read = true
	var at := start
	if rune.data.accepts_soul and not rune.alive and slot.loose_souls > 0:
		_add("bind", slot, slot, at)
		_taken[slot] = _taken.get(slot, 0) + 1
		at += BIND
	if not simultaneous and rune.data.id != "vida":
		at = _formation(slot, at)
	_effects(ctx, rune.data, at, simultaneous)


func _effects(ctx: EffectContext, data: RuneData, at: float, simultaneous: bool) -> void:
	var previous := false
	var contributors := {}
	for index in data.effects.size():
		var effect := data.effects[index]
		if not effect or effect.trigger != GameEnums.EffectTrigger.ON_READ or not effect.selector or not effect.action:
			continue
		ctx.effect_index = index
		var enabled := effect.get_preview_condition(ctx) != GameEffect.PreviewCondition.UNMET
		if effect.condition is ConditionPreviousEffectNew:
			enabled = previous
		if effect.condition is ConditionSimultaneousActivation and simultaneous:
			enabled = true
		var targets := effect.selector.get_preview(ctx)
		previous = enabled and not targets.is_empty()
		var source := ctx.source_slot
		var before := _events.size()
		if effect.condition is ConditionElementAdjacentNew:
			for cell in effect.condition.get_highlight_slots(ctx):
				_contribute(cell, source, contributors, at)
		if not enabled:
			continue
		var action := effect.action
		if not (action is ActionHeatedScore and action.basis == ActionHeatedScore.ScoreBasis.TRIGGER_NEIGHBORS):
			var values := action.get_value_source_slots(ctx)
			var formation: Array = _grid.get_earth_formation(source.grid_position) if not values.is_empty() else []
			for cell in values:
				if cell.rune and cell != source and cell not in formation:
					_contribute(cell, source, contributors, at)
		if before != _events.size():
			at += STEP
		if targets.is_empty():
			continue
		before = _events.size()
		_action(ctx, action, targets, at, simultaneous)
		previous = _events.size() > before
		for i in range(before, _events.size()):
			at = maxf(at, _events[i].delay + STEP)


func _contribute(cell: GridSlot, source: GridSlot, seen: Dictionary, at: float) -> void:
	if not cell.rune or seen.has(cell):
		return
	seen[cell] = true
	var hot := GameEnums.Element.FIRE in cell.rune.get_elements()
	if source.rune.data.id in ["lago", "mar", "cachoeira", "rio"]:
		hot = false
	_add("fire" if hot else "earth", cell, source, at)


func _creator(cell: GridSlot, light: GridSlot) -> void:
	var ctx := EffectContext.new(cell.rune, cell, _battle)
	for effect in cell.rune.data.effects:
		if not effect or not (effect.action is ActionDuplicateSelf or effect.action is TransformCopy):
			continue
		if effect.get_preview_condition(ctx) == GameEffect.PreviewCondition.UNMET:
			continue
		var bind := effect.can_absorb_before_read(ctx) and not cell.rune.alive
		if _copy(ctx, effect.action, effect.selector.get_preview(ctx), BIND if bind else 0.0, light) and bind:
			_add("bind", cell, cell, 0.0)


func _offering(source: GridSlot) -> GridSlot:
	for cell in _grid.get_sides(source):
		if not cell.is_void() and cell.loose_souls > _taken.get(cell, 0):
			_taken[cell] = _taken.get(cell, 0) + 1
			return cell
	return null


func _copy(ctx: EffectContext, action: EffectAction, targets: Array[GridSlot], at: float, light: GridSlot = null) -> bool:
	var cell := ctx.source_slot
	var destination: GridSlot
	var model := cell
	if action is TransformCopy:
		model = _grid.get_slot(cell.grid_position + Vector2i.UP)
		destination = _grid.get_slot(cell.grid_position + Vector2i.DOWN)
		if not model or model.is_void() or not model.rune or model in _gone:
			return false
		if not destination or destination.is_void() or not destination.is_empty() or destination in _reserved:
			return false
		var soul := _offering(cell)
		if not soul:
			return false
		_add("sacrifice", soul, cell, at)
		at += 0.464
	else:
		for candidate in targets:
			if not candidate.is_void() and candidate.is_empty() and candidate not in _reserved:
				destination = candidate
				break
	if not destination:
		return false
	_reserved[destination] = true
	var ghost := _add("ghost", cell, destination, at)
	ghost.id = String(model.rune.data.id)
	for observer in _grid.grid:
		if observer.rune and observer.rune.data.growth_per_creation > 0 and (not light or light == observer):
			_add("score_permanent", cell, observer, at + STEP)
	return true


func _cost(ctx: EffectContext, both: bool, at: float) -> bool:
	var source := ctx.source_slot
	var neighbors := _grid.get_sides(source)
	var partial: GridSlot
	for cell in neighbors:
		if cell.is_void():
			continue
		if cell.slot.has_specific_residue("mana_anomaly"):
			partial = cell
		if not cell.slot.has_specific_residue("mana_residue"):
			continue
		partial = cell
		if both:
			var paid := false
			for other in neighbors:
				if other.is_void() or not other.slot.has_specific_residue("mana_anomaly"):
					continue
				if other != cell or cell.slot.residue_key("mana_residue") != "mana_anomaly":
					_add("take_anomaly", other, source, at)
					paid = true
					break
			if not paid:
				continue
		_add("take_mana", cell, source, at)
		return true
	var missing := _add("short", partial if partial else source, source, at)
	missing.anomaly = partial != null and partial.slot.has_specific_residue("mana_anomaly")
	return false

func _reader(ctx: EffectContext, action: ActionMoveReader, targets: Array[GridSlot], at: float) -> void:
	var path := SelectorSequence.get_readable_traversal(ctx)
	var slot := ctx.source_slot
	var i := path.find(slot.grid_position)
	if i < 0:
		return
	var end := -1
	match action.mode:
		ActionMoveReader.MoveMode.TO_START:
			end = 0
		ActionMoveReader.MoveMode.REWIND_STEPS:
			end = maxi(0, i - action.rewind_steps(ctx, targets))
		ActionMoveReader.MoveMode.TO_PREVIOUS_ELEMENT:
			end = action._find_previous_element(ctx, i)
		ActionMoveReader.MoveMode.TO_NEAREST_RESIDUE:
			for j in range(i - 1, -1, -1):
				if _grid.get_slot(path[j]).slot.has_specific_residue(action.target_residue_id):
					end = j
					break
	if end >= 0 and end != i:
		_add("star", slot, _grid.get_slot(path[end]), at)
		for index in range(end, i):
			var crossed := _grid.get_slot(path[index])
			if crossed.rune and crossed not in _gone and crossed.rune.data.effects.any(func(effect: GameEffect) -> bool: return effect.trigger == GameEnums.EffectTrigger.ON_REWIND_PASSED):
				_add("score_permanent", slot, crossed, at + STEP)


func _trigger(source: GridSlot, cell: GridSlot, at: float, simultaneous: bool, free := false) -> void:
	if cell.is_void() or not cell.rune or cell in _gone or cell.rune in _seen:
		return
	if cell.rune.is_disabled or cell.rune.data.anomaly_aura or (not free and not cell.rune.can_activate()):
		return
	_add("activate", source, cell, at)
	_read(cell.rune, cell, at + 0.275, simultaneous)


func _action(ctx: EffectContext, act: EffectAction, targets: Array[GridSlot], at: float, simultaneous: bool) -> void:
	var src := ctx.source_slot
	var rune := ctx.source_rune
	var neighbors := _grid.get_sides(src)
	if act is ActionDuplicateSelf or act is TransformCopy:
		_copy(ctx, act, targets, at)
	elif act is ActionMoveReader:
		_reader(ctx, act, targets, at)
	elif act is ActionBankHeat:
		_add("burn", src, src, at)
		var path := SelectorSequence.get_readable_traversal(ctx)
		for i in range(path.find(src.grid_position) + 1, path.size()):
			var next := _grid.get_slot(path[i])
			if next.rune and next.rune.can_activate():
				_add("next", src, next, at + 0.425)
				break
	elif act is ActionSoul:
		if act.sacrifice_adjacent:
			var donor := _offering(src)
			if not donor:
				return
			_add("sacrifice", donor, src, at)
			at += STEP
			for cell in _grid.grid:
				if not cell.is_void():
					_add("mana_deposit", src, cell, at)
		else:
			_add("release", src, src, at)
		_add("destroy", src, src, at + STEP)
		_gone[src] = true
	elif act is ActionPayMarks:
		if _cost(ctx, act.needs_anomaly, at):
			_action(ctx, act.reward, targets, at + 0.445, simultaneous)
	elif act is ActionCopyEffects:
		var path := SelectorSequence.get_readable_traversal(ctx)
		var i := path.find(src.grid_position) - 1
		# An echo of an echo keeps walking back, exactly like the effect.
		while i >= 0 and _grid.get_slot(path[i]).rune and _grid.get_slot(path[i]).rune.data.id == "empatia":
			i -= 1
		var prev: GridSlot = _grid.get_slot(path[i]) if i >= 0 else null
		if prev and prev.rune and prev not in _gone and prev.rune.data.id != "humano":
			_add("activate", prev, src, at)
			_effects(ctx, prev.rune.data, at + STEP, simultaneous)
	elif act is ActionConsumeResidue:
		var count := 0
		for cell in targets:
			if not cell.is_void() and cell.slot.has_specific_residue(act.residue_id):
				_add("take_anomaly" if act.residue_id == "mana_anomaly" else "take_mana", cell, src, at)
				count += 1
				if act.max_consume > 0 and count >= act.max_consume:
					break
		if count and act.heat_per_consumed > 0:
			_add("heat", src, src, at + STEP)
	elif act is ActionHeatedScore:
		if act.basis != ActionHeatedScore.ScoreBasis.ADJACENT_FIRE:
			_add("burn", src, src, at)
			at += 0.425
		if act.basis == ActionHeatedScore.ScoreBasis.TRIGGER_NEIGHBORS:
			var before := _seen.size()
			for cell in neighbors:
				_trigger(src, cell, at, true)
			if before == _seen.size():
				return
			at += STEP
		elif act.basis != ActionHeatedScore.ScoreBasis.FIXED and act.get_value_source_slots(ctx).is_empty():
			return
		_add("points", src, src, at)
	elif act is ActionGenerateHeat:
		if rune.reads_this_round + 1 >= act.minimum_read and (act._units(ctx) > 0 or (act.scale == ActionGenerateHeat.Scale.PETRIFIED_PANEL and not _stones.is_empty())):
			_add("heat", src, src, at)
	elif act is ActionScalePermanentScore:
		match act.payment:
			ActionScalePermanentScore.Payment.ADJACENT_ANOMALIES:
				var before := _events.size()
				for cell in neighbors:
					if not cell.is_void() and cell.slot.has_specific_residue("mana_anomaly"):
						_add("take_anomaly", cell, src, at)
				if before == _events.size():
					return
				at += STEP
			ActionScalePermanentScore.Payment.HEAT:
				_add("burn", src, src, at)
				at += STEP
		for cell in targets:
			if cell.rune:
				_add("score_permanent", src, cell, at)
	elif act is ActionScoreFormationPermanent:
		if act._total(ctx) > 0:
			_add("points", src, src, at)
	elif act is ActionScore:
		if act.value and act.value.resolve_int(ctx, targets) == 0:
			return
		var kind := "score_permanent" if act.is_permanent else "points"
		if act.apply_mode == ActionScore.ApplyMode.SOURCE:
			_add(kind, src, src, at)
		else:
			for cell in targets:
				if cell.rune:
					_add(kind, src, cell, at)
	elif act is ActionActivateFree:
		if act.spend_heat_in_read_order:
			_add("burn", src, src, at)
			var left := ctx.battle.heat
			for cell in act.slots_ahead(ctx):
				if left <= 0:
					break
				if act._eligible(cell.rune):
					_trigger(src, cell, at + STEP, true, true)
					left -= 1
	elif act is ActionReappear:
		var place := src
		var ahead: Array[GridSlot] = act.destination_selector.get_preview(ctx)
		if not ahead.is_empty() and not src.slot.is_petrified():
			place = ahead[0]
			var ghost := _add("ghost", src, place, at)
			ghost.id = String(rune.data.id)
			at += STEP
		if rune.alive or _taken.has(src):
			for cell in _grid.get_sides(place):
				if cell != src:
					_trigger(place, cell, at, simultaneous, true)
	elif act is ActionComposite:
		for child in act.actions:
			_action(ctx, child, targets, at, simultaneous)
			at += STEP
	elif act is ActionRecreateShuffled:
		for cell in neighbors:
			if cell.rune:
				_add("destroy", src, cell, at)
	elif act is ActionChargeNextRewind:
		# Which runes the charges reach depends on a later rewind.
		pass
	elif act is ActionSilenceRune:
		pass
	else:
		if act is ActionBuffActivation and act.value and act.value.resolve_int(ctx, targets) == 0:
			return
		for cell in targets:
			if cell.is_void() or cell in _gone:
				continue
			if act is ActionApplyResidue:
				if act.residue_id == "mana_residue":
					_add("mana_deposit", src, cell, at)
				elif act.residue_id == "mana_anomaly" and not cell.slot.has_specific_residue("mana_anomaly"):
					_add("anomaly_deposit", src, cell, at)
			elif act is ActionPetrify:
				if not cell.slot.is_petrified():
					_stones[cell] = true
					_add("stone", src, cell, at)
			elif cell.rune:
				if act is ActionDestroyRune:
					_add("destroy", src, cell, at)
					_gone[cell] = true
				elif act is ActionBuffActivation:
					_add("charge_permanent" if act.is_permanent else "charge_shift", src, cell, at)
				elif act is ActionFreeActivation or act is ActionRefundActivation:
					_add("charge_refund", src, cell, at)
				elif act is ActionTriggerActivation:
					_trigger(src, cell, at, simultaneous or act.simultaneous)
				elif act is ActionTriggerOrBuffActivation:
					if cell.rune.can_activate():
						_trigger(src, cell, at, simultaneous or act.simultaneous)
					elif act.accepts_preview_target(cell):
						_add("charge_shift", src, cell, at + STEP)

