extends "res://tests/test_rune_interactions.gd"
var current_unit: int = -1
var finished := false
var pulse_records: Array = []
var frame_records: Array = []
var event_count := 0
func pulse(_index: int, _relic: RelicInstance, unit: int, total: int, duration: float) -> void:
	current_unit=unit;pulse_records.append({"unit":unit,"count":total,"duration":duration})
func resolve(relic:RelicInstance,snapshot:BattleRoundStatistics) -> void:
	await main.reader._process_relics_sequentially([relic],snapshot)
	finished=true
func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):quit(1);return
	capture="--capture" in OS.get_cmdline_user_args();EffectLogger.enabled=false
	main=load("res://scenes/main.tscn").instantiate()
	viewport=SubViewport.new();viewport.size=Vector2i(640,360);viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport);viewport.add_child(main);current_scene=viewport
	await settle();main._on_view_panel_requested();await settle()
	var panel:PanelInstance=main._panel_manager.get_panel(0)
	panel.attached_relics.clear()
	var relic:=RelicInstance.new(load("res://resources/relics/relic_boulder.tres"));relic.attach_to_panel(0);panel.attached_relics.append(relic)
	main._update_relic_slots_display();await settle()
	var slot:SlotUI=main._relic_slot_uis[0]
	var icon:ItemUI=slot.item_ui
	var fixed_rect:=icon.get_global_rect();var original_texture:=icon.texture;var original_material:=icon.material
	main.reader.relic_activation_pulse.connect(pulse)
	root.get_node("EventBus").relic_activated.connect(func(_event):event_count+=1)
	var snapshot:=BattleRoundStatistics.new();snapshot.activations_by_element[GameEnums.Element.EARTH]=4
	for fps in [60,30,15]:
		Engine.max_fps=fps
		var units:=40 if fps==15 else 4
		snapshot.activations_by_element[GameEnums.Element.EARTH]=units
		for i in 4:await process_frame
		current_unit=-1;finished=false;pulse_records.clear();event_count=0
		var active_units:Dictionary={};var samples:=0
		resolve(relic,snapshot)
		while not finished:
			await process_frame
			if capture:await RenderingServer.frame_post_draw
			var visual:Node=main._relic_activation_visuals.get(0)
			check(is_instance_valid(visual),"Production callback creates aura at FPS%d"%fps)
			if not is_instance_valid(visual):break
			check(icon.texture==original_texture and icon.material==original_material and icon.get_global_rect()==fixed_rect,"Aura preserves texture/material/hitbox FPS%d"%fps)
			if visual.active and visual.aura.visible:
				active_units[current_unit]=true
			frame_records.append({"fps":fps,"unit":current_unit,"active":visual.active})
			if capture and (samples<8 or current_unit in [19,39]):
				viewport.get_texture().get_image().save_png("res://tests/relic-fps%d-%03d.png"%[fps,samples])
			samples+=1
		check(pulse_records.size()==units and event_count==1,"Every unit has a visual pulse but one aggregate gameplay event FPS%d"%fps)
		for unit in units:check(active_units.has(unit),"Production aura starts for unit%d at FPS%d"%[unit,fps])
		check(not main._relic_activation_visuals[0].active and not main._relic_activation_visuals[0].aura.visible,"Final pulse cleans all layers FPS%d"%fps)
	# Retarget same ItemUI: source map must track the concrete texture.
	var replacement:=RelicInstance.new(load("res://resources/relics/relic_alchemist.tres"))
	panel.attached_relics[0]=replacement;main._update_relic_slots_display();await settle()
	snapshot=BattleRoundStatistics.new();snapshot.successful_conditions_count=1
	current_unit=-1;finished=false;resolve(replacement,snapshot)
	await process_frame
	var current:Node=main._relic_activation_visuals[0]
	check(current.bound_texture==replacement.data.icon and current.source_map.resource_path.ends_with("alchemist.png"),"Reused ItemUI binds replacement's own mana origins")
	main.reader.stop_sequence();await settle()
	check(not current.active and not current.aura.visible,"Interrupted Reader clears aura immediately")
	await create_timer(0.4).timeout
	Engine.max_fps=0
	FileAccess.open("res://tests/relic-ui-results.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"frames":frame_records,"cases":cases}))
	main.queue_free();await settle();print("%d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
