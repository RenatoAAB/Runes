class_name ActionActivateFree
extends EffectAction

@export var spend_heat_in_read_order := false

func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
	if not spend_heat_in_read_order:
		for cell in targets:
			_activate_free(ctx, cell)
		return

	var heat := ctx.battle.consume_heat()
	if heat <= 0:
		return
	# Lock in rune identities before any effect can move or replace a neighbor.
	var selected: Dictionary[RuneInstance, GridSlot] = {}
	for cell in slots_ahead(ctx):
		if _eligible(cell.rune):
			selected[cell.rune] = cell
			if selected.size() == heat:
				break
	if selected.is_empty():
		return
	ctx.battle.begin_simultaneous_batch()
	for rune in selected:
		var cell: GridSlot = selected[rune]
		if cell.rune == rune:
			_activate_free(ctx, cell)
		else:
			for moved_to in ctx.battle.grid.grid:
				if moved_to.rune == rune:
					_activate_free(ctx, moved_to)
					break
	ctx.battle.end_simultaneous_batch()

## Reading order after the source, without wrapping back to the start.
func slots_ahead(ctx: EffectContext) -> Array[GridSlot]:
	var ahead: Array[GridSlot] = []
	var path := SelectorSequence.get_readable_traversal(ctx)
	for index in range(path.find(ctx.source_slot.grid_position) + 1, path.size()):
		ahead.append(ctx.battle.grid.get_slot(path[index]))
	return ahead


func _eligible(rune: RuneInstance) -> bool:
	return rune != null and not rune.is_disabled and rune.activation_depth == 0 and not rune.data.anomaly_aura

func _activate_free(ctx: EffectContext, cell: GridSlot) -> void:
	var rune := cell.rune
	if cell.is_void() or not _eligible(rune):
		return
	var previously_free := rune.next_activation_free
	rune.next_activation_free = true
	if _activate_with_slot_pipeline(ctx, cell):
		ctx.battle.record_activation(rune, cell)
	rune.next_activation_free = previously_free

func get_keywords() -> Array[StringName]:
	var keys: Array[StringName] = [Keywords.TRIGGER, Keywords.FREE_ACTIVATION]
	if spend_heat_in_read_order:
		keys.append(Keywords.SIMULTANEOUS)
		keys.append(Keywords.HEAT)
	return keys
