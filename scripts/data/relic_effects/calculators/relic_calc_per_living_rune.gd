class_name RelicCalcPerLivingRune
extends RelicMultiplierCalculator

## A Criança
## ×M por runa viva no painel no fim da leitura.

@export var per_rune_multiplier: float = 1.5


func calculate_multiplier(stats: BattleRoundStatistics) -> float:
	return pow(per_rune_multiplier, get_activation_count(stats))


func get_description() -> String:
	return "Pontos ×%.1f por runa viva no painel." % per_rune_multiplier


func get_activation_count(stats: BattleRoundStatistics) -> int:
	return maxi(0, stats.living_runes_count)
