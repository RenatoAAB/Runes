class_name SlotUI
extends PanelContainer
const MODIFIER_REVEAL_HOLD = preload("res://scripts/ui/modifier_reveal_hold.gd")
const MODIFIER_PRESENTER = preload("res://scripts/ui/modifier_activation_presenter.gd")
var modifier_activation_presenter: Node

## Visual representation of a GridSlot or Inventory Slot.
## Handles the Drop part of Drag & Drop for both runes and slots.
## Supports multi-effect visualization when multiple effects target this slot.
## Also supports ExtraInventory items (relics, modifiers, pieces) via ItemUI.
## Grid slots can be in two states:
##   - UNLOCKED: Can hold runes, can receive modifiers
##   - LOCKED: Empty space, can receive slot pieces to unlock

const LOOP_HEAT := preload("res://scripts/ui/juice/loop_heat.gd")
var _loop_heat: Node2D
const SOUL_PRESENTATION := preload("res://scripts/ui/soul_presentation.gd")
var _soul_marker: SOUL_PRESENTATION

signal rune_dropped(source_rune: RuneInstance, target_slot_ui: SlotUI, source_slot_ui: SlotUI)
signal slot_type_dropped(source_slot: SlotInstance, target_slot_ui: SlotUI, source_slot_ui: SlotUI)
signal extra_item_dropped(item_type: String, item_data: Variant, item_instance: Variant, target_slot_ui: SlotUI)
signal modifier_dropped(modifier: SlotModifierData, target_slot_ui: SlotUI)
signal piece_dropped(piece: SlotPieceInstance, target_slot_ui: SlotUI)
signal relic_slot_dropped(relic: RelicInstance, target_slot_ui: SlotUI, source_slot_ui: SlotUI)
signal relic_slot_clicked(relic: RelicInstance)
signal mount_changed(slot: SlotUI, fitted: bool)
signal piece_target(valid: bool)
signal mount_rejected(slot: SlotUI)
var _blocked_mount := false
var _released_here := false

var _mounted := {}

## Context type that defines which sprite this slot displays.
enum SlotContext { PANEL, RELIC, INVENTORY, SHOP }

@export_group("Slot Sprites")
@export var texture_panel_empty: Texture2D    ## Unlocked panel slot (no modifier)
@export var texture_panel_modified: Texture2D ## Panel slot that has a slot modifier
@export var texture_panel_locked: Texture2D   ## Locked expansion panel slot
@export var texture_relic: Texture2D          ## Relic container slot
@export var texture_inventory: Texture2D      ## Inventory slot
@export var texture_shop: Texture2D           ## Shop slot

## Current visual context — call set_slot_context() to change it.
var slot_context: SlotContext = SlotContext.PANEL
## Reference to the Sprite2D child that shows the slot frame.
var _slot_sprite: Sprite2D = null
var _base_slot_texture: Texture2D = null
var _modifier_overlay: Sprite2D = null
var _modifier_icon: Sprite2D = null
var _item_kit_hides_base := false
var _default_sprite_position := Vector2.ZERO
var _modifier_visual_offset := Vector2.ZERO
var _modifier_texture_cache: Dictionary = {}
var _warm_visible := false
var _mana_group: ManaPieceVisual
var _mana_material: ShaderMaterial
const BronzeFrame = preload("res://scripts/ui/bronze_frame.gd")
const MANA_SHADER = preload("res://scripts/ui/shaders/piece_mana_flow.gdshader")

# If part of the grid, this will be set.
var grid_coord: Vector2i = Vector2i(-1, -1)
# If part of the inventory, this might be the index.
var inventory_index: int = -1
# If this UI represents a slot type in inventory/shop
var is_slot_type_ui: bool = false
# Whether this slot is unlocked (can hold runes) or locked (empty space for pieces)
var is_unlocked: bool = true
# Whether this slot acts as a relic container
var is_relic_slot: bool = false
var relic_slot_index: int = 0
var relic_panel_index: int = 0
var _relic_instance: RelicInstance = null

var rune_ui: RuneUI
var item_ui: ItemUI  # For extra inventory items
var multi_effect_overlay: MultiEffectOverlay
var buff_rect: ColorRect
var residue_visual: ResidueVisual
var slot_type_label: Label  # Shows multiplier badge

var current_slot_data: GridSlot

# Track which effect indices are currently highlighting this slot
var _current_effect_indices: Array = []
var _effect_preview_role: String = ""

@export var tooltip_label_settings: LabelSettings

func _ready() -> void:
	set_process_input(false)
	clip_contents = true

	# Get the sprite child and clear the PanelContainer background fill
	_slot_sprite = get_node_or_null("Sprite2D")
	if _slot_sprite:
		_default_sprite_position = _slot_sprite.position
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if _slot_sprite and _slot_sprite.texture:
		_base_slot_texture = _slot_sprite.texture
	elif texture_panel_empty:
		_base_slot_texture = texture_panel_empty
	_prepare_context_fallback_textures()

	_modifier_overlay = Sprite2D.new()
	_modifier_overlay.name = "ModifierBorder"
	_modifier_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_modifier_overlay.z_index = 1
	add_child(_modifier_overlay)
	resized.connect(_position_modifier_overlay)
	_position_modifier_overlay()
	modifier_activation_presenter=MODIFIER_PRESENTER.new()
	modifier_activation_presenter.name="ModifierActivationPresenter"
	add_child(modifier_activation_presenter)

	# Create buff overlay (persistent state)
	buff_rect = ColorRect.new()
	buff_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	buff_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buff_rect.color = Color(0, 0, 0, 0)
	add_child(buff_rect)

	# Create residue visual overlay (shader effects for mana residue/anomaly)
	residue_visual = ResidueVisual.new()
	residue_visual.z_index = 2  # Same plane as runes; tree order keeps residue above them.
	residue_visual.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(residue_visual)

	# Create multi-effect overlay (preview/interaction) - replaces old highlight_rect
	multi_effect_overlay = MultiEffectOverlay.new()
	multi_effect_overlay.z_index = 3
	multi_effect_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(multi_effect_overlay)
	
	# Ensure order: Sprite background -> Buff -> Residue/Rune/Item -> MultiEffectOverlay on top.
	if _slot_sprite:
		move_child(_slot_sprite, 0)
	move_child(buff_rect, 1)
	move_child(residue_visual, -1)
	move_child(multi_effect_overlay, -1)
	
	mouse_entered.connect(self._on_mouse_entered)
	mouse_exited.connect(self._on_mouse_exited)
	
	# Apply initial sprite based on slot context
	_refresh_slot_sprite()


