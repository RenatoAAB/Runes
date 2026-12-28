extends "res://tests/test_rune_interactions.gd"
var focus_records: Array = []
var read_done := 0

func press_debug_key(held_again := false) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_F3
	key.pressed = true
	key.echo = held_again
	viewport.push_input(key, true)
	key = key.duplicate()
	key.pressed = false
	key.echo = false
	viewport.push_input(key, true)

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):quit(1);return
	EffectLogger.enabled=false
	main=load("res://scenes/main.tscn").instantiate()
	viewport=SubViewport.new();viewport.size=Vector2i(640,360)
	var host:=SubViewportContainer.new();host.size=Vector2(640,360)
	root.size=Vector2i(640,360);root.add_child(host);host.add_child(viewport);viewport.add_child(main);current_scene=host
	await settle();main._on_view_panel_requested();await settle()
	var r:Reader=main.reader
	var marker: Node = main.get_node("UI/GameUI/PanelInscription")
	var light: Node = marker.get_node("ReaderLight")
	var observed: Array[StringName] = []
	marker.marks.presented.connect(func(kind: StringName, _coord: Vector2i): observed.append(kind))
	var debug_fill := marker.get_node_or_null("DebugReaderHighlight") as ColorRect
	check(debug_fill != null, "Production scene exposes the opt-in Reader debug overlay")
	if not debug_fill:
		quit(1)
		return
	var a:=Vector2i(0,0);var b:=Vector2i(1,0)
	for coord in main.grid_ui_slots:main.grid_manager.remove_rune(coord)
	main.grid_manager.place_rune(load("res://resources/runes/uncommon/rune_acido.tres"),a)
	main.grid_manager.place_rune(load("res://resources/runes/common/rune_labareda.tres"),b)
	await settle()
	r.reading_pace=null;r.step_delay=.5
	main.rune_read_focus_mode=1
	r.start_sequence();await settle()
	check(not observed.is_empty(), "The real first rune produces a local elemental response")
	# Model changes and repeated UI refreshes share slot_changed. Only an
	# actual transition should present feedback, never a duplicate refresh.
	var far := Vector2i(2,2)
	var watched: GridSlot = main.grid_manager.get_slot(far)
	var before_detail := observed.size()
	var original_score := r.total_score
	watched.slot.apply_residue("mana_anomaly")
	main.grid_manager.slot_changed.emit(far)
	main.grid_manager.slot_changed.emit(far)
	check(observed.size() == before_detail + 1 and observed.back() == &"anomaly_set", "A repeated refresh never creates a second anomaly cue")
	watched.slot.clear_residue("mana_anomaly")
	watched.slot.apply_residue("mana_residue")
	main.grid_manager.slot_changed.emit(far)
	check(observed.slice(-2) == [&"anomaly_clear", &"residue_set"], "Conversion clears the anomaly without charging the player")
	watched.slot.clear_residue("mana_residue")
	main.grid_manager.slot_changed.emit(far)
	check(observed.back() == &"residue_take", "A consumed residue releases its own cue")
	watched.loose_souls += 1
	main.grid_manager.slot_changed.emit(far)
	watched.loose_souls -= 1
	main.grid_manager.slot_changed.emit(far)
	check(observed.slice(-2) == [&"soul_release", &"soul_take"] and r.total_score == original_score, "Soul transitions do not alter the reading or award points")
	var ui:RuneUI=main.grid_ui_slots[a].rune_ui
	check(not debug_fill.visible and not marker.debug_reader_highlight, "Reading starts without a red debug cursor")
	press_debug_key()
	check(debug_fill.is_visible_in_tree() and debug_fill.get_global_rect() == main.grid_ui_slots[a].get_global_rect(), "F3 reveals the current occupied cell immediately")
	press_debug_key(true)
	check(debug_fill.visible, "Holding F3 does not toggle it again")
	press_debug_key()
	check(not debug_fill.visible and ui.read_focus_active, "Turning debug off immediately preserves ordinary rune focus")
	press_debug_key()
	check(ui.read_focus_active,"Real Reader highlights native zero-score Acido")
	var phase_before: float = marker.read_progress
	await process_frame
	await process_frame
	check(marker.step == a and marker.read_progress > phase_before, "A single visit advances the scan while the Reader stays on its socket")
	check(ui.material==ui._read_focus_material,"Focus material survives normal RuneUI process")
	check(not ui.rune_instance.can_activate() and ui.material.get_shader_parameter("spent"),"Spent presentation remains real and opaque while reading")
	check(not main.grid_ui_slots[b].rune_ui.read_focus_active,"Neighbor is not reader focus")
	var rect:Rect2=ui.get_global_rect();var slot_rect:Rect2=main.grid_ui_slots[a].get_global_rect()
	var original:RuneInstance=ui.rune_instance
	main.grid_manager.slot_changed.emit(a);await settle()
	ui=main.grid_ui_slots[a].rune_ui
	check(ui.rune_instance==original and ui.read_focus_active,"Same-identity RuneUI rebuild retains current focus")
	check(ui.get_global_rect()==rect,"Recreated focus preserves native input rectangle")
	# External nested/simultaneous activations are signaled by existing mana only.
	var other:GridSlot=main.grid_manager.get_slot(b)
	var current_light: Vector2 = light.head
	r.battle_context.set_current_context(other,other.rune);other.rune.on_activate(r.battle_context,other)
	check(light.head == current_light and light.orb.visible, "A simultaneous activation leaves the primary light on its ongoing flight")
	await settle()
	check(main.grid_ui_slots[a].rune_ui.read_focus_active and not main.grid_ui_slots[b].rune_ui.read_focus_active,"External activation never steals Reader focus")
	r.stop_sequence();await settle()
	check(not marker.marks.is_processing() and marker.marks._strokes.is_empty(), "Cancel releases the transient reading cues")
	before_detail = observed.size()
	watched.slot.apply_residue("mana_residue")
	main.grid_manager.slot_changed.emit(far)
	watched.slot.clear_residue("mana_residue")
	main.grid_manager.slot_changed.emit(far)
	check(observed.size() == before_detail, "A cancelled reader cannot react to later planning changes")
	check(not light.orb.visible and not light.crystal.visible and not light.bass.playing, "Cancellation releases the entire light presentation")
	check(not debug_fill.visible and marker.debug_reader_highlight, "Cancelling hides the cursor until the next read")
	check(not ui.read_focus_active and ui.material==ui.disabled_material,"Cancel without step_completed removes focus and restores spent")
	# Both modes use identical geometry. No score callback drives identification.
	for mode in [1,2]:
		main.rune_read_focus_mode=mode;r.start_sequence();await settle()
		ui=main.grid_ui_slots[a].rune_ui
		check(ui.read_focus_active,"Reader restart mode "+str(mode))
		check(ui.get_global_rect()==rect and main.grid_ui_slots[a].get_global_rect()==slot_rect,"Mode preserves rune/slot hitbox "+str(mode))
		check(ui.scale==Vector2.ONE and main.grid_ui_slots[a].scale==Vector2.ONE,"No whole-slot scale "+str(mode))
		r.stop_sequence();await settle()
		check(not ui.read_focus_active,"Cleanup variant "+str(mode))
	# Replacing/destroying the current rune cannot lend focus to new identity.
	r.start_sequence();await settle()
	main.grid_manager.remove_rune(a)
	main.grid_manager.place_rune(load("res://resources/runes/common/rune_gota.tres"),a)
	await settle()
	check(not main.grid_ui_slots[a].rune_ui.read_focus_active,"Replacement never inherits old rune focus")
	r.stop_sequence();r.start_sequence();await settle()
	main.grid_manager.remove_rune(a);await settle()
	check(main.grid_ui_slots[a].rune_ui==null and main._reading_rune_instance==null,"Destruction releases focus identity")
	r.stop_sequence();await settle()
	main.grid_manager.place_rune(load("res://resources/runes/common/rune_labareda.tres"),a)
	await settle();r.start_sequence();await settle()
	main._generate_grid_ui();await settle()
	check(not is_instance_valid(main._reading_rune_ui),"Full grid rebuild clears focus reference")
	r.stop_sequence();await settle()
	# Minimum real Reader interval: visible immediately and no two primaries.
	r.step_delay=.05
	r.step_started.connect(func(coord):
		if r.has_light_contact(r.grid_manager.get_slot(coord)):
			check(light.orb.visible and main.grid_ui_slots[coord].get_global_rect().has_point(light.to_global(light.head)), "Light arrives on the actual Reader visit before the rune sounds")
		check(debug_fill.is_visible_in_tree() and debug_fill.get_global_rect() == main.grid_ui_slots[coord].get_global_rect(), "Debug follows occupied and empty visits at minimum pace")
		check(marker.step == coord and is_zero_approx(marker.read_progress), "A fast visit restarts the scan on its actual socket")
		var count:=0
		for slot in main.grid_ui_slots.values():
			if slot.rune_ui and slot.rune_ui.read_focus_active:count+=1
		var has_rune:bool=main.grid_ui_slots[coord].rune_ui!=null
		check(count==(1 if has_rune else 0),"50ms start has exact primary at "+str(coord))
		focus_records.append({"coord":str(coord),"count":count,"msec":Time.get_ticks_msec()})
	)
	r.step_completed.connect(func(_coord):
		check(not debug_fill.visible, "Debug cursor clears on completion of every visit")
		read_done+=1
		check(marker.step == Vector2i(-1, -1), "The read head releases the completed socket immediately")
		check(not is_instance_valid(main._reading_rune_ui),"step_completed clears immediately")
	)
	r.start_sequence()
	for i in 200:
		if not r.is_running:break
		await create_timer(.01).timeout
	check(not r.is_running and read_done>0,"Real fast sequence completes")
	check(focus_records.size()==read_done,"Every fast start closes")
	# Native Vento requests a backwards visit. While the final charge is
	# on screen, cancellation must release the tween and never finish later.
	for coord in main.grid_ui_slots:
		main.grid_manager.remove_rune(coord)
	var wind_coord := Vector2i(2, 0)
	main.grid_manager.place_rune(load("res://resources/runes/common/rune_explosao.tres"), a)
	main.grid_manager.get_slot(a).rune.permanent_buffs["activation_bonus"] = 1
	main.grid_manager.place_rune(load("res://resources/runes/common/rune_vento.tres"), wind_coord)
	var wind_destinations: Array[Vector2i] = []
	r.step_departing.connect(func(destination, _delay):
		if marker.step == wind_coord:
			wind_destinations.append(destination)
	)
	# A normal paced final activation must finish before absorption starts.
	# Exhausted sockets after it still drain without an additional note.
	r.step_delay = 0.18
	var timing := {"active": false, "held": 0.0, "end": -1, "early": false, "expected": 0.0}
	var mark_note := func(_slot, _rune, _batch):
		timing.active = true
		timing.held = 0.0
		timing.expected = r.current_step_seconds
	var release_note := func(_coord):
		if timing.active:
			timing.end = Engine.get_process_frames()
			timing.active = false
	r.step_completed.connect(release_note)
	root.get_node("EventBus").rune_activation_started.connect(mark_note)
	var completions := [0]
	r.sequence_finished.connect(func(_score): completions[0] += 1)
	var sound := root.get_node("SoundManager")
	var was_enabled: bool = sound.sfx_enabled
	sound.sfx_enabled = false
	main.game_manager.start_battle()
	var deadline := Time.get_ticks_msec() + 5000
	while not light._finale and Time.get_ticks_msec() < deadline:
		await process_frame
		if timing.active:
			timing.held += r.get_process_delta_time()
			timing.early = timing.early or light._finale != null or light.bass.playing
	root.get_node("EventBus").rune_activation_started.disconnect(mark_note)
	r.step_completed.disconnect(release_note)
	check(timing.expected > 0.0 and timing.held + 0.025 >= timing.expected and not timing.early, "The final rune after Vento keeps its reading beat before absorption")
	check(timing.end >= 0 and Engine.get_process_frames() - timing.end <= 2, "Empty and exhausted tail slots add no pause after the final note")
	while not light.crystal.visible and Time.get_ticks_msec() < deadline:
		await process_frame
	check(&"read_back" in observed and &"read_air" in observed, "Vento triggers the wind and the actual backward path")
	check(not marker.marks.is_processing(), "Board feedback ends before the crystal discharge")
	check(a in wind_destinations, "Vento sends the flight back to the real earlier rune")
	check(light.crystal.visible and not light.bass.playing, "A muted battle still reaches the crystal charge")
	var finishing_context := r.battle_context
	r.start_sequence()
	check(r.is_running and r.battle_context == finishing_context and light.crystal.visible, "An active discharge owns the Reader and rejects a second start")
	r.stop_sequence()
	check(not r.is_running, "Explicit cancellation makes the Reader available immediately")
	check(not light.bass.playing and not light.crystal.visible and not light.orb.visible, "Stopping mid-charge releases the light, crystal and bass immediately")
	await create_timer(2.7).timeout
	check(completions[0] == 0, "Cancelled discharge never completes a stale round")
	sound.sfx_enabled = was_enabled
	var bus := root.get_node("EventBus")
	# A fresh entrance can be cancelled independently of the previous charge.
	var before_entry := focus_records.size()
	bus.begin_battle(1)
	bus.begin_panel(0)
	r.start_sequence()
	var entry := r._crystal_tween
	check(entry and entry.is_valid() and not light.orb.visible and focus_records.size() == before_entry, "The new reading holds its first contact until the entity arrives")
	r.stop_sequence()
	await settle()
	check(entry and not entry.is_valid() and not light.orb.visible and not r.is_running and focus_records.size() == before_entry and completions[0] == 0, "Cancelling the entrance releases the reader without a note or a stale completion")
	# Hiding just the board releases the presentation while the round resolves.
	bus.begin_battle(1)
	bus.begin_panel(0)
	r.start_sequence()
	deadline = Time.get_ticks_msec() + 5000
	while not light.crystal.visible and Time.get_ticks_msec() < deadline:
		await process_frame
	check(light.crystal.visible and r.is_running, "The board is hidden during a live discharge")
	main.grid_container.hide()
	await settle()
	check(not r.is_running and completions[0] == 1 and main.game_manager.current_phase == GameEnums.GamePhase.RESOLUTION, "A hidden presenter releases its panel and resolves the round exactly once")
	main.grid_container.show()
	if main.victory_laser.playing:
		await main.victory_laser.finished
		await settle()
	check(main.game_manager._result_screen != null, "The result is ready before continuing to another reading")
	if main.game_manager._result_screen:
		main.game_manager._result_screen.continue_pressed.emit()
	await settle()
	main._on_view_panel_requested()
	main.game_manager.start_battle()
	deadline = Time.get_ticks_msec() + 5000
	while not light.crystal.visible and Time.get_ticks_msec() < deadline:
		await process_frame
	check(light.crystal.visible and r.is_running, "The scene teardown starts during an active crystal discharge")
	# Native mouse input route remains covered by unchanged mana_activation/ui suites.
	FileAccess.open(OS.get_user_data_dir().path_join("focus-cases.json"),FileAccess.WRITE).store_string(JSON.stringify(cases,"\t"))
	FileAccess.open(OS.get_user_data_dir().path_join("focus-fast-reader.json"),FileAccess.WRITE).store_string(JSON.stringify(focus_records,"\t"))
	var bass_voice: WeakRef = weakref(light.bass.get_stream_playback()) if light.bass.playing else null
	main.queue_free();await settle()
	check(bus.battle_context == null and completions[0] == 1, "Scene exit detaches the discarded battle without completing it")
	# The audio mixer releases the stopped bass playback on its own thread.
	var audio_deadline := Time.get_ticks_msec() + 1500
	while bass_voice and bass_voice.get_ref() and Time.get_ticks_msec() < audio_deadline:
		await process_frame
	check(not bass_voice or not bass_voice.get_ref(), "The mixer releases the crystal bass after teardown")
	print("RUNE READ FOCUS: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
