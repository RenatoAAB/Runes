extends ConfirmationDialog
## Debug only. Always return through the real entrance so cached progress,
## the current run and any tutorial checkpoints in memory are discarded.
const Profile := preload("res://scripts/tutorial/lapidario/registro.gd")
var _previous_pause := false

static func ask(scene: Node) -> void:
	if OS.is_debug_build() and scene and not scene.has_node("ResetProgress"):
		scene.add_child(new())

func _ready() -> void:
	name = "ResetProgress"
	process_mode = PROCESS_MODE_ALWAYS
	title = "Console de desenvolvedor"
	dialog_text = "Começar do zero?\n\nVocê voltará ao título e perderá o progresso dos\ntutoriais, dos grimórios e da loja. A partida será encerrada.\n\nO histórico e as configurações de som serão mantidos."
	ok_button_text = "Começar do zero"
	cancel_button_text = "Cancelar"
	dialog_hide_on_ok = false
	confirmed.connect(_reset)
	canceled.connect(queue_free)
	_previous_pause = get_tree().paused
	get_tree().paused = true
	popup_centered()
	get_cancel_button().grab_focus()

func _exit_tree() -> void:
	get_tree().paused = _previous_pause

func _reset() -> void:
	var entrance := load("res://scenes/entrance.tscn") as PackedScene
	if not entrance or not OS.is_debug_build() or not _clear_progress():
		dialog_text = "Não foi possível reiniciar. Verifique o acesso à pasta de dados."
		return
	var tree := get_tree()
	for key in [&"title_shown", &"shelf_selection", &"grimoire_choice", &"tutorial_world"]:
		if tree.has_meta(key): tree.remove_meta(key)
	Stats.end_practice()
	EventBus.reset_session()
	_previous_pause = false
	if tree.change_scene_to_packed(entrance) != OK:
		dialog_text = "Progresso reiniciado. Reabra o jogo para voltar ao título."

func _clear_progress() -> bool:
	var path := ProjectSettings.globalize_path(Profile.PATH)
	var previous := Profile.new()
	# Keep the previous profile outside the automatic recovery chain.
	if not previous.db.get_sections().is_empty():
		if previous.db.save(path + ".before_reset") != OK: return false
	var blank := ConfigFile.new()
	# Replace the recovery file first. A broken profile must not resurrect
	# old unlocks the next time Registro tries its fallback.
	for target in [path + ".bak", path]:
		if blank.save(path + ".reset") != OK: return false
		if DirAccess.rename_absolute(path + ".reset", target) != OK: return false
	return true