func set_loop_heat(repeats: int) -> void:
	if repeats <= 0 or not is_instance_valid(rune_ui):
		if is_instance_valid(_loop_heat):
			if _mana_material:
				_mana_material.set_shader_parameter("loop_churn", 0.0)
			if is_instance_valid(rune_ui):
				rune_ui.loop_heat = 0.0
			_loop_heat.hide()
			_loop_heat.queue_free()
			_loop_heat = null
		return
	if not is_instance_valid(_loop_heat):
		_loop_heat = LOOP_HEAT.new()
		add_child(_loop_heat)
	_loop_heat.position = (size * 0.5).floor()
	_loop_heat.update_heat(repeats, grid_coord)


func _input(event: InputEvent) -> void:
	# Use the actual release in this canvas. A cancelled drag, or the system
	# pointer outside a SubViewport, must not count as an invalid mount.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		_released_here = Rect2(Vector2.ZERO, size).has_point(point)

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		if _blocked_mount and _released_here and not get_viewport().gui_is_drag_successful():
			mount_rejected.emit(self)
		set_process_input(false)
		_released_here = false
		_blocked_mount = false
		if multi_effect_overlay:
			multi_effect_overlay.set_drop_state(-1)
		# Restoring the RuneUI mouse filter does not guarantee another enter signal.
		# Wait until all drag-end notifications and queued replacements have settled.
		call_deferred("_restore_rune_hover_after_drag")
		var mc = get_tree().get_first_node_in_group("main_controller")
		if mc and mc.has_method("clear_piece_drag_preview"):
			mc.clear_piece_drag_preview()


func _restore_rune_hover_after_drag() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree() or not is_visible_in_tree() or get_viewport().gui_is_dragging():
		return
	if not is_instance_valid(rune_ui) or rune_ui.is_queued_for_deletion():
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered == rune_ui or hovered == self:
		rune_ui._on_mouse_entered()


## Set whether this slot is unlocked (can hold runes) or locked (empty expansion space)
func set_locked_state(unlocked: bool) -> void:
	is_unlocked = unlocked
	_update_locked_visual()
	_sync_soul_marker()


## Update the visual appearance based on locked/unlocked state
func _update_locked_visual() -> void:
	_refresh_slot_sprite()


## Set the slot context to switch which sprite is displayed.
func set_slot_context(context: SlotContext) -> void:
	slot_context = context
	_refresh_slot_sprite()
	_sync_soul_marker()


## Refresh the sprite texture based on current context and unlock state.
func _refresh_slot_sprite() -> void:
	_clear_mana_visual()
	if not _slot_sprite:
		return
	_clear_modifier_icon()
	_modifier_visual_offset = Vector2.ZERO
	_set_modifier_overlay(null)
	_slot_sprite.self_modulate = Color.WHITE
	match slot_context:
		SlotContext.RELIC:
			_slot_sprite.texture = texture_relic if texture_relic else texture_panel_empty
		SlotContext.INVENTORY:
			_slot_sprite.texture = texture_inventory
		SlotContext.SHOP:
			_slot_sprite.texture = texture_shop if texture_shop else texture_panel_empty
		SlotContext.PANEL:
			if not is_unlocked:
				_slot_sprite.texture = texture_panel_locked if texture_panel_locked else texture_panel_empty
			else:
				_slot_sprite.texture = texture_panel_empty
	_bind_mana_visual(current_slot_data)


## Border pixels may extend beyond the cell; input controls remain 40px.
## Separate z-order keeps later opaque neighbor bases from covering the border.
static func mounted_art(cell: GridSlot) -> Texture2D:
	if not cell or not cell.slot or not cell.slot.data:
		return null
	var data := cell.slot.data
	var equipment := cell.slot.get_applied_modifier_data()
	if equipment and equipment.is_anomalous:
		return SlotModifierData.ANOMALOUS_ART.texture_for(data.id, true, data.modifier_overlay_texture)
	return data.modifier_overlay_texture


func _set_modifier_overlay(data: SlotData, cell: GridSlot = null) -> void:
	if data:
		_clear_modifier_icon()
	if _modifier_overlay:
		_modifier_overlay.texture = mounted_art(cell) if cell else (data.modifier_overlay_texture if data else null)
		_modifier_overlay.visible = _modifier_overlay.texture != null
	_position_modifier_overlay()
	_update_modifier_clipping()


func _position_modifier_overlay() -> void:
	if _modifier_icon:
		_modifier_icon.position = (size * 0.5).floor()
	if _modifier_overlay:
		_modifier_overlay.position = (size * 0.5).floor() + _modifier_visual_offset
		if _slot_sprite:
			_slot_sprite.position = _modifier_overlay.position if _modifier_overlay.texture else _default_sprite_position


