class_name PracticeGame
extends GameManager
## The room uses the same board, shop and Reader as a run. It owns its own
## preparation and returns immediately to editing after every reading.
signal reading_finished(points: int)

var read_allowed: Callable


func start_battle() -> void:
	if read_allowed.is_valid() and not read_allowed.call():
		return
	super.start_battle()


func _ready() -> void:
	add_to_group("game_manager")
	add_to_group("practice_game")
	start_game()

func start_game() -> void:
	is_initial_setup = false
	current_target_score = _calculate_target_score(current_level)
	current_phase = GamePhase.PLANNING

func _on_battle_finished(total_score: int) -> void:
	if current_phase != GamePhase.BATTLE:
		return
	current_phase = GamePhase.PLANNING
	phase_changed.emit(current_phase)
	reading_finished.emit(total_score)
