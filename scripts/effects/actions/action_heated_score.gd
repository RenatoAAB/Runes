class_name ActionHeatedScore
extends ActionScore

enum ScoreBasis { FIXED, ADJACENT_FIRE, NEARBY_FIRE_AIR, TRIGGER_NEIGHBORS }
@export var basis := ScoreBasis.FIXED
@export var points := 100

func execute(ctx: EffectContext, _targets: Array[GridSlot]) -> void:
	var multiplier := 1 if basis == ScoreBasis.ADJACENT_FIRE else maxi(ctx.battle.consume_heat(), 1)
	var units := 0
	var cells := ctx.battle.grid.get_neighbors(ctx.source_slot.grid_position, basis == ScoreBasis.NEARBY_FIRE_AIR)
	match basis:
		ScoreBasis.FIXED:
			units = 1
		ScoreBasis.TRIGGER_NEIGHBORS:
			var trigger := ActionTriggerActivation.new()
			ctx.battle.begin_simultaneous_batch()
			trigger.execute(ctx, cells)
			var members := ctx.battle.end_simultaneous_batch()
			members.erase(ctx.source_rune.get_instance_id())
			units = members.size()
		_:
			units = get_value_source_slots(ctx).size()
	if units > 0:
		ctx.battle.add_score(ctx.source_rune.get_modified_score(points) * units * multiplier, ctx.source_rune, multiplier > 1)

func get_value_source_slots(ctx: EffectContext) -> Array[GridSlot]:
	var sources: Array[GridSlot] = []
	if not ctx or not ctx.battle or not ctx.source_slot or basis == ScoreBasis.FIXED:
		return sources
	for cell in ctx.battle.grid.get_neighbors(ctx.source_slot.grid_position, basis == ScoreBasis.NEARBY_FIRE_AIR):
		if cell.is_void() or not cell.rune:
			continue
		var elements := cell.rune.get_elements()
		if basis == ScoreBasis.TRIGGER_NEIGHBORS or GameEnums.Element.FIRE in elements or (basis == ScoreBasis.NEARBY_FIRE_AIR and GameEnums.Element.AIR in elements):
			sources.append(cell)
	return sources

func get_preview_unit(on_board: bool) -> String:
	if basis == ScoreBasis.TRIGGER_NEIGHBORS:
		return "por runa ativada"
	if on_board:
		return "pontos"
	match basis:
		ScoreBasis.ADJACENT_FIRE: return "por runa de Fogo"
		ScoreBasis.NEARBY_FIRE_AIR: return "por runa de Ar ou Fogo"
	return "pontos base"


func get_preview_amount(ctx: EffectContext, _targets: Array[GridSlot]) -> String:
	if not ctx:
		return "%d" % points
	if basis == ScoreBasis.TRIGGER_NEIGHBORS:
		return str(ctx.source_rune.get_modified_score(points) * maxi(1, ctx.battle.heat))
	var units := 1 if basis == ScoreBasis.FIXED else get_value_source_slots(ctx).size()
	var multiplier := 1 if basis == ScoreBasis.ADJACENT_FIRE else maxi(1, ctx.battle.heat)
	return "%d" % (units * ctx.source_rune.get_modified_score(points) * multiplier)

func get_keywords() -> Array[StringName]:
	if basis == ScoreBasis.ADJACENT_FIRE:
		return [Keywords.SCORE]
	return [Keywords.SCORE, Keywords.HEAT]
