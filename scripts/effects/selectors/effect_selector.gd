class_name EffectSelector
extends Resource

## Base class for selecting which slots are affected by an effect.
## Replaces the old EffectTarget with clearer naming and SlotFilter support.

func select(ctx: EffectContext) -> Array[GridSlot]:
	return []


## True when the rule reads the source's four sides, which a Refractor widens.
func reads_sides() -> bool:
	return false


func get_preview(ctx: EffectContext) -> Array[GridSlot]:
	return select(ctx)


## The preview contains alternatives that execution will resolve by chance.
func has_random_selection() -> bool:
	return false


func get_description() -> String:
	return ""


func get_description_colored(effect_index: int) -> String:
	var desc = get_description()
	if desc.is_empty():
		return ""
	return EffectColors.colorize_text(desc, effect_index)


func get_keywords() -> Array[StringName]:
	return []
