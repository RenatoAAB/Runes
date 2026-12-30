extends GameManager
## Only runs launched from the shelf use the selected loadout.
const Catalog := preload("res://scripts/ui/grimoire_catalog.gd")
var _started := false


func start_game() -> void:
	var tree := get_tree()
	if _started:
		# Wait for the board's deferred slot updates after game_lost/game_won.
		await tree.process_frame
		if not is_inside_tree():
			return
		if tree.change_scene_to_file("res://scenes/entrance.tscn") == OK:
			return
		super.start_game()
		return

	var choice: Vector2i = tree.get_meta(Catalog.CHOICE, Vector2i(-1, -1))
	if tree.has_meta(Catalog.CHOICE):
		tree.remove_meta(Catalog.CHOICE)
	if choice.x < 0 or choice.x >= Catalog.RUNES.size():
		super.start_game()
		return
	_started = true
	initial_runes = []
	initial_runes.assign(Catalog.RUNES[choice.x])
	super.start_game()
	# Replace the first level’s default landscape with the window view for this run.
	var board := get_node("../..") as MainController
	board.victory_laser.scene_index = choice.y
	board.get_node("UI/ShopPassage").cross()

var _restoration: Node2D

func start_level() -> void:
	if _started:
		var board := get_node("../..") as MainController
		var profile = board.get_node("PauseMenu").record
		if not _restoration:
			_restoration = preload("res://scripts/ui/shop_reconstruction.gd").new()
			_restoration.attach(board, profile)
		profile.start_shop_round(current_level)
	super.start_level()