## Composition offset only: never moves the Control, tooltip anchor or hitbox.
func set_modifier_visual_offset(offset: Vector2) -> void:
	_modifier_visual_offset = offset.round()
	_position_modifier_overlay()


func _update_modifier_clipping() -> void:
	var border_visible := _modifier_overlay != null and _modifier_overlay.texture != null
	var item_border := is_instance_valid(item_ui) and item_ui.has_modifier_border()
	var hide_inventory_base := slot_context == SlotContext.INVENTORY and is_instance_valid(item_ui) and (item_ui.has_modifier_icon() or item_ui.item_type == ItemUI.ItemType.PIECE)
	if _slot_sprite and (hide_inventory_base or _item_kit_hides_base):
		_slot_sprite.visible = not hide_inventory_base
	_item_kit_hides_base = hide_inventory_base
	# Shop kits can extend one opaque pixel beyond the23x19 click area.
	clip_contents = not (border_visible or item_border or _modifier_icon != null)


func set_modifier_icon_display(icon: Texture2D) -> void:
	set_shop_kit_display(icon, &"ModifierKit")


## The native artwork can overhang the slot without expanding its click or tooltip area.
func set_shop_kit_display(icon: Texture2D, kit_name: StringName, texture_offset := Vector2.ZERO) -> void:
	clear_display()
	if not icon:
		return
	_modifier_icon = Sprite2D.new()
	_modifier_icon.name = kit_name
	_modifier_icon.offset = texture_offset
	_modifier_icon.texture = icon
	_modifier_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_modifier_icon)
	if _slot_sprite:
		_slot_sprite.visible = false
	_position_modifier_overlay()
	_update_modifier_clipping()


func _clear_modifier_icon() -> void:
	if not _modifier_icon:
		return
	_modifier_icon.hide()
	_modifier_icon.queue_free()
	_modifier_icon = null
	if _slot_sprite:
		_slot_sprite.visible = true


func _prepare_context_fallback_textures() -> void:
	if not _base_slot_texture:
		if texture_panel_empty:
			_base_slot_texture = texture_panel_empty
		else:
			return

	if not texture_panel_empty:
		texture_panel_empty = _base_slot_texture
	if not texture_panel_locked:
		texture_panel_locked = _build_tinted_texture(_base_slot_texture, Color(0.45, 0.45, 0.5, 1.0), 0.7)
	if not texture_inventory:
		texture_inventory = _build_tinted_texture(_base_slot_texture, Color(0.45, 0.95, 0.7, 1.0), 1.0)
	if not texture_relic:
		texture_relic = _build_tinted_texture(_base_slot_texture, Color(0.95, 0.85, 0.35, 1.0), 1.0)
	if not texture_shop:
		texture_shop = _build_tinted_texture(_base_slot_texture, Color(0.55, 0.78, 1.0, 1.0), 1.0)
	if not texture_panel_modified:
		texture_panel_modified = _build_tinted_texture(_base_slot_texture, Color(1.0, 0.82, 0.45, 1.0), 1.0)


func _build_tinted_texture(source: Texture2D, tint: Color, brightness: float = 1.0) -> Texture2D:
	if not source:
		return null
	var image := source.get_image()
	if image == null:
		return source
	image.convert(Image.FORMAT_RGBA8)
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel := image.get_pixel(x, y)
			if pixel.a <= 0.01:
				continue
			var mixed := Color(
				clampf(pixel.r * tint.r * brightness, 0.0, 1.0),
				clampf(pixel.g * tint.g * brightness, 0.0, 1.0),
				clampf(pixel.b * tint.b * brightness, 0.0, 1.0),
				pixel.a
			)
			image.set_pixel(x, y, mixed)
	return ImageTexture.create_from_image(image)


func _get_modifier_texture(slot_data: SlotData, modifier_key: String = "") -> Texture2D:
	if not slot_data:
		return texture_panel_modified
	if slot_data.texture:
		return slot_data.texture

	var key := modifier_key
	if key.is_empty():
		key = slot_data.id if not slot_data.id.is_empty() else slot_data.slot_name
	if key.is_empty() or not _base_slot_texture:
		return texture_panel_modified

	if _modifier_texture_cache.has(key):
		return _modifier_texture_cache[key] as Texture2D

	var hue := float(abs(key.hash()) % 360) / 360.0
	var generated := _build_tinted_texture(_base_slot_texture, Color.from_hsv(hue, 0.55, 1.0, 1.0), 1.0)
	_modifier_texture_cache[key] = generated
	return generated


## Sets effect highlighting using the new multi-effect system.
## Pass an array of effect indices to show, or empty array to clear.
func set_effect_highlight(effect_indices: Array) -> void:
	_current_effect_indices = effect_indices.duplicate()
	if multi_effect_overlay:
		multi_effect_overlay.set_effect_indices(effect_indices)

## Sets condition highlight (green border).
func set_condition_highlight(has_condition: bool) -> void:
	if multi_effect_overlay:
		multi_effect_overlay.set_condition_highlight(has_condition)

## Sets value source highlight (dashed border in effect color).
func set_value_source_highlight(effect_indices: Array) -> void:
	if multi_effect_overlay:
		multi_effect_overlay.set_value_source_indices(effect_indices)


func set_effect_preview_role(role_text: String) -> void:
	_effect_preview_role = role_text.strip_edges()

## Legacy method for backwards compatibility - converts single color to effect index.
## Deprecated: use set_effect_highlight instead.
func set_highlight(color: Color) -> void:
	if color.a < 0.01:
		set_effect_highlight([])
	else:
		# For legacy support, we can't determine the exact effect index
		# So we just use index 0 for any non-clear color
		set_effect_highlight([0])

