extends "res://tests/test_runes_v5.gd"

var reader: Reader

func fresh_board() -> void:
	if reader:
		reader.free()
	board()
	reader = Reader.new()
	root.add_child(reader)
	reader.grid_manager = grid
	reader.battle_context = battle
	battle.event_bus = root.get_node("EventBus")
	battle.event_bus.set_battle_references(battle, grid)
	battle.score_event.connect(reader._on_score_event)

func activate(cell: GridSlot) -> int:
	var before := reader.total_score
	reader._activate_rune(cell, cell.grid_position, before)
	return reader.total_score - before

func card_view(cell: GridSlot) -> Dictionary:
	var ctx := EffectContext.new(cell.rune, cell, battle)
	return NotebookContent.rune(cell.rune, TooltipBuilder.build_rune_effect_pages(cell.rune, ctx, true), "", ctx)

func test_empathy() -> void:
	for previous_count in range(3):
		fresh_board()
		if previous_count > 0:
			activate(card("queimadura", Vector2i.ZERO))
		if previous_count > 1:
			activate(card("ametista", Vector2i(3, 0)))
		var source := card("empatia", CENTER)
		var neighbor := grid.get_slot(CENTER + Vector2i.UP)
		neighbor.slot.apply_residue("mana_residue")
		var gained := activate(source)
		check(gained == [0, 200, 10][previous_count], "Empatia repeats the immediately preceding read with %d predecessors" % previous_count)
		check(not neighbor.slot.has_specific_residue("mana_residue"), "Empatia pays exactly one available residue even on the first read")

	fresh_board()
	activate(card("queimadura", Vector2i.ZERO))
	var free_rune := card("ametista", Vector2i(3, 0))
	free_rune.rune.next_activation_free = true
	activate(free_rune)
	var first := card("empatia", CENTER)
	var second := card("empatia", CENTER + Vector2i.RIGHT)
	grid.get_slot(CENTER + Vector2i.LEFT).slot.apply_residue("mana_residue")
	check(activate(first) == 10, "A free activation counts as the most recent rune")
	grid.get_slot(second.grid_position + Vector2i.UP).slot.apply_residue("mana_residue")
	grid.get_slot(second.grid_position + Vector2i.DOWN).slot.apply_residue("mana_residue")
	check(activate(second) == 10, "Copying Empatia replays its paid effect at the new slot and terminates")
	check(not grid.get_slot(second.grid_position + Vector2i.UP).slot.has_residue() and not grid.get_slot(second.grid_position + Vector2i.DOWN).slot.has_residue(), "Each link pays one residue beside the current copy")
	fresh_board()
	activate(card("queimadura", Vector2i.ZERO))
	var unpaid := card("empatia", CENTER)
	unpaid.slot.apply_modifier(load("res://resources/slot_modifiers/slot_refractor.tres"))
	check(activate(unpaid) == 0, "Refractor cannot copy the previous score without paying a residue")
	battle.reset_round_state()
	var empty_history := card("empatia", Vector2i(0,4))
	grid.get_slot(Vector2i(0,3)).slot.apply_residue("mana_residue")
	check(activate(empty_history) == 0, "A new round starts with no copy source")

func test_remaining_charges() -> void:
	for free in [false, true]:
		for available in [1, 3]:
			fresh_board()
			var ice := card("gelo", CENTER)
			ice.rune.permanent_buffs["activation_bonus"] = available - 1
			ice.rune.next_activation_free = free
			var remaining: int = available if free else available - 1
			var expected := remaining * 10
			check(card_view(ice).result.is_empty(), "Gelo omits projected score and permanent gains")
			check(ice.rune.current_activations == 0 and ice.rune.next_activation_free == free and not ice.rune.permanent_buffs.has("score_bonus"), "Opening the notebook never spends or grants anything")
			check(activate(ice) == 10 and ice.rune.permanent_buffs.get("score_bonus", 0) == expected, "Gelo counts charges after payment, including a free read")
			fresh_board()
			var stream := card("corrente", Vector2i(3,0))
			stream.rune.permanent_buffs["activation_bonus"] = available - 1
			stream.rune.next_activation_free = free
			var path: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(2,0), Vector2i(3,0)]
			battle.set_reader_path(path)
			battle.current_step_index = 3
			battle.set_meta("reader_pending_jump_index", 3)
			var jumps: Array[int] = []
			battle.reader_jump_request.connect(func(index: int): jumps.append(index))
			check(card_view(stream).result.is_empty(), "Corrente omits projected steps")
			activate(stream)
			check(int(battle.get_meta("reader_pending_jump_index")) == 3 - remaining, "Corrente requests one step per remaining charge")
			check(jumps == ([3 - remaining] if remaining else []), "Zero recuo schedules no extra visit to the current slot")
	fresh_board()
	var preserved := card("gelo", CENTER)
	preserved.slot.temp_preserves_charges = true
	check(card_view(preserved).result.is_empty(), "Preserving a charge does not add a prediction")
	activate(preserved)
	check(preserved.rune.current_activations == 0 and preserved.rune.permanent_buffs.get("score_bonus", 0) == 10, "Gelo's gain agrees with the refunded charge on a preserving slot")

