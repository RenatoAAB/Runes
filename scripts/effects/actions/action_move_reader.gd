class_name ActionMoveReader
extends EffectAction

## Moves the reader using ValueResolver for step count.
## Replaces PayloadMoveReaderDynamic with a simpler, composable design.

enum MoveMode {
	REWIND_STEPS,           ## Rewind by resolved value steps
	TO_PREVIOUS_ELEMENT,    ## Jump to last rune of specific element
	TO_RANDOM_VISITED,      ## Jump to random previously visited slot
	TO_START,               ## Jump to first slot
	FORWARD_STEPS,          ## Advance by resolved value steps
	TO_NEAREST_RESIDUE,     ## Jump to nearest slot with specific residue (search backwards)
}

## Reading again in the same round may rewind further (Sopro). 0 = same steps.
@export var later_steps := 0
@export var mode: MoveMode = MoveMode.REWIND_STEPS
@export var value: ValueResolver
@export var target_element: GameEnums.Element = GameEnums.Element.FIRE
@export var target_residue_id: String = "mana_residue"  ## For TO_NEAREST_RESIDUE mode


func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
	EffectLogger.log_action(ctx, self, targets)
	if not ctx or not ctx.battle:
		return

	var path_length = ctx.battle.get_reader_path_length()
	if path_length <= 0:
		return

	var current_idx = clampi(ctx.battle.current_step_index, 0, path_length - 1)
	var base_idx = current_idx
	if ctx.battle.has_meta("reader_pending_jump_index"):
		base_idx = clampi(int(ctx.battle.get_meta("reader_pending_jump_index", current_idx)), 0, path_length - 1)
	var target_idx = -1

	match mode:
		MoveMode.REWIND_STEPS:
			var steps := rewind_steps(ctx, targets)
			if steps <= 0:
				return
			target_idx = max(0, base_idx - steps)
		MoveMode.FORWARD_STEPS:
			var steps = value.resolve_int(ctx, targets) if value else 1
			target_idx = min(path_length - 1, base_idx + steps)
		MoveMode.TO_PREVIOUS_ELEMENT:
			target_idx = _find_previous_element(ctx, base_idx)
		MoveMode.TO_RANDOM_VISITED:
			target_idx = ctx.battle.get_random_visited_slot()
		MoveMode.TO_START:
			target_idx = 0
		MoveMode.TO_NEAREST_RESIDUE:
			target_idx = ctx.battle.find_nearest_residue_slot(target_residue_id, base_idx, true)

	if target_idx >= 0 and target_idx < path_length:
		ctx.battle.set_meta("reader_pending_jump_index", target_idx)
		ctx.battle.request_reader_jump(target_idx)
		if target_idx < base_idx:
			_cross_slots(ctx.battle, target_idx, base_idx)


func rewind_steps(ctx: EffectContext, targets: Array[GridSlot]) -> int:
	var steps := value.resolve_int(ctx, targets) if value else 1
	# The current read is already counted while the effect executes.
	if later_steps > 0 and ctx.source_rune.reads_this_round > (0 if ctx.previewing_read else 1):
		steps = later_steps
	return steps + _get_reader_return_bonus(ctx)


## A rewind passes every slot between its start and its destination, landing included.
## Clouds waiting for a rewind spend themselves on this one, even if they reach no rune.
func _cross_slots(battle: BattleContext, destination: int, start: int) -> void:
	var crossed: Array[GridSlot] = []
	for index in range(destination, start):
		var cell := battle.grid.get_slot(battle.get_reader_coord(index))
		if cell and cell.rune:
			crossed.append(cell)
	var clouds := battle.pending_rewind_charges
	battle.pending_rewind_charges = []
	for cloud in clouds:
		cloud.pour(battle, crossed)
	for cell in crossed:
		for effect in cell.rune.data.effects:
			if effect.trigger == GameEnums.EffectTrigger.ON_REWIND_PASSED:
				effect.execute(EffectContext.new(cell.rune, cell, battle))


func _get_reader_return_bonus(ctx: EffectContext) -> int:
	if not ctx or not ctx.source_rune:
		return 0
	return ctx.source_rune.get_reader_return_bonus()


func _find_previous_element(ctx: EffectContext, current_index: int) -> int:
	for i in range(current_index - 1, -1, -1):
		var coord = ctx.battle.get_reader_coord(i)
		if coord.x >= 0:
			var slot = ctx.battle.grid.get_slot(coord)
			if slot and not slot.is_empty():
				if target_element in slot.rune.get_elements():
					return i
	return -1


func get_description() -> String:
	match mode:
		MoveMode.REWIND_STEPS:
			return "Reader recua " + _step_description()
		MoveMode.FORWARD_STEPS:
			return "Reader avança " + _step_description()
		MoveMode.TO_PREVIOUS_ELEMENT:
			return "Reader volta à runa %s anterior" % ElementIcons.get_bbcode(target_element)
		MoveMode.TO_RANDOM_VISITED:
			return "Reader volta a uma casa já lida ao acaso"
		MoveMode.TO_START:
			return "Reader volta ao início"
		MoveMode.TO_NEAREST_RESIDUE:
			var display := TooltipTexts.get_residue_info(target_residue_id).get("name", target_residue_id) as String
			return "Reader volta ao último %s" % display
	return "Move o Reader"

func get_preview_unit(_on_board: bool) -> String:
	return "passos de recuo" if mode == MoveMode.REWIND_STEPS else ""


func get_preview_amount(ctx: EffectContext, targets: Array[GridSlot]) -> String:
	if mode != MoveMode.REWIND_STEPS or (not ctx and value and not value.per.is_empty()):
		return ""
	if not ctx:
		return str(value.resolve_int(ctx, targets) if value else 1)
	return str(maxi(0, rewind_steps(ctx, targets)))


func _step_description() -> String:
	var amount := value.get_description().trim_prefix("+") if value else "1"
	return "%s %s" % [amount, "casa" if amount == "1" else "casas"]


func get_value_source_slots(ctx: EffectContext) -> Array[GridSlot]:
	if not value:
		return []
	return value.get_source_slots(ctx)


func get_keywords() -> Array[StringName]:
	return [Keywords.MOVE]


func reads_sides() -> bool:
	return value != null and value.reads_sides()
