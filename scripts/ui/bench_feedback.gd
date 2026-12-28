extends Node2D
const Assembly := preload("res://scripts/ui/assembly.gd")
## Brief marks in the plane of the board. No hit regions or persistent furniture.
const INK := Color("#8ff8e2")
const PAPER := Color("#fdcbb0")
const OUTLINE := Color("#45293f")

signal gesture_started(kind: StringName)

var shop: Node
var board: Node
var _marks: Array[Dictionary] = []
var _hovered: Control
var _valid_piece := false
var _panel: PanelInstance
var _pending: Array[Vector2i] = []
var _rare: Array = []

func attach(source: Node) -> void:
	shop = source
	board = source.get_parent().get_parent()
	if not board or not board.is_in_group("main_controller"):
		queue_free()
		return
	name = "BenchFeedback"
	z_index = 15
	shop.get_parent().add_child(self)
	set_process(false)
	shop.visibility_changed.connect(_changed_view)
	shop.sell_area.offer_entered.connect(_water)
	if shop._offers:
		shop._offers.renewal_finished.connect(_reveal)
	board.grid_container.child_entered_tree.connect(_bind_slot)
	for slot in board.grid_ui_slots.values():
		_bind_slot(slot)
	get_node("/root/EventBus").planning_action.connect(_planning)
	if shop.visible:
		_reveal()

func _bind_slot(slot: Node) -> void:
	if not slot is SlotUI:
		return
	slot.mount_changed.connect(_mount)
	slot.mount_rejected.connect(_reject)
	slot.piece_target.connect(_destination)
	slot.mouse_entered.connect(_enter.bind(slot))
	slot.mouse_exited.connect(_leave.bind(slot))
	var active: PanelInstance = board._panel_manager.get_active_panel()
	if active == _panel:
		return
	if _panel:
		_panel.slot_unlocked.disconnect(_queue_socket)
		_panel.relic_attached.disconnect(_equip)
		_panel.relic_detached.disconnect(_detaching)
	_panel = active
	if active:
		active.slot_unlocked.connect(_queue_socket)
		active.relic_attached.connect(_equip, CONNECT_DEFERRED)
		active.relic_detached.connect(_detaching)

func _center(item: Control) -> Vector2:
	return (get_global_transform_with_canvas().affine_inverse() * item.get_global_transform_with_canvas() * (item.size * 0.5)).round()

func _detail(id: StringName) -> void:
	get_node("/root/SoundManager").play_detail(id)

func _mark(kind: StringName, pos: Vector2, color: Color, duration := 0.29, end := Vector2.ZERO, delay := 0.0, drawn_by_slot := false) -> void:
	if not is_inside_tree():
		return
	if _marks.size() >= 24:
		_marks.pop_front()
	_marks.append({"kind":kind, "pos":pos, "color":color, "duration":duration, "age":-delay, "end":end, "drawn_by_slot":drawn_by_slot})
	if delay <= 0.0:
		gesture_started.emit(kind)
	set_process(true)
	queue_redraw()

func _changed_view() -> void:
	_marks.clear()
	_hovered = null
	_valid_piece = false
	queue_redraw()
	if shop.visible:
		_water()
		_reveal.call_deferred()
	else:
		_returned.call_deferred()

func _returned() -> void:
	if not shop.visible and board.grid_container.is_visible_in_tree() and board.enter_shop_button.visible:
		_detail(&"water_out")
		_mark(&"return", _center(board.enter_shop_button), PAPER)

func _water() -> void:
	if not shop.visible:
		return
	_detail(&"water_ring" if shop.sell_area._dragging_over else &"water_in")
	_mark(&"water", _center(shop.sell_area), INK, 0.42)

func stock_changed() -> void:
	_rare.clear()

func pedestal(_element: int) -> void:
	stock_changed()
	# The surface now draws the paid wave. Preserve the existing feedback signals.
	gesture_started.emit(&"pedestal")
	gesture_started.emit(&"circle")
	_reveal()

func seal(binding: bool) -> void:
	if not is_inside_tree() or not shop.visible or not shop.relic_seal_button:
		return
	var altar := _center(shop.purchasable_relics_container.get_child(0))
	for crystal: Sprite2D in shop.relic_seal_button.crystals:
		var local := crystal.get_rect().get_center()
		var point := (get_global_transform_with_canvas().affine_inverse() * crystal.get_global_transform_with_canvas() * local).round()
		if binding:
			_mark(&"seal", point, INK, 0.43, altar)
		else:
			_mark(&"unseal", altar, PAPER, 0.43, point)

func sale() -> void:
	if is_inside_tree() and shop.visible:
		_mark(&"sale", _center(shop.sell_area), INK, 0.46, _center(board.money_label))

