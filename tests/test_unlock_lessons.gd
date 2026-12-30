extends "res://tests/test_shop_reconstruction.gd"
## Run only in the disposable test profile. No visual snapshots determine success.
var guide
var board
var shop
var manager
var build
var profile

func wait_frames(count: int) -> void:
	for i in count: await process_frame

func wheel(button := MOUSE_BUTTON_WHEEL_DOWN) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.position=Vector2(185,120)
	mouse.global_position=mouse.position
	mouse.button_index=button
	mouse.pressed=true
	vp.push_input(mouse,true)
	await process_frame

func page(key: String) -> void:
	await wait_frames(3)
	check(guide.current==key and guide.book.visible,"Open "+key)
	if guide.current!=key:return
	# A reversed turn keeps the old sheet current until the fold finishes.
	guide.book._process(0.6)
	var data = guide.book._buffers[guide.book._current].get_child(0)
	check(data._heading==data.Library.get_meta("pages")[key].title,"Displayed title "+key)
	var rows := PackedStringArray()
	for line in data._inscriptions:
		if line.visible: rows.append(line.get_parsed_text())
	check("\n".join(rows).strip_edges()=="\n".join(data.Library.get_meta("pages")[key].body).strip_edges(),"Reviewed text "+key)
	guide._process(0.6)
	check(Save.new().read_lesson(key),"Remember "+key)

func enter_shop() -> void:
	await click(Vector2(24,336))
	await wait_frames(3)
	for i in 9:
		if build.active.is_empty(): break
		build._process(9.0)
	await wait_frames(3)

func run() -> void:
	if ProjectSettings.get_setting("application/config/custom_user_dir_name","")!="runes-victory-tests":
		quit(2)
		return
	var fresh=Save.new()
	fresh.db.clear()
	fresh.skip_tutorials()
	set_meta(&"grimoire_choice",Vector2i(0,0))
	board=load("res://scenes/grimoire_game.tscn").instantiate()
	vp=SubViewport.new()
	vp.size=Vector2i(640,360)
	root.add_child(vp)
	vp.add_child(board)
	current_scene=vp
	await wait_frames(18)
	shop=board.shop_ui
	manager=board.get_shop_manager()
	build=shop.get_node("Reconstruction")
	profile=build._save
	guide=board.get_node("UI/UnlockLessons")
	await click(Vector2(24,336))
	check(guide.current=="" and not profile.read_lesson("neutro"),"Wait for the physical reveal")
	build._process(9.0)
	await page("neutro")
	await wheel()
	check(guide.current=="" and guide.tips.visible,"Restore tooltips")
	await click(Vector2(24,336))
	await enter_shop()
	check(guide.current=="","No repeated neutral page")
	await click(Vector2(24,336))
	board.game_manager.current_level=4
	board.game_manager.start_level()
	await enter_shop()
	board._on_view_panel_requested()
	check(guide.current=="" and not profile.read_lesson("elementos"),"Interrupt opening before it is read")
	await enter_shop()
	await page("elementos")
	await wheel()
	await page("maquina")
	await wheel(MOUSE_BUTTON_WHEEL_UP)
	await page("elementos")
	await wheel()
	await page("maquina")
	await wheel()
	var stats=root.get_node("Stats")
	stats.run.money=0
	await click(Vector2(400,113))
	check(guide.current=="" and not profile.tried("elementos"),"Rejected payments teach nothing")
	stats.run.money=30
	await click(Vector2(318,83))
	check(guide.current=="" and stats.get_money()==29,"Neutral never teaches elemental use")
	await click(Vector2(400,113))
	check(stats.get_money()==28,"Only one elemental payment")
	await page("fonte")
	await wheel()
	await page("sorte")
	await wheel()
	check(guide.light.marks.is_empty(),"Release light targets")
	await click(Vector2(400,113))
	check(guide.current=="","No repeated use after successful action")
	await click(Vector2(24,336))
	var coords=board.get_node("PanelManager").get_active_panel().get_unlocked_coords()
	var stones=load("res://scripts/ui/grimoire_catalog.gd").RUNES[0]
	for i in 6:
		board.grid_manager.place_rune_instance(RuneInstance.new(stones[i%4]),coords[i])
	board.game_manager.current_level=6
	board.game_manager.start_level()
	await enter_shop()
	await page("expansao")
	await wheel()
	await page("modificador")
	await wheel()
	await click(Vector2(24,336))
	board.game_manager.current_level=7
	board.game_manager.start_level()
	await enter_shop()
	await page("fornalha")
	await wheel()
	await click(Vector2(106,101))
	check(manager.overclock_purchased_this_round,"Paid Overclock")
	await page("danificada")
	await wheel()
	await page("anomalo")
	await wheel()
	await click(Vector2(24,336))
	board.game_manager.current_level=8
	board.game_manager.start_level()
	manager.available_relics.assign([load("res://resources/relics/relic_squire.tres")])
	manager.shop_updated.emit()
	await enter_shop()
	await page("altar")
	await wheel()
	stats.run.money=50
	await click(Vector2(524,158))
	check(manager.available_relics.is_empty() and guide.current=="","Wait for panel before explaining supports")
	await click(Vector2(24,336))
	await page("suportes")
	await wheel()
	profile.relic_round_played()
	board.game_manager.current_level=9
	board.game_manager.start_level()
	await enter_shop()
	await page("selo")
	await wheel()
	for id in ["cinzento","tempestuoso","alquimico"]:profile.earn_book(id)
	board.queue_free()
	await wait_frames(5)
	var shelf=load("res://scripts/tutorial/cientista/estante.gd").new()
	shelf.record=Save.new()
	shelf.available=3
	shelf.winter=true
	vp.add_child(shelf)
	shelf.reveal_pending()
	check(not shelf.has_node("UnlockLessons"),"Wait for ink on the covers")
	await reveal_covers(shelf)
	guide=shelf.get_node_or_null("UnlockLessons")
	check(guide!=null,"Illustrations follow the shelf queue")
	if guide:
		for key in ["cinzento","tempestuoso","alquimico"]:
			await page(key)
			check(shelf._selected==guide.COVERS[key],"Focus cover "+key)
			await wheel()
		check(guide.current=="" and not shelf._locked,"Return to shelf")
		shelf.reveal_pending()
		check(guide.current=="","No duplicate shelf pages")
	# Release audio and the test fixture before the engine shuts down.
	if shelf._sound: shelf._sound.stop()
	guide=null
	board=null
	shop=null
	manager=null
	build=null
	profile=null
	current_scene=null
	vp.queue_free()
	vp=null
	await wait_frames(12)
	call_deferred("finish")

func finish() -> void:
	print("Unlock lessons: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func reveal_covers(shelf: Control) -> void:
	# Advance the shelf after the board has exited the tree.
	for i in 3:
		for tween in get_processed_tweens():
			if tween.is_valid() and tween.is_running(): tween.custom_step(3.0)
		await wait_frames(4)
		if shelf.has_node("UnlockLessons"): break

