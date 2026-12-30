extends "res://tests/test_notebook_rules.gd"
## The rules closed in design/runes_set_6: sides, rewinds, permanent points,
## charges between rounds, relics and shop weights.

const UP := Vector2i.UP
const DOWN := Vector2i.DOWN
const LEFT := Vector2i.LEFT
const RIGHT := Vector2i.RIGHT

func fit(cell: GridSlot, modifier: String) -> GridSlot:
	cell.slot.apply_modifier(load("res://resources/slot_modifiers/slot_%s.tres" % modifier))
	return cell

func permanent(cell: GridSlot) -> int:
	return int(cell.rune.permanent_buffs.get("score_bonus", 0))

func extra(cell: GridSlot) -> int:
	return int(cell.rune.stat_modifiers.get("activation_bonus", 0))

func again(cell: GridSlot) -> int:
	cell.rune.current_activations = 0
	return activate(cell)

## A straight reading path along the first two rows.
func line() -> void:
	fresh_board()
	var path: Array[Vector2i] = []
	for i in 10:
		path.append(Vector2i(i % 5, i / 5))
	battle.set_reader_path(path)

## Activates the rune at a path index and returns where the reader goes next.
func rewind_from(index: int) -> int:
	var cell := grid.get_slot(battle.get_reader_coord(index))
	battle.current_step_index = index
	battle.set_meta("reader_pending_jump_index", index)
	again(cell)
	return int(battle.get_meta("reader_pending_jump_index"))

func test_refractor() -> void:
	for wide in [false, true]:
		fresh_board()
		var flare := card("labareda", CENTER)
		card("queimadura", CENTER + UP)
		card("queimadura", CENTER + Vector2i.ONE)
		if wide: fit(flare, "refractor")
		check(activate(flare) == (200 if wide else 100) and battle.heat == (2 if wide else 1), "Refractor lets Labareda count diagonal fire: %s" % wide)

		fresh_board()
		var lake := card("lago", CENTER)
		var rock := card("rocha", CENTER + UP)
		var corner := card("rocha", CENTER + Vector2i.ONE)
		if wide: fit(lake, "refractor")
		activate(lake)
		check(extra(rock) == (1 if wide else 0) and extra(corner) == (1 if wide else 0), "The condition and the targets widen together: %s" % wide)

		fresh_board()
		var nymph := card("ninfa", CENTER)
		grid.get_slot(CENTER + Vector2i.ONE).slot.apply_residue("mana_residue")
		if wide: fit(nymph, "refractor")
		activate(nymph)
		check(nymph.rune.get_max_activations() == (2 if wide else 1), "A cost can be paid on a diagonal: %s" % wide)

		fresh_board()
		var aura := card("mudanca", CENTER)
		if wide: fit(aura, "refractor")
		var mark := grid.get_slot(CENTER + Vector2i.ONE)
		mark.slot.apply_residue("mana_anomaly")
		check(mark.slot.has_specific_residue("mana_residue") == wide, "Mudança reaches its diagonals: %s" % wide)

	fresh_board()
	var gem := fit(card("esmeralda", CENTER), "refractor")
	card("rocha", CENTER + RIGHT)
	card("rocha", CENTER + Vector2i(-1, -1))
	check(activate(gem) == 20, "Formação Rochosa still joins by sides only")

