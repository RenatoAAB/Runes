extends SceneTree
var checks := 0
var fails := 0
func check(ok:bool,label:String):
	checks+=1
	if not ok:
		fails+=1
		push_error(label)
func _initialize():run.call_deferred()
func run():
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(2)
		return
	var main=load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene=main
	for i in 10:await process_frame
	main._on_enter_shop_pressed()
	for i in 5:await process_frame
	main._on_view_panel_requested()
	for i in 4:await process_frame
	var coord=Vector2i(1,1)
	var market=main.shop_ui.shop_manager
	var slot=main.grid_manager.get_slot(coord)
	var ui=main.grid_ui_slots[coord]
	var display=ui.modifier_activation_presenter
	var base_rect=ui.get_global_rect()
	var pool=market._modifier_pool.duplicate()
	check(pool.size()==14,"Pool")
	var original=main.shop_ui.purchasable_modifiers_container
	var stats=root.get_node("Stats")
	stats.run.money=1000
	for standard in pool:
		var before=standard.icon
		var mounted=standard.slot_data_override.modifier_overlay_texture
		market.available_modifiers.assign([standard])
		market._modifier_pool.assign([standard])
		market.overclock_purchased_this_round=false
		check(market.buy_overclock(),"Overclock")
		var special=market.available_modifiers[1]
		main.shop_ui._refresh_modifiers_shop()
		var kit=special.icon
		check(kit is AtlasTexture and kit.get_size()==Vector2(32,32),standard.id+" shop dimensions")
		check(original.get_node("Extra")._modifier_icon.texture==kit and original.get_node("SlotModifier")._modifier_icon.texture==before,standard.id+" offers")
		check(standard.icon==before and kit!=before,standard.id+" shared base intact")
		check(slot.slot.apply_modifier(special),standard.id+" equip")
		ui.update_slot_info(slot)
		var art=ui._modifier_overlay.texture
		check(art is AtlasTexture and art.get_size()==Vector2(40,40),standard.id+" mounted")
		check(art!=mounted and standard.slot_data_override.modifier_overlay_texture==mounted,standard.id+" normal overlay intact")
		check(ui.get_global_rect()==base_rect,standard.id+" hitbox")
		if kit is AtlasTexture and art is AtlasTexture:
			for t in [kit,art]:
				check(t.atlas.get_width()==5*t.get_height(),standard.id+" five frames")
				check(t.atlas.resource_path.contains(standard.id.trim_prefix("slot_")+"-"),standard.id+" correct sheet")
		display.refresh()
		if standard.id!="slot_dispenser":display._play({"element":0,"rune":null})
		display.visual.advance(1.0)
		check(ui._modifier_overlay.texture==art,standard.id+" restore")
		check(slot.slot.apply_modifier(standard),standard.id+" replace")
		ui.update_slot_info(slot)
		display.refresh()
		check(ui._modifier_overlay.texture==mounted,standard.id+" remove anomaly")
		slot.slot.unequip_modifier()
		ui.update_slot_info(slot)
		check(not ui._modifier_overlay.visible,standard.id+" unequip")
	var anim=market.available_modifiers[1].icon
	var seen={}
	var until=Time.get_ticks_msec()+3450
	while Time.get_ticks_msec()<until:
		await process_frame
		if anim is AtlasTexture:seen[anim.region.position.x]=true
	check(seen.size()==5,"Playback "+str(seen))
	print("ANOMALOUS ",checks," checks, ",fails," failures")
	quit(int(fails>0))

