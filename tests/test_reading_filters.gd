extends "res://tests/test_rune_interactions.gd"

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(2)
		return
	EffectLogger.enabled = false
	main = load("res://scenes/main.tscn").instantiate()
	viewport = SubViewport.new()
	viewport.size = Vector2i(640,360)
	var host := SubViewportContainer.new()
	host.size = Vector2(640,360)
	root.size = Vector2i(640,360)
	root.add_child(host)
	host.add_child(viewport)
	viewport.add_child(main)
	current_scene = host
	await settle()
	main._on_view_panel_requested()
	await settle()
	var fx = main.get_node("ReadingFilters")
	var reader: Reader = main.reader
	var grid: GridManager = main.grid_manager
	var a := Vector2i.ZERO
	var b := Vector2i.RIGHT
	for coord in main.grid_ui_slots:
		grid.remove_rune(coord)
	var fire: RuneData = load("res://resources/runes/common/rune_labareda.tres")
	grid.place_rune(fire, a)
	grid.place_rune(fire, b)
	await settle()
	for channel in fx.CHANNELS:
		check(fx.intensity(channel) == 0.0, "Opt-in channel starts off: " + str(channel))
	check(not fx.accent(&"lighting", 1., 0.4), "No stale event outside a reading")
	reader.reading_pace = null
	reader.step_delay = 1.4
	reader.start_sequence()
	await settle()
	check(not fx.visible and not fx.is_processing() and fx._surface == null and fx._runes == null and fx._context == null, "No screen pass, tracking or local painter when disabled")
	reader.stop_sequence()
	await settle()
	fx.score_pulse = 1.5
	fx.rune_pulse = -0.4
	check(fx.score_pulse == 1.0 and fx.rune_pulse == 0.0, "Both limits clamp on runtime assignment")
	check(fx.local_power(-20) == 0 and fx.local_power(0) == 0 and fx.local_power(10) < fx.local_power(80) and fx.local_power(800) == 1.0, "Only positive own gains scale up to the cap")
	fx.rune_pulse = 0.18
	reader.start_sequence()
	var ctx := reader.battle_context
	var sa := grid.get_slot(a)
	var sb := grid.get_slot(b)
	var ra := sa.rune
	var rb := sb.rune
	check(fx._runes.active_count() == 1 and not fx.visible and fx._surface == null, "Native activation only lights its rune without a screen pass")
	var score := reader.total_score
	fx._runes.clear()
	# Synthetic nested scopes on the UI side only, with the active board identities.
	fx._on_activation(sa, ra, 7)
	fx._on_score(60, ra)
	fx._on_activation(sb, rb, 7)
	fx._on_score(999, null)
	fx._on_score(-10, ra)
	fx._on_score(0, rb)
	fx._on_finish(sb, rb, 7)
	fx._on_finish(sa, ra, 7)
	check(fx._runes.active_count() == 2 and fx._scopes.is_empty() and fx._chord_size == 2, "A chord keeps both local pulses and one global contact")
	check(is_equal_approx(fx._runes._pulses[ra].power,fx.local_power(50)) and is_equal_approx(fx._runes._pulses[rb].power,fx.local_power(0)), "Signed nested score stays with its instance and ignores global credits")
	check(reader.total_score == score, "Presentation never credits the reader")
	fx.rune_pulse = 0.0
	fx.score_pulse = 0.0
	check(fx._runes.active_count() == 0 and not fx.is_processing(), "Zero clears surviving local pulses immediately")
	check(not fx.accent(&"other", 1., .3) and not fx.accent(&"lighting", 1., 0.), "Invalid envelopes are ignored")
	check(fx.accent(&"lighting", .75, .04) and fx.visible and fx._history == null, "A live event enables only the requested pass")
	await create_timer(.08).timeout
	check(not fx.visible and not fx.is_processing() and fx.lighting == 0.0, "Temporary envelope expires without editing the stored gain")
	fx.lighting = .21
	fx.ritual = .8
	check(fx.visible and fx._history != null and fx._surface.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Combined pass requests history without taking GUI input")
	fx.ritual = 0.0
	check(fx.lighting == .21 and fx._history == null, "Mix removes history while preserving independent lighting")
	main.get_node("ReadingTools/Pause").pause_for_reading(false)
	check(not fx.visible and paused, "Pause leaves reading tools unobscured")
	main.get_node("ReadingTools/Pause").resume_reading()
	check(fx.visible and not paused, "Resume restores configured pass")
	fx.stop_motion = .7
	fx.accent(&"fracture", .9, 2.)
	fx._on_activation(sa,ra,8)
	reader.stop_sequence()
	check(not fx.visible and fx._context == null and fx._history == null and not fx.is_processing() and fx._scopes.is_empty(), "Cancellation releases scopes and frame history")
	check(not ctx.score_event.is_connected(fx._on_score) and fx.intensity(&"fracture") == 0., "No stale context listeners or transient strength after a stop")
	fx.reset()
	fx.rune_pulse = .33
	reader.start_sequence()
	await settle()
	grid.remove_rune(a)
	grid.place_rune(fire,a)
	await settle()
	check(fx._runes.active_count() == 0, "A replacement does not inherit the pulse of a removed rune")
	fx.reset()
	check(fx._context == null and not fx.is_processing() and not fx.visible, "Runtime all-off bypass")
	reader.stop_sequence()
	await settle()
	print("READING FILTERS: %d checks, %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
