extends "res://tests/test_rune_interactions.gd"

var stats
var bus
var gm: GameManager
var market: ShopManager
var grid: GridManager
var bag: InventoryManager
var stocks := []
var rock: RuneData


func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(1)
		return
	EffectLogger.enabled = false
	viewport = SubViewport.new()
	viewport.size = Vector2i(640, 360)
	root.add_child(viewport)
	viewport.notify_mouse_entered()
	main = load("res://scenes/main.tscn").instantiate()
	viewport.add_child(main)
	current_scene = viewport
	await settle()
	stats = root.get_node("Stats")
	bus = root.get_node("EventBus")
	gm = main.game_manager
	market = main.get_shop_manager()
	grid = main.grid_manager
	bag = main.inventory_manager
	market.shop_stocked.connect(func(offers): stocks.append([market.current_level, offers.size()]))
	rock = load("res://resources/runes/common/rune_rocha.tres")
	await check_bag_and_shop()
	check_grid()
	await check_rounds()
	print("ARCHITECTURE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check_bag_and_shop() -> void:
	main._on_view_panel_requested()
	await settle()
	var old := bag.get_rune_at(0)
	var previous_count: int = stats.run.runes_acquired.size()
	await grab(main.inventory_ui_slots[0].rune_ui)
	await move_mouse(center(main.inventory_ui_slots[7]), true)
	await button(false)
	check(bag.get_rune_at(7) == old and stats.run.runes_acquired.size() == previous_count, "Moving within bag preserves acquisition count")
	main._on_enter_shop_pressed()
	await settle()
	var shop: ShopUI = main.shop_ui
	set_money(0)
	market.available_runes.assign([rock, rock, rock])
	shop._refresh_rune_shop()
	await settle()
	var offer: SlotUI = shop.purchasable_runes_container.get_child(0)
	await move_mouse(center(offer))
	await button(true)
	await move_mouse(pointer + Vector2(16, 0), true)
	check(not viewport.gui_is_dragging(), "Unaffordable offer cannot start a drag")
	var water := center(shop.sell_area) + Vector2(0, 21)
	await move_mouse(water, true)
	await button(false)
	check(stats.get_money() == 0 and market.available_runes.size() == 3 and offer.rune_ui != null, "Shop retains ownership at fountain")
	var payload := {"rune_instance": RuneInstance.new(rock)}
	var p := shop.sell_area.size * 0.5 + Vector2(0, 21)
	var balance: int = stats.get_money()
	check(not shop.sell_area._can_drop_data(p, payload), "Absent copy has no sale preview")
	shop.sell_area._drop_data(p, payload)
	shop.sell_area._drop_data(p, payload)
	check(stats.get_money() == balance, "Unowned rune cannot be sold")
	var sale := {"rune_instance": old}
	shop.sell_area._drop_data(p, sale)
	var credited: int = stats.get_money()
	shop.sell_area._drop_data(p, sale)
	check(credited > balance and stats.get_money() == credited and not bag.has_rune(old), "Owned rune credited exactly once")
	set_money(100)
	for i in bag.max_slots - bag.get_rune_count():
		bag.add_rune(RuneInstance.new(rock))
	var void_data: RelicData = load("res://resources/relics/relic_void.tres")
	market.available_relics.assign([void_data])
	shop._refresh_relic_shop()
	await settle()
	var altar: SlotUI = shop.purchasable_relics_container.get_child(0)
	await click_control(altar)
	var extra: ExtraInventoryManager = main._extra_inventory
	check(stats.get_money() == 100 and extra.relics.is_empty() and market.available_relics.size() == 1, "Full bag rejects purchase before debit")
	bag.remove_rune(bag.get_rune_at(0))
	await settle()
	await click_control(altar)
	await settle()
	check(extra.relics.size() == 1 and relic_inventory_slot(extra.relics[0]) != null and main.is_inventory_full(), "Last shared position holds a visible relic")
	bag.clear_all()
	extra.clear_all()
	main._on_view_panel_requested()
	await settle()
	var active: PanelInstance = main._panel_manager.get_active_panel()
	for i in 2:
		var item := RelicInstance.new(void_data)
		extra.add_relic(item)
		await settle()
		var origin := relic_inventory_slot(item)
		check(void_data.can_attach_to_panel(active) == (i == 0), "Data limit for O Nada")
		await move_mouse(center(origin.item_ui))
		await button(true)
		await move_mouse(pointer + Vector2(18, 0), true)
		await move_mouse(center(main._relic_slot_uis[i]), true)
		await button(false)
		check(active.attached_relics.size() == 1 and item.is_attached() == (i == 0) and (item in extra.relics) == (i == 1), "Panel enforces limit without losing rejected item")
	check_transactions(active)


func check_grid() -> void:
	var a := Vector2i(0, 0)
	var b := Vector2i(1, 0)
	grid.clear_grid()
	var r := RuneInstance.new(rock)
	grid.place_rune_instance(r, a)
	var cell := grid.get_slot(a)
	cell.add_state("burning", 2, 7, 1)
	grid.move_rune(a, b)
	check(r.stat_modifiers.score_bonus == 0 and r.stat_modifiers.get("activation_bonus", 0) == 0, "Leaving clears slot bonus")
	grid.move_rune(b, a)
	check(r.stat_modifiers.score_bonus == 7 and r.stat_modifiers.activation_bonus == 1, "Reentry applies only one bonus")
	cell.remove_state("burning")
	check(r.stat_modifiers.score_bonus == 0, "Removing a state clears its contribution")
	check_equipment()
	var lock := Vector2i(4, 4)
	check(grid.get_slot(lock).is_void() and not grid.place_rune(rock, lock), "Locked slot refuses placement")
	grid.remove_rune(lock)
	var blocked := grid.get_slot(lock)
	var gear: SlotModifierData = load("res://resources/slot_modifiers/slot_charger.tres")
	check(not blocked.slot.apply_modifier(gear) and blocked.is_void(), "A modifier cannot unlock a void slot")
	check(not grid.place_rune_instance(r, b), "One rune cannot occupy two positions")
	grid.remove_rune(b)


func check_rounds() -> void:
	stocks.clear()
	gm._handle_win()
	await settle()
	check(stocks.size() == 1 and bus.current_planning_events.is_empty(), "Level starts with one stock and fresh planning")
	market.grant_free_pick()
	stocks.clear()
	gm.start_game()
	await settle()
	check(stocks.size() == 1 and bus.current_planning_events.is_empty() and market.free_rune_picks == 0, "Restart clears shop and planning state")
	var panel: PanelInstance = main._panel_manager.get_active_panel()
	var rel := RelicInstance.new(load("res://resources/relics/relic_void.tres"))
	panel.attach_relic(rel)
	check(rel.is_attached(), "Panel owns both sides of attachment")
	main._panel_manager.reset_run()
	check(not rel.is_attached() and not panel.attached_relics.has(rel), "Reset detaches both sides")
	var timed := grid.get_slot(Vector2i(2, 2))
	timed.add_state("wet", 5)
	main.reader.sequence_finished.connect(func(_score): check(timed.active_states.get("wet", {}).get("duration") == 4, "One tick per completed reading"), CONNECT_ONE_SHOT)
	gm.start_battle()
	await settle()
	if not main.reader.is_running:
		gm.start_game()
		await settle()
	grid.place_rune(rock, Vector2i(2, 2))
	timed.add_state("wet", 5)
	gm.start_battle()
	check(timed.active_states.wet.duration == 5, "Starting a reading spends no duration")
	check(panel.battle_context == main.reader.battle_context, "Single active battle context")
	grid.slot_processor.set_slot_data(timed, "test", 42)
	main.reader.stop_sequence()
	check(grid.slot_processor.get_slot_data(timed, "test") == null, "Cancellation discards per-reading effect memory")
	check(timed.active_states.wet.duration == 5, "Cancellation consumes no duration")
	check(not bus.battle_context and not panel.battle_context and not main.reader.battle_context, "No interrupted context remains published")
	check(not main.reader.is_running and not main._panel_manager.is_battle_running and not bus.is_battle_active, "Cancellation closes all active flags")
	check(gm.current_phase == GameManager.GamePhase.PLANNING and not bus.round_ledger.active, "Cancellation returns to planning without active ledger")
	var old_ledger = bus.round_ledger
	gm.start_battle()
	check(bus.is_battle_active and bus.round_ledger != old_ledger and not old_ledger.active, "Restart uses a fresh ledger")
	main.reader.stop_sequence()


func check_equipment() -> void:
	var cell := GridSlot.new(Vector2i.ZERO)
	var ctx := BattleContext.new(grid)
	cell.set_rune(RuneInstance.new(rock))
	var acc: SlotModifierData = load("res://resources/slot_modifiers/slot_accumulator.tres")
	var other: SlotModifierData = load("res://resources/slot_modifiers/slot_charger.tres")
	var anomalous := other.duplicate() as SlotModifierData
	anomalous.is_anomalous = true
	cell.slot.apply_modifier(anomalous)
	check(cell.slot.has_anomalous_flag(), "Anomaly belongs to installed modifier")
	cell.slot.apply_residue("mana_anomaly")
	cell.slot.apply_modifier(acc)
	check(not cell.slot.has_anomalous_flag() and cell.slot.has_specific_residue("mana_anomaly"), "Replacement retires producer and preserves residue")
	cell.rune.permanent_buffs.score_bonus = 12
	cell.on_rune_activation(ctx)
	cell.on_before_rune_read(ctx)
	check(cell.rune.stat_modifiers.score_bonus == 12, "Accumulator applies memory")
	cell.slot.apply_modifier(other)
	check(cell.rune.stat_modifiers.score_bonus == 0 and cell.rune.permanent_buffs.score_bonus == 12, "Replacement cleans temporary bonus only")
	cell.slot.apply_modifier(acc)
	cell.on_before_rune_read(ctx)
	check(cell.rune.stat_modifiers.score_bonus == 0, "New accumulator starts empty")
	cell.on_rune_activation(ctx)
	cell.slot.apply_modifier(acc)
	cell.on_before_rune_read(ctx)
	check(cell.rune.stat_modifiers.score_bonus == 0, "Replacing with same type gets fresh memory")

func check_transactions(panel: PanelInstance) -> void:
	var extra: ExtraInventoryManager = main._extra_inventory
	var shop: ShopManager = main.get_shop_manager()
	var equipped: RelicInstance = panel.attached_relics[0]
	var conflicts := equipped.data.duplicate() as RelicData
	conflicts.id = "test_conflict"
	conflicts.incompatible_relic_ids.append(equipped.data.id)
	check(not panel.attach_relic(RelicInstance.new(conflicts)), "Incompatible relic stays out")
	for i in bag.max_slots - extra.get_total_item_count():
		bag.add_rune(RuneInstance.new(rock))
	main._on_relic_clicked(equipped)
	check(equipped.is_attached() and equipped not in extra.relics, "Full bag blocks unequip")
	bag.clear_all()
	extra.clear_all()
	main._on_relic_clicked(equipped)
	check(not equipped.is_attached() and equipped in extra.relics, "Unequip returns the same copy")
	var balance: int = stats.get_money()
	var price := shop.sell_relic(equipped)
	check(price > 0 and shop.sell_relic(equipped) == 0 and stats.get_money() == balance + price, "Relic sells once")
	var kit: SlotModifierData = load("res://resources/slot_modifiers/slot_accumulator.tres")
	extra.add_modifier(kit)
	check(shop.sell_modifier(kit) > 0 and shop.sell_modifier(kit) == 0, "Modifier sells once")
	var item := RuneInstance.new(rock)
	bag.add_rune(item)
	var coord := Vector2i.ZERO
	var observe := func(_pos):
		check(not (bag.has_rune(item) and main.grid_manager.get_slot(coord).rune == item), "Board signal never exposes duplicate ownership")
	main.grid_manager.slot_changed.connect(observe)
	main._on_rune_dropped(item, main.grid_ui_slots[coord], main.inventory_ui_slots[0])
	main.grid_manager.slot_changed.disconnect(observe)
	main._on_rune_dropped(item, main.inventory_ui_slots[0], main.grid_ui_slots[coord])
	check(bag.has_rune(item) and main.grid_manager.get_slot(coord).is_empty(), "Board return preserves identity")
	bag.clear_all()

	# Synthetic upgrade path exercises a dormant operation without changing the catalog.
	var base := rock.duplicate() as RuneData
	base.upgrades_to = rock
	var first := RuneInstance.new(base)
	var second := RuneInstance.new(base)
	bag.add_rune(first)
	shop.set_upgrade_rune_1(first)
	shop.set_upgrade_rune_2(first)
	check(not shop.can_upgrade(), "One copy cannot fill both upgrade inputs")
	shop.set_upgrade_rune_2(second)
	check(not shop.can_upgrade(), "Upgrade requires ownership of both inputs")
	bag.add_rune(second)
	var result := shop.perform_upgrade()
	check(result != null and bag.has_rune(result) and bag.get_rune_count() == 1, "Upgrade commits both inputs and output together")
	bag.clear_all()

	# An inventory listener can act before the shop has published its new stock.
	shop.available_runes.assign([rock, rock])
	var nested := []
	bag.inventory_updated.connect(func(): nested.append(shop.buy_rune(0)), CONNECT_ONE_SHOT)
	var purchase := shop.buy_rune(0)
	check(purchase != null and nested == [null] and bag.get_rune_count() == 1, "Synchronous listeners cannot buy the same offer twice")
	bag.clear_all()
