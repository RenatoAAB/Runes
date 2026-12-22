class_name PracticeTargets
extends RefCounted
const NONE := Vector2i(-1, -1)
const SHOP_GOALS := ["sell", "pedestal", "buy_rune", "buy_mod", "overclock", "buy_relic"]
const READ := ["read_panel", "fire_mod", "multiply"]
const CAPTIONS := {
	"read_panel": "Clique para ler", "fire_mod": "Clique para testar", "multiply": "Clique para ler",
	"sell": "Solte na água", "pedestal": "Pedestal de Fogo", "buy_rune": "Escolha uma runa",
	"buy_mod": "Igniter", "expand": "Abra esta casa", "install_mod": "Instale aqui",
	"overclock": "Overclock", "buy_relic": "O Inferno", "equip": "Suporte de relíquia",
}
const CUE_CAPTIONS := {
	"vizinha": "Vizinhança", "origem": "Anomalia", "reserva": "Calor",
	"mana": "Mana", "anomalia": "Saldo de Mana", "calor": "Pontos de Incêndio",
	"recuo": "Recuo", "igniter": "Pontos com Igniter",
	"reliquia": "Subtotal do painel", "extras": "Ofertas extras",
}
var board: MainController
var linked := false
var _activator := Rect2()
var _kit_bounds := {}

func rune_at(id: String) -> Vector2i:
	for cell in board.grid_manager.grid:
		if cell.rune and cell.rune.data.id == id:
			return cell.grid_position
	return NONE

func igniter_at() -> Vector2i:
	for cell in board.grid_manager.grid:
		if not cell.is_void() and cell.slot.has_modifier("slot_igniter"):
			return cell.grid_position
	return NONE

func cell_at(coord: Vector2i) -> Control:
	return board.grid_ui_slots.get(coord) as Control

func bag(id: String, kind := ItemUI.ItemType.NONE) -> Control:
	for slot in board.inventory_ui_slots:
		if slot.rune_ui and slot.rune_ui.rune_instance and slot.rune_ui.rune_instance.data.id == id:
			return slot
		if kind != ItemUI.ItemType.NONE and slot.item_ui and slot.item_ui.item_type == kind:
			if kind == ItemUI.ItemType.MODIFIER and slot.item_ui.item_data != preload("res://resources/slot_modifiers/slot_igniter.tres"):
				continue
			return slot
	return null

