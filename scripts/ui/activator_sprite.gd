class_name ActivatorSprite
extends Node2D

## Handles click and hover effects for the ativador (battle activator) sprite.
## Replaces the deprecated invisible BattleButton node.
## Battle starts when the player clicks directly on the sprite.

var _sprite: Sprite2D = null
var _shader_material: ShaderMaterial = null
var _is_hovering: bool = false
var _pointer := Vector2(-1, -1)
var _sprite_image: Image = null
var _alpha_threshold: float = 0.08


func _ready() -> void:
	_sprite = get_node_or_null("Sprite2D")
	_cache_sprite_image()
	_setup_shader()


func _cache_sprite_image() -> void:
	if not _sprite or not _sprite.texture:
		_sprite_image = null
		return
	_sprite_image = _sprite.texture.get_image()
	if _sprite_image:
		_sprite_image.convert(Image.FORMAT_RGBA8)


# The coordinates are local to the original 640 × 360 artwork.
const HEART := Vector2(547, 128)
const RED := Color("#d33039")
const BLOOD := Color("#ad2034")
const CUT := Color("#6e2727")
const GLINT := Color("#fd604e")
const DURATION := 1.06
var _beat := 0.0
var _hover := 0.0
var _contact_age := -1.0
var _contact_duration := 0.0
var _contact_frame := -1
var _charge_progress := -1.0
const DROP_STARTS := [0.05, 0.095, 0.26, 0.41, 0.54, 0.66]
const HANG := 0.09
const DROP_RELEASE := 0.14
var _elapsed := DURATION
var _reading := false
var _can_start := false
var _spray: Node2D

func _setup_shader() -> void:
	if not _sprite:
		return
	_shader_material = ShaderMaterial.new()
	_shader_material.shader = preload("res://resources/shaders/ritual_seal.gdshader")
	_sprite.material = _shader_material
	_spray = Node2D.new()
	_spray.name = "RitualDrops"
	_sprite.add_child(_spray)
	_spray.position = _sprite.get_rect().position + HEART
	_spray.draw.connect(_draw_blood)

func set_phase(phase: GameEnums.GamePhase) -> void:
	_can_start = phase == GameEnums.GamePhase.PLANNING
	var active := phase == GameEnums.GamePhase.BATTLE
	if active == _reading:
		return
	_reading = active
	_is_hovering = false
	_hover = 0.0
	_elapsed = 0.0 if active else DURATION
	_contact_age = -1.0
	_charge_progress = -1.0
	_spray.queue_redraw()
	_refresh_seal()

func read_contact(seconds: float) -> void:
	if not _reading or not is_visible_in_tree() or _charge_progress >= 0.0:
		return
	# Each visible landing restarts the pulse, even on a return to the same
	# socket. A shorter beat also leaves a shorter decay before the next one.
	_contact_duration = clampf(seconds * 0.76, 0.045, 0.36)
	_contact_age = 0.0
	_contact_frame = Engine.get_process_frames()
	_refresh_seal()

func on_absorption_changed(_active: bool) -> void:
	# The orb leaves after the last full beat. A killed tween also comes here.
	_contact_age = -1.0
	_charge_progress = -1.0
	_spray.queue_redraw()
	_refresh_seal()

func follow_crystal(fraction: float) -> void:
	if not _reading or not is_visible_in_tree():
		return
	if _charge_progress < DROP_RELEASE and fraction >= DROP_RELEASE:
		get_node("/root/SoundManager").play_detail(&"blood_drip")
	_charge_progress = fraction
	_spray.queue_redraw()
	_refresh_seal()

func _process(delta: float) -> void:
	if not _sprite or not is_visible_in_tree():
		_is_hovering = false
		_pointer = Vector2(-1, -1)
		return
	_is_hovering = _can_start and not get_viewport().gui_is_dragging() and _is_opaque_pixel(_sprite.get_global_transform_with_canvas().affine_inverse() * _pointer)
	_hover = move_toward(_hover, 1.0 if _is_hovering else 0.0, 5.0 * delta)
	if not _reading:
		_beat = fmod(_beat + delta * (2.1 + 4.7 * _hover), TAU)
	if _contact_age >= 0.0 and Engine.get_process_frames() != _contact_frame:
		_contact_age += delta
		if _contact_age >= _contact_duration:
			_contact_age = -1.0
	if _elapsed < DURATION:
		_elapsed = minf(DURATION, _elapsed + delta)
		_spray.queue_redraw()
	_refresh_seal()

func _refresh_seal() -> void:
	var t := _contact_age / _contact_duration if _contact_age >= 0.0 else 1.0
	var flash := 1.0 - smoothstep(0.06, 0.93, t)
	# At fast playback keep the flicker local to the eye, so a run of short
	# contacts does not strobe the entire ring of stones.
	var ring := flash * smoothstep(0.045, 0.20, _contact_duration)
	var opening := smoothstep(0.07, 0.40, _elapsed)
	var press := smoothstep(0.0, 0.085, _elapsed) * (1.0 - smoothstep(0.09, 0.235, _elapsed))
	var wave := 77.0 * opening - 9.0
	var heat := 0.0
	if _charge_progress >= 0.0:
		var p := _charge_progress
		heat = smoothstep(0.0, 0.26, p) * (1.0 - smoothstep(0.51, 0.96, p))
		wave = 77.0 * (smoothstep(0.0, 0.23, p) - smoothstep(0.73, 0.98, p)) - 9.0
	_shader_material.set_shader_parameter("beat", TAU * t if _reading else _beat)
	_shader_material.set_shader_parameter("wake", maxf(_hover, maxf(ring * 0.69, heat)))
	_shader_material.set_shader_parameter("wave", wave)
	_shader_material.set_shader_parameter("charge", _hover * 0.16 + ring * 0.25 + heat * 0.42)
	_shader_material.set_shader_parameter("contraction", maxf(press, flash * 0.62))
	_shader_material.set_shader_parameter("eye_flash", flash)