func test_marks_and_items() -> void:
	fresh_board()
	var nymph := card("ninfa", CENTER)
	nymph.loose_souls = 1
	var soul_ctx := EffectContext.new(nymph.rune, nymph, battle)
	var soul_pages := TooltipBuilder.build_rune_effect_pages(nymph.rune, soul_ctx, true)
	check(soul_pages[1].enabled and soul_pages[1].condition_status.contains("Absorve a Alma") and nymph.loose_souls == 1 and not nymph.rune.alive, "Soul preview explains the imminent absorption without performing it")
	check(activate(nymph) == 1000 and nymph.loose_souls == 0 and nymph.rune.alive, "Ninfa's living score agrees with her preview over a loose Soul")
	fresh_board()
	var golem := card("golem", CENTER)
	golem.rune.alive = true
	var mark := grid.get_slot(CENTER + Vector2i.UP)
	mark.slot.apply_residue("mana_anomaly")
	activate(golem)
	check(mark.slot.has_specific_residue("mana_anomaly"), "A living isolated Golem preserves adjacent Anomalies")
	card("rocha", CENTER + Vector2i.LEFT)
	golem.rune.reset_state()
	activate(golem)
	check(not mark.slot.has_specific_residue("mana_anomaly") and golem.rune.permanent_buffs.get("score_bonus",0) == 100, "Golem spends the Anomaly inside a formation")
	fresh_board()
	var djinn := card("djinn", CENTER)
	djinn.rune.alive = true
	var neighbor := card("queimadura", CENTER + Vector2i.RIGHT)
	for cell in grid.grid:
		cell.slot.data.is_void = cell != djinn and cell != neighbor
	neighbor.slot.apply_residue("mana_residue")
	activate(djinn)
	check(djinn.rune != null and not neighbor.slot.has_specific_residue("mana_residue") and neighbor.rune.reads_this_round == 1 and neighbor.rune.current_activations == 0, "A blocked Djinn pays and activates beside its current slot")
	fresh_board()
	var occupied := card("ametista", CENTER)
	for balance in [5,1]:
		set_money(balance)
		occupied.slot.apply_residue("mana_anomaly")
		var result := grid.residue_processor.on_reader_visit(occupied, battle)
		check(battle.get_money() == (3 if balance == 5 else 1) and result.mana_delta == (-2 if balance == 5 else 0), "Anomaly reports only the mana actually deducted")
		check(not occupied.slot.has_specific_residue("mana_anomaly") and not result.should_destroy_rune and occupied.rune != null, "Occupied Anomaly is collected without destroying its rune")
	for cell in grid.grid:
		cell.slot.data.is_void = cell != occupied
	var void_relic: RelicData = load("res://resources/relics/relic_void.tres")
	var empty_stats := BattleRoundStatistics.build_from(battle, grid)
	check(empty_stats.empty_slots_count == 0 and void_relic.calculator.calculate_multiplier(empty_stats) == 1.0, "O Nada ignores every blocked cell and the occupied open cell")
	grid.grid[0].slot.data.is_void = false
	grid.grid[1].slot.data.is_void = false
	grid.grid[1].slot.apply_residue("mana_residue")
	empty_stats = BattleRoundStatistics.build_from(battle, grid)
	check(empty_stats.empty_slots_count == 2 and void_relic.calculator.get_activation_count(empty_stats) == 2 and is_equal_approx(void_relic.calculator.calculate_multiplier(empty_stats), 1.21), "O Nada counts only open slots without runes, including a marked slot")
	check(plain(NotebookContent.relic(void_relic).compact).contains("slot aberto e vazio"), "O Nada states the open-slot requirement")
	fresh_board()
	var charger := load("res://resources/slot_modifiers/slot_charger.tres") as SlotModifierData
	var anomalous := charger.duplicate() as SlotModifierData
	anomalous.id = "anomalous_" + charger.id
	anomalous.is_anomalous = true
	grid.get_slot(Vector2i.ZERO).slot.apply_modifier(charger)
	grid.get_slot(Vector2i.ONE).slot.apply_modifier(anomalous)
	check(BattleRoundStatistics.build_from(battle, grid).distinct_slot_types == 2, "O Engenheiro counts ordinary and anomalous versions separately")