func rect(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func _focus_rect(control: Control) -> Rect2:
	var transform := control.get_global_transform_with_canvas()
	if control is DiegeticNumerals and not control.digits.is_empty():
		var score := control as DiegeticNumerals
		var ink := score.glyph_rect(0)
		for i in range(1, score.digits.length()):
			ink = ink.merge(score.glyph_rect(i))
		return transform * ink.grow(5)
	if control == board.shop_ui.sell_area:
		# Aim at open water below the floating offers.
		return transform * Rect2(control.size * 0.5 + Vector2(-25, 5), Vector2(50, 22))
	if control == board.shop_ui.overclock_button:
		# The entire silhouette accepts a click, including the long left pipe.
		# The firebox is the visible control above the two shelves.
		return transform * Rect2(67, 49, 62, 64)
	if control is SlotUI:
		var kit := control.get_node_or_null("PieceKit") as Sprite2D
		if not kit:
			kit = control.get_node_or_null("ModifierKit") as Sprite2D
		if kit and kit.visible and kit.texture:
			if not _kit_bounds.has(kit.texture):
				_kit_bounds[kit.texture] = Rect2(kit.texture.get_image().get_used_rect())
			var ink: Rect2 = _kit_bounds[kit.texture]
			ink.position += kit.get_rect().position
			return kit.get_global_transform_with_canvas() * ink
	return rect(control)

func caption(goal: String) -> String:
	if SHOP_GOALS.has(goal) != board.shop_ui.visible:
		return "Voltar ao painel" if board.shop_ui.visible else "Ir à loja"
	if goal == "install_mod" and igniter_at() != NONE:
		return "Mova Queimadura"
	return CAPTIONS.get(goal, "")

func _rects(controls: Array) -> Array[Rect2]:
	var boxes: Array[Rect2] = []
	for control: Control in controls:
		if control and control.is_visible_in_tree():
			boxes.append(_focus_rect(control))
	return boxes

func for_goal(goal: String) -> Array[Rect2]:
	linked = false
	if goal in ["", "free"]:
		return []
	var shop := board.shop_ui
	if SHOP_GOALS.has(goal) != shop.visible:
		return _rects([shop.enter_panel_button if shop.visible else board.enter_shop_button])
	var controls: Array = []
	match goal:
		"read_panel", "fire_mod", "multiply":
			if not _activator.has_area():
				var sprite: Sprite2D = board.activator_node.get_node("Sprite2D")
				var ink := Rect2(sprite.texture.get_image().get_used_rect())
				ink.position += sprite.get_rect().position
				_activator = sprite.get_global_transform_with_canvas() * ink
			return [_activator]
		"sell": controls = [bag("chuva"), shop.sell_area]
		"pedestal": controls = [shop.get_node("ElementPedestals/Fire")]
		"buy_rune": controls = shop.purchasable_runes_container.get_children()
		"buy_mod": controls = [shop.get_node("PurchasableSlotsModifiers/SlotModifier")]
		"overclock": controls = [shop.overclock_button]
		"buy_relic": controls = [shop.purchasable_relics_container.get_child(0)]
		"equip": controls = [bag("", ItemUI.ItemType.RELIC), board.relic_slots_container.get_child(0)]
		"expand":
			for cell in board.grid_manager.grid:
				if cell.is_void() and board.grid_manager.get_neighbors(cell.grid_position, false).any(func(n: GridSlot) -> bool: return not n.is_void()):
					controls = [bag("", ItemUI.ItemType.PIECE), cell_at(cell.grid_position)]
					break
		"install_mod":
			var fire := cell_at(rune_at("queimadura"))
			if not fire:
				fire = bag("queimadura")
			var installed := igniter_at()
			controls = [bag("", ItemUI.ItemType.MODIFIER), fire] if installed == NONE else [fire, cell_at(installed)]
	var result := _rects(controls)
	linked = result.size() == 2 and goal in ["sell", "equip", "expand", "install_mod"]
	return result

func for_finding(id: String, coord: Vector2i) -> Array[Rect2]:
	var cell := cell_at(coord)
	match id:
		"vizinha": return _rects([cell, cell_at(rune_at("queimadura")), board.score_label])
		"mana": return _rects([cell_at(rune_at("chuva")), cell])
		"origem": return _rects([cell_at(rune_at("borbulhar")), cell])
		"anomalia":
			var bag_area := board.money_label.get_global_transform_with_canvas() * board.money_label.ink_bounds()
			if not cell:
				return [bag_area]
			return [rect(cell), bag_area]
		"reserva", "calor":
			var gauge: Node2D = board.get_node("UI/GameUI/HeatPressure")
			var transform := gauge.get_global_transform_with_canvas()
			var ruby := transform * Rect2(4, 2, 44, 50)
			if id == "reserva":
				# The column runs left of the ruby's center and ends above the bag.
				return [rect(cell), ruby, transform * Rect2(8, 70, 16, 154)]
			return [ruby, rect(cell), _focus_rect(board.score_label)]
		"recuo": return _rects([cell_at(rune_at("fluxo")), cell, cell_at(rune_at("brisa"))])
		"igniter": return _rects([cell, board.score_label])
		"reliquia":
			var equipped: Array = []
			for slot in board.relic_slots_container.get_children():
				if slot is SlotUI and slot.item_ui and slot.item_ui.item_data and slot.item_ui.item_data.id == "relic_inferno":
					equipped.append(slot)
			equipped.append(board.score_label)
			return _rects(equipped)
		"extras": return _rects([board.shop_ui.get_node("PurchasableSlotsModifiers/Extra"), board.shop_ui.get_node("PurchasableSlotsPieces/Extra")])
	return []