func full_bag() -> void:
	if not is_inside_tree() or not shop.visible or board.inventory_ui_slots.is_empty():
		return
	_detail(&"bag_full")
	var bounds := Rect2(_center(board.inventory_ui_slots[0]), Vector2.ZERO)
	for slot: SlotUI in board.inventory_ui_slots:
		if slot.is_visible_in_tree():
			bounds = bounds.expand(_center(slot))
	_mark(&"full", bounds.position, PAPER, 0.32, bounds.end)

func _reveal() -> void:
	if not is_inside_tree() or not shop.visible or not shop.shop_manager:
		return
	if shop._offers and shop._offers.renewal_time >= 0:
		return
	var found := []
	var fresh := false
	var offers: Array = shop.shop_manager.available_runes
	for i in mini(offers.size(), shop.purchasable_runes_container.get_child_count()):
		if not offers[i] or offers[i].rarity < GameEnums.Rarity.RARE:
			continue
		found.append(offers[i])
		if offers[i] not in _rare:
			_mark(&"rare", _center(shop.purchasable_runes_container.get_child(i)), PAPER, 0.55)
			fresh = true
	_rare = found
	if fresh:
		_detail(&"rare_offer")

func refused() -> void:
	if is_inside_tree() and shop.visible:
		_mark(&"refused", _center(board.money_label), PAPER, 0.27)

func purchase(item: Variant, origin: Control, free := false) -> void:
	if not is_inside_tree() or not shop.visible or not origin:
		return
	var start := _center(origin)
	if item is RelicInstance:
		_mark(&"altar", start, PAPER)
	elif item is SlotModifierData:
		_mark(&"gear", start, PAPER)
	elif item is SlotPieceInstance:
		_mark(&"gear", start, PAPER)
	elif item is RuneInstance:
		_mark(&"dust", start, PAPER, 0.24)
	if free:
		_mark(&"gift", start, INK, 0.35)
	# Inventory slots are rebuilt by the transaction. Resolve the destination by identity.
	_deliver.call_deferred(item, start)

func _deliver(item: Variant, start: Vector2) -> void:
	if not shop.visible:
		return
	# Duplicate modifier kits share the same resource. Use the newly reserved
	# slot in the existing inventory map instead of the first matching kit.
	if item is SlotModifierData:
		var occurrence: int = board._extra_inventory.modifiers.count(item) - 1
		var key: String = board._make_extra_item_base_key("modifier", item, null) + "#" + str(occurrence)
		var index: int = board._extra_item_slot_map.get(key, -1)
		if index >= 0 and index < board.inventory_ui_slots.size():
			_mark(&"delivery", start, PAPER, 0.32, _center(board.inventory_ui_slots[index]))
			return
	for slot: SlotUI in board.inventory_ui_slots:
		if (slot.rune_ui and slot.rune_ui.rune_instance == item) or (slot.item_ui and (slot.item_ui.item_instance == item or slot.item_ui.item_data == item)):
			_mark(&"delivery", start, INK if item is RuneInstance else PAPER, 0.32, _center(slot))
			return

func upgrade() -> void:
	if not is_inside_tree() or not shop.upgraded_rune_preview_container or not shop.runes_to_upgrade_container:
		return
	var dest := _center(shop.upgraded_rune_preview_container)
	for slot in shop.runes_to_upgrade_container.get_children():
		if slot is SlotUI:
			_mark(&"fusion", _center(slot), INK, 0.36, dest)
	_detail(&"rune_fuse")

func _planning(event: PlanningEvent) -> void:
	if not event.action_success or shop.visible or not board.grid_container.visible:
		return
	if event.action_type in [PlanningEvent.ActionType.PLACE_RUNE, PlanningEvent.ActionType.MOVE_RUNE]:
		var target: SlotUI = board.grid_ui_slots.get(event.destination_location)
		if target and get_viewport().gui_is_dragging():
			_mark(&"dust", _center(target), PAPER, 0.28)
	if event.action_type == PlanningEvent.ActionType.UPGRADE_RUNE:
		var slot: SlotUI = board.grid_ui_slots.get(event.destination_location)
		if slot:
			var center := _center(slot)
			for side in [-1, 1]:
				_mark(&"fusion", center + Vector2(18 * side, 0), INK, 0.32, center)
			_detail(&"rune_fuse")
	if event.action_type != PlanningEvent.ActionType.SWAP_RUNES:
		return
	var a: SlotUI = board.grid_ui_slots.get(event.source_location)
	var b: SlotUI = board.grid_ui_slots.get(event.destination_location)
	if not a or not b or a == b:
		return
	_mark(&"swap", _center(a), PAPER, 0.2, _center(b))
	_mark(&"swap", _center(b), INK, 0.2, _center(a))
	_detail(&"rune_swap")

