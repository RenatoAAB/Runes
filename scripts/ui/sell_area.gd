class_name SellArea
extends Control

## Area where items can be dropped to sell them.
## Accepts: RuneInstance, SlotPieceInstance, SlotModifierData, RelicInstance.
## Displays the sell price when an item is being dragged over.

const PieceKit := preload("res://scripts/ui/shop_piece_kit.gd")

signal offer_entered
signal rune_sold(rune: RuneInstance, price: int)
signal piece_sold(piece: SlotPieceInstance, price: int)
signal modifier_sold(modifier: SlotModifierData, price: int)
signal relic_sold(relic: RelicInstance, price: int)

@onready var label: Label = $Label if has_node("Label") else null

var _dragging_over: bool = false


func _log_sell_event(action: String, details: Dictionary) -> void:
	var keys := details.keys()
	keys.sort()
	var parts: Array[String] = []
	for key in keys:
		parts.append("%s=%s" % [String(key), str(details[key])])
	var details_text := ", ".join(parts)
	if details_text.is_empty():
		print("[SellLog] %s" % action)
	else:
		print("[SellLog] %s | %s" % [action, details_text])


func _describe_sell_source(source_ui: Variant) -> String:
	if source_ui == null:
		return "unknown"

	var source_slot: SlotUI = null
	if source_ui is SlotUI:
		source_slot = source_ui as SlotUI
	elif source_ui is Node and source_ui.get_parent() is SlotUI:
		source_slot = source_ui.get_parent() as SlotUI

	if source_slot:
		if source_slot.grid_coord != Vector2i(-1, -1):
			return "grid(%d,%d)" % [source_slot.grid_coord.x, source_slot.grid_coord.y]
		if source_slot.is_relic_slot:
			return "relic_slot[%d]" % source_slot.relic_slot_index
		if source_slot.inventory_index >= 0:
			return "inventory[%d]" % source_slot.inventory_index
		return "inventory_visual_slot"

	if source_ui is Object:
		return (source_ui as Object).get_class()

	return "unknown"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(_update_display_default)
	
	# Make sure children don't block mouse events
	for child in get_children():
		if child is Control:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	# Create label if it doesn't exist
	if not label:
		label = Label.new()
		label.name = "Label"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
	
	_update_display_default()


func _dragged_item(data: Variant) -> Variant:
	if not data is Dictionary:
		return null
	if data.has("rune_instance"):
		return data.rune_instance
	if data.has("relic_instance"):
		return data.relic_instance
	if data.get("item_type") == "modifier":
		return data.get("item_data")
	return data.get("item_instance", data.get("piece"))


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	var item = _dragged_item(data)
	var main := _get_main_controller()
	if not main or not main.get_shop_manager().inventory.can_sell(item):
		_update_display_default()
		return false
	if item is RuneInstance:
		_update_display_sell(NotebookContent.rune_title(item.data.rune_name), ShopConfig.get_rune_sell_price(item.data.rarity, item.data.tier), NotebookContent._portrait(item.data))
	elif item is SlotPieceInstance:
		_update_display_sell(item.data.display_name.trim_prefix("Defective "), ShopConfig.get_piece_sell_price(item.data), PieceKit.texture_for(item.get_current_shape()))
	elif item is SlotModifierData:
		var icon: Texture2D = item.icon
		if not icon and item.slot_data_override:
			icon = item.slot_data_override.texture
		_update_display_sell(item.display_name, ShopConfig.get_modifier_sell_price(item), icon)
	elif item is RelicInstance:
		_update_display_sell(item.data.display_name, ShopConfig.get_relic_sell_price(item.data), item.data.icon)
	return true


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	var item = _dragged_item(data)
	var main := _get_main_controller()
	if not main or not item:
		return
	var shop := main.get_shop_manager()
	var origin := _describe_sell_source(data.get("source_ui"))
	var price := 0
	if item is RuneInstance:
		price = shop.sell_rune(item)
		if price > 0:
			rune_sold.emit(item, price)
	elif item is SlotPieceInstance:
		price = shop.sell_piece(item)
		if price > 0:
			piece_sold.emit(item, price)
	elif item is SlotModifierData:
		price = shop.sell_modifier(item)
		if price > 0:
			modifier_sold.emit(item, price)
	elif item is RelicInstance:
		price = shop.sell_relic(item)
		if price > 0:
			main._update_relic_slots_display()
			relic_sold.emit(item, price)
	if price > 0:
		_log_sell_event("sale", {"origin": origin, "price": price, "result": "ok"})


func _get_main_controller() -> MainController:
	var controller = get_tree().get_first_node_in_group("main_controller")
	if controller and controller is MainController:
		return controller as MainController
	return get_node_or_null("/root/Main") as MainController


func _update_display_sell(item_name: String, price: int, _icon: Texture2D) -> void:
	if not label:
		return
	label.text = "Reciclar %s\n%d Mana" % [item_name, price]
	label.add_theme_color_override("font_color", Color.LIME)
	if not _dragging_over:
		_dragging_over = true
		offer_entered.emit()


func _update_display_default() -> void:
	if not label:
		return
	label.text = "Arraste aqui\npara reciclar"
	label.add_theme_color_override("font_color", Color.WHITE)
	_dragging_over = false


func _notification(what: int) -> void:
	# Reset display when drag ends
	if what == NOTIFICATION_DRAG_END:
		_update_display_default()
