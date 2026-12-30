extends SceneTree
const Save := preload("res://scripts/tutorial/lapidario/registro.gd")
var checks:=0
var failures:=0
var vp:Viewport
func _initialize():
	call_deferred("run")

func check(value:bool,label:String):
	checks+=1
	if not value:
		failures+=1
		print("FAIL: ",label)

func click(point:Vector2):
	var move:=InputEventMouseMotion.new()
	move.position=point
	move.global_position=point
	vp.push_input(move,true)
	await process_frame
	for down in [true,false]:
		var action:=InputEventMouseButton.new()
		action.position=point
		action.global_position=point
		action.button_index=MOUSE_BUTTON_LEFT
		action.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		action.pressed=down
		vp.push_input(action,true)
		await process_frame
	await process_frame

func run():
	if ProjectSettings.get_setting("application/config/custom_user_dir_name","")!="runes-victory-tests":
		quit(2)
		return
	var record=Save.new()
	record.db.clear()
	record.skip_tutorials()
	set_meta(&"grimoire_choice",Vector2i(0,0))
	var board=load("res://scenes/grimoire_game.tscn").instantiate()
	vp=root
	vp.add_child(board)
	current_scene=board
	for f in 14:await process_frame
	var shop=board.shop_ui
	var manager=board.get_shop_manager()
	var node=shop.get_node("Reconstruction")
	record=node._save
	var panel=board.get_node("PanelManager").get_active_panel()
	var balance=manager._get_money()
	check(not record.shop_open(1),"Shelf entry is not shop entry")
	await inspect_pause(board,[])
	check(manager.available_pieces.is_empty() and manager.available_modifiers.is_empty() and manager.available_relics.is_empty(),"No locked stock")
	check(not manager.buy_overclock() and not manager.toggle_relic_seal() and not manager.reroll_with_current_probabilities(),"Reject locked actions")
	check(balance==manager._get_money(),"No locked charges")
	await click(Vector2(24,336))
	check(shop.is_visible_in_tree() and node.active==[1],"Actual shop passage starts neutral reveal")
	check(not shop.get_node("ElementPedestals/Repeat").is_visible_in_tree(),"Not usable while reconstructing")
	await click(Vector2(24,336))
	check(not shop.visible and not Save.new().shop_seen(1),"Returning to the panel retains pending reveal")
	await click(Vector2(24,336))
	node._process(9.0)
	check(record.shop_seen(1) and shop.get_node("ElementPedestals/Repeat").is_visible_in_tree(),"Neutral usable after reveal")
	await click(Vector2(318,83))
	check(manager._get_money()==balance-1,"Neutral is a real transaction")
	balance=manager._get_money()
	await click(Vector2(235,115))
	check(manager._get_money()==balance,"Broken pedestal does not charge")
	board._on_view_panel_requested()
	for n in [2,3]:record.start_shop_round(n)
	check(not record.shop_open(2) and not record.shop_open(3),"Round three")
	board.game_manager.current_level=4
	board.game_manager.start_level()
	await inspect_pause(board,["Pedestal neutro","Pedestais elementais","Máquina de raridade"])
	board._show_shop()
	check(node.active==[2,3],"Round four paired reveal")
	node._process(9.0)
	check(shop.element_distribution_hover_area.is_visible_in_tree() and shop.get_node("ElementPedestals/Water").is_visible_in_tree(),"Paired access")
	board._on_view_panel_requested()
	var coords=panel.get_unlocked_coords()
	for i in 6:
		if i==5:check(not record.shop_open(4),"Five cells do not count")
		check(board.grid_manager.place_rune_instance(RuneInstance.new(load("res://resources/runes/common/rune_rocha.tres")),coords[i]),"Place rune")
	check(record.shop_open(4) and not manager.available_pieces.is_empty(),"Six occupied cells stock expansion")
	board.game_manager.current_level=6
	board.game_manager.start_level()
	check(record.shop_open(5) and not record.shop_open(8),"Modifiers without instant overclock")
	board.game_manager.current_level=7
	board.game_manager.start_level()
	check(record.shop_open(8) and not record.shop_open(6),"Overclock independent of relics")
	board.game_manager.current_level=8
	board.game_manager.start_level()
	check(record.shop_open(6) and not record.shop_open(7),"Altar precedes sealing")
	board._show_shop()
	for i in [4,5,6,8]:
		check(node.active==[i],"Queue station "+str(i))
		node._process(9.0)
	check(node.active.is_empty() and shop.overclock_button.visible,"Queue finishes")
	node._after_reading(0)
	check(not record.db.get_value("loja","rodada_com_reliquia",false),"Empty board does not earn seal")
	panel.attached_relics.append(RelicInstance.new(manager.available_relics[0]))
	node._after_reading(0)
	check(not Save.new().shop_open(7),"First equipped round stores only eligibility")
	var next=Save.new()
	next.start_shop_round(1)
	check(next.shop_open(7) and not next.shop_seen(7),"Defeat followed by a new run")
	board.get_node("PauseMenu").record=next
	await inspect_pause(board,["Pedestal neutro","Pedestais elementais","Máquina de raridade","Bancada de expansão","Bancada de modificadores","Altar de relíquias","Cristais de selamento","Fornalha de overclock"])
	next.db.clear()
	next.start_shop_round(6)
	next.open_shop_parts([4])
	check(not next.shop_open(8),"Expansion after modifiers still waits")
	next=Save.new()
	next.start_shop_round(1)
	check(next.shop_open(8),"Overclock persists across runs")
	next.earn_book("cinzento")
	next.earn_book("alquimico")
	next.seen_book(3)
	next.earn_book("cinzento")
	check(Save.new().pending_books()==[5] and Save.new().is_open("cinzento"),"No duplicate book reveal")
	current_scene=null
	board.queue_free()
	await process_frame
	print("Shop reconstruction: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func pause_action(button: int) -> void:
	for down in [true,false]:
		if button == KEY_ESCAPE:
			var key := InputEventKey.new()
			key.keycode = KEY_ESCAPE
			key.pressed = down
			vp.push_input(key,true)
		else:
			var wheel := InputEventMouseButton.new()
			wheel.position = Vector2(310,180)
			wheel.button_index = button
			wheel.pressed = down
			vp.push_input(wheel,true)
		await process_frame

func inspect_pause(board: Node, expected: Array) -> void:
	var menu = board.get_node("PauseMenu")
	var before: String = menu.record.db.encode_to_text()
	await pause_action(KEY_ESCAPE)
	check(paused and menu.opened,"Pause opens in a real run")
	await pause_action(MOUSE_BUTTON_WHEEL_DOWN)
	await create_timer(0.42,true).timeout
	var reader = menu.reader
	var page = reader._pages[reader._active]
	check(reader.spread==1 and page.get("shop_entries")!=null,"The progress spread includes the shop")
	if page.get("shop_entries")!=null:
		var entries: Dictionary = page.shop_entries
		check(entries.size()==8,"The elemental group counts once")
		var earned := []
		for label in entries:
			if entries[label]: earned.append(label)
		check(earned.size()==expected.size() and earned.all(func(label):return label in expected),"Earned stations %s"%[expected])
		await pause_snapshot(earned.size())
	await pause_action(MOUSE_BUTTON_WHEEL_UP)
	await create_timer(0.42,true).timeout
	check(reader.spread==0 and paused,"Wheel up returns to pause")
	await pause_action(KEY_ESCAPE)
	check(not paused and not menu.opened and menu.record.db.encode_to_text()==before,"Reading progress changes no unlocks")

func pause_snapshot(_count: int) -> void:
	pass

