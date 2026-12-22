extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(2)
		return
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 4: await process_frame
	main._on_view_panel_requested()
	for coord in main.grid_ui_slots:
		main.grid_manager.remove_rune(coord)
	var arrangement := {Vector2i.ZERO: "common/rune_redemoinho", Vector2i.RIGHT: "uncommon/rune_plasma", Vector2i.DOWN: "common/rune_quartzo"}
	for coord in arrangement:
		check(main.grid_manager.place_rune(load("res://resources/runes/" + arrangement[coord] + ".tres"), coord), "Place fixture at %s" % coord)
	var panel = main.get_node("UI/GameUI/PanelInscription")
	var light = panel.light
	var split = light.split
	var fire: Array[GameEnums.Element] = [GameEnums.Element.FIRE]
	var p: Vector2 = panel.center_at(Vector2i.RIGHT)
	light.touch(panel.center_at(Vector2i.ZERO))
	split.collect(p, fire, light.head, 0.05)
	split.collect(p, fire, light.head, 0.05)
	split.advance(0.035, light.head, light.orb, light.element_filter)
	check(split._count == 1 and split.get_child(0).position == p, "Repeated activations share a destination, even at maximum pace")
	light.clear()
	check(split._count == 0 and not split.get_child(0).visible and light.element_filter.scale == Vector2.ONE, "Cancel recycles all fragments and restores the main filter")
	var context := BattleContext.new(main.grid_manager)
	context.begin_simultaneous_batch()
	var outer := context.get_simultaneous_batch_id()
	context.begin_simultaneous_batch()
	check(context.get_simultaneous_batch_id() == outer, "Nested activations share the initial chord")
	context.end_simultaneous_batch()
	check(context.get_simultaneous_batch_id() == outer, "Later siblings retain their outer chord")
	context.end_simultaneous_batch()
	check(context.get_simultaneous_batch_id() == -1, "Ordinary reads resume outside the chord")
	var contacts := {}
	var notes := []
	var listener := func(slot: GridSlot, _rune: RuneInstance, batch: int):
		if batch >= 0: notes.append(slot.grid_position)
	var bus := root.get_node("EventBus")
	bus.rune_activation_started.connect(listener)
	main.game_manager.start_battle()
	var reunited := false
	var at_crystal := false
	var deadline := Time.get_ticks_msec() + 12000
	while main.game_manager.current_phase == GameEnums.GamePhase.BATTLE and Time.get_ticks_msec() < deadline:
		await process_frame
		if split._count == 2:
			var both := true
			for i in 2:
				var part = split.get_child(i)
				both = both and part.is_visible_in_tree() and part.position == part.target
			if both:
				for i in 2:
					var part = split.get_child(i)
					contacts[part.target] = part.field.elements.duplicate()
		elif not contacts.is_empty() and light.orb.visible and light.ink.get_shader_parameter("strength") == 1.0:
			reunited = true
		if light.crystal.visible:
			at_crystal = at_crystal or (split._count == 0 and not light.orb.visible)
	bus.rune_activation_started.disconnect(listener)
	check(notes.size() == 2 and Vector2i.RIGHT in notes and Vector2i.DOWN in notes, "Only the two Redemoinho targets activate in the chord")
	check(contacts.get(p) == fire and contacts.get(panel.center_at(Vector2i.DOWN)) == [GameEnums.Element.EARTH], "Both fragments touch the real rune centers on the same frame with their effective elements")
	check(reunited and at_crystal, "The moving reader reunites before handing off to the crystal")
	main.queue_free()
	await process_frame
	print("READER SPLIT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
