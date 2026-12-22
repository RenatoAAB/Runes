extends "res://tests/test_rune_interactions.gd"
## Real pointer input against the production scene and presentation signals.
func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		push_error("Use the isolated runner")
		quit(1)
		return
	EffectLogger.enabled = false
	main = load("res://scenes/main.tscn").instantiate()
	viewport = SubViewport.new()
	viewport.size = Vector2i(640,360)
	root.add_child(viewport)
	viewport.add_child(main)
	current_scene = viewport
	await settle()
	main._on_view_panel_requested()
	await settle()
	var a := Vector2i.ZERO
	var b := Vector2i.RIGHT
	for coord in main.grid_ui_slots:
		main.grid_manager.remove_rune(coord)
	main.grid_manager.place_rune(load("res://resources/runes/uncommon/rune_obsidiana.tres"), a)
	main.grid_manager.place_rune(load("res://resources/runes/common/rune_quartzo.tres"), b)
	await settle()
	var slot: SlotUI = main.grid_ui_slots[a]
	var cell: GridSlot = slot.current_slot_data
	var rim: Node = slot.get_node("StoneCasing")
	var disc: Node = main.activator_node
	var gestures: Array = []
	rim.gesture.connect(func(id): gestures.append(id))
	var original: RuneInstance = cell.rune
	cell.slot.petrify()
	cell.slot.petrify()
	main._on_grid_slot_changed(a)
	check(rim.locked and gestures == [&"petrify_set"], "An applied residue locks once even when the slot is refreshed")
	await move_mouse(center(slot.rune_ui))
	await button(true)
	await move_mouse(pointer + Vector2(19,0),true)
	check(not viewport.gui_is_dragging() and &"stone_resist" in gestures, "Real drag on a petrified rune meets resistance")
	await button(false)
	check(cell.rune == original and original != null, "Refusal preserves the original rune")
	cell.remove_rune(true)
	check(not rim.locked and gestures.back() == &"petrify_break", "Destruction breaks the casing")
	cell.slot.add_state("petrified",1)
	cell.slot.process_states()
	check(not rim.locked and gestures.back() == &"petrify_break", "Expiry also releases a legacy stone")
	main._on_grid_slot_changed(a)
	main.grid_manager.place_rune(load("res://resources/runes/uncommon/rune_obsidiana.tres"),a)
	await settle()
	var gm: GameManager = main.game_manager
	await move_mouse(Vector2(486,65))
	await button(true)
	await button(false)
	check(gm.current_phase == GameEnums.GamePhase.PLANNING and not disc._reading, "Transparent pixels stay inactive")
	var events: Array = []
	root.get_node("SoundManager").cue_played.connect(func(id): events.append(id))
	main.reader.reading_pace = null
	main.reader.step_delay = 0.46
	var contacts: Array[Vector2i] = []
	main.reader.step_started.connect(func(at):
		if disc._contact_age == 0.0:
			contacts.append(at)
	)
	await move_mouse(Vector2(547,128))
	check(disc._is_hovering,"Hover follows the seal in a SubViewport")
	await button(true)
	await button(false)
	check(disc._reading and gm.current_phase == GameEnums.GamePhase.BATTLE, "Click on the seal starts a reading")
	var light: Node = main.get_node("UI/GameUI/PanelInscription/ReaderLight")
	var entrance: Tween = main.reader._crystal_tween
	check(entrance and entrance.is_valid() and not light.orb.visible and contacts.is_empty() and not rim.locked, "The seal releases the entity before any note, light or activation")
	await button(true)
	await button(false)
	check(events.count(&"battle_start") == 1 and main.reader._crystal_tween == entrance, "A second click does not restart the pulse or release")
	var beat: float = disc._contact_age
	var before: float = disc._elapsed
	var released := entrance.get_total_elapsed_time() if entrance else -1.0
	paused = true
	await settle()
	check(disc._elapsed == before and disc._contact_age == beat, "A teaching pause freezes the ritual")
	check(entrance and entrance.get_total_elapsed_time() == released and contacts.is_empty(), "A teaching pause also freezes the release before the first contact")
	paused = false
	var deadline := Time.get_ticks_msec() + 5000
	while contacts.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(entrance and not entrance.is_valid() and contacts == [a] and light.orb.visible, "The first note and its orbit begin together after the release")
	var trails: Array = []
	main._score_trails.presented.connect(func(id): trails.append(id))
	var battle: BattleContext = main.reader.battle_context
	battle.heat = 4
	var store := preload("res://scripts/effects/actions/action_bank_heat.gd").new()
	store.execute(EffectContext.new(cell.rune,cell,battle),[])
	check(battle.heat == 0 and battle.next_heat_multiplier >= 4 and trails.has(&"store"), "Stored heat is signalled after banking")
	battle.add_score(1,cell.rune)
	check(trails.has(&"heat") and battle.next_heat_multiplier == 1, "A heated contribution reaches the score exactly once")
	await create_timer(0.64,false).timeout
	check(contacts == [a, b], "Each visible read starts its beat at the corresponding socket")
	check(not events.has(&"blood_drip") and events.count(&"battle_start") == 1, "The opening and initial reads do not discharge blood")
	check(cell.rune != null and rim.locked and gestures.count(&"petrify_set") == 3, "Obsidian petrifies itself during a real reading")
	battle.add_score(2,cell.rune,true)
	check(not main._score_trails._trails.is_empty(), "A late heated score launches a local trail")
	main.reader.stop_sequence()
	check(main._score_trails._trails.is_empty() and not disc._reading, "Cancellation clears travelling sparks and blood immediately")
	disc.set_phase(GameEnums.GamePhase.PLANNING)
	check(not disc._reading and disc._can_start, "Return to planning rearms the circle")
	await check_rebirth(main.grid_ui_slots[Vector2i(2, 2)], slot)
	await check_eye_timing(disc, events, contacts)
	main.queue_free()
	await settle()
	print("RITUAL: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func check_rebirth(host: SlotUI, neighbor: SlotUI) -> void:
	var socket: GridSlot = host.current_slot_data
	var stone: Node = host.get_node("StoneCasing")
	var neighbor_locked: bool = neighbor.get_node("StoneCasing").locked
	var feedback := []
	stone.gesture.connect(func(id): feedback.append(id))
	var phoenix := RuneInstance.new(load("res://resources/runes/rare/rune_fenix.tres"))
	socket.set_rune(phoenix)
	main._on_grid_slot_changed(socket.grid_position)
	socket.slot.petrify()
	await settle()
	paused = true
	var elapsed: float = stone._elapsed
	await settle()
	check(stone.locked and stone._elapsed == elapsed, "A teaching pause freezes the solidification in progress")
	paused = false
	await create_timer(0.56, false).timeout
	socket.slot.apply_modifier(load("res://resources/slot_modifiers/slot_charger.tres"))
	main._on_grid_slot_changed(socket.grid_position)
	check(stone.locked and not stone.is_processing() and feedback == [&"petrify_set"], "Fitting a modifier to a hardened pool preserves its single lock")
	socket.remove_rune(true)
	main._on_grid_slot_changed(socket.grid_position)
	var reborn: RuneInstance = socket.rune
	check(reborn and reborn != phoenix and reborn.data == phoenix.data and not stone.locked, "Rebirth releases the new occupant immediately")
	await create_timer(stone.BREAK + 0.05, false).timeout
	check(not stone.is_processing() and feedback == [&"petrify_set", &"petrify_break"] and neighbor.get_node("StoneCasing").locked == neighbor_locked, "Breakage settles once and does not unlock other pools")
	var prior := socket.set_slot(SlotInstance.new())
	main._on_grid_slot_changed(socket.grid_position)
	prior.petrify()
	check(not stone.locked and feedback.size() == 2, "A replaced socket no longer drives this pool")

func check_eye_timing(disc: Node, events: Array, contacts: Array[Vector2i]) -> void:
	var reader: Reader = main.reader
	var light := main.get_node("UI/GameUI/PanelInscription/ReaderLight") as Node
	# Accelerate a real sequence with an empty crossing and a residue-only
	# contact. A redraw must not invent another beat.
	for coord in main.grid_ui_slots:
		var cell: GridSlot = main.grid_manager.get_slot(coord)
		if not cell:
			continue
		cell.remove_rune(true)
		cell.set_rune(null)
		cell.slot.clear_residue("petrified")
		main._on_grid_slot_changed(coord)
	var first := Vector2i.RIGHT
	var pool := Vector2i(2, 0)
	var last := Vector2i(1, 1)
	for pos in [first, last]:
		main.grid_manager.place_rune(load("res://resources/runes/common/rune_quartzo.tres"), pos)
	main.grid_manager.get_slot(pool).slot.apply_residue("mana_residue")
	main._on_grid_slot_changed(pool)
	contacts.clear()
	events.clear()
	disc.set_phase(GameEnums.GamePhase.BATTLE)
	reader.step_delay = 0.07
	# stop_sequence invalidated the previous ledger. Start the next panel
	# with the same round boundary as the live PanelManager.
	reader.event_bus.begin_battle(1)
	reader.event_bus.begin_panel(0)
	reader.start_sequence()
	main._on_grid_slot_changed(first)
	var deadline := Time.get_ticks_msec() + 8000
	var early_orb: bool = light.orb.visible
	while contacts.is_empty() and reader.is_running and Time.get_ticks_msec() < deadline:
		await process_frame
		early_orb = early_orb or (contacts.is_empty() and light.orb.visible)
	check(not early_orb and not contacts.is_empty() and contacts[0] == first, "The empty leading socket never spawns another orb before the first real contact")
	while not light.absorbing and reader.is_running and Time.get_ticks_msec() < deadline:
		await process_frame
	check(contacts == [first, pool, last], "Rapid contacts include collected Mana and exclude blank crossings, redraws and silent tails")
	check(light.absorbing and disc._contact_age < 0 and disc._charge_progress < 0 and not events.has(&"blood_drip"), "The last read settles before the crystal flight. No early discharge")
	while light.absorbing and not light.crystal.visible and Time.get_ticks_msec() < deadline:
		await process_frame
	check(light.crystal.visible and disc._charge_progress >= 0, "Blood begins with the visible charging crystal")
	paused = true
	var progress: float = disc._charge_progress
	await settle()
	check(disc._charge_progress == progress, "The crystal and ritual share the same teaching pause")
	paused = false
	while light.absorbing and not events.has(&"blood_drip") and Time.get_ticks_msec() < deadline:
		await process_frame
	check(light.crystal.visible and events.count(&"blood_drip") == 1, "Exactly one release accompanies a real charge")
	var voice: WeakRef = weakref(light.bass.get_stream_playback()) if light.bass.playing else null
	reader.stop_sequence()
	await settle()
	# The audio mixer drops the stopped playback asynchronously.
	var audio_deadline := Time.get_ticks_msec() + 1500
	while voice and voice.get_ref() and Time.get_ticks_msec() < audio_deadline:
		await process_frame
	check(not voice or not voice.get_ref(), "Cancelling releases the crystal bass playback")
	check(not disc._reading and disc._charge_progress < 0 and not light.absorbing and events.count(&"blood_drip") == 1, "Interrupting the charge clears the release without replay")