## Returns the current effect indices highlighting this slot.
func get_effect_indices() -> Array:
	return _current_effect_indices.duplicate()

func set_buff_highlight(color: Color) -> void:
	if buff_rect:
		buff_rect.color = color

func _sync_soul_marker() -> void:
	var on_board := slot_context == SlotContext.PANEL and is_unlocked and current_slot_data != null
	var loose := on_board and current_slot_data.loose_souls > 0
	var living: RuneInstance
	if on_board and is_instance_valid(rune_ui) and rune_ui.rune_instance == current_slot_data.rune:
		if current_slot_data.rune and current_slot_data.rune.alive:
			living = current_slot_data.rune
	if not _soul_marker and (loose or living):
		_soul_marker = SOUL_PRESENTATION.new()
		_soul_marker.name = "LooseSoul"
		add_child(_soul_marker)
	if _soul_marker:
		_soul_marker.refresh(living, loose)

func update_slot_info(slot: GridSlot) -> void:
	_clear_mana_visual()
	if slot_context == SlotContext.PANEL and slot and slot.slot:
		var mounted: Dictionary = slot.slot.get_meta("applied_modifiers", {})
		if current_slot_data == slot and _mounted != mounted:
			mount_changed.emit(self, not mounted.is_empty())
		_mounted = mounted.duplicate()
	current_slot_data = slot
	if has_node("StoneCasing"):
		get_node("StoneCasing").bind_slot(slot)
	_sync_soul_marker()
	if modifier_activation_presenter:modifier_activation_presenter.refresh()
	if is_instance_valid(rune_ui):_sync_modifier_reveal(rune_ui.rune_instance)
	if not slot:
		set_buff_highlight(Color(0, 0, 0, 0))
		if residue_visual:
			residue_visual.clear()
		if slot_context == SlotContext.PANEL:
			_refresh_slot_sprite()
		return

	if slot_context == SlotContext.PANEL and slot.slot and is_unlocked:
		var modifier_key := slot.slot.slot_modifier_id
		if modifier_key.is_empty():
			var applied_modifiers = slot.slot.get_meta("applied_modifiers", {})
			if applied_modifiers is Dictionary and applied_modifiers.size() > 0:
				modifier_key = String(applied_modifiers.keys()[0])

		if not modifier_key.is_empty() or (slot.slot.data and slot.slot.data.id != "default"):
			_set_modifier_overlay(slot.slot.data, slot)
			var modifier_texture := _get_modifier_texture(slot.slot.data, modifier_key)
			if _slot_sprite and modifier_texture:
				_slot_sprite.texture = modifier_texture
				if slot.slot.data and slot.slot.data.color_tint != Color.WHITE:
					_slot_sprite.self_modulate = slot.slot.data.color_tint
				else:
					_slot_sprite.self_modulate = Color.WHITE
		else:
			_refresh_slot_sprite()
	
	_bind_mana_visual(slot)

	# Update residue visual overlay
	if residue_visual and slot.slot:
		var aura_source := slot.slot if slot_context == SlotContext.PANEL else null
		residue_visual.update_residues(slot.slot.get_residue_ids(), slot.slot.mana_residue_count(), aura_source)
	elif residue_visual:
		residue_visual.clear()
	
	# Update visual based on slot properties
	var highlight_color = Color(0, 0, 0, 0)
	
	# Stone already has a surface. Keep the generic blue tint for other states.
	for state in slot.active_states:
		if state not in ["petrified", SlotInstance.RESIDUE_PREFIX + "petrified", SlotInstance.RESIDUE_PREFIX + "mana_residue", SlotInstance.RESIDUE_PREFIX + "mana_anomaly"]:
			highlight_color = Color(0.2, 0.2, 1.0, 0.3)
			break
	
	# Check for slot multiplier bonus
	if slot.get_multiplier() > 1.0:
		highlight_color = Color(0.8, 0.6, 0.0, 0.3)  # Gold for multiplier
	elif slot.get_multiplier() < 1.0:
		highlight_color = Color(0.5, 0.0, 0.0, 0.3)  # Red for penalty
	
	# Check for special properties
	if slot.preserves_charges():
		highlight_color = Color(0.0, 0.8, 0.4, 0.3)  # Green for preserve
	
	if slot.get_trigger_count() > 1:
		highlight_color = Color(0.6, 0.0, 0.8, 0.3)  # Purple for repeater
	
	set_buff_highlight(highlight_color)
	if modifier_activation_presenter:modifier_activation_presenter.refresh()

func accepts_planning_hover() -> bool:
	if slot_context != SlotContext.PANEL:
		return true
	var game := get_tree().get_first_node_in_group("game_manager") as GameManager
	return not game or game.current_phase == GameEnums.GamePhase.PLANNING or get_tree().paused

func _on_mouse_entered() -> void:
	# While dragging, the carried rune owns effect feedback; don't replace it
	# with the hovered destination's occupant or tooltip.
	if get_viewport().gui_is_dragging() or not accepts_planning_hover():
		return
	if slot_context == SlotContext.PANEL and current_slot_data and current_slot_data.rune:
		var highlighter = get_tree().get_first_node_in_group("grid_highlighter")
		if highlighter and highlighter.has_method("highlight_rune_effects"):
			highlighter.highlight_rune_effects(current_slot_data.rune, current_slot_data)

	# Handle shop item tooltip first
	if _shop_mode and _shop_item_data:
		_show_shop_item_tooltip()
		return
	
	if not current_slot_data:
		return
	
	var text = TooltipBuilder.build_slot_tooltip(current_slot_data)
	if slot_context == SlotContext.PANEL and not _effect_preview_role.is_empty():
		if text.strip_edges().length() > 0:
			text = "[color=#FFD66B][b]%s[/b][/color]\n%s" % [_effect_preview_role, text]
		else:
			text = "[color=#FFD66B][b]%s[/b][/color]" % _effect_preview_role
	
	if text.strip_edges().length() > 0:
		var tooltip_manager = get_tree().get_first_node_in_group("tooltip_manager")
		if tooltip_manager:
			tooltip_manager.set_board_slot(current_slot_data, text, _effect_preview_role if slot_context == SlotContext.PANEL else "")

