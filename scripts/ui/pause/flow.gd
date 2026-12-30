extends CanvasLayer
const Save=preload("res://scripts/tutorial/lapidario/registro.gd")
const Catalog=preload("res://scripts/ui/grimoire_catalog.gd")
const IDS=["lapidario","magmatico","cientista","cinzento","tempestuoso","alquimico","invernal"]
const SELECT_BOOK := "Selecionar novo grimório"
var index := -1
var world:=0
var opened:=false
var splash
var leaving:=false
var overlay:=ColorRect.new()
var seal=preload("res://scripts/ui/pause/seal.gd").new()
var reader
var items:Array=[]
var confirm:=""
var record=Save.new()
var drag:=-1
var hot:=-1
var original_pause:=false
var mode:=""
var slide:Tween

func _ready() -> void:
	name = "PauseMenu"
	var tree := get_tree()
	if tree.has_meta(Catalog.CHOICE):
		var choice: Vector2i = tree.get_meta(Catalog.CHOICE)
		index = choice.x
		world = choice.y
	elif tree.has_meta(&"shelf_selection"):
		index = tree.get_meta(&"shelf_selection")
		tree.remove_meta(&"shelf_selection")
	if index < 0 and get_parent() is Control:
		index = 0
	process_mode=PROCESS_MODE_ALWAYS
	layer=119
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color=Color("100b1ed0")
	overlay.hide()
	reader=preload("res://scripts/ui/pause/reader.gd").new()
	add_child(reader)
	add_child(seal)
	seal.pressed.connect(toggle)
	seal.mouse_entered.connect(_update_seal)
	seal.mouse_exited.connect(_update_seal)
	_update_seal()
	get_viewport().size_changed.connect(_resize)
	_resize()

func _exit_tree() -> void:
	if opened:
		get_tree().paused = original_pause

func owns_pointer(event:InputEvent) -> bool:
	if OS.is_debug_build() and event is InputEventMouseButton:
		var console = get_tree().get_first_node_in_group("rune_console")
		if console and console.popup.visible and console.popup.get_global_rect().has_point(event.position):
			return true
	return event is InputEventMouseButton and seal.visible and seal.get_global_rect().has_point(event.position)

func _resize():
	var size:=get_viewport().get_visible_rect().size
	reader.position=((size-Vector2(640,360))*0.5).floor()
	seal.position=Vector2(size.x-47,0)

func available(i:int)->bool:
	return record.is_open(IDS[i])

func guided(i:int)->bool:
	return i>=0 and i<3 and not record.done(IDS[i])

func status(i:int)->String:
	if record.done(IDS[i]):return "Concluído"
	if not available(i):return "Bloqueado"
	return "Disponível" if record.restore(IDS[i]).is_empty() else "Em andamento"

func intro(scene):
	record=scene.record
	world=scene.world
	if not get_tree().has_meta(&"title_shown"):
		get_tree().set_meta(&"title_shown", true)
		title(scene)

func title(scene):
	if splash:return
	scene.shelf._locked=true
	splash=preload("res://scripts/ui/pause/title.gd").new()
	add_child(splash)
	seal.hide()

func enter():
	if leaving:return
	leaving=true
	SoundManager.play_detail(&"chamber_wake")
	var tween=create_tween()
	tween.tween_property(splash,"opacity",0.0,0.38).set_trans(Tween.TRANS_SINE)
	await tween.finished
	splash.queue_free()
	splash=null
	get_parent().shelf._locked=false
	leaving=false
	seal.show()

func _update_seal():
	seal.modulate.a=1.0 if seal.is_hovered() or opened else 0.58
	seal.queue_redraw()

func levels()->Array:
	return [SoundManager.master_volume, SoundManager.sfx_volume, SoundManager.music_volume]

func adjust(x:float):
	var v:=clampf((x-355.0)/142.0,0,1)
	match drag:
		0:SoundManager.set_master_volume(v)
		1:SoundManager.set_sfx_volume(v)
		2:SoundManager.set_music_volume(v)
	refresh()

func context()->String:
	var scene=get_tree().current_scene
	if scene and scene.scene_file_path.ends_with("grimoire_game.tscn"):return "play"
	if scene and scene.get("shelf")!=null:return "shelf"
	return "lesson"

