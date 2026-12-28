class_name ShopUI
extends Control

## UI for the shop scene.
## Uses nodes defined in the scene tree instead of creating via code.
## Contains sections for: Buy Runes, Buy Pieces, Buy Modifiers, Upgrade, Sell, Relics

signal rune_purchased(rune: RuneInstance)
signal piece_purchased(piece: SlotPieceInstance)
signal modifier_purchased(modifier: SlotModifierData)
signal relic_purchased(relic: RelicInstance)
signal rune_sold(rune: RuneInstance)
signal piece_sold(piece: SlotPieceInstance)
signal upgrade_completed(new_rune: RuneInstance)
signal view_panel_requested
signal shop_closed

const ShopPieceKit := preload("res://scripts/ui/shop_piece_kit.gd")

# --- References ---
var shop_manager: ShopManager
@onready var _offers: Node = get_node_or_null("RunePresentation")
var _fresh_runes := false
var _prior_offers: Array[Texture2D] = []
var feedback := preload("res://scripts/ui/bench_feedback.gd").new()

# --- UI Node References (from scene via @onready) ---
@onready var enter_panel_button: Button = $EnterPanel
@onready var purchasable_runes_container: Control = $PurchasableRunes
# @onready var purchasable_slots_container: GridContainer = get_node_or_null("PurchasableSlots")  # For pieces & modifiers
@onready var purchasable_pieces_container: Control = get_node_or_null("PurchasableSlotsPieces")
@onready var purchasable_modifiers_container: Control = get_node_or_null("PurchasableSlotsModifiers")
@onready var overclock_button: Button = get_node_or_null("ExtraOptionsFurnace")
@onready var relic_seal_button: Button = get_node_or_null("RelicSealButton")
@onready var _mana_surface = $FountainArt/ManaSurface
var _pedestal_pending := false
@onready var element_distribution_hover_area: Control = get_node_or_null("ElementDistribution/HoverArea")
@onready var purchasable_relics_container: GridContainer = get_node_or_null("PurchasableRelics")
@onready var sell_area: SellArea = get_node_or_null("SellArea")

# Pergaminho (scroll) button — repurposed from old GetOneOfThree section
@onready var pergaminho_section: Control = get_node_or_null("Pergaminho")
@onready var pergaminho_button: Button = get_node_or_null("Pergaminho/BuyRunePack")

# Upgrade section
@onready var upgrade_section: Control = get_node_or_null("Upgrade")
@onready var runes_to_upgrade_container: GridContainer = get_node_or_null("Upgrade/RunesToUpgrade")
@onready var upgraded_rune_preview_container: GridContainer = get_node_or_null("Upgrade/UpgradedRunePreview")
@onready var upgrade_cost_label: Label = get_node_or_null("Upgrade/Label")

# --- Internal State ---
var _upgrade_rune_1: RuneInstance = null
var _upgrade_rune_2: RuneInstance = null


func _ready() -> void:
	# Permitir que eventos de mouse passem pelo ShopUI para o inventário embaixo
	# (necessario para drag&drop de runas funcionar na tela da loja)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_connect_signals()
	_setup_ui()
	feedback.attach.call_deferred(self)