func plain(text: String) -> String:
	return text.replace("\u00a0", " ")

func test_per_copy_inspection() -> void:
	fresh_board()
	var sand := card("areia", CENTER)
	var rune := sand.rune
	rune.permanent_buffs = {"score_bonus":150, "activation_bonus":2}
	rune.stat_modifiers.activation_bonus = 1
	rune.stat_modifiers.score_bonus = 20
	rune.history_by_level.append({"level":1, "points":10, "charges":1})
	sand.slot.apply_modifier(load("res://resources/slot_modifiers/slot_accumulator.tres"))
	sand.slot.set_meta("accumulator_score_bonus", 100)
	sand.slot.apply_residue("mana_residue")
	sand.slot.apply_residue("mana_anomaly")
	sand.loose_souls = 1
	sand.slot.petrify()
	var panel := card_view(sand)
	var bag := NotebookContent.rune(rune, [])
	var offer := NotebookContent.rune(rune, [], "3 Mana")
	check(panel.compact == bag.compact and panel.compact == offer.compact, "The same copy retains its rule and permanent gain everywhere")
	check(panel.compact.contains("Pontue 10 [color=#c04a04]+150[/color].") and panel.compact.contains("+10 pontos permanentes") and not panel.compact.contains("+20"), "The permanent gain annotates the base score only")
	check(panel.charge_base == rune.data.base_max_activations and panel.charge_gain == 2 and panel.charge_extra == 1, "Base, permanent and temporary charges are separate")
	check(panel.history.size() == 1 and panel.history[0].points == 10 and bag.history == panel.history, "History belongs to the same copy")
	check(panel.marks == ["permanent", "residue", "anomaly", "soul", "stone"] and bag.marks.is_empty() and panel.life_text == "Petrificado", "Only the fitted copy sees the current slot marks")
	check(panel.details.contains("+100 pontos") and panel.details.contains("Nesta runa") and not panel.compact.contains("Neste slot"), "Detailed annotations stay outside the rule")
	rune.set_max_activations_override(1)
	var limited := card_view(sand)
	check(limited.charge_base == 1 and limited.charge_gain == 0 and limited.charge_extra == 0, "A hard charge cap cannot display unavailable bonus charges")
	rune.clear_max_activations_override()
	var clean := NotebookContent.rune(RuneInstance.new(rune.data), [])
	check(clean.history.is_empty() and not clean.compact.contains("+150"), "Two copies of a rune do not share gains or history")
	for id in ["luz", "nuvem", "lago", "ninfa", "obsidiana", "supernova"]:
		fresh_board()
		var cell := card(id, CENTER)
		cell.rune.permanent_buffs.score_bonus = 50
		var compact := str(card_view(cell).compact)
		var gain := "[color=#c04a04]+50[/color]"
		var count := 2 if id == "nuvem" else (0 if id == "lago" else 1)
		check(compact.count(gain) == count and not compact.contains("{gain}"), "Annotate each point-bearing unit, never another reward, in " + id)
		if id == "luz":
			check(compact.contains("Pontue 0 " + gain + "."), "Luz distinguishes zero base from the growth already earned")
		if id == "ninfa":
			check(compact.contains("pontue 1.000 " + gain) and compact.contains("+1 carga"), "Ninfa preserves its condition and independent charge gain")

