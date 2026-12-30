class_name EffectAction
extends Resource

var _modifier_observations: Array[Dictionary] = []

## Base class for the action performed by a GameEffect.
## Actions use ValueResolver for dynamic values and report value source slots for highlights.

func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
	pass


func get_description() -> String:
	return ""


## Returns description with resolved runtime values when context is available.
## Override in actions that display dynamic numerical values.
func get_description_with_context(ctx: EffectContext) -> String:
	return get_description()


## Returns description with keyword/target text colorized by effect index.
## Override in actions that colorize parts of their description.
func get_description_colored(effect_index: int) -> String:
	return get_description()

## True when execution may choose only some of the preview candidates.
func has_random_preview_targets(_count: int) -> bool:
	return false


## The recipient is the grid cell, independently of its occupant.
func applies_to_cell() -> bool:
	return false


func get_preview_unit(_on_board: bool) -> String:
	return ""


func get_empty_preview_text() -> String:
	return "Sem alvo agora"


## Compact magnitude for the illustrated card, using the same inputs as gameplay.
func get_preview_amount(_ctx: EffectContext, _targets: Array[GridSlot]) -> String:
	return ""


func _format_preview_range(amounts: Array[int]) -> String:
	if amounts.is_empty():
		return ""
	var low: int = amounts.min()
	var high: int = amounts.max()
	return "%+d" % low if low == high else "%+d a %+d" % [low, high]


func accepts_preview_target(_slot: GridSlot) -> bool:
	return true

## The selector is available to actions whose result depends on the receiving slots.
func get_preview_description(ctx: EffectContext, _selector: EffectSelector, effect_index: int) -> String:
	return get_description_with_context(ctx) if ctx else get_description_colored(effect_index)


## True when the rule reads the source's four sides, which a Refractor widens.
func reads_sides() -> bool:
	return false


func get_value_source_slots(ctx: EffectContext) -> Array[GridSlot]:
	return []


func get_keywords() -> Array[StringName]:
	return []


func _gain_permanent_score(rune: RuneInstance, slot: GridSlot, amount: int, battle: BattleContext) -> void:
	if slot and slot.rune == rune:
		slot.gain_permanent_score(amount, battle)
	else:
		# The rune left its slot during this same reading.
		rune.permanent_buffs["score_bonus"] = rune.permanent_buffs.get("score_bonus", 0) + amount


## Returns buff multiplier for runes in an Enhancer slot.
func _get_enhancer_multiplier(target_slot: GridSlot) -> int:
	if not target_slot or not target_slot.slot or not target_slot.slot.data:
		return 1
	var multiplier := 2 if target_slot.slot.data.id == "slot_enhancer" else 1
	# The helper also serves previews: only an executing ledger scope may mark
	# a candidate, and observe() requires an actual subsequent stat change.
	var tree = Engine.get_main_loop() as SceneTree
	var bus = tree.root.get_node_or_null("EventBus") if tree else null
	if multiplier != 1 and bus and bus.round_ledger and target_slot.rune:
		bus.round_ledger.mark_enhancer(target_slot)
	if multiplier != 1 and not _modifier_observations.is_empty():
		var scope: Dictionary = _modifier_observations.back()
		if not scope.has(target_slot.get_instance_id()):
			scope[target_slot.get_instance_id()] = {"slot":target_slot,"rune":target_slot.rune,"state":_modifier_buff_state(target_slot.rune)}
	return multiplier


## Formats residue id into a user-facing name (optionally colorized with residue palette).
func _format_residue_name(residue_id: String, use_bbcode: bool = true) -> String:
	if residue_id.is_empty():
		return residue_id

	var fallback_name := _to_title_case(residue_id.replace("_", " "))
	var info := TooltipTexts.get_residue_info(residue_id)
	if info.is_empty():
		return fallback_name

	var display_name := str(info.get("name", fallback_name))
	if not use_bbcode:
		return display_name

	var name_bbcode := str(info.get("name_bbcode", ""))
	if not name_bbcode.is_empty():
		return name_bbcode

	var color := str(info.get("color", "#FFCC00"))
	return "[color=%s]%s[/color]" % [color, display_name]