func test_rewinds() -> void:
	line()
	var sand := card("areia", Vector2i(1, 0))
	var wind := card("vento", Vector2i(3, 0))
	sand.rune.current_activations = 1
	check(rewind_from(3) == 1 and permanent(sand) == 30, "Areia grows where the rewind lands, even exhausted")
	wind.rune.permanent_buffs.reader_return_bonus = 1
	check(rewind_from(3) == 0 and permanent(sand) == 60, "Areia grows when the rewind goes past it")
	wind.rune.permanent_buffs.reader_return_bonus = -1
	check(rewind_from(3) == 2 and permanent(sand) == 60, "A rewind that stops short leaves Areia alone")

	line()
	var clouds := [card("nuvem", Vector2i(3, 0)), card("nuvem", Vector2i(4, 0))]
	var target := card("rocha", Vector2i(0, 1))
	var before := card("rocha", Vector2i(2, 0))
	var gust := card("vento", Vector2i(1, 1))
	var beyond := card("rocha", Vector2i(2, 1))
	for cloud in clouds: activate(cloud)
	check(battle.pending_rewind_charges.size() == 2 and extra(target) == 0, "Clouds wait for a rewind")
	check(rewind_from(6) == 4, "The rewind keeps its own length")
	check(extra(target) == 2 and extra(clouds[1]) == 2 and extra(clouds[0]) == 0 and extra(before) == 0 and extra(gust) == 0 and extra(beyond) == 0, "Two clouds add up on every rune the rewind passes, landing included")
	rewind_from(6)
	check(extra(target) == 2 and battle.pending_rewind_charges.is_empty(), "A cloud is spent on a single rewind")
	activate(clouds[0])
	battle.reset_round_state()
	check(battle.pending_rewind_charges.is_empty(), "An unused cloud ends with the round")

	line()
	sand = card("areia", Vector2i(3, 0))
	card("sopro", Vector2i(4, 0))
	check(rewind_from(4) == 3 and permanent(sand) == 30, "Sopro first rewinds one slot")
	check(rewind_from(4) == 1 and permanent(sand) == 60, "Later reads are one rewind of three slots")

	line()
	card("brisa", Vector2i(1, 0))
	card("rocha", Vector2i(2, 0))
	card("vendaval", Vector2i(4, 0))
	check(rewind_from(4) == 4, "Vendaval needs two neighbors of Ar")
	card("vento", Vector2i(3, 0))
	card("brisa", Vector2i(4, 1))
	check(rewind_from(4) == 3, "Vendaval jumps to the nearest previous Ar")

func test_stone() -> void:
	fresh_board()
	var ruby := card("rubi", CENTER)
	var crystal := card("rocha", CENTER + RIGHT)
	var plain_rock := card("rocha", CENTER + LEFT)
	var apart := card("rocha", Vector2i.ZERO)
	for cell in [crystal, apart]: cell.slot.petrify()
	check(activate(ruby) == 10 and permanent(crystal) == 50 and permanent(plain_rock) == 0 and permanent(apart) == 0 and permanent(ruby) == 0, "Rubi feeds only crystallized runes of its formation")
	ruby.slot.petrify()
	again(ruby)
	check(permanent(ruby) == 50 and permanent(crystal) == 100, "A crystallized Rubi feeds itself too")

	fresh_board()
	var spike := card("estalactite", CENTER)
	var above := card("vento", CENTER + UP)
	check(activate(spike) == 10 and permanent(above) == 30 and permanent(spike) == 0, "Estalactite feeds the rune above, whatever its element")

	fresh_board()
	var diamond := card("diamante", CENTER)
	for side in [UP, DOWN, LEFT]: card("rocha", CENTER + side)
	activate(diamond)
	check(permanent(diamond) == 0 and diamond.slot.is_petrified(), "Three Pedras crystallize Diamante without growth")
	card("rocha", CENTER + RIGHT)
	again(diamond)
	check(permanent(diamond) == 100, "Pedra on the four sides grows Diamante")

	fresh_board()
	var golem := card("golem", CENTER)
	var friend := card("rocha", CENTER + RIGHT)
	golem.rune.permanent_buffs.score_bonus = 5
	friend.rune.permanent_buffs.score_bonus = 40
	card("rocha", Vector2i.ZERO).rune.permanent_buffs.score_bonus = 1000
	check(activate(golem) == 205, "Golem without Alma scores only itself")
	golem.rune.alive = true
	check(again(golem) == 205 + 40, "Living Golem adds only the others in its own formation")
	fit(golem, "stabilizer")
	check(again(golem) == 2 * (205 + 40), "Golem's slot multiplies both parts once")

