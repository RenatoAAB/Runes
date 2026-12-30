class_name ActionPayMarks
extends EffectAction

@export var needs_anomaly := false
@export var reward: EffectAction

func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
	var neighbors := ctx.battle.grid.get_sides(ctx.source_slot)
	var residue: GridSlot
	var anomaly: GridSlot
	for cell in neighbors:
		if cell.is_void() or not cell.slot.has_specific_residue("mana_residue"):
			continue
		if needs_anomaly:
			for other in neighbors:
				if other.is_void() or not other.slot.has_specific_residue("mana_anomaly"):
					continue
				if other != cell or cell.slot.residue_key("mana_residue") != "mana_anomaly":
					anomaly = other
					break
			if not anomaly:
				continue
		residue = cell
		break
	if not residue:
		ctx.resolved(&"mark_missing")
		return
	ctx.note_side(residue)
	ctx.note_side(anomaly)
	var consume := ActionConsumeResidue.new()
	consume.execute(ctx, [residue])
	if anomaly:
		consume.residue_id = "mana_anomaly"
		consume.execute(ctx, [anomaly])
	reward.execute(ctx, targets)

func get_keywords() -> Array[StringName]:
	var keys: Array[StringName] = [Keywords.ABSORB]
	if reward:
		keys.append_array(reward.get_keywords())
	return keys