func _connect_signals() -> void:
	# Connect button signals
	if enter_panel_button and not enter_panel_button.pressed.is_connected(_on_enter_panel_pressed):
		enter_panel_button.pressed.connect(_on_enter_panel_pressed)
	
	# Pergaminho (scroll) button
	if pergaminho_button and not pergaminho_button.pressed.is_connected(_on_reroll_pressed):
		pergaminho_button.pressed.connect(_on_reroll_pressed)
	
	# Connect to economy updates
	var event_bus = get_node_or_null("/root/EventBus")
	if event_bus and event_bus.has_signal("economy_transaction"):
		if not event_bus.economy_transaction.is_connected(_on_economy_changed):
			event_bus.economy_transaction.connect(_on_economy_changed)
			
	# Overclock button
	if overclock_button and not overclock_button.pressed.is_connected(_on_overclock_pressed):
		overclock_button.pressed.connect(_on_overclock_pressed)
		
	# Refresh relic button
	if relic_seal_button and not relic_seal_button.pressed.is_connected(_on_relic_seal_pressed):
		relic_seal_button.pressed.connect(_on_relic_seal_pressed)
		
	# ElementPedestals
	var element_pedestals = get_node_or_null("ElementPedestals")
	if element_pedestals:
		element_pedestals.visible = true
		
		# Connect pedestal buttons to adjust weights and stir the fountain
		var fire_btn = element_pedestals.get_node_or_null("Fire")
		if fire_btn and not fire_btn.pressed.is_connected(_on_pedestal_pressed.bind(GameEnums.Element.FIRE)):
			fire_btn.pressed.connect(_on_pedestal_pressed.bind(GameEnums.Element.FIRE))
			
		var air_btn = element_pedestals.get_node_or_null("Air")
		if air_btn and not air_btn.pressed.is_connected(_on_pedestal_pressed.bind(GameEnums.Element.AIR)):
			air_btn.pressed.connect(_on_pedestal_pressed.bind(GameEnums.Element.AIR))
			
		var spirit_btn = element_pedestals.get_node_or_null("Spirit")
		if spirit_btn and not spirit_btn.pressed.is_connected(_on_pedestal_pressed.bind(GameEnums.Element.SPIRIT)):
			spirit_btn.pressed.connect(_on_pedestal_pressed.bind(GameEnums.Element.SPIRIT))
			
		var earth_btn = element_pedestals.get_node_or_null("Earth")
		if earth_btn and not earth_btn.pressed.is_connected(_on_pedestal_pressed.bind(GameEnums.Element.EARTH)):
			earth_btn.pressed.connect(_on_pedestal_pressed.bind(GameEnums.Element.EARTH))
			
		var water_btn = element_pedestals.get_node_or_null("Water")
		if water_btn and not water_btn.pressed.is_connected(_on_pedestal_pressed.bind(GameEnums.Element.WATER)):
			water_btn.pressed.connect(_on_pedestal_pressed.bind(GameEnums.Element.WATER))
			
		var repeat_btn = element_pedestals.get_node_or_null("Repeat")
		if repeat_btn and not repeat_btn.pressed.is_connected(_on_pedestal_pressed.bind(-1)):
			repeat_btn.pressed.connect(_on_pedestal_pressed.bind(-1))

	_connect_element_distribution_hover()


func _connect_shop_manager_signals() -> void:
	if shop_manager:
		if not shop_manager.shop_stocked.is_connected(_on_stocked):
			shop_manager.shop_stocked.connect(_on_stocked)
		if not shop_manager.shop_updated.is_connected(_on_shop_updated):
			shop_manager.shop_updated.connect(_on_shop_updated)
		if not shop_manager.transaction_completed.is_connected(_on_transaction_completed):
			shop_manager.transaction_completed.connect(_on_transaction_completed)
		if not shop_manager.insufficient_funds.is_connected(_on_insufficient_funds):
			shop_manager.insufficient_funds.connect(_on_insufficient_funds)
		if not shop_manager.free_pick_available.is_connected(_on_free_pick_changed):
			shop_manager.free_pick_available.connect(_on_free_pick_changed)


func _setup_ui() -> void:
	_update_reroll_button()
	_setup_sell_area()
	_setup_shop_slot_contexts()


func _setup_shop_slot_contexts() -> void:
	for container in [purchasable_runes_container, purchasable_pieces_container, purchasable_modifiers_container, purchasable_relics_container]:
		if not container:
			continue
		for child in container.get_children():
			var slot_ui = child as SlotUI
			if slot_ui:
				slot_ui.set_slot_context(SlotUI.SlotContext.SHOP)


func initialize(manager: ShopManager, player_level: int = 1, refresh_now: bool = true) -> void:
	shop_manager = manager
	_connect_shop_manager_signals()
	if refresh_now:
		shop_manager.refresh_shop(player_level)
	else:
		_on_shop_updated()


func _on_stocked(offers: Array[Dictionary]) -> void:
	if _offers and offers.any(func(offer: Dictionary): return offer.type == "rune"):
		_fresh_runes = true
		_prior_offers.clear()
		if is_visible_in_tree():
			_prior_offers = _offers.snapshot()
		feedback.stock_changed()

func _on_shop_updated() -> void:
	_refresh_rune_shop()
	_refresh_slots_shop()  # Combined pieces & modifiers
	_refresh_relic_shop()
	_refresh_upgrade_slots()
	_update_reroll_button()
	if _fresh_runes:
		_fresh_runes = false
		_offers.renew(_prior_offers)
		_prior_offers.clear()
	if element_distribution_hover_area and get_viewport().gui_get_hovered_control() == element_distribution_hover_area:
		_show_element_distribution_tooltip()
	elif sell_area and get_viewport().gui_get_hovered_control() == sell_area:
		_show_fountain_elements()