func _on_mouse_exited() -> void:
	set_process_input(false)
	_blocked_mount = false
	if multi_effect_overlay:
		multi_effect_overlay.set_drop_state(-1)
	var tooltip_manager = get_tree().get_first_node_in_group("tooltip_manager")
	if tooltip_manager:
		tooltip_manager.clear_slot_tooltip()
		if tooltip_manager.has_method("hide_item_tooltip"):
			tooltip_manager.hide_item_tooltip()
		tooltip_manager.hide_tooltip()

	if slot_context == SlotContext.PANEL:
		var highlighter = get_tree().get_first_node_in_group("grid_highlighter")
		if highlighter and highlighter.has_method("clear_highlights") and not get_viewport().gui_is_dragging():
			highlighter.clear_highlights()


## Handle click on relic slots to remove the relic
func _gui_input(event: InputEvent) -> void:
	if not is_relic_slot or not _relic_instance:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		relic_slot_clicked.emit(_relic_instance)


## Handle dragging relics out of relic slots
func _get_drag_data(_at_position: Vector2) -> Variant:
	if not is_relic_slot or not _relic_instance:
		return null

	# Check phase
	var game_manager = get_tree().get_first_node_in_group("game_manager")
	if game_manager:
		if game_manager.current_phase == GameEnums.GamePhase.BATTLE or game_manager.current_phase == GameEnums.GamePhase.RESOLUTION:
			return null

	# Create preview
	var preview = TextureRect.new()
	if _relic_instance.data and _relic_instance.data.icon:
		preview.texture = _relic_instance.data.icon
		preview.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	preview.custom_minimum_size = Vector2(48, 48)
	preview.size = Vector2(48, 48)
	preview.modulate = Color(1, 1, 1, 0.7)

	var control = Control.new()
	control.add_child(preview)
	preview.position = -0.5 * preview.size
	set_drag_preview(control)

	# Start breathing animation on the preview
	var juice = get_node_or_null("/root/JuiceManager")
	if juice:
		juice.start_breathing_on_preview(preview)

	return {
		"source_ui": self,
		"source_type": "relic_slot",
		"relic_instance": _relic_instance,
		"item_type": "relic",
		"item_instance": _relic_instance,
		"panel_index": relic_panel_index,
		"slot_index": relic_slot_index
	}


func set_rune(rune: RuneInstance) -> void:
	# If this is a relic slot, ignore rune set calls
	if is_relic_slot:
		return
	if slot_context == SlotContext.PANEL and is_visible_in_tree() and accepts_planning_hover():
		var viewport := get_viewport()
		var hovered := viewport.gui_get_hovered_control()
		if hovered and (hovered == self or hovered == rune_ui) and not viewport.gui_is_dragging():
			if not get_tree().process_frame.is_connected(_refresh_replaced_rune_hover):
				get_tree().process_frame.connect(_refresh_replaced_rune_hover, CONNECT_ONE_SHOT)
	# Clear existing UI
	if rune_ui:
		rune_ui.soul_offset = Vector2.ZERO
		rune_ui.queue_free()
		rune_ui = null
	if item_ui:
		item_ui.visible = false
		item_ui.queue_free()
		item_ui = null
	_update_modifier_clipping()
	if _placeholder_label:
		_placeholder_label.visible = false
	
	if rune:
		# Create new RuneUI
		# In a real project, we would instantiate a PackedScene.
		# For this script-only task, we create it programmatically.
		rune_ui = RuneUI.new()
		rune_ui.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rune_ui.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		rune_ui.custom_minimum_size = Vector2(32, 32)
		rune_ui.z_index = 2  # Above mounted equipment; below targeting overlay (3).
		add_child(rune_ui)
		rune_ui.setup(rune)
		_sync_modifier_reveal(rune)
		# Keep overlay above all visuals for clear targeting/condition feedback.
		if residue_visual:
			move_child(residue_visual, -1)
		if multi_effect_overlay:
			move_child(multi_effect_overlay, -1)
	var casing := get_node_or_null("StoneCasing")
	if casing:
		casing.bind_rune(rune_ui)
	_sync_soul_marker()

