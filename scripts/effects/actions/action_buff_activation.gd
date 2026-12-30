class_name ActionBuffActivation
extends EffectAction

## Adds activation charges to target runes.

@export var value: ValueResolver
@export var is_permanent: bool = false


func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
	EffectLogger.log_action(ctx, self, targets)
	if not value or not ctx:
		return

	for slot in targets:
		if slot.is_empty():
			continue
		var target_rune = slot.rune
		var amount = value.resolve_int(ctx, targets)
		var final_bonus := bonus_for_slot(amount, slot)

		if is_permanent:
			var current = target_rune.permanent_buffs.get("activation_bonus", 0)
			target_rune.permanent_buffs["activation_bonus"] = current + final_bonus
			# Notify reactive passives (e.g. Topázio — ON_BUFF_RECEIVED)
			EventBus.notify_buff_received(slot, target_rune)
		else:
			var current = target_rune.stat_modifiers.get("activation_bonus", 0)
			target_rune.stat_modifiers["activation_bonus"] = current + final_bonus
		if final_bonus != 0:
			ctx.resolved(&"charge_permanent" if is_permanent else &"charge_shift", slot)


func bonus_for_slot(amount: int, slot: GridSlot) -> int:
	return amount * _get_enhancer_multiplier(slot)

func accepts_preview_target(slot: GridSlot) -> bool:
	return not slot.is_empty()

func _charge_text(amount: String) -> String:
	var singular := absi(amount.to_int()) == 1 and amount.is_valid_int()
	var unit := "carga" if singular else "cargas"
	if is_permanent:
		unit += " permanente" if singular else " permanentes"
	return "%s %s" % [amount, unit]

func get_description() -> String:
	if not value:
		return ""
	return _charge_text(value.get_description())


func get_preview_description(ctx: EffectContext, selector: EffectSelector, _effect_index: int) -> String:
	if not value or not ctx or not ctx.battle or not ctx.source_slot:
		return get_description()
	if not selector:
		return get_description_with_context(ctx)
	var amount := get_preview_amount(ctx, selector.get_preview(ctx))
	return _charge_text(amount) if not amount.is_empty() else get_description()


func get_preview_amount(ctx: EffectContext, targets: Array[GridSlot]) -> String:
	if not value:
		return ""
	if not ctx:
		return "%+d" % value.resolve_int(null) if value.per.is_empty() else ""
	var base := value.resolve_int(ctx, targets)
	var amounts: Array[int] = []
	for slot in targets:
		if accepts_preview_target(slot):
			amounts.append(bonus_for_slot(base, slot))
	return _format_preview_range(amounts)


func get_description_with_context(ctx: EffectContext) -> String:
	if not ctx or not ctx.battle or not value or value.per.is_empty():
		return get_description()
	return _charge_text("%+d" % value.resolve_int(ctx))

func get_value_source_slots(ctx: EffectContext) -> Array[GridSlot]:
	if not value:
		return []
	return value.get_source_slots(ctx)


func get_keywords() -> Array[StringName]:
	var kw: Array[StringName] = [Keywords.BUFF, Keywords.CHARGED]
	if is_permanent:
		kw.append(Keywords.PERMANENT)
	return kw


func reads_sides() -> bool:
	return value != null and value.reads_sides()
