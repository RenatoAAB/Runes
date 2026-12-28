extends "res://tests/test_rune_interactions.gd"

var grid: GridManager
var battle: BattleContext
var scored := 0
const CENTER := Vector2i(2, 2)

func board() -> void:
	if grid:
		grid.free()
	grid = GridManager.new()
	root.add_child(grid)
	battle = BattleContext.new(grid)
	battle.score_event.connect(func(points: int, _source: RuneInstance): scored += points)
	scored = 0

func card(key: String, coord: Vector2i) -> GridSlot:
	for rarity in ["common", "uncommon", "rare", "epic", "legendary"]:
		var path := "res://resources/runes/%s/rune_%s.tres" % [rarity, key]
		if ResourceLoader.exists(path):
			var cell := grid.get_slot(coord)
			cell.set_rune(RuneInstance.new(load(path)))
			return cell
	assert(false, "Missing rune " + key)
	return null

func read_card(cell: GridSlot) -> void:
	battle.set_current_context(cell, cell.rune)
	cell.rune.on_activate(battle, cell)

func test_propagation() -> void:
	board()
	var flare := card("labareda", CENTER)
	card("raio", CENTER + Vector2i.RIGHT)
	card("calor", CENTER + Vector2i.DOWN)
	card("sopro", CENTER + Vector2i.UP)
	card("calor", CENTER + Vector2i.ONE)
	battle.heat = 7
	read_card(flare)
	check(scored == 200 and battle.heat == 9, "Labareda counts hybrid fire once, excludes air and diagonals, and banks heat")
	board()
	var root_bolt := card("raio", CENTER)
	card("raio", CENTER + Vector2i.RIGHT)
	card("raio", CENTER + Vector2i.DOWN)
	var shared := card("eletricidade", CENTER + Vector2i.ONE)
	var root_points := [0]
	battle.score_event.connect(func(points, source):
		if source == root_bolt.rune:
			root_points[0] += points)
	read_card(root_bolt)
	check(shared.rune.reads_this_round == 2 and root_points[0] == 150, "A shared target can activate twice but counts once per Raio")
	check(BattleRoundStatistics.build_from(battle, grid).simultaneous_runes_activated_count == 3, "A repeated instance only counts once for the relic")
	for heat in [0, 3]:
		board()
		var first := card("raio", CENTER)
		var second := card("raio", CENTER + Vector2i.RIGHT)
		var spark := card("eletricidade", second.grid_position + Vector2i.UP)
		card("calor", second.grid_position + Vector2i.DOWN)
		card("calor", second.grid_position + Vector2i.RIGHT)
		var spent := card("calor", CENTER + Vector2i.LEFT)
		spent.rune.current_activations = spent.rune.get_max_activations()
		battle.heat = heat
		read_card(first)
		check(scored == 200 * maxi(1, heat) + 150, "Each Raio scores its own successful subtree, excluding exhausted targets")
		var batch := second.rune.last_simultaneous_batch_id
		check(batch >= 0 and spark.rune.last_simultaneous_batch_id == batch and spark.rune.current_activations == 0 and spark.rune.reads_this_round == 1, "Nested Eletricidade shares the group and recovers its charge")
		check(BattleRoundStatistics.build_from(battle, grid).simultaneous_runes_activated_count == 4, "Relic counts the four triggered instances once")
		check(not battle.is_simultaneous_active() and first.rune.last_simultaneous_batch_id == -1, "The root read stays outside the triggered group")
		read_card(spark)
		check(spark.rune.last_simultaneous_batch_id == -1 and spark.rune.current_activations == 1, "Independent later reads do not inherit simultaneity")
		battle.reset_round_state()
		check(BattleRoundStatistics.build_from(battle, grid).simultaneous_runes_activated_count == 0, "Simultaneous membership resets with the round")

