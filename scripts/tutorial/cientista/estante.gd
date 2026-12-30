extends "res://scripts/ui/grimoire_shelf.gd"
signal selected(index: int)
var record
var available := 1
var focus_index := 0
var winter := false
const WindowPanels := preload("res://scripts/tutorial/cientista/janela.gd")
var _window: WindowPanels

func _draw_background() -> void:
	super._draw_background()
	if _window:
		_window.draw_panels(self)


func unlocked(index:int) -> bool:
	return index >= 0 and not _pending.has(index) and (index < available or (winter and index==6) or (index < Catalog.NAMES.size() and record.is_open(BOOK_IDS[index])))

const BOOK_IDS := preload("res://scripts/ui/pause/flow.gd").IDS
var reveal := false
var _unlock: Sprite2D
var _pending: Array[int] = []
var _masks := {}
var _revealing := -1
var _wave := 1.0
const DURATION := 3.0 * 0.73
var _sound: AudioStreamPlayer
const DARK := """
shader_type canvas_item;
render_mode unshaded;
uniform float progress = 0.0;
uniform bool stone = false;
varying vec2 page;
void vertex(){page = VERTEX;}
void fragment(){
	vec4 cover = texture(TEXTURE,UV);
	float tone = dot(cover.rgb, vec3(0.2126,0.7152,0.0722));
	vec3 tint = vec3(36.,28.,41.);
	if(tone >= 0.2) tint = vec3(50.,37.,54.);
	if(tone >= 0.4) tint = vec3(69.,50.,68.);
	if(tone >= 0.6) tint = vec3(95.,70.,82.);
	if(tone >= 0.8) tint = vec3(118.,87.,97.);
	vec2 p = floor(page) - vec2(61.,52.);
	if(stone) p = floor(UV/TEXTURE_PIXEL_SIZE) + .5 - .5 / TEXTURE_PIXEL_SIZE;
	float r = length(p*vec2(1.1,0.87)) + 2.0*sin(p.x*0.24+p.y*0.12) + 1.3*sin(p.y*0.49);
	float front = r - mix(-5.,stone ? 25. : 97.,progress);
	float glint = (1.0 - smoothstep(0.0,1.8,abs(front))) * 0.56;
	COLOR = vec4(mix(tint/255.,vec3(0.42,1.,0.82),glint), cover.a*smoothstep(-4.,1.,front));
}
"""

func _ready() -> void:
	super()
	# Keep these covers dark even while the title is on top of the shelf.
	# Tutorial unlocks retain their own window sequence.
	if not reveal:
		_pending = record.pending_books().duplicate()
	focus_index = 6 if winter else available - 1
	var dark := ShaderMaterial.new()
	dark.shader = Shader.new()
	dark.shader.code = DARK
	for i in CENTERS.size():
		if unlocked(i) and not (reveal and i==focus_index): continue
		var mask := Sprite2D.new()
		mask.centered = false
		mask.texture = _covers
		mask.region_enabled = true
		mask.region_rect = Rect2(112*i,0,112,120)
		mask.position = Vector2(CENTERS[i]-56,107)
		mask.material = dark
		add_child(mask)
		move_child(mask,0)
		if _pending.has(i):
			_masks[i] = mask
			mask.material = dark.duplicate()
		elif reveal and i==focus_index:
			_unlock = mask
			mask.material = dark.duplicate()
	for i in _books.size():
		_books[i].disabled = not unlocked(i)
		if _books[i].disabled: _books[i].mouse_default_cursor_shape = CURSOR_ARROW
	_preview(-1)
	var opening := reveal and winter
	if opening or not record.done("cientista"):
		_window = WindowPanels.new()
		add_child(_window)
		move_child(_window, _reader.get_index())
	super._select(2 if opening else focus_index)
	_exit.visible = true
	if not _pending.is_empty():
		_locked = true
	if reveal:
		_wave = 0.0
		_locked = true
		if opening:
			_suspension[2] = 1.0
			_open_and_reveal()
		else:
			_reveal_book()

func _open_and_reveal() -> void:
	await _window.open()
	_window.queue_free()
	_window = null
	queue_redraw()
	await get_tree().create_timer(0.13, false).timeout
	_locked = false
	_select(focus_index)
	_locked = true
	_reveal_book()

func reveal_pending() -> void:
	if _revealing >= 0: return
	if _pending.is_empty():
		_offer_lessons()
		return
	_revealing = _pending.pop_front()
	focus_index = _revealing
	_unlock = _masks[focus_index]
	_masks.erase(focus_index)
	_wave = 0.0
	_locked = false
	_select(focus_index)
	_locked = true
	_reveal_book()

func _reveal_book() -> void:
	if not _sound:
		_sound = AudioStreamPlayer.new()
		_sound.stream = preload("res://scripts/tutorial/revelacao.res")
		_sound.volume_db = -3.5
		if AudioServer.get_bus_index("SFX") >= 0: _sound.bus = "SFX"
		add_child(_sound)
	var tween := create_tween()
	tween.tween_interval(0.12)
	tween.tween_callback(_sound.play)
	tween.tween_method(_unseal,0.0,1.0,DURATION)
	tween.tween_callback(_finish_reveal)

func _finish_reveal() -> void:
	if _revealing >= 0:
		# A scene exit cancels the bound tween. Only fully revealed books are
		# acknowledged, so a restart resumes at the first unfinished cover.
		record.seen_book(_revealing)
		_books[_revealing].disabled = false
		_books[_revealing].mouse_default_cursor_shape = CURSOR_POINTING_HAND
		_revealing = -1
	if _pending.is_empty():
		_locked = false
		_offer_lessons()
	else:
		reveal_pending()

func _offer_lessons() -> void:
	if not reveal and not has_node("UnlockLessons"):
		var pending: Array[String] = record.pending_cover_lessons()
		if not pending.is_empty():
			preload("res://scripts/tutorial/desbloqueios/guia.gd").new().bind_shelf(self,record,pending)

func _unseal(progress: float) -> void:
	_wave = progress
	_unlock.material.set_shader_parameter("progress",progress)
	if progress >= 1.0:
		_unlock.queue_free()
		_unlock = null

func _process(delta: float) -> void:
	super(delta)
	if _unlock:
		_unlock.position.y = 107 - roundi(SELECTED_HEIGHT * smoothstep(0.0,1.0,_lift[focus_index]))

func _preview(index: int) -> void:
	super(index if not _locked and unlocked(index) else -1)

func _select(index: int) -> void:
	if unlocked(index) and not _reader.visible and not _locked:
		super(index)
		selected.emit(index)
	elif index < 0:
		super(index)

func _book_input(event: InputEvent, index: int) -> void:
	if _locked or not unlocked(index): return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
			accept_event()
			_select(index)
			_confirm()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			accept_event()
			_select(index)
			_open_book(index)

func _open_book(index: int) -> void:
	if unlocked(index):
		super(index)

func _input(event: InputEvent) -> void:
	if _locked or not event.is_pressed() or event.is_echo(): return
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		var dir := 1 if event.is_action_pressed("ui_right") else -1
		var viewing := _reader.visible
		var start := _reader.book if _reader.visible else _selected
		for i in 7:
			var target := posmod(start + (i+1)*dir, 7)
			if unlocked(target):
				if _reader.visible: _close_book()
				_select(target)
				if start != -1 and viewing: _open_book(target)
				break
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and not _reader.visible:
		return
	else:
		super(event)