func _refresh_replaced_rune_hover() -> void:
	if not is_visible_in_tree() or not accepts_planning_hover():
		return
	var viewport := get_viewport()
	if viewport.gui_is_dragging() or Input.get_mouse_button_mask() != 0:
		return
	if not Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position()):
		return
	# The old face may already be freed. Re-hit-test this viewport at its
	# current pointer so exits, replacement tooltips and input occlusion stay native.
	var motion := InputEventMouseMotion.new()
	motion.position = viewport.get_mouse_position()
	motion.global_position = motion.position
	viewport.push_input(motion, true)

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	
	# Relic slots accept relic data only
	if is_relic_slot:
		if _relic_instance != null:
			return false  # Already has a relic
		var relic := data.get("relic_instance", data.get("item_instance")) as RelicInstance
		var controller := get_tree().get_first_node_in_group("main_controller") as MainController
		return controller != null and controller.can_equip_relic(relic, relic_panel_index)

	# Can drop rune instances only on UNLOCKED slots
	if data.has("rune_instance") and not data.has("source_type"):
		var accepted := _can_drop_rune(data)
		if get_viewport().gui_is_dragging() and multi_effect_overlay:
			multi_effect_overlay.set_drop_state(1 if accepted else 0)
		return accepted
	
	# Can drop relics FROM relic slots back to inventory (other_inventory slots only)
	if data.get("source_type") == "relic_slot" and data.has("relic_instance"):
		return _is_inventory_drop_target_empty()
	
	# Can drop slot types (for replacing slot on grid) on UNLOCKED slots
	if data.has("slot_instance") and grid_coord != Vector2i(-1, -1):
		return is_unlocked
	
	# Can drop MODIFIERS on UNLOCKED grid slots
	if data.has("modifier_data") and grid_coord != Vector2i(-1, -1):
		var modifier := data.get("modifier_data") as SlotModifierData
		var valid := is_unlocked and current_slot_data != null and current_slot_data.slot != null and modifier != null and modifier.can_apply_to_slot(current_slot_data.slot)
		if get_viewport().gui_is_dragging():
			_blocked_mount = not valid
			set_process_input(_blocked_mount)
			if multi_effect_overlay:
				multi_effect_overlay.set_drop_state(1 if valid else 0)
		return valid
	
	# Can drop PIECES on LOCKED grid slots (to expand the panel)
	if data.has("piece_data") and grid_coord != Vector2i(-1, -1):
		# Request drag preview highlighting on the grid
		var mc = get_tree().get_first_node_in_group("main_controller")
		if mc and mc.has_method("show_piece_drag_preview"):
			mc.show_piece_drag_preview(data.get("piece_instance"), data["piece_data"], grid_coord)

		# Validity must be based on the actual piece shape placement, not anchor slot state.
		if mc and mc.has_method("can_place_piece_at_coord"):
			var valid: bool = mc.can_place_piece_at_coord(data.get("piece_instance"), data["piece_data"], grid_coord)
			if get_viewport().gui_is_dragging():
				_blocked_mount = not valid
				set_process_input(_blocked_mount)
			piece_target.emit(valid)
			return valid
		return not is_unlocked
	
	return false


func _can_drop_rune(data: Dictionary) -> bool:
	var game_manager = get_tree().get_first_node_in_group("game_manager")
	if game_manager and game_manager.current_phase in [GameEnums.GamePhase.BATTLE, GameEnums.GamePhase.RESOLUTION]:
		return false
	var source = data.get("source_ui")
	var source_slot: SlotUI = source.get_parent() as SlotUI if is_instance_valid(source) else null
	if not source_slot or source_slot.slot_context == SlotContext.SHOP:
		return false
	if source_slot.current_slot_data and source_slot.current_slot_data.slot and source_slot.current_slot_data.slot.is_petrified():
		return false
	if slot_context == SlotContext.INVENTORY:
		return _is_inventory_drop_target_empty()
	if slot_context != SlotContext.PANEL or not is_unlocked:
		return false
	if current_slot_data and current_slot_data.rune:
		# Inventory placement cannot replace a rune; grid movement may swap.
		if source_slot.grid_coord == Vector2i(-1, -1):
			return false
		if current_slot_data.slot and current_slot_data.slot.is_petrified():
			return false
	return true


func _is_inventory_drop_target_empty() -> bool:
	if slot_context != SlotContext.INVENTORY:
		return false
	if grid_coord != Vector2i(-1, -1):
		return false
	if inventory_index != -1:
		return false
	if has_extra_item():
		return false
	return rune_ui == null


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	var source_ui = data.get("source_ui")
	var source_slot_ui = null
	if source_ui is SlotUI:
		source_slot_ui = source_ui
	elif source_ui and source_ui.get_parent() is SlotUI:
		source_slot_ui = source_ui.get_parent()
	
	# Handle relic drop onto a relic slot
	if is_relic_slot:
		var dropped_relic: RelicInstance = null
		if data.has("relic_instance"):
			dropped_relic = data.relic_instance as RelicInstance
		elif data.get("item_type") == "relic" and data.has("item_instance"):
			dropped_relic = data.item_instance as RelicInstance
		if dropped_relic:
			relic_slot_dropped.emit(dropped_relic, self, source_slot_ui)
		return
	
	# Handle relic drop from relic slot back to inventory
	if data.get("source_type") == "relic_slot" and data.has("relic_instance"):
		extra_item_dropped.emit("relic", data.get("relic_instance").data, data.get("relic_instance"), self)
		return
	
	# Handle rune drop
	if data.has("rune_instance"):
		rune_dropped.emit(data["rune_instance"], self, source_slot_ui)
	
	# Handle slot type drop
	elif data.has("slot_instance"):
		slot_type_dropped.emit(data["slot_instance"], self, source_slot_ui)
	
	# Handle modifier drop on unlocked slot
	elif data.has("modifier_data"):
		modifier_dropped.emit(data["modifier_data"], self)
	
	# Handle piece drop on locked slot
	elif data.has("piece_data"):
		var piece_instance = data.get("piece_instance") as SlotPieceInstance
		if not piece_instance:
			piece_instance = data.get("item_instance") as SlotPieceInstance
		if not piece_instance and data["piece_data"] is SlotPieceData:
			piece_instance = SlotPieceInstance.new(data["piece_data"])
		if piece_instance:
			piece_dropped.emit(piece_instance, self)


# --- Shop Mode Support ---

var _shop_mode: bool = false
var _shop_price_text: String = ""  # Price text for tooltip display
var _price_label: Label = null
var _placeholder_label: Label = null
var _display_icon: TextureRect = null