func test_connector_history() -> void:
	var connector := load("res://resources/slot_modifiers/slot_conector.tres")
	var inferno := load("res://resources/relics/relic_inferno.tres") as RelicData
	for recipients in range(-1, 4):
		board()
		var reader := Reader.new()
		reader.grid_manager = grid
		reader.battle_context = battle
		var cells: Array[GridSlot] = []
		for i in 4:
			var cell := card("explosao", Vector2i(i, 0))
			cells.append(cell)
			if recipients >= 0:
				check(cell.slot.apply_modifier(connector), "Install connector on Explosão")
				if i > recipients:
					if i == 3:
						cell.rune.is_disabled = true
					else:
						cell.rune.current_activations = cell.rune.get_max_activations()
		# Visit every cell, including targets already spent by the chain.
		for cell in cells:
			reader._activate_rune(cell, cell.grid_position, scored)
		reader.free()
		var expected: int = 4 if recipients < 0 else recipients + 1
		var label := "Connector recipients %d (negative means plain slots): " % recipients
		var stats := BattleRoundStatistics.build_from(battle, grid)
		check(scored == expected * 200 and battle.activation_history.size() == expected, label + "one history entry per scoring activation")
		check(stats.get_element_activations(GameEnums.Element.FIRE) == expected and battle.get_element_activation_count(GameEnums.Element.FIRE) == expected, label + "round and live fire counts agree")
		check(is_equal_approx(inferno.calculator.calculate_multiplier(stats), pow(1.05, expected)), label + "Inferno credits every Explosão")
		var grouped: bool = recipients >= 2
		var batch := cells[1].rune.last_simultaneous_batch_id
		check(stats.simultaneous_runes_activated_count == (recipients if grouped else 0), label + "only multiple eligible recipients form a group")
		check(not battle.is_simultaneous_active() and cells[0].rune.last_simultaneous_batch_id == -1, label + "source stays independent and group closes")
		for i in cells.size():
			var rune := cells[i].rune
			check(rune.reads_this_round == (1 if i < expected else 0), label + "eligible rune read once at index %d" % i)
			if grouped and i > 0 and i < expected:
				check(batch >= 0 and rune.last_simultaneous_batch_id == batch, label + "recipients share one batch")


func test_nested_modifiers() -> void:
	for modifier in ["conector", "resonator"]:
		board()
		var first := card("raio", CENTER)
		var second := card("raio", CENTER + Vector2i.RIGHT)
		var target := card("explosao" if modifier == "resonator" else "calor", CENTER + Vector2i.RIGHT * 2)
		var distant := card("eletricidade", Vector2i.ZERO)
		var resource := load("res://resources/slot_modifiers/slot_%s.tres" % modifier)
		target.slot.apply_modifier(resource)
		if modifier == "conector":
			distant.slot.apply_modifier(resource)
		var points := [0, 0, 0]
		battle.score_event.connect(func(amount: int, source: RuneInstance):
			if source == first.rune:
				points[0] += amount
			elif source == second.rune:
				points[1] += amount
			elif source == target.rune:
				points[2] += amount)
		read_card(first)
		var stats := BattleRoundStatistics.build_from(battle, grid)
		if modifier == "conector":
			check(points == [150, 100, 0], "Each Raio counts the remote connector target only in its own branch")
			check(distant.rune.reads_this_round == 1 and distant.rune.current_activations == 0, "Connected Eletricidade refunds a charge")
			check(stats.simultaneous_runes_activated_count == 3, "The relic counts each nested connector recipient once")
		else:
			check(points == [100, 50, 600], "Resonator triples only the nested target, leaving both Raio awards unchanged")
			check(stats.simultaneous_runes_activated_count == 2 and distant.rune.reads_this_round == 0, "Unconnected runes receive no simultaneous credit")
		check(not battle.is_simultaneous_active(), "No simultaneous state leaks after " + modifier)