# --- Purchasable Runes Section ---

func _refresh_rune_shop() -> void:
	if not purchasable_runes_container or not shop_manager:
		return
	
	var slots = purchasable_runes_container.get_children()
	
	# Update each slot with available runes
	for i in range(slots.size()):
		var slot_ui = slots[i] as SlotUI
		if not slot_ui:
			continue
		
		if i < shop_manager.available_runes.size() and shop_manager.available_runes[i]:
			var rune_data = shop_manager.available_runes[i]
			if not slot_ui.rune_ui or slot_ui.rune_ui.rune_instance.data != rune_data:
				slot_ui.set_rune(RuneInstance.new(rune_data))
			slot_ui.set_shop_mode(true, _get_rune_price_text(rune_data))
			
			# Connect buy signal if not already connected
			_connect_slot_buy_signal(slot_ui, i, "rune")
		else:
			if slot_ui.gui_input.is_connected(_on_shop_slot_clicked):
				slot_ui.gui_input.disconnect(_on_shop_slot_clicked)
			slot_ui.set_rune(null)
			slot_ui.set_shop_mode(false)


func _get_rune_price_text(rune_data: RuneData) -> String:
	if shop_manager and shop_manager.has_free_pick():
		return "Grátis"
	return "%d Mana" % ShopConfig.get_rune_buy_price(rune_data.rarity)


func _connect_slot_buy_signal(slot_ui: SlotUI, index: int, item_type: String) -> void:
	# Disconnect any existing connection first
	if slot_ui.gui_input.is_connected(_on_shop_slot_clicked):
		slot_ui.gui_input.disconnect(_on_shop_slot_clicked)
	
	# Connect new handler with item type
	slot_ui.gui_input.connect(_on_shop_slot_clicked.bind(index, item_type))


