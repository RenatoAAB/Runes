extends RefCounted

## Retain the exact round dictionary that received the contribution.
## A rune reset replaces it, so cleanup cannot subtract from a later round.
var _stats: Dictionary = {}
var _score := 0
var _activations := 0


func apply(rune: RuneInstance, score: int, activations: int = 0) -> void:
	clear()
	if not rune or (score == 0 and activations == 0):
		return
	_stats = rune.stat_modifiers
	_score = score
	_activations = activations
	_stats.score_bonus += score
	_stats.activation_bonus += activations


func clear() -> void:
	if _stats.is_empty():
		return
	_stats.score_bonus -= _score
	_stats.activation_bonus -= _activations
	_stats = {}
