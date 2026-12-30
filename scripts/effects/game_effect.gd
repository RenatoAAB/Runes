class_name GameEffect
extends Resource

## Unified effect container: trigger + condition + selector + action.
## Used by runes, slot modifiers, relics, and residues.

@export var trigger: GameEnums.EffectTrigger = GameEnums.EffectTrigger.ON_READ
@export var condition: NewEffectCondition
@export var selector: EffectSelector
@export var action: EffectAction
@export var requires_soul := false
@export_multiline var description_override: String = ""

enum PreviewCondition { UNMET, MET }

## Read-only condition result shared by the tooltip and the board highlights.
func can_absorb_before_read(ctx: EffectContext) -> bool:
	return trigger == GameEnums.EffectTrigger.ON_READ and ctx and ctx.source_rune and ctx.source_rune.data.accepts_soul and ctx.source_rune.can_activate() and ctx.source_slot and ctx.source_slot.loose_souls > 0

func get_preview_condition(ctx: EffectContext) -> PreviewCondition:
	if requires_soul and (not ctx or not ctx.source_rune or (not ctx.source_rune.alive and not can_absorb_before_read(ctx))):
		return PreviewCondition.UNMET
	if not condition or condition.evaluate(ctx):
		return PreviewCondition.MET
	return PreviewCondition.UNMET

func execute(ctx: EffectContext) -> bool:
	if ctx.battle and ctx.battle.round_ledger:
		ctx.battle.round_ledger.begin_effect(ctx.source_rune)
	ctx.begin_effect_execution()
	var result := _execute(ctx)
	ctx.end_effect_execution()
	if ctx.battle and ctx.battle.round_ledger:
		ctx.battle.round_ledger.end_effect()
	return result


func _execute(ctx: EffectContext) -> bool:
	EffectLogger.log_trigger(ctx, self)
	if requires_soul and not ctx.source_rune.alive:
		ctx.resolved(&"soul_missing")
		ctx.source_rune.last_effect_success = false
		return false

	if not selector or not action:
		push_warning("GameEffect missing selector or action.")
		if ctx.source_rune:
			ctx.source_rune.last_effect_success = false
		EffectLogger.log_effect_complete(ctx, self, false)
		return false

	# Evaluate condition (null condition = always true)
	var condition_met: bool = true
	if condition:
		condition_met = condition.evaluate_for_execution(ctx)
	EffectLogger.log_condition(ctx, condition, condition_met)

	if not condition_met:
		ctx.resolved(&"condition_miss")
		if ctx.source_rune:
			ctx.source_rune.last_effect_success = false
		EffectLogger.log_effect_complete(ctx, self, false)
		return false

	# Select targets
	var targets = selector.select(ctx)

	if targets.is_empty():
		ctx.resolved(&"target_missing")
		if ctx.source_rune:
			ctx.source_rune.last_effect_success = false
		EffectLogger.log_effect_complete(ctx, self, false)
		return false

	# Execute action
	var refracted := ctx.source_slot
	# Mark consumption and transformation report whether they actually paid their cost.
	if ctx.source_rune:
		ctx.source_rune.last_effect_success = true
	var outer_wide_side := ctx.used_wide_side
	ctx.used_wide_side = _reaches_diagonal(ctx, targets)
	action.begin_modifier_observation()
	action.execute(ctx, targets)
	action.end_modifier_observation(ctx)

	var succeeded := not ctx.source_rune or ctx.source_rune.last_effect_success
	if succeeded and ctx.used_wide_side:
		ModifierActivationEvents.emit_result(ctx.battle, refracted, "slot_refractor", {"rune":ctx.source_rune})
		if ctx.battle and ctx.battle.round_ledger:
			ctx.battle.round_ledger.record_modifier(ctx.source_rune, refracted, "wide_sides", 1)
	ctx.used_wide_side = outer_wide_side
	if condition and succeeded:
		ctx.resolved(&"condition_met")
	EffectLogger.log_effect_complete(ctx, self, succeeded)
	return succeeded


## A Refractor only acts when a diagonal really took part in the effect.
func _reaches_diagonal(ctx: EffectContext, targets: Array[GridSlot]) -> bool:
	if not ctx.source_slot or not ctx.source_slot.widens_sides():
		return false
	var reached: Array[GridSlot] = []
	if selector.reads_sides():
		reached.append_array(targets.filter(action.accepts_preview_target))
	if condition and condition.reads_sides():
		reached.append_array(condition.get_highlight_slots(ctx))
	if action.reads_sides():
		reached.append_array(action.get_value_source_slots(ctx))
	return reached.any(ctx.source_slot.is_diagonal_to)


func get_description() -> String:
	if not description_override.is_empty():
		return description_override
	return _auto_description()