func _enter(slot: SlotUI) -> void:
	if shop.visible or get_viewport().gui_is_dragging() or not slot.accepts_planning_hover() or not slot.is_unlocked or not slot.current_slot_data or slot.current_slot_data.rune:
		return
	_hovered = slot
	_mark(&"hover", _center(slot), PAPER, 0.23)

func _leave(slot: SlotUI) -> void:
	if _hovered == slot:
		_hovered = null
		queue_redraw()

func _destination(valid: bool) -> void:
	if valid and not _valid_piece:
		_detail(&"socket_ready")
	_valid_piece = valid

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_valid_piece = false
	elif what == NOTIFICATION_DRAG_BEGIN:
		_hovered = null
		queue_redraw()

func _reject(slot: SlotUI) -> void:
	if not shop.visible and slot.is_visible_in_tree():
		_mark(&"blocked", _center(slot), PAPER, 0.24)
		_detail(&"mount_reject")

func _fit_parts(slot: SlotUI) -> void:
	if is_instance_valid(slot) and slot.is_visible_in_tree() and not shop.visible and not slot.is_queued_for_deletion():
		Assembly.begin(slot, true)

func _mount(slot: SlotUI, fitted: bool) -> void:
	if not slot.is_visible_in_tree() or shop.visible:
		return
	# Keep the feedback events. The assembly draws particles at the actual joints.
	if fitted and slot.current_slot_data and slot.current_slot_data.slot and slot.current_slot_data.slot.data and slot.current_slot_data.slot.data.modifier_overlay_texture:
		gesture_started.emit(&"fit")
		_detail(&"modifier_fit")
		gesture_started.emit(&"dust")
		_fit_parts.call_deferred(slot)
		return
	_mark(&"fit" if fitted else &"release", _center(slot), PAPER)
	_detail(&"modifier_fit" if fitted else &"modifier_release")
	if fitted:
		_mark(&"dust", _center(slot), PAPER, 0.24)

func _queue_socket(coord: Vector2i) -> void:
	if _pending.is_empty():
		_open_sockets.call_deferred()
	_pending.append(coord)

func _open_sockets() -> void:
	var cells := _pending
	_pending = []
	# Deferred after the new grid exists, before the first draw of the opened material.
	if not is_inside_tree() or shop.visible or not board.grid_container.is_visible_in_tree():
		return
	var carved := {}
	for i in cells.size():
		var cell: SlotUI = board.grid_ui_slots.get(cells[i])
		if not cell or not cell.is_unlocked or not cell._mana_group or not cell.current_slot_data or not cell.current_slot_data.slot:
			continue
		if cell.current_slot_data.slot.get_meta("can_receive_modifiers", true):
			Assembly.begin(cell, false, i)
			carved[cell] = true
	# New grid children are positioned by their container after the successful drop.
	await get_tree().process_frame
	if not is_inside_tree() or shop.visible or not board.grid_container.visible:
		return
	var cracked := false
	var opened := 0
	for coord in cells:
		var slot: SlotUI = board.grid_ui_slots.get(coord)
		if not slot or not slot.is_unlocked or not slot.current_slot_data:
			continue
		var broken: bool = not slot.current_slot_data.slot.get_meta("can_receive_modifiers", true)
		var delay := opened * 0.045
		var point := _center(slot)
		_mark(&"crack" if broken else &"open", point, OUTLINE if broken else PAPER, 0.38, Vector2.ZERO, delay, carved.has(slot))
		_mark(&"dust", point, PAPER, 0.32, Vector2.ZERO, delay, carved.has(slot))
		_mark(&"current", point, INK, 0.47, Vector2.ZERO, delay + 0.055, carved.has(slot))
		cracked = cracked or broken
		opened += 1
	if opened:
		_detail(&"socket_crack" if cracked else &"socket_open")

# A move detaches and reattaches synchronously. Resolve it once the final
# socket order and the inventory are visible, without inventing a second sale.
func _detaching(relic: RefCounted) -> void:
	if shop.visible:
		return
	for slot: SlotUI in board._relic_slot_uis:
		if slot._relic_instance == relic:
			_finish_release.call_deferred(relic, _center(slot))
			return

func _finish_release(relic: RefCounted, start: Vector2) -> void:
	if shop.visible or not board.grid_container.visible:
		return
	for slot: SlotUI in board._relic_slot_uis:
		if slot._relic_instance == relic:
			if _center(slot) != start:
				_mark(&"transfer", start, INK, 0.28, _center(slot))
			return
	for slot: SlotUI in board.inventory_ui_slots:
		if slot.item_ui and slot.item_ui.item_instance == relic:
			_mark(&"relic_return", start, INK, 0.35, _center(slot))
			_detail(&"relic_release")
			return

func _equip(relic: RefCounted) -> void:
	if shop.visible:
		return
	for slot: SlotUI in board._relic_slot_uis:
		if slot._relic_instance == relic:
			_mark(&"equip", _center(slot), INK, 0.35)
			_detail(&"relic_fit")
			break

