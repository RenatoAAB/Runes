extends RefCounted

## One installation, even when replacing a modifier with another of the same type.
const Contribution = preload("res://scripts/logic/rune_stat_contribution.gd")

var data: SlotModifierData
var stored_score := 0
var bonus := Contribution.new()


func _init(definition: SlotModifierData = null) -> void:
	data = definition


func store_score(score: int) -> bool:
	if score <= stored_score:
		return false
	stored_score = score
	return true