func get_description_colored(effect_index: int, is_condition_met: bool = true, can_evaluate: bool = true, ctx: EffectContext = null) -> String:
	if not description_override.is_empty():
		return description_override

	var parts: Array[String] = []
	var trigger_prefix = _get_trigger_prefix()

	# Action description (includes ValueResolver text + optional resolved values)
	var action_desc = ""
	if action:
		action_desc = action.get_preview_description(ctx, selector, effect_index)

	# Selector description (colored)
	var selector_desc_colored = ""
	if selector:
		var sel_desc = selector.get_description()
		if not sel_desc.is_empty() and sel_desc != "Self":
			selector_desc_colored = EffectColors.colorize_text(sel_desc, effect_index)

	# Combine action + colored selector
	var main_desc = action_desc
	if not selector_desc_colored.is_empty():
		if "targets" in main_desc:
			main_desc = main_desc.replace("targets", selector_desc_colored)
		elif "target" in main_desc:
			main_desc = main_desc.replace("target", selector_desc_colored)
		else:
			main_desc = selector_desc_colored + " · " + main_desc

	# Keep base text unchanged; color only the specific domain term to match effect highlight.
	main_desc = _colorize_formation_term(main_desc, effect_index)

	parts.append(main_desc)

	# Trigger prefix
	if not trigger_prefix.is_empty():
		parts.insert(0, trigger_prefix)

	# Condition description (colored green/red/gray)
	if condition:
		var cond_desc = condition.get_description()
		if not cond_desc.is_empty() and cond_desc != "Always":
			var cond_colored = condition.get_description_colored(is_condition_met, can_evaluate)
			parts.append("se " + cond_colored)

	return TooltipFormatter.format(" ".join(parts))


func _colorize_formation_term(text: String, effect_index: int) -> String:
	if text.is_empty():
		return text

	var colored_title = EffectColors.colorize_text("Formação Rochosa", effect_index)
	var colored_lower = EffectColors.colorize_text("formação rochosa", effect_index)

	var result = text.replace("Formação Rochosa", colored_title)
	result = result.replace("formação rochosa", colored_lower)
	return result


func get_all_highlights(ctx: EffectContext) -> Dictionary:
	## Returns {condition: Array[GridSlot], target: Array[GridSlot], value_source: Array[GridSlot]}
	var result = {
		"condition": [],
		"target": [],
		"value_source": []
	}

	if condition:
		result["condition"] = condition.get_highlight_slots(ctx)

	if selector:
		result["target"] = selector.get_preview(ctx)

	if action:
		result["value_source"] = action.get_value_source_slots(ctx)

	return result


func get_keywords() -> Array[StringName]:
	var keywords: Array[StringName] = []
	if condition:
		for kw in condition.get_keywords():
			if kw not in keywords:
				keywords.append(kw)
	if selector:
		for kw in selector.get_keywords():
			if kw not in keywords:
				keywords.append(kw)
	if action:
		for kw in action.get_keywords():
			if kw not in keywords:
				keywords.append(kw)
	return keywords


func get_keywords_display() -> String:
	return Keywords.format_keyword_line(get_keywords())


func _auto_description() -> String:
	var desc = ""
	var trigger_prefix = _get_trigger_prefix()
	if action:
		desc += action.get_description()
	if selector:
		var sel_desc = selector.get_description()
		if not sel_desc.is_empty() and sel_desc != "Self":
			if "targets" in desc:
				desc = desc.replace("targets", sel_desc)
			elif "target" in desc:
				desc = desc.replace("target", sel_desc)
			else:
				desc += " on " + sel_desc
	if not trigger_prefix.is_empty():
		desc = trigger_prefix + " " + desc
	if condition:
		var cond_desc = condition.get_description()
		if not cond_desc.is_empty() and cond_desc != "Always":
			var connector = "when" if trigger == GameEnums.EffectTrigger.ON_ADJACENT_ACTIVATED else "if"
			desc += " " + connector + " " + cond_desc
	return desc.strip_edges()


func _get_trigger_prefix() -> String:
	match trigger:
		GameEnums.EffectTrigger.ON_DESTROY:
			return "Ao ser destruída,"
		GameEnums.EffectTrigger.ON_ADJACENT_ACTIVATED:
			return "Quando uma runa vizinha ativa,"
		GameEnums.EffectTrigger.ON_CREATED:
			return "Ao ser criada,"
		GameEnums.EffectTrigger.ON_BUFF_RECEIVED:
			return "Ao receber um bônus permanente,"
		GameEnums.EffectTrigger.ON_ROUND_END:
			return "Ao fim da rodada,"
		GameEnums.EffectTrigger.ON_ROUND_START:
			return "No início da rodada,"
		GameEnums.EffectTrigger.ON_ACTIVATED:
			return "Ao ativar,"
	return ""
