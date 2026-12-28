extends "res://scripts/ui/sell_area.gd"
## The fountain mask owns hover/drop; original SellArea owns all transactions.
const WATER_MASK := preload("res://sprites/scenes/shop/water.png")
signal elements_requested
var _mask: Image
var _tooltip: TooltipManager
var _hovered := false
var _offer: Dictionary = {}

func _ready() -> void:
	_mask = WATER_MASK.get_image()
	super._ready()
	if label: label.hide()
	if has_node("Panel"): get_node("Panel").hide()
	mouse_entered.connect(_entered)
	mouse_exited.connect(_left)
	visibility_changed.connect(_visibility_changed)
	call_deferred("_bind_tooltip")

func _bind_tooltip() -> void:
	_tooltip = get_tree().get_first_node_in_group("tooltip_manager")

func _has_point(point: Vector2) -> bool:
	if not _mask: return false
	var pixel := Vector2i(floori(point.x),floori(point.y))
	return Rect2i(Vector2i.ZERO,_mask.get_size()).has_point(pixel) and _mask.get_pixelv(pixel).a > 0.5

func _entered() -> void:
	_hovered = true
	_restore_elements()

func _clear_offer() -> void:
	if _offer.is_empty(): return
	_offer = {}
	if _tooltip: _tooltip.clear_recycling()

func _clear_elements() -> void:
	if _tooltip and _tooltip._slot_card.get("title", "") == "Elementos":
		_tooltip.clear_slot_tooltip()

func _restore_elements() -> void:
	if not _hovered or not is_visible_in_tree() or get_viewport().gui_is_dragging():
		return
	_clear_offer()
	elements_requested.emit()

func _left() -> void:
	_hovered = false
	_clear_offer()
	_clear_elements()

func _visibility_changed() -> void:
	if not is_visible_in_tree(): _left()

func _update_display_sell(item_name: String, price: int, icon: Texture2D) -> void:
	super._update_display_sell(item_name, price, icon)
	_hovered = true
	if not _tooltip or not is_visible_in_tree(): return
	var card := {
		"title": "Reciclar %s" % item_name,
		"icon": icon,
		"compact": "+%d Mana" % price,
		"meta": "", "result": "", "details": "",
		"recycling": true,
	}
	# Godot checks the drop on every mouse movement. Keep the book steady.
	if _offer == card: return
	_clear_elements()
	_offer = card
	_tooltip.show_recycling(card)

func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	return _has_point(at_position) and super._can_drop_data(at_position, data)

func _drop_data(at_position: Vector2, data: Variant) -> void:
	if _has_point(at_position): super._drop_data(at_position,data)

func _update_display_default() -> void:
	super._update_display_default()
	_clear_offer()
	# Reset runs on exit, cancellation and a completed sale.
	if _hovered:
		_restore_elements.call_deferred()
