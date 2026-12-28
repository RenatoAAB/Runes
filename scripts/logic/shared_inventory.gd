extends RefCounted

## Domain boundary for transfers between the bag, board and equipped relics.
## Presentation supplies the preferred empty position, never the item owner.
var runes: InventoryManager
var extras: ExtraInventoryManager
var panels: PanelManager
var preferred_slot: Callable


func _init(bag: InventoryManager, other: ExtraInventoryManager, manager: PanelManager) -> void:
	runes = bag
	extras = other
	panels = manager


func is_full() -> bool:
	return runes.get_rune_count() + extras.get_total_item_count() >= runes.max_slots


func acquire(item: Variant) -> bool:
	if is_full():
		return false
	if item is RuneInstance:
		if preferred_slot.is_valid():
			return runes.add_rune_at(item, preferred_slot.call())
		return runes.add_rune(item)
	if item is SlotPieceInstance:
		return extras.add_slot_piece(item)
	if item is SlotModifierData:
		return extras.add_modifier(item)
	if item is RelicInstance:
		return extras.add_relic(item)
	return false


func can_equip(relic: RelicInstance, panel: PanelInstance) -> bool:
	if not relic or not panel:
		return false
	if relic in panel.attached_relics:
		return relic.attached_panel_index == panel.panel_index
	return relic in extras.relics and panel.can_attach_relic(relic)


func equip(relic: RelicInstance, panel: PanelInstance) -> bool:
	if not can_equip(relic, panel):
		return false
	# Moving to a free socket appends to the compact list.
	if relic in panel.attached_relics:
		if not panel.detach_relic(relic):
			return false
	elif not extras.remove_relic(relic):
		return false
	if panel.attach_relic(relic):
		return true
	extras.return_relic(relic)
	return false


func unequip(relic: RelicInstance) -> bool:
	if not relic or not relic.is_attached() or is_full() or relic in extras.relics:
		return false
	var panel := panels.get_panel(relic.attached_panel_index)
	if not panel or not panel.detach_relic(relic):
		return false
	if extras.return_relic(relic):
		return true
	panel.attach_relic(relic)
	return false


func move_to_board(rune: RuneInstance, target: Vector2i) -> bool:
	if not rune:
		return false
	var grid := panels.get_active_panel().grid_manager
	var source := runes.slots.find(rune)
	if source == -1:
		var owner := _board_owner(rune)
		return owner != null and grid.move_rune(owner.grid_position, target)
	return runes.transfer(source, rune, null, grid.place_rune_instance.bind(rune, target))


func move_to_bag(rune: RuneInstance, target: int) -> bool:
	if not rune or target < 0 or target >= runes.max_slots or runes.get_rune_at(target):
		return false
	var source := runes.slots.find(rune)
	if source != -1:
		runes.swap_slots(source, target)
		return true
	var cell := _board_owner(rune)
	if not cell or is_full():
		return false
	return runes.transfer(target, null, rune, func():
		return cell.grid_manager.remove_rune(cell.grid_position) == rune
	)


func _board_owner(rune: RuneInstance) -> GridSlot:
	var panel := panels.get_active_panel()
	if panel and panel.grid_manager:
		for cell in panel.grid_manager.grid:
			if cell.rune == rune and not cell.slot.is_petrified():
				return cell
	return null


func can_sell(item: Variant) -> bool:
	if item is RuneInstance:
		return item.data != null and not item.alive and (runes.has_rune(item) or _board_owner(item) != null)
	if item is SlotPieceInstance:
		return item in extras.slot_pieces
	if item is SlotModifierData:
		return item in extras.modifiers
	if item is RelicInstance:
		if item.is_attached():
			var panel := panels.get_panel(item.attached_panel_index)
			return panel != null and item in panel.attached_relics
		return item in extras.relics
	return false


func withdraw_for_sale(item: Variant) -> bool:
	if not can_sell(item):
		return false
	if item is RuneInstance:
		if runes.has_rune(item):
			return runes.remove_rune_at(runes.slots.find(item)) == item
		var cell := _board_owner(item)
		return cell.grid_manager.remove_rune(cell.grid_position) == item
	if item is SlotPieceInstance:
		return extras.remove_slot_piece(item)
	if item is SlotModifierData:
		return extras.remove_modifier(item)
	if item is RelicInstance:
		if item.is_attached():
			return panels.get_panel(item.attached_panel_index).detach_relic(item)
		return extras.remove_relic(item)
	return false