func _on_shop_slot_clicked(event: InputEvent, index: int, item_type: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		match item_type:
			"rune":
				_on_buy_rune_pressed(index)
			"piece":
				_on_buy_piece_pressed(index)
			"modifier":
				_on_buy_modifier_pressed(index)
			"relic":
				_on_buy_relic_pressed(index)


# --- Purchasable Pieces Section ---

# --- Purchasable Slots Section (Pieces & Modifiers separated) ---

func _refresh_slots_shop() -> void:
	_refresh_pieces_shop()
	_refresh_modifiers_shop()


func _refresh_pieces_shop() -> void:
	if not purchasable_pieces_container or not shop_manager:
		return
	for child in purchasable_pieces_container.get_children():
		var slot := child as SlotUI
		if not slot:
			continue
		_reset_bench_slot(slot)
		var index := _bench_offer_index(shop_manager.available_pieces, slot.name == "Extra")
		if index < 0:
			continue
		var data: SlotPieceData = shop_manager.available_pieces[index]
		var instance := SlotPieceInstance.new(data)
		instance.current_rotation = shop_manager.get_piece_display_rotation(index)
		var kit := ShopPieceKit.texture_for(instance.get_current_shape())
		slot.set_shop_kit_display(kit, &"PieceKit", Vector2(1.5, -1.5))
		slot.set_shop_mode(true, shop_manager.get_piece_price_display(data))
		slot.set_shop_item("piece", data, instance)
		_connect_bench_buy(slot, index, "piece")


func _refresh_modifiers_shop() -> void:
	if not purchasable_modifiers_container or not shop_manager:
		return
	for child in purchasable_modifiers_container.get_children():
		var slot := child as SlotUI
		if not slot:
			continue
		_reset_bench_slot(slot)
		var index := _bench_offer_index(shop_manager.available_modifiers, slot.name == "Extra")
		if index < 0:
			continue
		var data: SlotModifierData = shop_manager.available_modifiers[index]
		var color := SlotPieceUI.get_color_for_modifier_type(data.modifier_type)
		# Use the actual modifier's short name, not the shared "Anomalo" prefix.
		var label_text := data.display_name.trim_prefix("An\u00f4malo ").substr(0,2)
		slot.set_placeholder_display(label_text, color)
		slot.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		slot.get_node("Sprite2D").visible = false
		var label := slot._placeholder_label
		label.add_theme_font_size_override("font_size", 10)
		label.add_theme_color_override("font_color", color.lightened(0.25))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if data.icon:
			slot.set_modifier_icon_display(data.icon)
		elif data.slot_data_override and data.slot_data_override.modifier_overlay_texture:
			slot._placeholder_label.visible = false
			slot.get_node("Sprite2D").visible = true
			slot.update_slot_data_display(data.slot_data_override)
			# The overclock bench has 34px between click areas. Separate only the
			# mounted fallback artwork; kits stay on their natural click centers.
			if shop_manager.overclock_purchased_this_round and _bench_offer_index(shop_manager.available_modifiers, true) >= 0 and _bench_offer_index(shop_manager.available_modifiers, false) >= 0:
				slot.set_modifier_visual_offset(Vector2(7 if slot.name == "Extra" else -7, 0))
		slot.set_shop_mode(true, shop_manager.get_modifier_price_display(data))
		slot.set_shop_item("modifier", data)
		_connect_bench_buy(slot, index, "modifier")


func _bench_offer_index(offers: Array, extra: bool) -> int:
	for index in offers.size():
		if bool(offers[index].get_meta("shop_overclock_offer", false)) == extra:
			return index
	return -1


func _reset_bench_slot(slot: SlotUI) -> void:
	if slot.has_meta("bench_buy_callback"):
		var callback: Callable = slot.get_meta("bench_buy_callback")
		if slot.gui_input.is_connected(callback):
			slot.gui_input.disconnect(callback)
		slot.remove_meta("bench_buy_callback")
	slot.clear_display()
	slot.set_shop_mode(false)
	slot.set_shop_item("", null)
	slot.visible = slot.name != "Extra" or shop_manager.overclock_purchased_this_round
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.get_node("Sprite2D").visible = false
	slot.add_theme_stylebox_override("panel", StyleBoxEmpty.new())


func _connect_bench_buy(slot: SlotUI, index: int, item_type: String) -> void:
	var callback := _on_shop_slot_clicked.bind(index, item_type)
	slot.set_meta("bench_buy_callback", callback)
	slot.gui_input.connect(callback)
	slot.mouse_filter = Control.MOUSE_FILTER_STOP


func _get_piece_shape_color(piece_data: SlotPieceData) -> Color:
	# Return color based on first modifier if present
	if piece_data.slot_modifiers.size() > 0 and piece_data.slot_modifiers[0]:
		var modifier = piece_data.slot_modifiers[0] as SlotModifierData
		if modifier:
			return SlotPieceUI.get_color_for_modifier_type(modifier.modifier_type)
	return Color.GRAY


# --- Relic Section ---

func _refresh_relic_shop() -> void:
	if not purchasable_relics_container or not shop_manager:
		return
	
	var slots = purchasable_relics_container.get_children()
	
	for i in range(slots.size()):
		var slot_ui = slots[i] as SlotUI
		if not slot_ui:
			continue
		
		slot_ui.visible = i < shop_manager.available_relics.size()
		if i < shop_manager.available_relics.size():
			var relic_data = shop_manager.available_relics[i]
			# Show relic icon or placeholder
			var display_text = relic_data.display_name.substr(0, 2) if relic_data.display_name else "?"
			if relic_data.icon:
				slot_ui.set_icon_display(relic_data.icon)
			else:
				slot_ui.set_placeholder_display(display_text, Color.PURPLE.darkened(0.3))
			slot_ui.set_shop_mode(true, shop_manager.get_relic_price_display(relic_data))
			slot_ui.set_shop_item("relic", relic_data)
			_connect_slot_buy_signal(slot_ui, i, "relic")
		else:
			slot_ui.clear_display()
			slot_ui.set_shop_mode(false)
			slot_ui.set_shop_item("", null)


func _on_free_pick_changed(_count: int) -> void:
	_refresh_rune_shop()


# --- Upgrade Section ---

func _refresh_upgrade_slots() -> void:
	if not runes_to_upgrade_container:
		return
	
	var slots = runes_to_upgrade_container.get_children()
	
	# Slot 1
	if slots.size() > 0:
		var slot1 = slots[0] as SlotUI
		if slot1:
			slot1.set_rune(_upgrade_rune_1)
			# Allow dropping runes for upgrade
			if not slot1.rune_dropped.is_connected(_on_upgrade_slot_1_drop):
				slot1.rune_dropped.connect(_on_upgrade_slot_1_drop)
	
	# Slot 2
	if slots.size() > 1:
		var slot2 = slots[1] as SlotUI
		if slot2:
			slot2.set_rune(_upgrade_rune_2)
			if not slot2.rune_dropped.is_connected(_on_upgrade_slot_2_drop):
				slot2.rune_dropped.connect(_on_upgrade_slot_2_drop)
	
	_update_upgrade_preview()


func _on_upgrade_slot_1_drop(rune: RuneInstance, _target: SlotUI, _source: SlotUI) -> void:
	set_upgrade_rune(0, rune)


func _on_upgrade_slot_2_drop(rune: RuneInstance, _target: SlotUI, _source: SlotUI) -> void:
	set_upgrade_rune(1, rune)


func set_upgrade_rune(slot_index: int, rune: RuneInstance) -> void:
	if slot_index == 0:
		_upgrade_rune_1 = rune
		if shop_manager:
			shop_manager.set_upgrade_rune_1(rune)
	else:
		_upgrade_rune_2 = rune
		if shop_manager:
			shop_manager.set_upgrade_rune_2(rune)
	
	_refresh_upgrade_slots()


func _update_upgrade_preview() -> void:
	if not upgraded_rune_preview_container:
		return
	
	var preview_slots = upgraded_rune_preview_container.get_children()
	if preview_slots.is_empty():
		return
	
	var preview_slot = preview_slots[0] as SlotUI
	if not preview_slot:
		return
	
	# Check if upgrade is possible
	if shop_manager and shop_manager.can_upgrade() and _upgrade_rune_1:
		var upgraded_data = _upgrade_rune_1.data.upgrades_to
		if upgraded_data:
			var preview_rune = RuneInstance.new(upgraded_data)
			preview_slot.set_rune(preview_rune)
			
			# Connect click to perform upgrade
			if not preview_slot.gui_input.is_connected(_on_upgrade_preview_clicked):
				preview_slot.gui_input.connect(_on_upgrade_preview_clicked)
		else:
			preview_slot.set_rune(null)
	else:
		preview_slot.set_rune(null)
	
	_update_upgrade_cost_label()


func _update_upgrade_cost_label() -> void:
	if not upgrade_cost_label:
		return
	
	if shop_manager and shop_manager.can_upgrade():
		upgrade_cost_label.text = "Clique para aprimorar! (%d Mana)" % ShopConfig.UPGRADE_COST
		upgrade_cost_label.add_theme_color_override("font_color", Color.GREEN)
	elif _upgrade_rune_1 and _upgrade_rune_2:
		upgrade_cost_label.text = "Runas diferentes!"
		upgrade_cost_label.add_theme_color_override("font_color", Color.RED)
	else:
		upgrade_cost_label.text = "Arraste 2 runas iguais (%d Mana)" % ShopConfig.UPGRADE_COST
		upgrade_cost_label.add_theme_color_override("font_color", Color.GRAY)


func _on_upgrade_preview_clicked(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_perform_upgrade()


func _perform_upgrade() -> void:
	if not shop_manager or not shop_manager.can_upgrade():
		return
	
	var new_rune = shop_manager.perform_upgrade()
	if new_rune:
		_upgrade_rune_1 = null
		_upgrade_rune_2 = null
		_refresh_upgrade_slots()
		upgrade_completed.emit(new_rune)
		feedback.upgrade()


# --- Buy Handlers ---

func _on_buy_rune_pressed(index: int) -> void:
	if not shop_manager:
		return
	
	if _offers:
		_offers.finish_renewal()
	# Check if inventory is full
	var main_ctrl = get_tree().get_first_node_in_group("main_controller")
	if main_ctrl and main_ctrl.is_inventory_full():
		feedback.full_bag()
		shop_manager.transaction_completed.emit(false, "Inventory full!")
		return
	
	var free := shop_manager.has_free_pick()
	var rune = shop_manager.buy_rune(index)
	if rune:
		rune_purchased.emit(rune)
		feedback.purchase(rune, purchasable_runes_container.get_child(index), free)


func _on_buy_piece_pressed(index: int) -> void:
	if not shop_manager:
		return
	
	var main_ctrl = get_tree().get_first_node_in_group("main_controller")
	if main_ctrl and main_ctrl.is_inventory_full():
		feedback.full_bag()
		shop_manager.transaction_completed.emit(false, "Inventory full!")
		return
	
	var origin: Control
	for slot in purchasable_pieces_container.get_children():
		if slot is SlotUI and _bench_offer_index(shop_manager.available_pieces, slot.name == "Extra") == index:
			origin = slot
	var piece = shop_manager.buy_piece(index)
	if piece:
		piece_purchased.emit(piece)
		feedback.purchase(piece, origin)
		_refresh_slots_shop()


func _on_buy_modifier_pressed(index: int) -> void:
	if not shop_manager:
		return
	
	var main_ctrl = get_tree().get_first_node_in_group("main_controller")
	if main_ctrl and main_ctrl.is_inventory_full():
		feedback.full_bag()
		shop_manager.transaction_completed.emit(false, "Inventory full!")
		return
	
	var origin: Control
	for slot in purchasable_modifiers_container.get_children():
		if slot is SlotUI and _bench_offer_index(shop_manager.available_modifiers, slot.name == "Extra") == index:
			origin = slot
	var modifier = shop_manager.buy_modifier(index)
	if modifier:
		modifier_purchased.emit(modifier)
		feedback.purchase(modifier, origin)
		_refresh_slots_shop()


func _on_buy_relic_pressed(index: int) -> void:
	if not shop_manager:
		return
	
	# Relics bypass the inventory capacity limit (they integrate directly into active passives)
	var relic = shop_manager.buy_relic(index)
	if relic:
		relic_purchased.emit(relic)
		feedback.purchase(relic, purchasable_relics_container.get_child(index))
		_refresh_relic_shop()


func _on_reroll_pressed() -> void:
	# Buy a scroll (pergaminho) — only rerolls runes
	if not shop_manager:
		return
	
	if shop_manager.buy_scroll():
		_update_reroll_button()


func _update_reroll_button() -> void:
	if not shop_manager:
		return
	
	if pergaminho_button:
		var cost = shop_manager.get_current_scroll_cost()
		pergaminho_button.text = "Pergaminho\n%d Mana" % cost
		pergaminho_button.disabled = _get_money() < cost
		
	if overclock_button:
		if shop_manager.overclock_purchased_this_round:
			overclock_button.text = ""
			overclock_button.disabled = true
		else:
			overclock_button.text = ""
			overclock_button.disabled = _get_money() < 1
			
	if relic_seal_button:
		relic_seal_button.text = ""
		relic_seal_button.disabled = not shop_manager.can_toggle_relic_seal()
		if relic_seal_button.has_method("sync_state"):
			relic_seal_button.sync_state()
		
	if not _pedestal_pending:
		_mana_surface.sync(shop_manager)


func _on_overclock_pressed() -> void:
	if not shop_manager:
		return
	shop_manager.buy_overclock()


func _on_relic_seal_pressed() -> void:
	if not shop_manager:
		return
	if shop_manager.toggle_relic_seal():
		feedback.seal(shop_manager.relic_sealed)


func _on_pedestal_pressed(element_index: int) -> void:
	if not shop_manager:
		return
	var old_faces: Array = _offers.snapshot() if _offers else []
	# shop_updated is synchronous. Keep the previous mixture until payment succeeds.
	_pedestal_pending = true
	var changed := shop_manager.reroll_with_current_probabilities() if element_index == -1 else shop_manager.adjust_elemental_probabilities(element_index as GameEnums.Element)
	_pedestal_pending = false
	if changed:
		_mana_surface.sync(shop_manager, element_index)
		if _offers:
			_offers.renew(old_faces)
		feedback.pedestal(element_index)


func _connect_element_distribution_hover() -> void:
	if element_distribution_hover_area:
		if not element_distribution_hover_area.mouse_entered.is_connected(_on_element_distribution_mouse_entered):
			element_distribution_hover_area.mouse_entered.connect(_on_element_distribution_mouse_entered)
		if not element_distribution_hover_area.mouse_exited.is_connected(_on_element_distribution_mouse_exited):
			element_distribution_hover_area.mouse_exited.connect(_on_element_distribution_mouse_exited)


func _on_element_distribution_mouse_entered() -> void:
	_show_element_distribution_tooltip()


func _on_element_distribution_mouse_exited() -> void:
	var tooltip_manager = get_tree().get_first_node_in_group("tooltip_manager")
	if tooltip_manager and tooltip_manager.has_method("clear_slot_tooltip"):
		tooltip_manager.clear_slot_tooltip()


func _show_element_distribution_tooltip() -> void:
	if not shop_manager:
		return

	var tooltip_manager := get_tree().get_first_node_in_group("tooltip_manager") as TooltipManager
	if tooltip_manager:
		tooltip_manager.show_distribution(NotebookContent.rarity_distribution(shop_manager.get_current_rarity_probabilities()))


func _show_fountain_elements() -> void:
	if not shop_manager or get_viewport().gui_is_dragging():
		return
	var tooltip_manager := get_tree().get_first_node_in_group("tooltip_manager") as TooltipManager
	if tooltip_manager:
		tooltip_manager.show_distribution(NotebookContent.element_distribution(shop_manager.elemental_weights))


# --- Sell Area ---

func _setup_sell_area() -> void:
	if not sell_area:
		return
	
	if sell_area.has_signal("elements_requested") and not sell_area.is_connected("elements_requested", _show_fountain_elements):
		sell_area.connect("elements_requested", _show_fountain_elements)
	# Connect sell area signals for all item types
	if sell_area.has_signal("rune_sold"):
		if not sell_area.rune_sold.is_connected(_on_sell_area_rune_sold):
			sell_area.rune_sold.connect(_on_sell_area_rune_sold)
	if sell_area.has_signal("piece_sold"):
		if not sell_area.piece_sold.is_connected(_on_sell_area_piece_sold):
			sell_area.piece_sold.connect(_on_sell_area_piece_sold)
	if sell_area.has_signal("modifier_sold"):
		if not sell_area.modifier_sold.is_connected(_on_sell_area_modifier_sold):
			sell_area.modifier_sold.connect(_on_sell_area_modifier_sold)
	if sell_area.has_signal("relic_sold"):
		if not sell_area.relic_sold.is_connected(_on_sell_area_relic_sold):
			sell_area.relic_sold.connect(_on_sell_area_relic_sold)


func _on_sell_area_rune_sold(rune: RuneInstance, price: int) -> void:
	rune_sold.emit(rune)
	print("[Sell] Sold rune for %d mana" % price)
	_refresh_after_sell()


func _on_sell_area_piece_sold(piece: SlotPieceInstance, price: int) -> void:
	piece_sold.emit(piece)
	print("[Sell] Sold piece for %d mana" % price)
	_refresh_after_sell()


func _on_sell_area_modifier_sold(_modifier: SlotModifierData, price: int) -> void:
	print("[Sell] Sold modifier for %d mana" % price)
	_refresh_after_sell()


func _on_sell_area_relic_sold(_relic: RelicInstance, price: int) -> void:
	print("[Sell] Sold relic for %d mana" % price)
	_refresh_after_sell()


func _refresh_after_sell() -> void:
	feedback.sale()
	# Refresh inventory display
	var main_controller = get_tree().get_first_node_in_group("main_controller")
	if not main_controller:
		main_controller = get_node_or_null("/root/Main")
	if main_controller and main_controller.has_method("_on_inventory_updated"):
		main_controller._on_inventory_updated()
	if main_controller and main_controller.has_method("_update_relic_slots_display"):
		main_controller._update_relic_slots_display()
	_update_reroll_button()


# --- Navigation ---

func _on_enter_panel_pressed() -> void:
	view_panel_requested.emit()


# --- Transaction Feedback ---

func _on_transaction_completed(success: bool, message: String) -> void:
	print("[Shop] %s: %s" % ["Success" if success else "Failed", message])
	# TODO: Show toast/notification to player


func _on_insufficient_funds(cost: int, balance: int) -> void:
	print("[Shop] Insufficient mana: need %d, have %d" % [cost, balance])
	feedback.refused()


func _on_economy_changed(_event) -> void:
	_update_reroll_button()


# --- Helpers ---

func _get_rarity_color(rarity: GameEnums.Rarity) -> Color:
	match rarity:
		GameEnums.Rarity.COMMON:
			return Color.GRAY
		GameEnums.Rarity.UNCOMMON:
			return Color.GREEN
		GameEnums.Rarity.RARE:
			return Color.BLUE
		GameEnums.Rarity.EPIC:
			return Color.PURPLE
		GameEnums.Rarity.LEGENDARY:
			return Color.ORANGE
		_:
			return Color.WHITE


func _get_money() -> int:
	var stats = get_node_or_null("/root/Stats")
	return stats.get_money() if stats else 0
