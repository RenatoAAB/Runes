class_name ActionSoul
extends EffectAction

@export var sacrifice_adjacent := false

func execute(ctx: EffectContext, _targets: Array[GridSlot]) -> void:
	if sacrifice_adjacent:
		var offering: GridSlot
		for cell in ctx.battle.grid.get_sides(ctx.source_slot):
			if not cell.is_void() and cell.loose_souls > 0:
				offering = cell
				break
		if not offering:
			return
		offering.loose_souls -= 1
		ctx.note_side(offering)
		ctx.resolved(&"soul_offering", ctx.source_slot, offering)
		var fill := ActionApplyResidue.new()
		fill.residue_id = "mana_residue"
		fill.execute(ctx, ctx.battle.grid.grid)
	else:
		ctx.source_slot.loose_souls = maxi(1, ctx.source_slot.loose_souls)
	ActionDestroyRune.new().execute(ctx, [ctx.source_slot])

func get_keywords() -> Array[StringName]:
	return [Keywords.SOUL, Keywords.DESTROY]
