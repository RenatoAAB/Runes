class_name RelicCalcPerWalledRune
extends RelicMultiplierCalculator

## O Baluarte
## ×M por runa sem Pedra que tem uma runa de Pedra em cada um dos 4 lados.

@export var per_rune_multiplier: float = 1.3


func calculate_multiplier(stats: BattleRoundStatistics) -> float:
	return pow(per_rune_multiplier, get_activation_count(stats))


func get_description() -> String:
	return "Pontos ×%.1f por runa de outro elemento com Pedra nos 4 lados." % per_rune_multiplier


func get_activation_count(stats: BattleRoundStatistics) -> int:
	return maxi(0, stats.walled_runes_count)