func test_fire_and_heat() -> void:
	fresh_board()
	var blaze := card("incendio", CENTER)
	card("raio", CENTER + UP)
	card("vento", CENTER + LEFT)
	card("rocha", CENTER + RIGHT)
	card("queimadura", CENTER + Vector2i.ONE)
	battle.heat = 3
	check(activate(blaze) == 2 * 100 * 3 and battle.heat == 0, "Incêndio counts a hybrid once and ignores diagonals")
	check(again(blaze) == 200, "Without Calor the points are not multiplied")

	fresh_board()
	var eruption := card("erupcao", CENTER)
	var victim := card("rocha", CENTER + DOWN)
	check(activate(eruption) == 400 and battle.heat == 4 and victim.is_empty() and grid.get_slot(CENTER + UP).slot.has_specific_residue("mana_anomaly"), "Erupção destroys below, scores, marks above and heats")

	fresh_board()
	var order := card("ordem", CENTER)
	var behind := card("rocha", CENTER + LEFT)
	var ahead := card("rocha", CENTER + RIGHT)
	ahead.rune.current_activations = 1
	battle.heat = 5
	activate(order)
	check(ahead.rune.reads_this_round == 1 and behind.rune.reads_this_round == 0 and battle.heat == 0, "Ordem only looks forward, fires exhausted runes and spends all Calor")
	ahead.remove_rune()
	battle.heat = 2
	again(order)
	check(battle.heat == 0 and behind.rune.reads_this_round == 0, "Ordem never wraps back to the start")

func test_groups() -> void:
	fresh_board()
	var storm := card("furacao", CENTER)
	var corner := card("rocha", CENTER + Vector2i.ONE)
	var other_corner := card("rocha", CENTER - Vector2i.ONE)
	var side := card("rocha", CENTER + UP)
	activate(storm)
	check(corner.rune.reads_this_round == 1 and other_corner.rune.reads_this_round == 1 and side.rune.reads_this_round == 0, "Furacão reaches the four diagonals only")
	check(corner.rune.last_simultaneous_batch_id >= 0 and corner.rune.last_simultaneous_batch_id == other_corner.rune.last_simultaneous_batch_id, "The diagonals fire together")

	fresh_board()
	var frost := card("geada", CENTER)
	var ready := card("rocha", CENTER + UP)
	var spent := card("rocha", CENTER + DOWN)
	var still := card("rocha", CENTER + DOWN * 2)
	var passive := card("mudanca", CENTER + UP * 2)
	spent.rune.current_activations = 1
	still.rune.is_disabled = true
	activate(frost)
	check(ready.rune.reads_this_round == 1 and extra(ready) == 0 and extra(spent) == 1 and extra(still) == 1 and extra(passive) == 0, "Geada gives a charge to whoever did not activate")

	fresh_board()
	var sea := card("mar", CENTER)
	card("rocha", CENTER + UP)
	card("rocha", CENTER + DOWN)
	var far := card("vento", CENTER + Vector2i.ONE)
	card("chuva", CENTER + LEFT)
	activate(sea)
	check(extra(far) == 0, "Pedras no longer open Mar")
	card("chuva", CENTER + RIGHT)
	again(sea)
	check(extra(far) == 1 and extra(sea) == 0, "Two Águas beside Mar charge the whole surround")

	fresh_board()
	var stall := card("estagnacao", CENTER)
	var next := card("rocha", CENTER + RIGHT)
	activate(stall)
	check(activate(next) == 0 and not next.rune.can_activate() and next.rune.permanent_buffs.activation_bonus == 1, "Estagnação stops the next rune and gives it a permanent charge")
	var ctx := EffectContext.new(next.rune, next, battle)
	check(plain(NotebookContent.rune(next.rune, TooltipBuilder.build_rune_effect_pages(next.rune, ctx, true), "", ctx).details).contains("Não ativa nesta rodada."), "The card says why the rune is still")
	next.rune.reset_state()
	check(next.rune.can_activate() and next.rune.get_max_activations() == 2, "The stopped rune returns next round with both charges")