func _process(delta: float) -> void:
	for i in range(_marks.size()-1, -1, -1):
		var mark := _marks[i]
		if mark.age < 0.0 and mark.age + delta >= 0.0:
			gesture_started.emit(mark.kind)
		mark.age += delta
		if mark.age >= mark.duration:
			_marks.remove_at(i)
	set_process(not _marks.is_empty())
	queue_redraw()

func _draw() -> void:
	for mark in _marks:
		if mark.age < 0.0 or mark.drawn_by_slot:
			continue
		var t: float = mark.age / mark.duration
		var p: Vector2 = mark.pos
		var color: Color = mark.color
		color.a *= minf(1.0, (1.0-t)*3.0)
		match mark.kind:
			&"water", &"circle":
				var radius := lerpf(8, 98 if mark.kind == &"circle" else 60, t)
				for j in 48:
					var dir := Vector2.from_angle(j*TAU/48.0)
					var q := p + (dir * Vector2(radius, radius * 0.68)).round()
					draw_rect(Rect2(q, Vector2(2, 1)), color)
			&"current":
				# Trace the inside of the new socket, preserving the shared water
				# field's authored phase, topology and perfectly periodic loop.
				for j in 7:
					var angle := TAU * t - 0.15*j
					var d := Vector2.from_angle(angle)
					var q := p + (d * 10.0 / maxf(absf(d.x), absf(d.y))).round()
					draw_rect(Rect2(q, Vector2(2, 1)), Color(color, color.a * (1.0 - j*0.115)))
			&"dust":
				for j in 7:
					var dir := Vector2.from_angle(TAU * j / 7.0)
					var q := p + dir * (9.0 + (6 + j % 4) * t)
					q.y += 6*t*t - 4*t
					draw_rect(Rect2(q.round(), Vector2(2 if j%3 == 0 else 1, 1)), color)
			&"full":
				var wobble := roundf(2.0*sin(4.0*PI*t))
				for sx in [-1, 1]:
					for sy in [-1, 1]:
						var q := Vector2(p.x if sx < 0 else mark.end.x, p.y if sy < 0 else mark.end.y)
						q += Vector2(sx * 11 + wobble, sy * 9)
						draw_line(q, q - Vector2(6 * sx, 0), color)
						draw_line(q, q - Vector2(0, 6 * sy), color)
			&"gear", &"blocked":
				var shake := roundf(2.0*sin(4.0*PI*t)) if mark.kind != &"gear" else 0.0
				var close := 14 if mark.kind != &"gear" else roundi(16.0 - 8.0*sin(t * PI))
				for side in [-1, 1]:
					for j in [-1, 1]:
						var q := p + Vector2(side*close + shake, j*5)
						draw_rect(Rect2(q, Vector2(2,5)), color)
			&"swap", &"fusion", &"delivery", &"transfer", &"relic_return", &"sale", &"seal", &"unseal":
				var dir: Vector2 = mark.end - p
				var arc := dir.normalized().orthogonal() * minf(dir.length()*0.13, 16)
				for j in 4:
					var u := maxf(0, t - j*0.025)
					var q := p + dir * smoothstep(0, 1, u) + arc * sin(u*PI)
					draw_rect(Rect2(q.round()-Vector2.ONE, Vector2.ONE * (3 if j == 0 else 1)), color)
				if mark.kind in [&"delivery", &"sale", &"relic_return"] and t > 0.72:
					for corner in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
						var edge: Vector2 = mark.end + corner * roundf(7 + (t-0.72)*26)
						draw_rect(Rect2(edge, Vector2(2, 2)), color)
			&"crack":
				var path := PackedVector2Array([Vector2(-12,-16),Vector2(-3,-6),Vector2(-7,0),Vector2(3,5),Vector2(0,8),Vector2(8,16)])
				for j in mini(path.size()-1, ceili(t*8)):
					draw_line(p + path[j], p + path[j+1], color)
			&"refused":
				for i in 3:
					var q := p + Vector2((i-1)*12, 10 - roundf(sin(PI*t)*4))
					draw_rect(Rect2(q, Vector2(2,2)), color)
			_:
				if mark.kind == &"hover" and (not is_instance_valid(_hovered) or _center(_hovered) != p):
					continue
				var radius := lerpf(6, 18, t)
				if mark.kind in [&"fit", &"equip", &"altar", &"gift"]:
					radius = lerpf(20, 13, t)
				elif mark.kind in [&"hover", &"rare"]:
					radius = lerpf(18, 16, t)
				for sign_x in [-1, 1]:
					for sign_y in [-1, 1]:
						var q := p + Vector2(sign_x, sign_y) * roundf(radius)
						draw_line(q, q - Vector2(sign_x * 4, 0), color)
						draw_line(q, q - Vector2(0, sign_y * 4), color)