## Shop item data for tooltips
var _shop_item_type: String = ""  # "piece", "modifier", "relic", "rune"
var _shop_item_data: Variant = null  # SlotPieceData, SlotModifierData, RelicData, RuneData
var _shop_piece: SlotPieceInstance

## Get the current price text for tooltip display
func get_shop_price_text() -> String:
	return _shop_price_text if _shop_mode else ""

## Enable/disable shop mode for this slot (price shown only in tooltip)
func set_shop_mode(enabled: bool, price_text: String = "") -> void:
	_shop_mode = enabled
	_shop_price_text = price_text


## Set shop item data for tooltip display
func set_shop_item(item_type: String, item_data: Variant, piece: SlotPieceInstance = null) -> void:
	var refresh_piece := (_shop_item_type == "piece" or item_type == "piece") and is_inside_tree() and get_viewport().gui_get_hovered_control() == self
	_shop_item_type = item_type
	_shop_item_data = item_data
	_shop_piece = piece
	if refresh_piece and not get_viewport().gui_is_dragging():
		if _shop_mode and _shop_item_data:
			_show_shop_item_tooltip()
		else:
			var manager := get_tree().get_first_node_in_group("tooltip_manager") as TooltipManager
			if manager: manager.hide_item_tooltip()


## Show tooltip for shop item — delegates to centralized TooltipBuilder
func _show_shop_item_tooltip() -> void:
	if not _shop_item_data:
		return
	
	var tooltip_manager = get_tree().get_first_node_in_group("tooltip_manager")
	if not tooltip_manager:
		return
	
	var price = _shop_price_text
	
	match _shop_item_type:
		"piece":
			var piece = _shop_item_data as SlotPieceData
			if piece:
				tooltip_manager.show_piece(piece, _shop_piece, price)
		"modifier":
			var modifier = _shop_item_data as SlotModifierData
			if modifier:
				tooltip_manager.show_modifier(modifier, price)
		"relic":
			var relic = _shop_item_data as RelicData
			if relic:
				tooltip_manager.show_relic(relic, null, price)
	
## Display a slot type (SlotData) instead of a rune
func update_slot_data_display(slot_data: SlotData) -> void:
	# Clear any rune display
	if rune_ui:
		rune_ui.queue_free()
		rune_ui = null
	
	_set_modifier_overlay(slot_data)
	# Update sprite for modified slot — use SlotData's own texture when available
	if _slot_sprite:
		var tex = _get_modifier_texture(slot_data)
		if tex:
			_slot_sprite.texture = tex
		_slot_sprite.self_modulate = slot_data.color_tint if slot_data.color_tint != Color.WHITE else Color.WHITE
	
	# Show multiplier badge
	if not slot_type_label:
		slot_type_label = Label.new()
		slot_type_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot_type_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot_type_label.set_anchors_preset(Control.PRESET_CENTER)
		slot_type_label.add_theme_font_size_override("font_size", 14)
		add_child(slot_type_label)
	
	# Build display text
	var display_text = ""
	if slot_data.base_multiplier != 1.0:
		display_text = "x%.1f" % slot_data.base_multiplier
	elif slot_data.trigger_count > 1:
		display_text = "%dx" % slot_data.trigger_count
	elif slot_data.preserves_charges:
		display_text = "∞"
	else:
		display_text = slot_data.slot_name.substr(0, 3).to_upper()
	
	slot_type_label.text = display_text
	slot_type_label.visible = slot_data.modifier_overlay_texture == null


## Authored icons keep their native pixels; the slot retains purchase and tooltip input.
func set_icon_display(icon: Texture2D) -> void:
	clear_display()
	_display_icon = TextureRect.new()
	_display_icon.name = "RelicIcon"
	_display_icon.texture = icon
	_display_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_display_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_display_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_display_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_display_icon)


## Show placeholder display (for relics, etc.)
func set_placeholder_display(text: String, bg_color: Color = Color(0.2, 0.2, 0.2)) -> void:
	clear_display()
	# Clear any rune display
	if rune_ui:
		rune_ui.queue_free()
		rune_ui = null
	
	# Tint the sprite to communicate the placeholder category
	if _slot_sprite:
		_slot_sprite.self_modulate = bg_color
	
	# Show placeholder text
	if not _placeholder_label:
		_placeholder_label = Label.new()
		_placeholder_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_placeholder_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_placeholder_label.set_anchors_preset(Control.PRESET_CENTER)
		_placeholder_label.add_theme_font_size_override("font_size", 24)
		add_child(_placeholder_label)
	
	_placeholder_label.text = text
	_placeholder_label.visible = true


## Clear all display (rune, slot type, placeholder)
func clear_display() -> void:
	if _display_icon:
		_display_icon.hide()
		_display_icon.queue_free()
		_display_icon = null
	if rune_ui:
		rune_ui.queue_free()
		rune_ui = null
	
	if slot_type_label:
		slot_type_label.visible = false
	
	if _placeholder_label:
		_placeholder_label.visible = false
	
	if _price_label:
		_price_label.visible = false
	
	# Clear item_ui if present
	if item_ui:
		item_ui.queue_free()
		item_ui = null
	
	# Reset sprite to context-appropriate texture
	_refresh_slot_sprite()