func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(1)
		return
	capture = "--capture" in OS.get_cmdline_user_args()
	EffectLogger.enabled = false
	test_propagation()
	test_connector_history()
	test_nested_modifiers()
	board()
	var furnace := card("derretimento", CENTER)
	grid.get_slot(Vector2i.ZERO).slot.petrify()
	read_card(furnace)
	check(battle.heat == 2 and scored == 0, "Derretimento counts the whole panel including itself")
	var oil := card("oleo", Vector2i.ZERO)
	read_card(oil)
	var spark := card("eletricidade", Vector2i.RIGHT)
	read_card(spark)
	var blast := card("explosao", Vector2i.DOWN)
	read_card(blast)
	check(scored == 400 and blast.slot.is_petrified() and blast.rune != null and battle.heat == 4 and battle.next_heat_multiplier == 1, "Oil survives a zero-score activation and multiplies the next score once")
	var flame := card("incendio", Vector2i.ONE)
	read_card(flame)
	check(scored == 400 + 4 * 50 * 4 and battle.heat == 0, "Incendio multiplies its own score and counts diagonal fire")
	battle.heat = 9
	battle.next_heat_multiplier = 4
	battle.reset_round_state()
	check(battle.heat == 0 and battle.next_heat_multiplier == 1, "Round reset clears heat and pending oil")

	board()
	var birth := card("vacuo", CENTER)
	read_card(birth)
	check(birth.is_empty() and birth.loose_souls == 1, "Nascimento leaves its soul in its former slot")
	var golem := card("golem", CENTER)
	var rock := card("obsidiana", CENTER + Vector2i.RIGHT)
	for cell in [rock,grid.get_slot(CENTER + Vector2i.UP)]:
		cell.slot.apply_residue("mana_anomaly")
	read_card(golem)
	check(golem.rune.alive and golem.loose_souls == 0 and scored == 200 and golem.rune.permanent_buffs.get("score_bonus") == 200 and rock.rune.permanent_buffs.get("score_bonus") == 200, "First living Golem activation pays two anomalies and grows each rock")
	var shop := ShopManager.new()
	check(shop.sell_rune(golem.rune) == 0, "A soul-bound rune cannot be sold")
	shop.free()
	golem.remove_rune(true, battle)
	check(golem.loose_souls == 1, "Destruction returns a bound soul")
	var pleroma := card("pleroma", CENTER + Vector2i.DOWN)
	read_card(pleroma)
	check(pleroma.is_empty() and golem.loose_souls == 0 and grid.get_slot(Vector2i.ZERO).slot.has_specific_residue("mana_residue"), "Pleroma kills one soul, fills the board and sacrifices itself")

	board()
	var host := card("golem", CENTER)
	host.loose_souls = 2
	var absorptions: Array = []
	host.rune.soul_absorbed.connect(func(source: GridSlot):
		absorptions.append([source.grid_position, source.loose_souls, source.rune.alive]))
	host.rune.is_disabled = true
	read_card(host)
	check(absorptions.is_empty() and host.loose_souls == 2, "A blocked read leaves both souls waiting")
	host.rune.is_disabled = false
	read_card(host)
	check(absorptions == [[CENTER, 1, true]], "Absorption reports its own slot after spending one soul and binding the rune")
	host.rune.reset_state()
	read_card(host)
	check(absorptions.size() == 1 and host.loose_souls == 1, "Reading a living rune does not replay absorption or spend the spare soul")

	board()
	var life := card("vida", CENTER)
	var light := card("luz", Vector2i.ZERO)
	life.loose_souls = 1
	read_card(life)
	check(battle.heat == 1 and battle.runes_created_this_round == 1 and light.rune.permanent_buffs.get("score_bonus") == 100, "Vida grows Luz exactly once")
	var child := grid.get_slot(CENTER + Vector2i.UP)
	check(child.rune and not child.rune.alive, "The adjacent copy starts without a soul")
	var phoenix := card("fenix", CENTER + Vector2i.DOWN)
	phoenix.loose_souls = 1
	read_card(phoenix)
	var original_phoenix := phoenix.rune
	check(original_phoenix.alive and phoenix.loose_souls == 0, "Phoenix first binds exactly one waiting soul on activation")
	phoenix.remove_rune(true, battle)
	check(phoenix.rune != original_phoenix and phoenix.rune.alive and not original_phoenix.alive and phoenix.loose_souls == 0, "The reborn Phoenix inherits the same soul without depositing it or leaving it on the destroyed copy")
	var reborn_absorptions: Array = []
	phoenix.rune.soul_absorbed.connect(func(slot: GridSlot): reborn_absorptions.append(slot))
	phoenix.loose_souls = 1
	read_card(phoenix)
	check(phoenix.rune.alive and phoenix.rune.rebirths_this_round == 1 and battle.heat == 2 and reborn_absorptions.is_empty() and phoenix.loose_souls == 1, "Reborn Phoenix produces heat without a second absorption or spending an unrelated loose soul")
	phoenix.remove_rune(true, battle)
	check(phoenix.rune.alive and phoenix.rune.rebirths_this_round == 2 and phoenix.loose_souls == 1, "Repeated rebirth preserves exactly one bound soul and the separate loose soul")
	var unbound := card("fenix", CENTER + Vector2i.LEFT)
	unbound.loose_souls = 1
	unbound.remove_rune(true, battle)
	check(not unbound.rune.alive and unbound.loose_souls == 1, "An unbound Phoenix cannot take a waiting soul simply by being destroyed")
	read_card(unbound)
	check(unbound.rune.alive and unbound.loose_souls == 0, "An unbound reborn Phoenix can absorb normally when it later activates")

	board()
	var entropy := card("entropia", CENTER)
	var mark := grid.get_slot(CENTER + Vector2i.UP)
	var aura := card("mudanca", mark.grid_position + Vector2i.RIGHT)
	mark.slot.apply_residue("mana_anomaly")
	check(not aura.rune.can_activate() and mark.slot.has_specific_residue("mana_residue"), "Mudança is a continuous spatial passive")
	read_card(entropy)
	check(battle.heat == 0 and mark.slot.has_specific_residue("mana_anomaly"), "A single mark cannot pay both costs")
	mark.slot.apply_residue("mana_residue")
	entropy.rune.reset_state()
	read_card(entropy)
	check(battle.heat == 10 and not mark.slot.has_residue(), "Two physical marks pay Entropia atomically")
	aura.remove_rune()
	mark.slot.apply_residue("mana_anomaly")
	check(not mark.slot.has_specific_residue("mana_residue"), "Moving Mudança immediately ends its aura")

	board()
	var gravity := card("gravidade", CENTER)
	var victim := card("fenix", CENTER + Vector2i.UP)
	victim.rune.alive = true
	var first_phoenix := victim.rune
	var side := card("explosao", CENTER + Vector2i.RIGHT)
	battle.heat = 7
	read_card(gravity)
	check(battle.heat == 14 and victim.rune != first_phoenix and victim.rune.rebirths_this_round == 1 and victim.rune.alive and victim.loose_souls == 0 and side.rune != null, "Gravity doubles heat on a successful sacrifice and Phoenix keeps its bound soul")
	victim.remove_rune()
	gravity.rune.reset_state()
	read_card(gravity)
	check(battle.heat == 14 and side.rune != null, "An empty slot above Gravity cannot pay with a side neighbor")
	victim.slot.data.is_void = true
	var beyond := card("explosao", CENTER + Vector2i.UP * 2)
	gravity.rune.reset_state()
	read_card(gravity)
	check(battle.heat == 14 and beyond.rune != null, "Gravity cannot reach across a gap")
	board()
	gravity = card("gravidade", CENTER)
	victim = card("explosao", CENTER + Vector2i.UP)
	read_card(gravity)
	check(victim.is_empty() and battle.heat == 0, "Gravity sacrifices its target even when heat starts at zero")
	board()
	var order := card("ordem", CENTER)
	blast = card("explosao", Vector2i.ZERO)
	read_card(blast)
	var air := card("eletricidade", Vector2i(0, 1))
	var later := card("explosao", Vector2i(1, 1))
	var passive := card("mudanca", Vector2i.RIGHT)
	var disabled := card("explosao", Vector2i(2, 0))
	disabled.rune.is_disabled = true
	# The active reader can supply its path independently of rune insertion order.
	battle.set_reader_path([order.grid_position, passive.grid_position, Vector2i(4, 0),
		disabled.grid_position, air.grid_position, blast.grid_position, later.grid_position])
	var targets_seen: Array[RuneInstance] = []
	var batches: Array[int] = []
	battle.rune_activation_started.connect(func(_cell: GridSlot, target: RuneInstance, batch: int):
		if target != order.rune:
			targets_seen.append(target)
			batches.append(batch))
	battle.heat = 2
	read_card(order)
	check(targets_seen == [air.rune, blast.rune] and later.rune.reads_this_round == 0, "Ordem takes the first two eligible runes along the reader path")
	check(batches.size() == 2 and batches[0] >= 0 and batches[0] == batches[1] and not battle.is_simultaneous_active(), "Ordem resolves its picks in a single simultaneous batch")
	check(not blast.rune.can_activate() and blast.rune.reads_this_round == 2 and air.rune.current_activations == 0 and scored == 400 and battle.heat == 4, "Ordem preserves exhausted and charged targets and banks the heat they produce")
	targets_seen.clear()
	order.rune.reset_state()
	battle.heat = 20
	read_card(order)
	check(targets_seen == [air.rune, blast.rune, later.rune] and battle.heat == 6, "Excess heat is spent and eligible runes each fire once")
	targets_seen.clear()
	order.rune.reset_state()
	battle.heat = 0
	read_card(order)
	check(targets_seen.is_empty() and not battle.is_simultaneous_active(), "Zero heat triggers no targets")
	board()
	order = card("ordem", CENTER)
	card("erupcao", Vector2i.ZERO)
	var reborn_target := card("fenix", Vector2i.DOWN)
	var original_target := reborn_target.rune
	battle.heat = 2
	read_card(order)
	check(reborn_target.rune != original_target and reborn_target.rune.reads_this_round == 0 and scored == 400, "A reborn replacement does not inherit Ordem's pending activation")
	board()
	var bubble := card("borbulhar", CENTER)
	read_card(bubble)
	check(battle.heat == 3 and grid.get_slot(CENTER + Vector2i.DOWN).slot.has_specific_residue("mana_anomaly"), "Borbulhar prepares marks and heat")
	var lava := card("lava", CENTER + Vector2i.LEFT)
	read_card(lava)
	check(scored == 50 and lava.rune.permanent_buffs.get("score_bonus") == 30 and battle.heat == 0, "Lava scores before it buys permanent points")
	board()
	var warm := card("calor", CENTER)
	var plasma := card("plasma", CENTER + Vector2i.RIGHT)
	var flare := card("labareda", CENTER + Vector2i.UP)
	read_card(warm)
	check(battle.heat == 4, "Aquecimento counts its two adjacent fire runes")
	read_card(flare)
	check(scored == 100 and battle.heat == 5, "Labareda preserves four heat and adds one per orthogonal fire")
	battle.heat = 0
	scored = 0
	plasma.rune.stat_modifiers.activation_bonus = 3
	var neighbor := grid.get_slot(plasma.grid_position + Vector2i.DOWN)
	var diagonal := grid.get_slot(plasma.grid_position + Vector2i.ONE)
	diagonal.slot.apply_residue("mana_anomaly")
	neighbor.slot.apply_residue("mana_residue")
	read_card(plasma)
	check(plasma.slot.is_petrified() and scored == 0 and battle.heat == 0, "Plasma petrifies even without an adjacent anomaly and awards no score")
	neighbor.slot.apply_residue("mana_anomaly")
	read_card(plasma)
	check(battle.heat == 4 and not neighbor.slot.has_specific_residue("mana_anomaly") and neighbor.slot.has_specific_residue("mana_residue"), "One adjacent anomaly yields four heat and preserves the other mark")
	neighbor.slot.apply_residue("mana_anomaly")
	warm.slot.apply_residue("mana_anomaly")
	read_card(plasma)
	check(battle.heat == 12 and not neighbor.slot.has_specific_residue("mana_anomaly") and not warm.slot.has_specific_residue("mana_anomaly") and diagonal.slot.has_specific_residue("mana_anomaly"), "Plasma consumes both orthogonal anomalies but leaves the diagonal")
	read_card(plasma)
	check(battle.heat == 12 and scored == 0, "An empty repeat gives neither heat nor points")
	var obsidian := card("obsidiana", Vector2i.ZERO)
	grid.get_slot(Vector2i.RIGHT).slot.petrify()
	read_card(obsidian)
	check(obsidian.rune.permanent_buffs.score_bonus == 150, "Obsidiana counts its own slot, Plasma and the prepared slot")
	check(scored == 150 and battle.heat == 12, "Obsidiana scores its newly earned bonus without spending heat")
	read_card(obsidian)
	check(scored == 150 and obsidian.rune.permanent_buffs.score_bonus == 150, "An exhausted Obsidiana neither grows nor scores")
	obsidian.rune.reset_state()
	read_card(obsidian)
	check(scored == 150 + 300 and obsidian.rune.permanent_buffs.score_bonus == 300, "Obsidiana scores the accumulated bonus once on each reading")
	var before_nova := scored
	var nova := card("supernova", Vector2i(4,4))
	read_card(nova)
	check(scored - before_nova == 600 * 12 and nova.slot.is_petrified() and grid.get_slot(Vector2i(3,4)).slot.has_specific_residue("mana_anomaly"), "Supernova heats its own points then prepares the board")

	board()
	var bolt := card("raio", CENTER)
	spark = card("eletricidade", CENTER + Vector2i.LEFT)
	blast = card("explosao", CENTER + Vector2i.DOWN)
	battle.heat = 3
	read_card(bolt)
	check(scored == 200 + 3 * 100 and spark.rune.current_activations == 0 and battle.heat == 4, "Raio banks heat before its neighbors act and multiplies only its own score")
	board()
	var nymph := card("ninfa", CENTER)
	nymph.loose_souls = 1
	grid.get_slot(CENTER + Vector2i.LEFT).slot.apply_residue("mana_residue")
	read_card(nymph)
	read_card(nymph)
	check(nymph.rune.get_max_activations() == 2 and scored == 2000, "Ninfa needs residue for permanent charges, only life for points")
	var chaos := card("caos", CENTER + Vector2i.LEFT)
	chaos.slot.apply_residue("mana_residue")
	nymph.slot.apply_residue("mana_residue")
	grid.get_slot(Vector2i(1,1)).slot.apply_residue("mana_anomaly")
	read_card(chaos)
	check(int(nymph.rune.stat_modifiers.activation_bonus) + int(chaos.rune.stat_modifiers.activation_bonus) == 1 and battle.heat == 0, "Caos gives charges to half of the panel")
	board()
	var djinn := card("djinn", Vector2i.ZERO)
	var destination := grid.get_slot(CENTER)
	blast = card("explosao", CENTER + Vector2i.RIGHT)
	var exhausted := card("explosao", CENTER + Vector2i.LEFT)
	read_card(exhausted)
	check(not exhausted.rune.can_activate() and scored == 200, "The neighbor spent its last charge before Djinn reads")
	djinn.loose_souls = 1
	for cell in grid.grid:
		cell.slot.data.is_void = cell not in [destination, djinn, blast, exhausted]
	blast.slot.apply_residue("mana_residue")
	read_card(djinn)
	check(djinn.is_empty() and destination.rune and destination.rune.alive and destination.rune.current_activations == 0, "Djinn awakens and moves without spending a charge")
	check(blast.rune.reads_this_round == 1 and blast.rune.current_activations == 0, "Djinn preserves the charged neighbor's charge")
	check(exhausted.rune.reads_this_round == 2 and not exhausted.rune.can_activate() and scored == 600 and battle.heat == 6, "Djinn triggers an exhausted neighbor once without refilling it")
	check(not blast.slot.has_specific_residue("mana_residue"), "One residue pays for both neighbors at the destination")
	djinn.slot.data.is_void = true
	read_card(destination)
	check(blast.rune.reads_this_round == 1 and exhausted.rune.reads_this_round == 2 and scored == 600, "Without a new residue Djinn cannot repeat either neighbor")
	await check_new_epics()
	grid.free()
	check_chamber_scale()
	await check_game_panel()
	print("RUNES V5: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check_new_epics() -> void:
	board()
	var transform := card("instabilidade", CENTER)
	var model := card("vida", CENTER + Vector2i.UP)
	var output := grid.get_slot(CENTER + Vector2i.DOWN)
	var offering := grid.get_slot(CENTER + Vector2i.LEFT)
	check(model.rune.data.elements.size() == 4 and GameEnums.Element.SPIRIT not in model.rune.data.elements and model.rune.data.accepts_soul, "Vida has all four material elements and can still awaken")
	model.rune.alive = true
	model.rune.permanent_buffs.score_bonus = 70
	read_card(transform)
	check(output.is_empty(), "Transformation needs a loose soul")
	offering.loose_souls = 1
	var blocker := card("rocha", output.grid_position).rune
	transform.rune.reset_state()
	read_card(transform)
	check(offering.loose_souls == 1 and output.rune == blocker, "Blocked destination preserves the soul and occupant")
	output.remove_rune()
	transform.rune.reset_state()
	read_card(transform)
	check(output.rune and output.rune.data == model.rune.data and not output.rune.alive and output.rune.permanent_buffs.get("score_bonus") == 70 and offering.loose_souls == 0 and battle.runes_created_this_round == 1, "Transformation places one independent copy below and pays one soul")

	board()
	var human := card("humano", Vector2i.ZERO)
	var mortal := human.rune
	check(mortal.data.rarity == GameEnums.Rarity.LEGENDARY and mortal.data.elements.size() == 5, "Human has all five elements and legendary rarity")
	read_card(human)
	check(human.rune == mortal and battle.runes_created_this_round == 0, "Human stays inert without a soul")
	human.loose_souls = 2
	mortal.reset_state()
	read_card(human)
	var machine := human.rune
	check(machine != mortal and machine.data.id == "the_machine" and human.loose_souls == 1 and battle.runes_destroyed_this_round == 1 and battle.runes_created_this_round == 1, "Human sacrifices its own soul and becomes the portal at the same position")

	var reader := Reader.new()
	reader.grid_manager = grid
	reader.step_delay = 0.001
	root.add_child(reader)
	reader.event_bus = null
	reader.start_sequence()
	var portal_battle := reader.battle_context
	for frame in 600:
		if portal_battle.infinite_loops_detected:
			break
		await process_frame
	check(portal_battle.infinite_loops_detected == 1 and machine.reads_this_round == InfiniteLoopDetector.MIN_REPETITIONS and human.is_empty(), "The production reader confirms a first-slot portal as a one-rune infinite and resolves it")
	for frame in 1800:
		if not reader.is_running:
			break
		await process_frame
	check(not reader.is_running, "Reader finishes the panel after resolving the portal")
	reader.stop_sequence()
	reader.queue_free()
	await process_frame

func check_chamber_scale() -> void:
	var chamber = preload("res://scenes/heat_pressure.tscn").instantiate()
	root.add_child(chamber)
	# Twelve units are one ninth of the way from the first unit to capacity.
	for sample in [[1, 0.30], [12, 0.30 + 0.70 / 9], [99, 1.0 - 0.70 / 99], [100, 1.0], [125, 1.0], [0, 0.0]]:
		chamber.set_balance(sample[0], 1)
		chamber._process(2.0)
		check(chamber.heat == sample[0] and is_equal_approx(chamber.fill_level, sample[1]),
			"Heat chamber displays the balance and calibrated fill for %d units" % sample[0])
	chamber.free()

func check_game_panel() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	viewport = SubViewport.new()
	viewport.size = Vector2i(640, 360)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(main)
	current_scene = viewport
	await settle()
	main._on_view_panel_requested()
	await settle()
	var panels: PanelManager = main._panel_manager
	var first_reader: Reader = main.reader
	var chamber_view: Node2D = main.get_node("UI/GameUI/HeatPressure")
	var audio := root.get_node("SoundManager")
	var accents: Array[StringName] = []
	var listen := func(id: StringName): accents.append(id)
	audio.cue_played.connect(listen)
	await move_mouse(chamber_view.to_global(Vector2(16, 165)))
	await button(true)
	await button(false)
	check(main.reader == first_reader, "Clicking the lower heat chamber does not navigate away")
	check(panels.get_panel(0) == panels.get_active_panel() and panels.get_panel(1) == null, "The run contains only the playable board")
	for name in ["PreviousPanel", "NextPanel", "PanelLabel"]:
		check(main.get_node_or_null("UI/GameUI/" + name) == null, "Board navigation no longer has " + name)
	check(not main._shop_manager.has_method("unlock_new_panel"), "The shop cannot sell an additional board")
	grid = main.grid_manager
	for cell in grid.grid:
		cell.remove_rune()
	var birth := card("vacuo", Vector2i.ZERO)
	grid.slot_changed.emit(birth.grid_position)
	var generator := card("explosao", Vector2i.RIGHT)
	grid.slot_changed.emit(generator.grid_position)
	for entry in [["oleo", Vector2i(2, 0)], ["rocha", Vector2i.DOWN], ["explosao", Vector2i.ONE]]:
		var cell := card(entry[0], entry[1])
		grid.slot_changed.emit(cell.grid_position)
	var seen := {"heat": false, "soul": false, "banked": false, "paid": false, "refilled": false}
	var chamber = main.get_node("UI/GameUI/HeatPressure")
	var slot_ui: SlotUI = main.grid_ui_slots[birth.grid_position]
	main.reader.step_completed.connect(func(coord: Vector2i):
		if coord == generator.grid_position:
			seen.heat = chamber.is_visible_in_tree() and chamber.heat == 2
		elif coord == Vector2i(2, 0):
			seen.banked = chamber.heat == 0 and chamber.multiplier == 2 and not chamber.has_node("OilBonus")
		elif coord == Vector2i.DOWN:
			seen.paid = seen.banked and chamber.multiplier == 1
		elif coord == Vector2i.ONE:
			seen.refilled = chamber.heat == 2
		var marker := slot_ui.get_node_or_null("LooseSoul") as Sprite2D
		if marker and marker.is_visible_in_tree():
			seen.soul = true)
	var manager: GameManager = main.get_node("Managers/GameManager")
	await move_mouse(Vector2(549,129))
	await button(true)
	await button(false)
	check(manager.current_phase == GameEnums.GamePhase.BATTLE, "Clicking the activator starts the panel reader")
	for i in range(2400):
		if seen.heat and seen.soul:
			break
		await process_frame
	check(seen.heat and seen.soul, "Production Reader displays generated heat and the loose soul left by Nascimento")
	await snap("v5-heat-and-soul")
	for i in range(2400):
		if manager.current_phase != GameEnums.GamePhase.BATTLE:
			break
		await process_frame
	check(accents.has(&"heat_ignite") and accents.has(&"heat_release"), "Heat starts and spends in response to gameplay")
	check(accents.count(&"heat_bonus") == 1, "Banked heat accents the next positive score exactly once")
	audio.cue_played.disconnect(listen)
	check(seen.banked and seen.paid, "Oil banks its multiplier without a visible seal and clears it on the next score")
	check(seen.refilled and manager.current_phase == GameEnums.GamePhase.RESOLUTION and chamber.heat == 0 and chamber.multiplier == 1, "Round end clears the refilled chamber and any pending multiplier")
	main.queue_free()
	await settle()
	# Let the audio mixer release the elemental chord before the isolated process exits.
	await create_timer(0.4).timeout
