extends "res://tests/test_rune_interactions.gd"

const MACHINE := preload("res://scripts/effects/actions/action_become_machine.gd")
var marks: Node
var battle: BattleContext
var seen: Array[StringName] = []
var last_coord := {}

func _presented(kind: StringName, coord: Vector2i) -> void:
	seen.append(kind)
	last_coord[kind] = coord

func has_heat_listener(context: BattleContext) -> bool:
	for connection in context.heat_balance_changed.get_connections():
		var listener: Callable = connection["callable"]
		if listener.get_object() == marks:
			return true
	return false

func check_stroke(kind: StringName, source: GridSlot, target: GridSlot = null) -> void:
	var board := marks.get_parent()
	var stroke: Dictionary = {}
	for i in range(marks._strokes.size() - 1, -1, -1):
		if marks._strokes[i].kind == kind:
			stroke = marks._strokes[i]
			break
	check(not stroke.is_empty() and stroke.age == 0.0 and stroke.duration > 0.0 and marks.is_processing(), "A live stroke starts at age zero for " + str(kind))
	if stroke.is_empty():
		return
	check(stroke.p == board.center_at(source.grid_position), "The real source anchors " + str(kind))
	if target:
		check(stroke.end == board.center_at(target.grid_position) and last_coord.get(kind) == target.grid_position, "Mana lands on the actual target at " + str(target.grid_position))
	else:
		check(last_coord.get(kind) == source.grid_position, "Presentation identifies the acting socket for " + str(kind))

# Use the second row only after the charge, purifier and Machine scenarios.
# These actions finish synchronously, leaving live strokes for the stop test.
func exercise_resource_marks(ctx: EffectContext, bearer: RuneData) -> void:
	var source := battle.grid.get_slot(Vector2i.DOWN)
	var receiver := battle.grid.get_slot(Vector2i.ONE)
	var deposit := ActionApplyResidue.new()
	deposit.residue_id = "mana_residue"
	seen.clear()
	deposit.execute(ctx, [ctx.source_slot])
	check(seen.count(&"mana_deposit") == 1 and ctx.source_slot.slot.has_specific_residue("mana_residue"), "A deposit on the caster's own socket still has a cue")
	check_stroke(&"mana_deposit", ctx.source_slot, ctx.source_slot)
	ctx.source_slot.slot.clear_residue("mana_residue")
	battle.grid.slot_changed.emit(ctx.source_slot.grid_position)

	var living := RuneInstance.new(bearer)
	living.alive = true
	receiver.set_rune(living)
	battle.grid.slot_changed.emit(receiver.grid_position)
	seen.clear()
	ActionDestroyRune.new().execute(ctx, [receiver])
	check(receiver.is_empty() and not living.alive and receiver.loose_souls == 1 and seen.count(&"soul_release") == 1 and &"soul_take" not in seen, "Destroying a living rune releases exactly one loose soul")
	check_stroke(&"soul_release", receiver)
	seen.clear()
	receiver.set_rune(RuneInstance.new(bearer))
	battle.grid.slot_changed.emit(receiver.grid_position)
	receiver.rune.on_activate(battle, receiver)
	check(receiver.rune.alive and receiver.loose_souls == 0 and seen.count(&"soul_take") == 1 and &"soul_release" not in seen, "A new bearer absorbs that same soul once")
	check_stroke(&"soul_take", receiver)

	var initial_heat := battle.heat
	var initial_multiplier := battle.next_heat_multiplier
	var old_slot := battle.current_slot
	var old_rune := battle.current_rune
	battle.set_current_context(null, null)
	seen.clear()
	battle.heat += 1
	battle.consume_heat()
	check(&"heat_gain" not in seen and &"heat_spend" not in seen, "Heat changes without a current socket have no animation")
	source.set_rune(RuneInstance.new(preload("res://resources/runes/uncommon/rune_calor.tres")))
	battle.grid.slot_changed.emit(source.grid_position)
	battle.set_current_context(source, source.rune)
	seen.clear()
	battle.next_heat_multiplier += 1
	battle.next_heat_multiplier = initial_multiplier
	check(&"heat_gain" not in seen and &"heat_spend" not in seen, "Changing only the multiplier does not animate heat")
	source.rune.on_activate(battle, source)
	check(battle.heat > 0 and seen.count(&"heat_gain") == 1 and &"heat_spend" not in seen, "Aquecimento creates one heat accent at its own socket")
	check_stroke(&"heat_gain", source)
	battle.set_current_context(ctx.source_slot, ctx.source_rune)
	var spent := battle.consume_heat()
	check(spent > 0 and battle.heat == 0 and seen.count(&"heat_spend") == 1 and seen.count(&"heat_gain") == 1, "Spending the heat at a different socket gives one distinct accent")
	check_stroke(&"heat_spend", ctx.source_slot)
	battle.set_current_context(null, null)
	battle.heat = initial_heat
	battle.set_current_context(old_slot, old_rune)