func test_chaos() -> void:
	fresh_board()
	battle.event_bus.is_battle_active = true
	var chaos := card("caos", CENTER)
	activate(chaos)
	check(battle.runes_destroyed_this_round == 0 and battle.runes_created_this_round == 0, "Caos alone does nothing")
	var names := {}
	var before := {}
	for entry in [["rocha", UP], ["vento", LEFT], ["golem", RIGHT], ["fenix", DOWN]]:
		var cell := card(entry[0], CENTER + entry[1])
		cell.rune.current_activations = 1
		cell.rune.permanent_buffs.score_bonus = 10
		cell.rune.stat_modifiers.activation_bonus = 4
		before[cell.rune] = true
		names[entry[0]] = 1
	grid.get_slot(CENTER + RIGHT).rune.alive = true
	var diagonal := card("rocha", CENTER + Vector2i.ONE)
	var kept := diagonal.rune
	var light := card("luz", Vector2i.ZERO)
	again(chaos)
	var found := {}
	for side in [UP, LEFT, RIGHT, DOWN]:
		var rune := grid.get_slot(CENTER + side).rune
		found[rune.data.id] = 1
		check(not before.has(rune) and rune.can_activate() and extra(grid.get_slot(CENTER + side)) == 0 and rune.permanent_buffs.score_bonus == (110 if rune.data.id == "fenix" else 10), "A recreated rune is fresh and keeps its permanent points: " + rune.data.id)
	check(found == names and diagonal.rune == kept, "The same four runes come back on the four sides")
	check(grid.get_slot(CENTER + RIGHT).loose_souls == 1, "The Alma stays where its rune fell")
	check(battle.runes_destroyed_this_round == 4 and permanent(light) == 100 * battle.runes_created_this_round, "Luz sees every creation once (%d destroyed, %d created, %d points)" % [battle.runes_destroyed_this_round, battle.runes_created_this_round, permanent(light)])
	var orders := {}
	for trial in 40:
		again(chaos)
		var row := ""
		for side in [UP, LEFT, RIGHT, DOWN]: row += grid.get_slot(CENTER + side).rune.data.id + " "
		orders[row] = true
	check(orders.size() > 5, "The order really changes")
	battle.event_bus.is_battle_active = false

func test_spirits() -> void:
	fresh_board()
	var djinn := card("djinn", Vector2i(1, 0))
	card("rocha", Vector2i(2, 0))
	activate(djinn)
	check(djinn.is_empty() and grid.get_slot(Vector2i(3, 0)).rune.data.id == "djinn", "Djinn takes the next empty slot in reading order")
	check(grid.get_slot(Vector2i(2, 0)).rune.reads_this_round == 0, "Without Alma it activates nothing")

	fresh_board()
	var life := card("vida", CENTER)
	life.loose_souls = 1
	activate(life)
	check(battle.heat == 2 and grid.get_slot(CENTER + UP).rune != null, "Vida heats twice and copies itself")

	var spark: RuneData = load("res://resources/runes/rare/rune_eletricidade.tres") if ResourceLoader.exists("res://resources/runes/rare/rune_eletricidade.tres") else load("res://resources/runes/uncommon/rune_eletricidade.tres")
	check(spark.rarity == GameEnums.Rarity.UNCOMMON and RuneLibrary.get_all_runes().has(spark), "Eletricidade is an uncommon offer")

func test_modifiers() -> void:
	fresh_board()
	var cell := fit(card("obsidiana", CENTER), "accumulator")
	check(activate(cell) == 50 + 50 + 50, "Points earned here count twice from the same reading on")
	check(cell.slot.equipment.stored_score == 50 and permanent(cell) == 50, "The slot copies the gain and the rune keeps it")
	check(int(cell.rune.stat_modifiers.get("score_bonus", 0)) == 0, "The slot's share leaves with the reading")
	var newcomer := card("vento", CENTER)
	check(cell.slot.equipment.stored_score == 50 and permanent(newcomer) == 0, "The memory stays when the rune changes")
	newcomer = card("queimadura", CENTER)
	check(activate(newcomer) == 250 and permanent(newcomer) == 0, "Any rune here has the stored points")
	var gifted := card("rocha", CENTER)
	activate(card("estalactite", CENTER + DOWN))
	check(cell.slot.equipment.stored_score == 80 and permanent(gifted) == 30, "A gift from another rune is stored as well")

	fresh_board()
	cell = fit(card("oleo", CENTER), "charger")
	activate(cell)
	cell.on_round_end(battle)
	check(cell.slot.equipment.stored_charges == 1, "One of two charges is left")
	cell.rune.reset_state()
	cell.on_round_start(battle)
	check(cell.rune.get_max_activations() == 3, "It returns on top of the full charges")
	for i in 3: activate(cell)
	cell.on_round_end(battle)
	check(cell.slot.equipment.stored_charges == 0, "Spent charges do not come back")
	cell.slot.equipment.stored_charges = 2
	cell.remove_rune()
	cell.on_round_start(battle)
	cell.on_round_end(battle)
	card("rocha", CENTER)
	cell.on_round_start(battle)
	check(cell.rune.get_max_activations() == 3, "An empty Charger waits for the next rune")

	fresh_board()
	cell = fit(card("rocha", CENTER), "transmuter")
	activate(card("vento", Vector2i.ZERO))
	activate(cell)
	check(cell.rune.get_elements().size() == 1, "The last activated rune no longer matters")
	card("vento", CENTER + LEFT)
	again(cell)
	check(GameEnums.Element.AIR in cell.rune.get_elements(), "The previous slot gives its element")

