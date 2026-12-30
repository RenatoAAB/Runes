class_name ActionGenerateHeat
extends EffectAction

enum Scale { FIXED, ADJACENT_FIRE, PETRIFIED_PANEL, REBIRTHS }
@export var amount := 1
@export var scale := Scale.FIXED
@export var minimum_read := 1

func execute(ctx: EffectContext, _targets: Array[GridSlot]) -> void:
	if ctx.source_rune.reads_this_round < minimum_read:
		return
	ctx.battle.heat += amount * _units(ctx)


func _units(ctx: EffectContext) -> int:
	match scale:
		Scale.REBIRTHS:
			return ctx.source_rune.rebirths_this_round
		Scale.FIXED:
			return 1
	return get_value_source_slots(ctx).size()


func get_value_source_slots(ctx: EffectContext) -> Array[GridSlot]:
	var sources: Array[GridSlot] = []
	if not ctx or not ctx.battle or not ctx.source_slot:
		return sources
	match scale:
		Scale.ADJACENT_FIRE:
			for cell in ctx.battle.grid.get_sides(ctx.source_slot):
				if cell.rune and GameEnums.Element.FIRE in cell.rune.get_elements():
					sources.append(cell)
		Scale.PETRIFIED_PANEL:
			for cell in ctx.battle.grid.grid:
				if not cell.is_void() and cell.slot.is_petrified():
					sources.append(cell)
	return sources

func get_preview_amount(ctx: EffectContext, _targets: Array[GridSlot]) -> String:
	if scale == Scale.FIXED:
		return "+%d" % amount
	return "+%d" % (amount * _units(ctx)) if ctx else ""

func get_keywords() -> Array[StringName]:
	return [Keywords.HEAT]


func reads_sides() -> bool:
	return scale == Scale.ADJACENT_FIRE
