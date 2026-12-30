extends Button
## The mirrored shop passage casts the shadow. Only the small book receives input.
const Passage := preload("res://scripts/ui/shop_passage.gd")
const COVERS := preload("res://sprites/ui/grimoire_shelf/covers_0.png")
var cover := Sprite2D.new()
var lift: Tween

func _ready() -> void:
	name = "VoltarEstante"
	accessibility_name = "Voltar à estante"
	focus_mode = FOCUS_NONE
	z_index = 202
	var shade := Passage.new()
	get_parent().add_child.call_deferred(shade)
	_setup.call_deferred(shade)

func _setup(shade: Node2D) -> void:
	shade.attach(self)
	shade.scale.x = -1
	shade.z_index = 201
	custom_minimum_size = Vector2.ZERO
	for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	size = Vector2(31,34)
	cover.texture = COVERS
	cover.texture_filter = TEXTURE_FILTER_NEAREST
	cover.region_enabled = true
	cover.region_rect = Rect2(240,6,80,108)
	cover.scale = Vector2(0.25,0.25)
	cover.position = Vector2(15,17)
	add_child(cover)
	_anchor(shade)
	get_viewport().size_changed.connect(_anchor.bind(shade))
	mouse_entered.connect(_lift.bind(true))
	mouse_exited.connect(_lift.bind(false))

func _anchor(shade: Node2D) -> void:
	var edge := get_viewport_rect().size
	shade.position = edge - Vector2(0,360)
	position = edge - size

func _lift(active: bool) -> void:
	if lift: lift.kill()
	lift = create_tween().set_trans(Tween.TRANS_SINE)
	lift.tween_property(cover,"position:y",14.0 if active else 17.0,0.14)