func test_catalog() -> void:
	fresh_board()
	var runes := RuneLibrary.get_all_runes().duplicate()
	var machine: RuneData = load("res://resources/generated_runes/rune_the_machine.tres")
	if not runes.has(machine): runes.append(machine)
	for data: RuneData in runes:
		var instance := RuneInstance.new(data)
		var pages := TooltipBuilder.build_rune_effect_pages(instance, null, false)
		var sheet := NotebookContent.rune(instance, pages)
		check(not sheet.compact.is_empty() and not sheet.details.is_empty() and str(sheet.meta).contains("Grau"), "The manuscript has a rule, catalog copy and grade for " + data.id)
		var copy := plain(sheet.compact + "\n" + sheet.details + "\n" + sheet.meta)
		check(not copy.contains("ativação") and not copy.contains("ativações") and not copy.contains("Recue o leitor") and not copy.contains("Calor gasto"), "Shared rune vocabulary for " + data.id)
		if data.id == "gelo":
			check(copy.contains("Ganhe +10 pontos permanentes por carga restante.") and copy.contains("Pontue 10."), "Ice distinguishes its score from the permanent gain")
		if data.id == "ninfa":
			check(not copy.contains("sem Mana") and copy.contains("pontue 1.000"), "Ninfa states the independent living score")
		if data.id == "humano":
			check(sheet.affinities.count("[img=") == 5, "Humano retains all five affinities in the compact view")
		if data.id == "luz":
			check(sheet.compact.contains("Pontue seus bônus.") and sheet.compact.contains("Enquanto Luz estiver no painel"), "Luz explains who gains points and when")
		var compact := plain(sheet.compact)
		var last := -2
		for page in pages:
			check(page.index > last, "Authored effects preserve their activation order for " + data.id)
			last = page.index
		if data.id in ["incendio", "oleo", "raio", "supernova"]:
			check(compact.contains("todo o Calor") and compact.contains("× Calor consumido") and not compact.contains("mínimo"), "Heat rules explain the consumed heat for " + data.id)
		if data.id == "labareda":
			check(compact.contains("Fogo") and compact.contains("4 lados") and compact.contains("Pontue 100 e gere 1 de"), "Labareda explains both neighbour rewards")
		if data.id == "raio":
			check(compact.contains("Pontue 50 por runa ativada simultaneamente"), "Raio names simultaneous activations")
		if data.id in ["lago", "mar"]:
			check(compact.contains("Pedra") and compact.contains("4 lados"), "The elemental requirement stays explicit for " + data.id)
	for file in DirAccess.get_files_at("res://resources/relics"):
		if not file.ends_with(".tres"): continue
		var data := load("res://resources/relics/" + file) as RelicData
		var sheet := NotebookContent.relic(data)
		check(sheet.meta == "Relíquia · " + sheet.rarity_text and not sheet.compact.contains("ao fim da rodada") and not sheet.details.contains("ao fim da leitura") and sheet.compact.contains("Pontos ×") and (sheet.details.contains("dão ×") or data.calculator is RelicCalcLargestFormationThreshold), "Concise relic header, factor and example match " + data.id)
	var creator := NotebookContent.relic(load("res://resources/relics/relic_creator.tres"))
	check(creator.details.contains("Duas runas criadas dão ×1,44"), "Creator illustrates two occurrences with its actual factor squared")
	for file in DirAccess.get_files_at("res://resources/slot_modifiers"):
		if not file.ends_with(".tres"): continue
		var data := load("res://resources/slot_modifiers/" + file) as SlotModifierData
		var ordinary := NotebookContent.modifier(data)
		var variant := data.duplicate() as SlotModifierData
		variant.is_anomalous = true
		variant.display_name = "Anômalo " + data.display_name
		var rebuilt := NotebookContent.modifier(variant)
		check(rebuilt.title == ordinary.title and ordinary.tag.is_empty() and rebuilt.tag == "Anômalo" and rebuilt.compact == ordinary.compact and rebuilt.details.contains("mesmo com o slot vazio") and rebuilt.details.contains("perde 2"), "Anomalous tag separates the modifier rule from its detailed deposit for " + data.id)
	for file in DirAccess.get_files_at("res://resources/slot_pieces"):
		if not file.ends_with(".tres"): continue
		var piece := load("res://resources/slot_pieces/" + file) as SlotPieceData
		var broken := piece.duplicate() as SlotPieceData
		broken.set_meta("can_receive_modifiers", false)
		var normal := NotebookContent.piece(piece)
		var faulty := NotebookContent.piece(broken)
		check(normal.details.contains("um slot aberto por um lado") and normal.details.contains("90°") and normal.compact == faulty.compact and faulty.tag == "Danificada" and faulty.details.contains("modificadores"), "Placement, rotation and modifier restriction for " + piece.id)
	for key in ["geada", "redemoinho", "pressao", "tempo"]:
		fresh_board()
		var subject := card(key, CENTER)
		var ctx := EffectContext.new(subject.rune, subject, battle)
		var pages := TooltipBuilder.build_rune_effect_pages(subject.rune, ctx, true)
		check(pages[0].shape_cells.is_empty() and pages[0].target == "Nenhuma runa ao alcance", "Empty slots do not look like rune targets for " + key)
	fresh_board()
	var lightning := card("raio", CENTER)
	battle.heat = 2
	var ctx := EffectContext.new(lightning.rune, lightning, battle)
	var ray := TooltipBuilder.build_rune_effect_pages(lightning.rune, ctx, true)[0]
	check(ray.caption == "por runa ativada" and ray.amount == "100" and battle.heat == 2, "Raio labels the heat-adjusted unit without predicting an unconditional total")

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(1)
		return
	EffectLogger.enabled = false
	test_empathy()
	test_remaining_charges()
	test_marks_and_items()
	test_per_copy_inspection()
	test_catalog()
	reader.free()
	grid.free()
	print("NOTEBOOK RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
