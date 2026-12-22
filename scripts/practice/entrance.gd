extends Control

const Motion := preload("res://scripts/ui/book_motion.gd")

func _ready() -> void:
	Motion.arrive($Layout)
	get_node("/root/SoundManager").play_detail(&"chamber_wake")
	$Layout/Practice.pressed.connect(_open.bind("res://scenes/practice/practice_room.tscn"))
	$Layout/Play.pressed.connect(_open.bind("res://scenes/main.tscn"))
	$Layout/Practice.grab_focus()

func _open(scene_path: String) -> void:
	if scene_path == "res://scenes/main.tscn":
		get_node("/root/SoundManager").play_detail(&"run_open")
	get_tree().change_scene_to_file.call_deferred(scene_path)

