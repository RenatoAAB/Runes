class_name ActionScalePermanentScore
extends ActionScore

enum Payment { HEAT, PETRIFIED_PANEL, ADJACENT_ANOMALIES }
@export var payment := Payment.HEAT
@export var points_per_unit := 10

func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
	var count := 0
	match payment:
		Payment.HEAT:
			count = ctx.battle.consume_heat()
		Payment.PETRIFIED_PANEL:
			for cell in ctx.battle.grid.grid:
				if not cell.is_void() and cell.slot.is_petrified():
					count += 1
		Payment.ADJACENT_ANOMALIES:
			var consume := ActionConsumeResidue.new()
			consume.residue_id = "mana_anomaly"
			for cell in ctx.battle.grid.get_sides(ctx.source_slot):
				if not cell.is_void() and cell.slot.has_specific_residue(consume.residue_id):
					consume.execute(ctx, [cell])
					count += 1
	for cell in targets:
		if cell.rune:
			_apply(count * points_per_unit, cell.rune, ctx, cell)

func get_keywords() -> Array[StringName]:
	var keys := super.get_keywords()
	if payment == Payment.HEAT:
		keys.append(Keywords.HEAT)
	return keys


func reads_sides() -> bool:
	return payment == Payment.ADJACENT_ANOMALIES