## Set an extra inventory item (relic, modifier, piece) using ItemUI
func set_extra_item(item_type: String, data: Variant, instance: Variant = null) -> void:
	# Clear any existing rune display
	if rune_ui:
		rune_ui.queue_free()
		rune_ui = null
	
	if _placeholder_label:
		_placeholder_label.visible = false
	
	# Create or reuse ItemUI
	if not item_ui:
		item_ui = ItemUI.new()
		item_ui.visuals_changed.connect(_update_modifier_clipping)
		item_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(item_ui)

	# Keep overlay above item visuals too.
	if multi_effect_overlay:
		move_child(multi_effect_overlay, -1)
	
	# Set the item based on type
	match item_type:
		"relic":
			if instance:
				item_ui.set_relic(instance as RelicInstance)
			else:
				item_ui.set_relic_data(data as RelicData)
		"modifier":
			item_ui.set_modifier(data as SlotModifierData)
		"piece":
			if instance:
				item_ui.set_piece(instance as SlotPieceInstance)
			else:
				item_ui.set_piece_data(data as SlotPieceData)


## Check if this slot has an extra item
func has_extra_item() -> bool:
	return item_ui != null and item_ui.item_type != ItemUI.ItemType.NONE


## Get the item_ui if present
func get_item_ui() -> ItemUI:
	return item_ui

func set_insight_mana_phase(origin_offset: Vector2i, phase: float) -> void:
	if _mana_material:
		_mana_material.set_shader_parameter("insight_cell_offset", Vector2(origin_offset) * 40.0)
		_mana_material.set_shader_parameter("insight_phase", phase)

func set_insight_affinity(element: int, weight: float) -> void:
	if _mana_material:
		_mana_material.set_shader_parameter("affinity_element", element)
		_mana_material.set_shader_parameter("affinity_weight", weight)

func _clear_mana_visual() -> void:
	if is_instance_valid(_slot_sprite) and _slot_sprite.material == _mana_material:
		_slot_sprite.material = null
	_mana_material = null
	_mana_group = null
	set_process(false)

func _bind_mana_visual(slot: GridSlot) -> void:
	_bind_liquid_field(slot)
	var casing := get_node_or_null("StoneCasing")
	if casing:
		var exposed := slot_context == SlotContext.PANEL and is_unlocked and slot != null and slot.slot != null
		casing.bind_surface(_slot_sprite if exposed else null, _mana_material)

func _bind_liquid_field(slot: GridSlot) -> void:
	if slot_context != SlotContext.PANEL or not is_unlocked or not slot or not slot.slot or not _slot_sprite:
		return
	if not slot.slot.has_meta("mana_visual_group"): return
	# The approved mask is authored against this exact base, never arbitrary fallback art.
	if not _slot_sprite.texture or _slot_sprite.texture.resource_path != "res://sprites/slots/construido.png": return
	var group = slot.slot.get_meta("mana_visual_group")
	if not group is ManaPieceVisual: return
	if not slot.grid_position in group.cells: return
	# Only the original base sprite gets this material. Rune/modifier/overlay unchanged.
	_mana_group = group
	_mana_material = ShaderMaterial.new()
	_mana_material.shader = MANA_SHADER
	_mana_material.set_shader_parameter("wave_field",group.field_texture)
	_mana_material.set_shader_parameter("cell_pixels",Vector2(slot.grid_position-group.origin_cell)*40.0)
	_mana_material.set_shader_parameter("field_pixels",Vector2(group.field_size)*ManaPieceVisual.DX)
	_mana_material.set_shader_parameter("opening_map",group.topology_texture)
	_mana_material.set_shader_parameter("open_internal_walls",true)
	_mana_material.set_shader_parameter("divider_detail_level",2)
	_mana_material.set_shader_parameter("red_divider_joints",true)
	_mana_material.set_shader_parameter("divider_accent",Vector3(171,148,122)/255.0)
	_mana_material.set_shader_parameter("divider_highlight",Vector3(252,167,144)/255.0)
	if not slot.slot.get_meta("can_receive_modifiers", true):
		var frame := BronzeFrame.texture_for(group)
		if frame:
			_mana_material.set_shader_parameter("bronze_frame", frame)
			_mana_material.set_shader_parameter("bronze_enabled", true)
	_slot_sprite.material = _mana_material
	set_process(true)

func _process(_delta: float) -> void:
	if _mana_group and _mana_material and is_visible_in_tree():
		_mana_group.advance_frame(_delta)
		if _mana_group.warmth.z >= 0.0 or _warm_visible:
			_mana_material.set_shader_parameter("afterheat",_mana_group.warmth)
			_warm_visible = _mana_group.warmth.z >= 0.0


## A presentation token belongs to one generated rune in one slot only.
func _sync_modifier_reveal(rune: RuneInstance) -> void:
	if not is_instance_valid(rune_ui) or not rune:
		return
	var hold = rune.get_meta(MODIFIER_REVEAL_HOLD.META) if rune.has_meta(MODIFIER_REVEAL_HOLD.META) else null
	if slot_context == SlotContext.PANEL and hold is ModifierRevealHold and hold.pending_for_ui(rune, grid_coord, current_slot_data):
		rune_ui.set_meta("modifier_hidden_by_hold", hold)
		rune_ui.hide()
		var callback = _on_modifier_reveal_released.bind(rune, hold)
		if not hold.released.is_connected(callback):
			hold.released.connect(callback, CONNECT_ONE_SHOT)
	elif rune_ui.has_meta("modifier_hidden_by_hold"):
		rune_ui.remove_meta("modifier_hidden_by_hold")
		rune_ui.show()

func _on_modifier_reveal_released(rune: RuneInstance, hold: ModifierRevealHold) -> void:
	if is_instance_valid(rune_ui) and rune_ui.rune_instance == rune and rune_ui.has_meta("modifier_hidden_by_hold") and rune_ui.get_meta("modifier_hidden_by_hold") == hold:
		rune_ui.remove_meta("modifier_hidden_by_hold")
		rune_ui.show()