func _to_title_case(text: String) -> String:
	var words := text.split(" ", false)
	for i in range(words.size()):
		var word = words[i]
		if word.is_empty():
			continue
		if word.length() == 1:
			words[i] = word.to_upper()
		else:
			words[i] = word.substr(0, 1).to_upper() + word.substr(1)
	return " ".join(words)


## Executes a full slot-based activation cycle for trigger actions.
## Includes slot BEFORE/AFTER hooks, residue hooks, and score context switching.
func _activate_with_slot_pipeline(ctx: EffectContext, slot: GridSlot) -> bool:
	if not ctx or not ctx.battle or not slot or slot.is_empty():
		return false
	var target_rune = slot.rune
	if not target_rune or not target_rune.can_activate():
		return false

	var battle = ctx.battle
	var previous_slot: GridSlot = battle.current_slot
	var previous_rune: RuneInstance = battle.current_rune
	var activations_before = target_rune.current_activations
	var should_preserve = slot.preserves_charges()
	var slot_id = slot.slot.data.id if slot.slot and slot.slot.data else ""
	var pressurizer_double_effect = slot_id == "slot_pressurizer" and GameEnums.has_element(target_rune.get_elements(), GameEnums.Element.AIR)
	var activation_cycles = 2 if pressurizer_double_effect else 1

	battle.current_slot = slot
	battle.current_rune = target_rune

	var residue_snapshot := {}
	if battle.grid and battle.grid.residue_processor:
		residue_snapshot = battle.grid.residue_processor.before_activation(slot, target_rune)

	var actual := 0
	for i in range(activation_cycles):
		if slot.rune != target_rune:
			break
		var is_pressurizer_bonus = pressurizer_double_effect and (i == 1)
		slot.on_before_rune_read(battle)
		if is_pressurizer_bonus:
			# Bonus execution: duplicate effects while preserving activation cost.
			var original_activations = target_rune.current_activations
			target_rune.current_activations = max(target_rune.get_max_activations() - 1, 0)
			if target_rune.can_activate(): actual += 1
			target_rune.on_activate(battle, slot)
			target_rune.current_activations = original_activations
		else:
			if target_rune.can_activate(): actual += 1
			target_rune.on_activate(battle, slot)
		slot.on_rune_activation(battle)

		if battle.grid and battle.grid.residue_processor:
			battle.grid.residue_processor.on_activation(slot, target_rune)

	if battle.grid and battle.grid.residue_processor:
		battle.grid.residue_processor.after_activation(slot, target_rune, residue_snapshot)

	if should_preserve:
		target_rune.current_activations = activations_before

	if battle.round_ledger:
		if pressurizer_double_effect and actual > 1:
			battle.round_ledger.record_modifier(target_rune, slot, "effects", actual)
		if should_preserve and actual > 0:
			battle.round_ledger.record_modifier(target_rune, slot, "charges_preserved", actual)
	if pressurizer_double_effect and actual > 1:
		ModifierActivationEvents.emit_result(battle, slot, "slot_pressurizer")
	battle.current_slot = previous_slot
	battle.current_rune = previous_rune
	return true


func begin_modifier_observation() -> void:
	_modifier_observations.append({})

func end_modifier_observation(ctx: EffectContext) -> void:
	var scope: Dictionary = _modifier_observations.pop_back()
	for entry in scope.values():
		var slot: GridSlot = entry.slot
		var rune := slot.rune
		if rune and (entry.rune==null or entry.rune==rune) and _modifier_buff_changed(entry.state,_modifier_buff_state(rune)):
			ModifierActivationEvents.emit_result(ctx.battle,slot,"slot_enhancer",{"rune":rune})

func _modifier_buff_changed(before: Dictionary, after: Dictionary) -> bool:
	for duration in ["permanent","round"]:
		var previous: Dictionary = before.get(duration,{})
		var current: Dictionary = after.get(duration,{})
		var attributes := previous.duplicate();attributes.merge(current)
		for attribute in attributes:
			var neutral := 1.0 if str(attribute).ends_with("multiplier") else 0.0
			if not is_equal_approx(float(previous.get(attribute,neutral)),float(current.get(attribute,neutral))):return true
	return false

func _modifier_buff_state(rune: RuneInstance) -> Dictionary:
	if not rune:return {}
	return {"permanent":rune.permanent_buffs.duplicate(true),"round":rune.stat_modifiers.duplicate(true)}
