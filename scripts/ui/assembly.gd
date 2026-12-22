extends Node2D
## A cosmetic child of the cell. Never move the slot or take input from its contents.
const CARVE := preload("res://scripts/ui/excavate.gd")
const FLIGHT := preload("res://scripts/ui/modifier_flight.gd")

var elapsed := 0.0
var duration := 0.0
var part
var border: Sprite2D
var original: Texture2D
var tint: Color
var slot: SlotUI
var model: GridSlot
var active := true

static func begin(cell: SlotUI, fitting: bool, rank := 0) -> void:
	var title := "FitAssembly" if fitting else "StoneAssembly"
	var last := cell.get_node_or_null(NodePath(title))
	if last:
		last.finish()
		cell.remove_child(last)
	var effect = new()
	effect.name = title
	effect.slot = cell
	effect.model = cell.current_slot_data
	effect.z_index = 1
	effect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cell.add_child(effect)
	effect.start(fitting, rank)

func start(fitting: bool, rank: int) -> void:
	if fitting:
		border = slot.get_node_or_null("ModifierBorder")
		if not border or not border.texture or not border.visible:
			finish()
			return
		# SlotUI keeps the actual equipment bound, even during an unrelated refresh.
		original = border.texture
		tint = border.self_modulate
		border.self_modulate.a = 0.0
		part = FLIGHT.new()
		add_child(part)
		part.configure(original)
		part.position = border.position - Vector2(20, 20)
		duration = 0.82
	else:
		part = CARVE.new()
		add_child(part)
		elapsed = -rank * 0.042
		part.setup(slot, rank)
		part.seek(elapsed)
		duration = 0.74
	slot.visibility_changed.connect(_check_visibility)

func _check_visibility() -> void:
	if not slot.is_visible_in_tree():
		finish()

func _process(delta: float) -> void:
	if not active:
		return
	elapsed += delta
	if elapsed >= duration or slot.current_slot_data != model or not slot.is_unlocked or slot.slot_context != SlotUI.SlotContext.PANEL:
		finish()
		return
	if border and (border.texture != original or not border.visible):
		finish()
		return
	part.seek(elapsed)

func finish() -> void:
	if not active:
		return
	active = false
	if is_instance_valid(border):
		border.self_modulate = tint
	hide()
	queue_free()