func _draw_blood() -> void:
	if not _reading:
		return
	if _charge_progress >= 0.0:
		_draw_release()
	# Eject grains on the native 640 × 360 grid. Keep a dark face below
	# each bright edge so a grain reads against the moving red veins.
	if _elapsed >= DURATION:
		return
	for i in 18:
		var t := (_elapsed - 0.13 - float(i % 4) * 0.036) / 0.51
		if t <= 0.0 or t >= 1.0:
			continue
		var ray := Vector2.from_angle(float(i) * 2.39996)
		var distance := float(26 + (i * 17) % 26) + (1.0 - pow(1.0 - t, 3.0)) * (17 + i % 5 * 5)
		var point := Vector2i((ray * distance + Vector2(0, t * t * 21.0)).round())
		var wide := i % 3 == 0
		if t < 0.69:
			var width := 2 if wide or t < 0.28 else 1
			_block(point, Vector2i(width, 2), CUT if t > 0.4 else BLOOD)
			_block(point, Vector2i(width, 1), GLINT if t < 0.4 else RED)
		else:
			_block(point, Vector2i.ONE, BLOOD)

# All coordinates are source pixels relative to HEART. A zero-length
# hanging thread is empty. The smallest visible fleck is one full texel.
func _block(at: Vector2i, extent: Vector2i, color: Color) -> void:
	if extent.x < 1 or extent.y < 1:
		return
	_spray.draw_rect(Rect2(Vector2(at), Vector2(extent)), color)

func _draw_release() -> void:
	var p := _charge_progress
	var stain := smoothstep(0.0, 0.09, p) * (1.0 - smoothstep(0.72, 0.97, p))
	for x in [-22, 20]:
		var depth := roundi(stain * (3.0 + sin(18.0 * p + x)))
		if depth > 0:
			_block(Vector2i(x - 1, 53), Vector2i(4, 1), CUT)
			_block(Vector2i(x, 53), Vector2i(2, depth), BLOOD)
	for i in DROP_STARTS.size():
		var age: float = p - DROP_STARTS[i]
		if age <= 0.0 or age > 0.24:
			continue
		var joint := Vector2i(-22 if i % 2 == 0 else 20, 53)
		var hanging := clampf(age / HANG, 0.0, 1.0)
		var falling := clampf((age - HANG) / 0.15, 0.0, 1.0)
		var dist := roundi(11.0 * hanging * hanging + 45.0 * falling * falling)
		var tip := joint + Vector2i(0, dist)
		var tail := roundi(mini(11, dist) * (1.0 - smoothstep(0.08, 0.14, age)))
		_block(joint, Vector2i(2, tail), BLOOD)
		if tail > 2:
			_block(joint + Vector2i.DOWN, Vector2i(1, tail - 2), RED)
		if falling < 0.85:
			_block(tip - Vector2i.ONE, Vector2i(3, 3), CUT)
			_block(tip - Vector2i(1, 2), Vector2i(2, 4), RED)
			_block(tip - Vector2i.ONE, Vector2i.ONE, GLINT)
		else:
			_block(tip, Vector2i.ONE, BLOOD)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_pointer = Vector2(-1, -1)

func _input(event: InputEvent) -> void:
	if not _sprite or not is_visible_in_tree() or not _can_start or get_viewport().gui_is_dragging():
		return
	if event is InputEventMouseMotion:
		_pointer = event.position
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var local_pos: Vector2 = _sprite.get_global_transform_with_canvas().affine_inverse() * event.position
		if _is_opaque_pixel(local_pos):
			_on_activator_clicked()
			get_viewport().set_input_as_handled()


func _is_opaque_pixel(local_pos: Vector2) -> bool:
	if not _sprite:
		return false
	var rect := _sprite.get_rect()
	if not rect.has_point(local_pos):
		return false
	if _sprite_image == null:
		return true

	var uv := (local_pos - rect.position) / rect.size
	uv.x = clampf(uv.x, 0.0, 1.0)
	uv.y = clampf(uv.y, 0.0, 1.0)

	var tex_x := int(floor(uv.x * float(_sprite_image.get_width() - 1)))
	var tex_y := int(floor(uv.y * float(_sprite_image.get_height() - 1)))

	if _sprite.flip_h:
		tex_x = (_sprite_image.get_width() - 1) - tex_x
	if _sprite.flip_v:
		tex_y = (_sprite_image.get_height() - 1) - tex_y

	var alpha := _sprite_image.get_pixel(tex_x, tex_y).a
	return alpha >= _alpha_threshold


func _on_activator_clicked() -> void:
	var game_manager = get_tree().get_first_node_in_group("game_manager")
	if game_manager and game_manager.has_method("start_battle"):
		game_manager.start_battle()
