extends RefCounted

## One installation, even when replacing a modifier with another of the same type.
const Contribution = preload("res://scripts/logic/rune_stat_contribution.gd")

var data: SlotModifierData
var stored_score := 0
var bonus := Contribution.new()
## The stored points are being paid to the rune under the light.
var paying := false
## Charger: charges left over from the last completed round.
var stored_charges := 0
var charges_delivered := false


func _init(definition: SlotModifierData = null) -> void:
	data = definition


func store(amount: int, rune: RuneInstance) -> void:
	stored_score += amount
	if paying:
		pay(rune)


func pay(rune: RuneInstance) -> void:
	paying = true
	bonus.apply(rune, stored_score)


func release() -> void:
	paying = false
	bonus.clear()