func visit(slot: GridSlot) -> void:
	marks.visit(slot.grid_position)
	battle.grid.residue_processor.on_reader_visit(slot, battle)
	battle.grid.slot_changed.emit(slot.grid_position)

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(1)
		return
	EffectLogger.enabled = false
	main = load("res://scenes/main.tscn").instantiate()
	viewport = SubViewport.new()
	viewport.size = Vector2i(640, 360)
	var host := SubViewportContainer.new()
	host.size = Vector2(640, 360)
	root.size = Vector2i(640, 360)
	root.add_child(host)
	host.add_child(viewport)
	viewport.add_child(main)
	current_scene = host
	await settle()
	main._on_view_panel_requested()
	await settle()
	var reader: Reader = main.reader
	marks = main.get_node("UI/GameUI/PanelInscription").marks
	marks.presented.connect(_presented)
	for coord in main.grid_ui_slots:
		main.grid_manager.remove_rune(coord)
	main.grid_manager.place_rune(load("res://resources/runes/common/rune_labareda.tres"), Vector2i.ZERO)
	await settle()
	reader.reading_pace = null
	reader.step_delay = 10.0
	root.get_node("EventBus").begin_battle(1)
	reader.start_sequence()
	await settle()
	battle = reader.battle_context
	var here := battle.grid.get_slot(Vector2i.ZERO)
	var next := battle.grid.get_slot(Vector2i.RIGHT)
	var far := battle.grid.get_slot(Vector2i(2, 0))
	var ctx := EffectContext.new(here.rune, here, battle)
	var stats := root.get_node("Stats")
	set_money(6)
	# The fixture posts a real economy event. Start a separate pickup burst.
	var ready_at := Time.get_ticks_msec() + 110
	while Time.get_ticks_msec() < ready_at:
		await process_frame
	var audio := root.get_node("SoundManager")
	var previous_sfx: bool = audio.sfx_enabled
	audio.sfx_enabled = true
	var pouch_cues: Array[StringName] = []
	var capture_cue := func(id: StringName): pouch_cues.append(id)
	audio.cue_played.connect(capture_cue)
	var put := ActionApplyResidue.new()
	put.residue_id = "mana_residue"
	seen.clear()
	put.execute(ctx, [next])
	put.execute(ctx, [next])
	check(seen.count(&"mana_deposit") == 2 and seen.count(&"residue_set") == 1 and next.slot.mana_residue_count() == 2, "Two units share a single powder field")
	check_stroke(&"mana_deposit", here, next)
	visit(next)
	check(seen.count(&"mana_collect") == 1 and stats.get_money() == 8, "Pickup flies into the pouch only on actual credit")
	check(pouch_cues.count(&"mana_gain") == 1 and not pouch_cues.has(&"residue_take"), "One powder sound per real credit, without a second panel accent")
	var bag: Control = main.money_label
	var mouth: Vector2 = marks.to_local(bag.get_global_transform() * bag.intake_point())
	check(marks.flight.live.size() == 1, "One solid mote is presented for one pickup")
	var trail = marks.flight.live.front()
	check(trail.finish == mouth and trail.start == marks.get_parent().center_at(next.grid_position), "The actual cell and visible Mana surface anchor the trail")
	check(trail.point(0.5).y < trail.start.lerp(trail.finish, 0.5).y - 14.0 and trail.duration >= 0.49, "Pickup has a readable arcing trajectory even at fast reader speeds")
	paused = true
	var age: float = trail.age
	await settle()
	check(trail.age == age and bag._landing == 0, "Pausing freezes the Mana in flight")
	paused = false
	await settle()
	check(trail.age > age, "Resuming continues that same flight")
	# A concurrent purchase or credit can move the surface before the mote lands.
	var before_fill: float = trail.finish.y
	bag.set_balance(25)
	await settle()
	check(trail.finish.y < before_fill and trail.finish.y < 360, "The open pouch follows its visible fill level")
	bag.set_balance(stats.get_money())
	var deadline := Time.get_ticks_msec() + 3000
	while not marks.flight.live.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(marks.flight.live.is_empty() and not marks.flight.is_processing() and bag._landing > 0 and stats.get_money() == 8, "A pickup lands once without another credit")
	put.residue_id = "mana_anomaly"
	put.execute(ctx, [next])
	visit(next)
	check(seen.count(&"mana_debit") == 1 and stats.get_money() == 7, "Anomaly draws Mana from the pouch on payment")
	check(pouch_cues.count(&"anomaly_take") == 1 and not pouch_cues.has(&"mana_spent"), "Paid drain plays the anomaly exactly once instead of the purchase sound")
	var debit = marks.flight.live.back()
	check(debit.debit and debit.start == marks.to_local(bag.get_global_transform() * bag.intake_point()) and debit.finish == marks.get_parent().center_at(next.grid_position), "A paid anomaly goes from the pouch to the socket")
	set_money(0)
	pouch_cues.clear() # Exclude the balance setup from the unpaid visit.
	seen.clear()
	put.execute(ctx, [next])
	visit(next)
	check(marks.flight.live.size() == 1 and &"anomaly_unpaid" in seen and &"mana_debit" not in seen and &"anomaly_take" not in seen, "An empty pouch never plays a false debit")
	seen.clear()
	put.execute(ctx, [next])
	ActionTransformResidue.new().execute(ctx, [next])
	check(&"mark_convert" in seen and &"mana_debit" not in seen and next.slot.has_specific_residue("mana_residue"), "Transformation changes the residue without taking money")
	check(not pouch_cues.has(&"anomaly_take") and not pouch_cues.has(&"mana_spent"), "Unpaid and converted anomalies never play a debit")
	audio.cue_played.disconnect(capture_cue)
	audio.sfx_enabled = previous_sfx
	var initial := next.slot.data
	next.slot.data = load("res://resources/slot_data/slot_condenser.tres")
	seen.clear()
	var consume_residue: EffectAction = load("res://scripts/effects/actions/action_consume_residue.gd").new()
	consume_residue.execute(ctx, [next])
	check(&"mark_paid" in seen and &"mark_restore" in seen and &"mana_collect" not in seen and stats.get_money() == 0, "Rune payment and condenser restoration do not credit the purse")
	visit(next)
	check(seen.count(&"mark_restore") == 2 and stats.get_money() == 1, "The reader can collect a restored mark")
	next.slot.data = initial
	visit(next)
	seen.clear()
	var pay_marks: EffectAction = load("res://scripts/effects/actions/action_pay_marks.gd").new()
	pay_marks.execute(ctx, [here])
	check(&"mark_missing" in seen and &"mark_paid" not in seen, "A missing mark has no payment cue")
	var stored: Array[int] = []
	battle.heat_stored.connect(func(): stored.append(battle.next_heat_multiplier))
	battle.heat = 0
	ActionBankHeat.new().execute(ctx, [])
	battle.heat = 3
	ActionBankHeat.new().execute(ctx, [])
	check(stored == [3] and battle.heat == 0, "Banked Heat signals exactly once after the multiplier updates")
	seen.clear()
	ActionDuplicateSelf.new().execute(ctx, [next])
	ActionDuplicateSelf.new().execute(ctx, [next])
	check(seen.count(&"rune_duplicate") == 1 and &"rune_form" in seen and next.rune != here.rune, "Only an actual duplicate links two sockets")
	ActionFreeActivation.new().execute(ctx, [next])
	ActionFreeActivation.new().execute(ctx, [next])
	next.rune.on_activate(battle, next)
	check(seen.count(&"charge_reserved") == 1 and &"charge_free" in seen and next.rune.current_activations == 0, "A free read is distinct from reserving it")
	next.rune.paid_current_charge = true
	next.rune.current_activations = 1
	ActionRefundActivation.new().execute(ctx, [next])
	ActionRefundActivation.new().execute(ctx, [next])
	check(seen.count(&"charge_refund") == 1 and next.rune.current_activations == 0, "Only a paid charge can be refunded")
	ActionTransferActivations.new().execute(ctx, [here])
	check(&"charge_transfer" in seen and next.rune.current_activations == next.rune.get_max_activations(), "Draining charges draws from actual donors")
	var moved := next.rune
	ActionRotateRunes.new().execute(ctx, [next, far])
	check(far.rune == moved and seen.count(&"rune_rotate") == 1, "Rotation traces the occupied cell only")
	far.slot.data = load("res://resources/slot_data/slot_purifier.tres")
	seen.clear()
	put.execute(ctx, [far])
	visit(far)
	check(&"anomaly_purified" in seen and &"mana_debit" not in seen, "A purifier with a rune intercepts the anomaly")
	battle.grid.remove_rune(far.grid_position)
	battle.grid.place_rune(load("res://resources/runes/uncommon/rune_mudanca.tres"), far.grid_position)
	put.execute(ctx, [next])
	visit(next)
	check(&"anomaly_aura" in seen and &"mana_collect" in seen and &"mana_debit" not in seen, "Mudança converts a visited anomaly into income")
	seen.clear()
	ctx.previewing_read = true
	ctx.resolved(&"condition_miss")
	ctx.previewing_read = false
	check(seen.is_empty(), "Preview evaluation cannot play live effects")
	var requires := GameEffect.new()
	requires.requires_soul = true
	requires.execute(ctx)
	check(seen == [&"soul_missing"], "Soul gating signals only the unmet prerequisite")
	var bearer := here.rune.data.duplicate(true) as RuneData
	bearer.accepts_soul = true
	bearer.effects.clear()
	next.set_rune(RuneInstance.new(bearer))
	next.loose_souls = 1
	battle.grid.slot_changed.emit(next.grid_position)
	next.rune.on_activate(battle, next)
	check(&"soul_bind" in seen and &"soul_take" in seen and next.rune.alive, "A living rune binds the loose soul")
	seen.clear()
	MACHINE.new().execute(EffectContext.new(next.rune, next, battle), [])
	check(&"machine_awake" in seen and next.rune.data.id == "the_machine" and &"soul_release" not in seen, "The Machine consumes the bound soul without releasing it")
	await settle()
	exercise_resource_marks(ctx, bearer)
	reader.stop_sequence()
	seen.clear()
	battle.set_current_context(here, here.rune)
	battle.heat += 1
	check(not has_heat_listener(battle) and not seen.has(&"heat_gain") and marks._strokes.is_empty(), "A cancelled context cannot restart heat strokes")
	battle.clear_effects_tracking()
	ctx.resolved(&"charge_shift")
	check(seen.is_empty() and marks._strokes.is_empty() and not marks.is_processing(), "Stopping a reading clears trails and detaches the old context")
	check(marks.flight.live.is_empty() and not marks.flight.is_processing() and bag._landing == 0, "Cancellation removes motes and prevents late pouch reactions")
	# Exercise the fast, natural end with a residue as the only contact.
	for cell in battle.grid.grid:
		if not cell.is_empty():
			battle.grid.remove_rune(cell.grid_position)
		cell.slot.clear_residues()
	here.slot.apply_residue("mana_residue")
	seen.clear()
	reader.step_delay = 0.03
	var previous: int = stats.get_money()
	root.get_node("EventBus").begin_battle(1)
	reader.start_sequence()
	var final_context := reader.battle_context
	deadline = Time.get_ticks_msec() + 3000
	while reader.is_running and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not reader.is_running and marks.flight.live.size() == 1 and seen.count(&"mana_collect") == 1, "A final pickup continues after the reader finishes without extending its clock")
	check(final_context != null and not has_heat_listener(final_context) and marks._strokes.is_empty() and not marks.is_processing(), "Natural completion detaches heat feedback while the pickup is still flying")
	while not marks.flight.live.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(bag._landing > 0 and stats.get_money() == previous + 1, "A final pickup arrives even with no rune and no crystal tween")
	bag.set_guided(true)
	bag._hover(true)
	check(not bag.readout.visible, "The tooltip takes over the balance during guided hover")
	bag._hover(false)
	check(bag.readout.visible, "Leaving the tooltip restores the guided balance")
	bag.set_guided(false)
	host.queue_free()
	await settle()
	print("READING EVENTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
