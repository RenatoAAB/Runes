class_name RelicCalcPerEmptySlot
extends RelicMultiplierCalculator

## O Nada
## Cada slot aberto sem runa contribui uma vez.

@export var per_empty_multiplier: float = 1.05


func calculate_multiplier(stats: BattleRoundStatistics) -> float:
	var count := stats.empty_slots_count
	if count <= 0:
		return 1.0
	return pow(per_empty_multiplier, count)


func get_description() -> String:
	return "×%.2f por slot aberto e vazio." % per_empty_multiplier


func get_activation_count(stats: BattleRoundStatistics) -> int:
	return maxi(0, stats.empty_slots_count)
