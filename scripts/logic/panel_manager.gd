class_name PanelManager
extends Node

## Owns the run's board and publishes the score after its Reader finishes.
signal panel_battle_started(panel_index: int)
signal battle_completed(final_score: int)
signal battle_cancelled

var is_battle_running := false
var _panel: PanelInstance
var event_bus: Node

func _ready() -> void:
	event_bus = get_node_or_null("/root/EventBus")

func initialize_default() -> void:
	if _panel == null:
		_panel = PanelInstance.new(preload("res://resources/panels/panel_default.tres"))

func get_active_panel() -> PanelInstance:
	return _panel

## Saved relic attachments use zero for the board and -1 for the inventory.
func get_panel(index: int) -> PanelInstance:
	return _panel if index == 0 else null

func setup_panel(parent_node: Node, step_delay := -1.0) -> void:
	initialize_default()
	if _panel.reader:
		return
	if step_delay < 0.0:
		for child in parent_node.get_children():
			if child is Reader:
				step_delay = child.step_delay
				break
	_panel.setup_grid_and_reader(parent_node, step_delay)
	_panel.reader.sequence_finished.connect(_finish_battle)
	_panel.reader.sequence_stopped.connect(_cancel_battle)
	_panel.reader.score_updated.connect(_on_score_updated)

func start_battle() -> void:
	if is_battle_running:
		return
	setup_panel(get_parent())
	is_battle_running = true
	if event_bus:
		event_bus.begin_battle(1)
		event_bus.begin_panel(0)
	panel_battle_started.emit(0)
	_panel.start_battle()

func _on_score_updated(score: int) -> void:
	_panel.current_score = score

func _finish_battle(final_score: int) -> void:
	if not is_battle_running:
		return
	is_battle_running = false
	if _panel:
		_panel.current_score = final_score
	if event_bus:
		var game := get_tree().get_first_node_in_group("game_manager") as GameManager
		var target := game.current_target_score if game else 0
		var victory_score := game.run_victory_score if game else 0
		# The Reader already ran round-end effects and applied relic multipliers.
		event_bus.end_battle(target, final_score, victory_score, false)
	battle_completed.emit(final_score)

func _cancel_battle() -> void:
	if not is_battle_running:
		return
	is_battle_running = false
	_panel.current_score = 0
	battle_cancelled.emit()


func reset_run() -> void:
	if _panel and _panel.reader and _panel.reader.is_running:
		_panel.reader.stop_sequence()
	is_battle_running = false
	if _panel:
		_panel.full_reset()
