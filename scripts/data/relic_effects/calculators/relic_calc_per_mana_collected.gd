class_name RelicCalcPerManaCollected
extends RelicMultiplierCalculator

## O Alquimista
## ×M por Mana que o leitor recolheu. Essa Mana não vira dinheiro.

@export var per_mana_multiplier: float = 1.1


func calculate_multiplier(stats: BattleRoundStatistics) -> float:
	return pow(per_mana_multiplier, get_activation_count(stats))


func get_description() -> String:
	return "Mana não vira dinheiro. Cada Mana que o leitor recolher dá pontos ×%.1f." % per_mana_multiplier


func get_activation_count(stats: BattleRoundStatistics) -> int:
	return maxi(0, stats.mana_collected_count)
