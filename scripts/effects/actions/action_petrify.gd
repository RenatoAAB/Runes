class_name ActionPetrify
extends EffectAction

## Petrifies target slots (rune can't move but still activates).
## Uses the residue system for consistent state management.

func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
	EffectLogger.log_action(ctx, self, targets)
	if not ctx:
		return

	for slot in targets:
		if not slot or slot.is_void():
			continue
		if slot.slot:
			slot.slot.petrify()


func applies_to_cell() -> bool:
	return true


func get_description() -> String:
	return "Cristaliza as casas selecionadas"

func get_preview_description(_ctx: EffectContext, selector: EffectSelector, _effect_index: int) -> String:
	return "Cristaliza esta casa" if selector is SelectorSelf else get_description()


func get_keywords() -> Array[StringName]:
	return [Keywords.PETRIFIED]