func toggle():
	if opened:
		close()
		return
	var scene=get_tree().current_scene
	if not scene or splash or index<0:return
	mode=context()
	if mode=="shelf" and scene.shelf._locked:return
	if mode=="lesson":
		var active = scene.lesson if scene.lesson else scene
		if active.locked or not is_instance_valid(active.board):return
	if get_viewport().gui_is_dragging():get_viewport().gui_cancel_drag()
	original_pause=get_tree().paused
	opened=true
	_update_seal()
	get_tree().paused=true
	overlay.show()
	items=["Continuar"]
	if (mode=="lesson" or mode=="shelf") and guided(index):
		items.append("Pular tutorial")
	elif mode=="shelf" and index<3:
		items.append("Rever tutorial")
	items.append("Voltar ao título" if mode=="shelf" else SELECT_BOOK)
	items.append("Sair do jogo")
	confirm=""
	hot=-1
	reader.open(index)
	reader.position.y+=30
	reader.modulate.a=0
	slide=create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var t=slide
	t.tween_property(reader,"position:y",reader.position.y-30,0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(reader,"modulate:a",1.0,0.12)
	t.tween_property(overlay,"modulate:a",1.0,0.12).from(0.0)

func close():
	if slide:slide.kill()
	opened=false
	_update_seal()
	drag=-1
	confirm=""
	overlay.hide()
	overlay.mouse_default_cursor_shape=Control.CURSOR_ARROW
	reader.close()
	get_tree().paused=original_pause
	_resize()

func question()->String:
	if confirm=="Pular tutorial":return "Marcar os 3 tutoriais\ncomo concluídos?"
	if confirm=="Sair do jogo":return "Sair do jogo?"
	return "Encerrar a partida?"

func refresh():
	reader._print(reader._active,reader.spread,hot)
	reader.queue_redraw()

func act(i:int):
	if i<0 or i>=items.size():return
	var cmd:String=items[i]
	if confirm!="":
		if i==1:
			confirm=""
			hot=-1
			refresh()
			return
		cmd=confirm
	elif cmd in ["Pular tutorial","Sair do jogo"] or (mode=="play" and cmd==SELECT_BOOK):
		confirm=cmd
		hot=-1
		refresh()
		return
	close()
	var scene=get_tree().current_scene
	match cmd:
		"Sair do jogo":get_tree().quit()
		"Voltar ao título":
			if scene.shelf._reader.visible:scene.shelf._close_book()
			title(scene)
		"Rever tutorial":
			scene.shelf._locked=true
			scene._choose(index)
		SELECT_BOOK,"Pular tutorial":
			if mode=="lesson":
				var active=scene.lesson if scene.lesson else scene
				if cmd != "Pular tutorial":active._checkpoint()
				if active.board.reader.is_running:active.board.reader.stop_sequence()
				Stats.end_practice()
			var tree=get_tree()
			if cmd=="Pular tutorial":
				record.skip_tutorials()
				tree.set_meta(Catalog.CHOICE,Vector2i(index,world))
				tree.change_scene_to_file("res://scenes/grimoire_game.tscn")
			else:
				tree.set_meta(&"shelf_selection",index)
				tree.set_meta(&"tutorial_world",world)
				tree.change_scene_to_file("res://scenes/entrance.tscn")
			EventBus.reset_session()

func entry_y(i:int)->int:
	if confirm!="":return 151 + 38*i
	return 152 + (2*i - items.size() + 1)*19

func hit(pt:Vector2)->int:
	if reader._direction:return -1
	if reader.spread!=0:return -1
	if absf(pt.x-426)<81:
		for i in 3:
			if absf(pt.y-(104+43*i))<12:return 10+i
	if absf(pt.x-214)<87:
		for i in (2 if confirm!="" else items.size()):
			if absf(pt.y-entry_y(i))<14:return i
	return -1

func _input(e:InputEvent):
	var mouse:=e is InputEventMouseButton
	var key:bool=e is InputEventKey and e.pressed and not e.echo
	# Before the first board exists the developer console only offers reset.
	if OS.is_debug_build() and key and e.get_keycode_with_modifiers()==KEY_TAB and not opened and (splash or context()=="shelf"):
		get_viewport().set_input_as_handled()
		load("res://scripts/debug/reset_progress.gd").ask(get_parent())
		return
	if splash:
		if (mouse and e.pressed and e.button_index==MOUSE_BUTTON_LEFT) or (key and e.keycode in [KEY_ENTER,KEY_SPACE,KEY_KP_ENTER]):
			enter()
		get_viewport().set_input_as_handled()
		return
	if not get_tree().current_scene or get_tree().current_scene != get_parent():return
	if key and e.keycode in [KEY_ESCAPE,KEY_P]:
		if not opened and context()=="shelf" and get_tree().current_scene.shelf._reader.visible:
			if e.keycode==KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				get_tree().current_scene.shelf._close_book()
			return
		get_viewport().set_input_as_handled()
		if opened and confirm!="":
			confirm=""
			hot=-1
			refresh()
		else:toggle()
		return
	if not opened:return
	if mouse and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_MIDDLE]:
		get_viewport().set_input_as_handled()
		if e.pressed and drag<0 and not reader._direction:
			hot=-1
			overlay.mouse_default_cursor_shape=Control.CURSOR_ARROW
			var direction := 1 if reader.spread==0 else -1
			if e.button_index!=MOUSE_BUTTON_MIDDLE:
				direction=1 if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1
			reader.turn(direction)
		return
	if e is InputEventMouse and seal.get_global_rect().has_point(e.position) and drag<0:return
	if key:
		if e.keycode in [KEY_LEFT,KEY_PAGEUP]:reader.turn(-1)
		if e.keycode in [KEY_RIGHT,KEY_PAGEDOWN]:reader.turn(1)
	if mouse or e is InputEventMouseMotion:
		var pt:Vector2=e.position-reader.position
		var i:=hit(pt)
		if mouse:
			if e.button_index==MOUSE_BUTTON_LEFT:
				if not e.pressed:
					drag=-1
				elif i>=10:
					drag=i-10
					adjust(pt.x)
				elif i>=0:
					act.call_deferred(i)
				elif not reader.BINDING.has_point(pt):close()
		elif drag>=0:adjust(pt.x)
		elif hot!=i:
			hot=i
			overlay.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if i>=0 else Control.CURSOR_ARROW
			if not reader._direction:refresh()
	if not e is InputEventMouseMotion:get_viewport().set_input_as_handled()