func factor(id: String, stats: BattleRoundStatistics) -> float:
	return (load("res://resources/relics/relic_%s.tres" % id) as RelicData).calculator.calculate_multiplier(stats)

func test_relics() -> void:
	fresh_board()
	var money: int = battle.get_money()
	for feeds in [false, true]:
		battle.mana_feeds_relic = feeds
		battle.mana_collected = 0
		var pile := grid.get_slot(Vector2i.ZERO)
		pile.slot.apply_residue("mana_residue")
		grid.residue_processor.on_reader_visit(pile, battle)
		check(battle.mana_collected == 1 and battle.get_money() == money + 1, "Mana %s" % ("goes to O Alquimista instead of the bag" if feeds else "pays as usual"))
	var stats := BattleRoundStatistics.build_from(battle, grid)
	check(is_equal_approx(factor("alchemist", stats), 1.1), "O Alquimista multiplies per Mana")

	fresh_board()
	var core := card("vento", CENTER)
	for side in [UP, DOWN, LEFT]: card("rocha", CENTER + side)
	stats = BattleRoundStatistics.build_from(battle, grid)
	check(stats.walled_runes_count == 0, "Three Pedras do not wall a rune")
	card("rocha", CENTER + RIGHT)
	card("golem", Vector2i.ZERO).rune.alive = true
	grid.get_slot(Vector2i(4, 4)).slot.petrify()
	grid.get_slot(Vector2i(4, 0)).slot.apply_residue("mana_residue")
	core.add_state("burning", 2, 7)
	stats = BattleRoundStatistics.build_from(battle, grid)
	check(stats.walled_runes_count == 1 and is_equal_approx(factor("bulwark", stats), 1.3), "O Baluarte counts a rune of another element between four Pedras")
	check(stats.living_runes_count == 1 and is_equal_approx(factor("child", stats), 1.5), "A Criança counts living runes")
	check(stats.slots_with_residue == 2, "O Palhaço ignores other states")
	card("gelo", CENTER)
	check(BattleRoundStatistics.build_from(battle, grid).walled_runes_count == 0, "A hybrid with Pedra is not walled")

func test_shop_and_loops() -> void:
	var shop := ShopManager.new()
	var expected := {1: [200.0, 100.0, 45.0, 8.0, 0.5], 7: [200.0, 112.0, 60.0, 12.0, 2.0], 40: [200.0, 120.0, 70.0, 12.0, 2.5]}
	for level: int in expected:
		for rarity in 5:
			check(is_equal_approx(shop._get_scaled_weight(rarity, level), expected[level][rarity]), "Offer weight of rarity %d at level %d" % [rarity, level])
	shop.free()
	var detector := InfiniteLoopDetector.new()
	var random := RandomNumberGenerator.new()
	random.seed = 6
	var confirmed := 0
	for i in 999:
		detector.record_activation(StringName("r%d" % random.randi_range(0, 9)), Vector2i(random.randi_range(0, 4), 0), 1)
		if not detector._check_runaway().is_empty(): confirmed += 1
	check(confirmed == 0, "A long reading is not a loop yet")
	detector.record_activation(&"caos", Vector2i.ZERO, 1)
	var loop := detector.check_for_loop()
	check(not loop.is_empty() and loop.cycle_slots.size() == 25, "A shuffled cycle still ends at the safety limit")

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(1)
		return
	EffectLogger.enabled = false
	test_refractor()
	test_rewinds()
	test_stone()
	test_fire_and_heat()
	test_groups()
	test_chaos()
	test_spirits()
	test_modifiers()
	test_relics()
	test_shop_and_loops()
	reader.free()
	grid.free()
	print("RUNES V6: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
