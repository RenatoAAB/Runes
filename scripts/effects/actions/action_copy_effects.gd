class_name ActionCopyEffects
extends EffectAction

## Repeats, in place, the ON_READ effects of the rune in the previous slot.
## Used by Empatia. Costs, targets and Alma are read from the repeating rune.

enum Source { PREVIOUS, NEXT }

@export var source: Source = Source.PREVIOUS


func execute(context: EffectContext, _targets: Array[GridSlot]) -> void:
	EffectLogger.log_action(context, self, _targets)
	if not context or not context.battle or not context.source_rune:
		return

	var path := SelectorSequence.get_readable_traversal(context)
	var from := context.copy_index if context.copy_index >= 0 else path.find(context.source_slot.grid_position)
	var model := context.battle.grid.get_slot(path[from - 1]) if from > 0 else null
	if source != Source.PREVIOUS or not model or not model.rune:
		context.resolved(&"target_missing")
		return
	var definition := model.rune.data
	var outer := context.copy_index
	context.copy_index = from - 1
	var echoed := false
	for effect in definition.effects:
		if effect and effect.trigger == GameEnums.EffectTrigger.ON_READ:
			if not echoed:
				context.resolved(&"rune_copy")
				echoed = true
			effect.execute(context)
	context.copy_index = outer


func get_description() -> String:
	match source:
		Source.PREVIOUS: return "repeat previous rune's effects"
		Source.NEXT: return "repeat next rune's effects"
	return ""


func get_keywords() -> Array[StringName]:
	return [&"copy", &"repeat"]
