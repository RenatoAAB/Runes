class_name ActionCopyEffects
extends EffectAction

## Copies and executes ON_READ effects from a previously activated rune.
## Used by Empathy.

enum Source { PREVIOUS, NEXT }

@export var source: Source = Source.PREVIOUS


func execute(context: EffectContext, _targets: Array[GridSlot]) -> void:
	EffectLogger.log_action(context, self, _targets)
	if not context or not context.battle or not context.source_rune:
		return

	var previous := context.previous_read_index
	if source != Source.PREVIOUS or previous < 0 or previous >= context.battle.read_sequence.size():
		return
	var definition := context.battle.read_sequence[previous]
	context.previous_read_index = previous - 1
	var echoed := false
	for effect in definition.effects:
		if effect and effect.trigger == GameEnums.EffectTrigger.ON_READ:
			if not echoed:
				context.resolved(&"rune_copy")
				echoed = true
			effect.execute(context)
	context.previous_read_index = previous


func get_description() -> String:
	match source:
		Source.PREVIOUS: return "repeat previous rune's effects"
		Source.NEXT: return "repeat next rune's effects"
	return ""


func get_keywords() -> Array[StringName]:
	return [&"copy", &"repeat"]
