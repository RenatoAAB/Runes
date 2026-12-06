class_name MainController
extends Node

const LOOP_SCREEN := preload("res://scripts/ui/juice/loop_screen.gd")
@onready var _panel_inscription: Node2D = $UI/GameUI/PanelInscription
var _loop_warning: CanvasLayer

@export_enum("Off", "Outline", "Outline + lift") var rune_read_focus_mode := 2
var _reading_rune_ui: RuneUI
var _reading_rune_instance: RuneInstance
var _reading_rune_coord := Vector2i(-1,-1)

func _restore_rune_read_focus(coord: Vector2i) -> void:
	if coord != _reading_rune_coord or not _reading_rune_instance:
		return
	var slot: GridSlot = grid_manager.get_slot(coord)
	if not slot or slot.rune != _reading_rune_instance or not reader.is_running:
		_clear_rune_read_focus()
		return
	var elapsed := _reading_rune_ui.read_focus_elapsed if is_instance_valid(_reading_rune_ui) else 0.0
	if is_instance_valid(_reading_rune_ui):
		_reading_rune_ui.set_read_focus(false)
	_reading_rune_ui = grid_ui_slots[coord].rune_ui
	if is_instance_valid(_reading_rune_ui):
		_reading_rune_ui.set_read_focus(true, reader, rune_read_focus_mode == 2)
		_reading_rune_ui.read_focus_elapsed = elapsed

func _clear_rune_read_focus() -> void:
	if is_instance_valid(_reading_rune_ui):
		_reading_rune_ui.set_read_focus(false)
	_reading_rune_ui = null
	_reading_rune_instance = null
	_reading_rune_coord = Vector2i(-1,-1)


## The "Glue" script that connects Logic to UI.
## Attaches to the Root Node of the Main Scene.

## Emitted when all managers and UI are initialized and ready
signal initialization_complete

@export_group("Managers")
@export var game_manager: GameManager
@export var inventory_manager: InventoryManager

## GridManager and Reader are obtained from the active panel via PanelManager
## These are set by _bind_active_panel_nodes()
var grid_manager: GridManager = null
var reader: Reader = null

@export_group("UI Containers")
@export var grid_container: Control # GridContainer
@export var inventory_container: Control # Single container for runes + extra items
@export var relic_slots_container: Control # Container for 3 relic slots per panel
@export var score_label: DiegeticNumerals
@export var level_label: Label
@export var target_value_label: DiegeticNumerals
@export var money_label: Label
@export var panel_label: Label  # Shows current panel (e.g., "Panel 1/3")
@export var enter_shop_button: Button
@export var activator_node: Node2D
@export var previous_panel_button: Button
@export var next_panel_button: Button

# Shop references (now from scene)
@export_group("Shop")
@export var shop_ui: ShopUI
var _shop_manager: ShopManager = null

# Panel system
var _panel_manager: PanelManager = null
var _extra_inventory: ExtraInventoryManager = null
var _relic_slot_uis: Array[SlotUI] = []
var _relic_activation_visuals: Dictionary = {}
var _current_panel_index: int = 0
var _bound_grid_manager: GridManager = null
var _bound_reader: Reader = null

# We need a PackedScene for the SlotUI to instantiate them dynamically
# You can assign this in Inspector, or we can try to load it if it exists.
@export var slot_scene: PackedScene

@export var grid_highlighter: GridHighlighter
@export var movement_link_overlay: MovementLinkOverlay

# Default LabelSettings to style SlotUI tooltips
@export var default_tooltip_label_settings: LabelSettings

# Map to keep track of UI instances
var grid_ui_slots: Dictionary = {} # Vector2i -> SlotUI
var inventory_ui_slots: Array[SlotUI] = []
## Stable mapping for extra items in shared inventory (key -> slot index)
var _extra_item_slot_map: Dictionary = {}

## Reference to live stats display during battle
var _stats_display: StatsDisplay = null

## Tracks which grid coords are currently highlighted for piece drag preview
var _piece_preview_coords: Array[Vector2i] = []
## Tracks the last coord used for piece drag preview (to avoid redundant updates)
var _piece_preview_last_coord: Vector2i = Vector2i(-999, -999)


func _slot_ui_log_label(slot_ui: SlotUI) -> String:
	if not slot_ui:
		return "none"
	if slot_ui.grid_coord != Vector2i(-1, -1):
		return "grid(%d,%d)" % [slot_ui.grid_coord.x, slot_ui.grid_coord.y]
	var visual_index := _get_inventory_visual_slot_index(slot_ui)
	if visual_index != -1:
		return "inventory[%d]" % visual_index
	if slot_ui.is_relic_slot:
		return "relic_slot[%d]" % slot_ui.relic_slot_index
	return "slot_ui"


func _rune_log_label(rune: RuneInstance) -> String:
	if not rune:
		return "null"
	if rune.data:
		if not rune.data.id.is_empty():
			return rune.data.id
		if not rune.data.rune_name.is_empty():
			return rune.data.rune_name
	return "rune_inst_%d" % rune.get_instance_id()


func _relic_log_label(relic: RelicInstance) -> String:
	if not relic:
		return "null"
	if relic.data:
		if not relic.data.id.is_empty():
			return relic.data.id
		if not relic.data.display_name.is_empty():
			return relic.data.display_name
	return "relic_inst_%d" % relic.get_instance_id()


func _log_inventory_event(action: String, details: Dictionary) -> void:
	var keys := details.keys()
	keys.sort()
	var parts: Array[String] = []
	for key in keys:
		parts.append("%s=%s" % [String(key), str(details[key])])
	var details_text := ", ".join(parts)
	if details_text.is_empty():
		print("[InventoryLog] %s" % action)
	else:
		print("[InventoryLog] %s | %s" % [action, details_text])

func _ready() -> void:
	print("[MainController] Initialization starting...")
	
	# Add to main_controller group
	add_to_group("main_controller")
	
	# Validate required exports
	assert(game_manager != null, "MainController: game_manager export is required")
	assert(inventory_manager != null, "MainController: inventory_manager export is required")
	
	# Wait for managers to be ready
	# await get_tree().process_frame
	
	# Initialize panel system
	_panel_inscription.setup(self)
	_initialize_panel_system()
	
	_generate_grid_ui()
	_generate_inventory_ui()
	_generate_relic_slots()
	
	# Connect Signals
	if inventory_manager:
		inventory_manager.inventory_updated.connect(_on_inventory_updated)
		# Force initial update in case items were added before we connected
		_on_inventory_updated()
	
	if grid_manager and not grid_manager.slot_changed.is_connected(_on_grid_slot_changed):
		grid_manager.slot_changed.connect(_on_grid_slot_changed)
		
	if reader:
		if not reader.loop_heat_changed.is_connected(_on_loop_heat_changed):
			reader.loop_heat_changed.connect(_on_loop_heat_changed)
		if not reader.step_started.is_connected(_on_reader_step):
			reader.step_started.connect(_on_reader_step)
		if not reader.step_completed.is_connected(_on_reader_step_done):
			reader.step_completed.connect(_on_reader_step_done)
		if not reader.score_updated.is_connected(_on_score_updated):
			reader.score_updated.connect(_on_score_updated)
		if not reader.relic_activation_pulse.is_connected(_on_relic_activation_pulse):
			reader.relic_activation_pulse.connect(_on_relic_activation_pulse)
		if not reader.relic_step_started.is_connected(_on_relic_step_started):
			reader.relic_step_started.connect(_on_relic_step_started)
		if not reader.relic_step_completed.is_connected(_on_relic_step_completed):
			reader.relic_step_completed.connect(_on_relic_step_completed)
		if not reader.relic_processing_finished.is_connected(_on_relic_processing_finished):
			reader.relic_processing_finished.connect(_on_relic_processing_finished)
		
	if game_manager:
		game_manager.level_started.connect(_on_level_started)
		game_manager.phase_changed.connect(_on_phase_changed)
		game_manager.free_pick_granted.connect(_on_free_pick_granted)
		game_manager.game_lost.connect(_on_game_lost)
		game_manager.game_won.connect(_reset_run_ui)
		# Force initial update in case level started before we connected
		_on_level_started(game_manager.current_level, game_manager.current_target_score)
	
	if grid_highlighter:
		grid_highlighter.request_multi_effect_highlight.connect(_on_request_multi_effect_highlight)
		grid_highlighter.request_condition_highlight.connect(_on_request_condition_highlight)
		grid_highlighter.request_value_source_highlight.connect(_on_request_value_source_highlight)
		grid_highlighter.request_movement_links.connect(_on_request_movement_links)
	
	# Connect Enter Shop button from GameUI
	if enter_shop_button and not enter_shop_button.pressed.is_connected(_on_enter_shop_pressed):
		enter_shop_button.pressed.connect(_on_enter_shop_pressed)
		# Initially hide it (will be shown during PLANNING phase)
		enter_shop_button.visible = false
	
	# Connect panel navigation buttons
	if previous_panel_button and not previous_panel_button.pressed.is_connected(_on_previous_panel_pressed):
		previous_panel_button.pressed.connect(_on_previous_panel_pressed)
	if next_panel_button and not next_panel_button.pressed.is_connected(_on_next_panel_pressed):
		next_panel_button.pressed.connect(_on_next_panel_pressed)
	
	# Connect to EventBus for economy updates
	var event_bus = get_node_or_null("/root/EventBus")
	if event_bus and event_bus.has_signal("economy_transaction"):
		event_bus.economy_transaction.connect(_on_economy_changed)
	
	# Initialize money display
	_update_money_display()
	_update_panel_navigation()

	# Configure TooltipManager if it exists
	var tooltip_manager = get_tree().get_first_node_in_group("tooltip_manager")
	if tooltip_manager and default_tooltip_label_settings:
		tooltip_manager.label_settings = default_tooltip_label_settings
		# RichTextLabel doesn't support label_settings directly, so we rely on TooltipManager to handle it.
	
	# Pass PanelManager reference to GameManager for direct access
	if game_manager and _panel_manager:
		game_manager.set_panel_manager(_panel_manager)
		print("[MainController] PanelManager reference passed to GameManager")
	
	# Register UI references with JuiceManager
	_register_juice_manager()
	
	# Ensure main inventory parent node and money label render on top of the ShopUI
	if inventory_container:
		var inventory_node = inventory_container.get_parent()
		if inventory_node is CanvasItem:
			inventory_node.z_index = 10
	if money_label:
		money_label.z_index = 10
	if shop_ui:
		shop_ui.z_index = 2
	
	if OS.is_debug_build():
		add_child(preload("res://scenes/debug/rune_console.tscn").instantiate())
	print("[MainController] Initialization complete!")
	# Signal that initialization is complete - GameManager waits for this
	initialization_complete.emit()


## Register UI node references with the JuiceManager autoload
func _register_juice_manager() -> void:
	var juice = get_node_or_null("/root/JuiceManager")
	if not juice:
		return
	juice.register_level_labels(level_label, null)
	juice.register_grid_ui_slots(grid_ui_slots)


## Refresh shop inventory (called after victory or manual reroll)
func refresh_shop() -> void:
	if not _shop_manager:
		push_warning("MainController.refresh_shop() called but _shop_manager is null")
		return
	if not game_manager:
		push_warning("MainController.refresh_shop() called but game_manager is null")
		return
	_shop_manager.refresh_shop(game_manager.current_level)


## Initialize the panel management system
func _initialize_panel_system() -> void:
	print("[MainController] Initializing panel system...")
	
	# Create PanelManager
	_panel_manager = PanelManager.new()
	_panel_manager.name = "PanelManager"
	add_child(_panel_manager)
	_panel_manager.add_to_group("panel_manager")
	_panel_manager.initialize_default()
	print("[MainController] PanelManager created with %d panels" % _panel_manager.panels.size())
	
	# Instantiate grids/readers for unlocked panels at game start
	var initial_step_delay = reader.step_delay if reader else -1.0
	_panel_manager.setup_all_panels(self, initial_step_delay)
	_bind_active_panel_nodes()
	print("[MainController] Panel nodes bound (grid_manager=%s, reader=%s)" % [grid_manager != null, reader != null])
	
	# Connect panel manager signals
	_panel_manager.panel_switched.connect(_on_panel_switched)
	_panel_manager.panel_unlocked.connect(_on_panel_unlocked)
	_panel_manager.panel_battle_started.connect(_follow_reading_panel)
	
	# Create ExtraInventoryManager for relics, modifiers, pieces
	_extra_inventory = ExtraInventoryManager.new()
	_extra_inventory.name = "ExtraInventory"
	add_child(_extra_inventory)
	
	# Connect ExtraInventory signals for UI updates
	_extra_inventory.inventory_changed.connect(_on_extra_inventory_updated)
	_update_other_inventory_display()
	
	# Create ShopManager early so it's available for refresh_shop calls
	_shop_manager = ShopManager.new()
	_shop_manager.name = "ShopManager"
	add_child(_shop_manager)


## Bind grid/reader references and signals to the currently active panel
func _bind_active_panel_nodes() -> void:
	if not _panel_manager:
		return
	var panel = _panel_manager.get_panel(_current_panel_index)
	_bind_panel_nodes(panel)


func _bind_panel_nodes(panel: PanelInstance) -> void:
	_disconnect_panel_nodes()
	if not panel:
		grid_manager = null
		reader = null
		return
	
	grid_manager = panel.grid_manager
	reader = panel.reader
	if grid_highlighter and grid_highlighter.has_method("set_grid_manager"):
		grid_highlighter.set_grid_manager(grid_manager)
	
	if grid_manager and not grid_manager.slot_changed.is_connected(_on_grid_slot_changed):
		grid_manager.slot_changed.connect(_on_grid_slot_changed)
	if reader:
		if not reader.loop_heat_changed.is_connected(_on_loop_heat_changed):
			reader.loop_heat_changed.connect(_on_loop_heat_changed)
		if not reader.step_started.is_connected(_on_reader_step):
			reader.step_started.connect(_on_reader_step)
		if not reader.step_completed.is_connected(_on_reader_step_done):
			reader.step_completed.connect(_on_reader_step_done)
		if not reader.score_updated.is_connected(_on_score_updated):
			reader.score_updated.connect(_on_score_updated)
		if not reader.relic_activation_pulse.is_connected(_on_relic_activation_pulse):
			reader.relic_activation_pulse.connect(_on_relic_activation_pulse)
		if not reader.relic_step_started.is_connected(_on_relic_step_started):
			reader.relic_step_started.connect(_on_relic_step_started)
		if not reader.relic_step_completed.is_connected(_on_relic_step_completed):
			reader.relic_step_completed.connect(_on_relic_step_completed)
		if not reader.relic_processing_finished.is_connected(_on_relic_processing_finished):
			reader.relic_processing_finished.connect(_on_relic_processing_finished)
	
	_bound_grid_manager = grid_manager
	_bound_reader = reader
	_panel_inscription.bind_reader(reader)


func _disconnect_panel_nodes() -> void:
	_clear_rune_read_focus()
	_panel_inscription.bind_reader(null)
	if _bound_grid_manager and _bound_grid_manager.slot_changed.is_connected(_on_grid_slot_changed):
		_bound_grid_manager.slot_changed.disconnect(_on_grid_slot_changed)
	if _bound_reader:
		_on_loop_heat_changed([], 0)
		if _bound_reader.battle_context:
			_bound_reader.battle_context.cancel_loop_presentations()
		if _bound_reader.loop_heat_changed.is_connected(_on_loop_heat_changed):
			_bound_reader.loop_heat_changed.disconnect(_on_loop_heat_changed)
		if _bound_reader.step_started.is_connected(_on_reader_step):
			_bound_reader.step_started.disconnect(_on_reader_step)
		if _bound_reader.step_completed.is_connected(_on_reader_step_done):
			_bound_reader.step_completed.disconnect(_on_reader_step_done)
		if _bound_reader.score_updated.is_connected(_on_score_updated):
			_bound_reader.score_updated.disconnect(_on_score_updated)
		_clear_relic_activation_visuals()
		if _bound_reader.relic_activation_pulse.is_connected(_on_relic_activation_pulse):
			_bound_reader.relic_activation_pulse.disconnect(_on_relic_activation_pulse)
		if _bound_reader.relic_step_started.is_connected(_on_relic_step_started):
			_bound_reader.relic_step_started.disconnect(_on_relic_step_started)
		if _bound_reader.relic_step_completed.is_connected(_on_relic_step_completed):
			_bound_reader.relic_step_completed.disconnect(_on_relic_step_completed)
		if _bound_reader.relic_processing_finished.is_connected(_on_relic_processing_finished):
			_bound_reader.relic_processing_finished.disconnect(_on_relic_processing_finished)
	_bound_grid_manager = null
	_bound_reader = null


## Configure relic slots from scene children (SlotUI instances)
func _generate_relic_slots() -> void:
	if not relic_slots_container:
		return
	_relic_slot_uis.clear()
	
	var idx := 0
	for child in relic_slots_container.get_children():
		var slot_ui = child as SlotUI
		if not slot_ui:
			continue
		slot_ui.is_relic_slot = true
		slot_ui.set_slot_context(SlotUI.SlotContext.RELIC)
		slot_ui.relic_slot_index = idx
		slot_ui.relic_panel_index = _current_panel_index
		if not slot_ui.relic_slot_dropped.is_connected(_on_relic_dropped):
			slot_ui.relic_slot_dropped.connect(_on_relic_dropped)
		if not slot_ui.relic_slot_clicked.is_connected(_on_relic_clicked):
			slot_ui.relic_slot_clicked.connect(_on_relic_clicked)
		_relic_slot_uis.append(slot_ui)
		idx += 1
	
	_update_relic_slots_display()


## Update relic slots to show current panel's relics
func _update_relic_slots_display() -> void:
	if not _panel_manager:
		return
	
	var panel = _panel_manager.get_panel(_current_panel_index)
	if not panel:
		return
	
	for i in range(_relic_slot_uis.size()):
		var slot_ui = _relic_slot_uis[i]
		slot_ui.relic_panel_index = _current_panel_index
		
		# Set relic if panel has one at this index
		if i < panel.attached_relics.size():
			var r = panel.attached_relics[i]
			slot_ui._relic_instance = r
			slot_ui.set_extra_item("relic", r.data, r)
		else:
			slot_ui._relic_instance = null
			slot_ui.clear_display()


## Handle panel navigation
func _on_previous_panel_pressed() -> void:
	if not _panel_manager:
		return
	
	var unlocked = _panel_manager.get_unlocked_panels()
	var current_idx = 0
	for i in range(unlocked.size()):
		if unlocked[i].panel_index == _current_panel_index:
			current_idx = i
			break
	
	if current_idx > 0:
		_current_panel_index = unlocked[current_idx - 1].panel_index
		_panel_manager.switch_to_panel(_current_panel_index)


func _on_next_panel_pressed() -> void:
	if not _panel_manager:
		return
	
	var unlocked = _panel_manager.get_unlocked_panels()
	var current_idx = 0
	for i in range(unlocked.size()):
		if unlocked[i].panel_index == _current_panel_index:
			current_idx = i
			break
	
	if current_idx < unlocked.size() - 1:
		_current_panel_index = unlocked[current_idx + 1].panel_index
		_panel_manager.switch_to_panel(_current_panel_index)


func _on_panel_switched(_from_index: int, to_index: int) -> void:
	_show_panel(to_index)


func _follow_reading_panel(index: int) -> void:
	if index != _current_panel_index:
		_show_panel(index)


func _show_panel(index: int) -> void:
	_current_panel_index = index
	_bind_active_panel_nodes()
	_update_panel_navigation()
	_update_relic_slots_display()
	_generate_grid_ui()


func _on_panel_unlocked(_panel: PanelInstance) -> void:
	_update_panel_navigation()


func _update_panel_navigation() -> void:
	if not _panel_manager:
		return
	
	var unlocked = _panel_manager.get_unlocked_panels()
	var total = _panel_manager.panels.size()
	var unlocked_count = unlocked.size()
	
	# Update panel label
	if panel_label:
		panel_label.text = "Panel %d/%d" % [_current_panel_index + 1, unlocked_count]
	
	# Find current position in unlocked panels
	var current_idx = 0
	for i in range(unlocked.size()):
		if unlocked[i].panel_index == _current_panel_index:
			current_idx = i
			break
	
	# Update button states
	if previous_panel_button:
		previous_panel_button.disabled = current_idx <= 0
	if next_panel_button:
		next_panel_button.disabled = current_idx >= unlocked_count - 1


## Handle relic dropped on a slot
func _on_relic_dropped(relic: RelicInstance, target_slot_ui: SlotUI, source_slot_ui: SlotUI) -> void:
	if not _panel_manager or not _extra_inventory:
		return
	
	var target_panel = _panel_manager.get_panel(target_slot_ui.relic_panel_index)
	if not target_panel:
		return
	
	# If relic comes from another relic slot, detach from that panel first
	if source_slot_ui and source_slot_ui.is_relic_slot:
		var source_panel = _panel_manager.get_panel(source_slot_ui.relic_panel_index)
		if source_panel:
			source_panel.detach_relic(relic)
		relic.detach_from_panel()
		source_slot_ui._relic_instance = null
	elif relic.is_attached():
		# Relic is attached to a panel but dragged from somewhere else
		var source_panel = _panel_manager.get_panel(relic.attached_panel_index)
		if source_panel:
			source_panel.detach_relic(relic)
		relic.detach_from_panel()
	else:
		# Remove from extra inventory since it's coming from there
		_extra_inventory.remove_relic(relic)
	
	# Try to attach relic to target panel
	if target_panel.attach_relic(relic):
		relic.attach_to_panel(target_slot_ui.relic_panel_index)
		target_slot_ui._relic_instance = relic
	
	_update_relic_slots_display()
	_update_other_inventory_display()


func _on_relic_clicked(relic: RelicInstance) -> void:
	# Click on attached relic detaches it and returns to extra inventory
	if relic and relic.is_attached():
		var panel = _panel_manager.get_panel(relic.attached_panel_index)
		if panel:
			panel.detach_relic(relic)
			relic.detach_from_panel()
			# Add back to extra inventory
			if _extra_inventory:
				_extra_inventory.add_relic(relic)
			_update_relic_slots_display()
			_update_other_inventory_display()

## Handles multi-effect highlight requests from GridHighlighter.
## effect_indices is an array of effect indices that target this slot.
func _on_request_multi_effect_highlight(coord: Vector2i, effect_indices: Array) -> void:
	if grid_ui_slots.has(coord):
		grid_ui_slots[coord].set_effect_highlight(effect_indices)

## Handles condition highlight requests from GridHighlighter.
func _on_request_condition_highlight(coord: Vector2i, has_condition: bool) -> void:
	if grid_ui_slots.has(coord):
		grid_ui_slots[coord].set_condition_highlight(has_condition)

## Handles value source highlight requests from GridHighlighter.
func _on_request_value_source_highlight(coord: Vector2i, effect_indices: Array) -> void:
	if grid_ui_slots.has(coord):
		grid_ui_slots[coord].set_value_source_highlight(effect_indices)


func _on_request_movement_links(links: Array) -> void:
	if movement_link_overlay:
		movement_link_overlay.set_links(links)
	_update_slot_preview_roles(links)


func _update_slot_preview_roles(links: Array) -> void:
	for slot_ui in grid_ui_slots.values():
		if slot_ui:
			slot_ui.set_effect_preview_role("")

	var source_coords: Dictionary = {}
	var destination_coords: Dictionary = {}
	for link in links:
		var source_coord = link.get("source")
		var destination_coord = link.get("destination")
		if source_coord is Vector2i:
			source_coords[source_coord] = true
		if destination_coord is Vector2i:
			destination_coords[destination_coord] = true

	for coord in source_coords.keys():
		if grid_ui_slots.has(coord):
			var label = "Origin/Target Slot" if destination_coords.has(coord) else "Origin Slot"
			grid_ui_slots[coord].set_effect_preview_role(label)

	for coord in destination_coords.keys():
		if source_coords.has(coord):
			continue
		if grid_ui_slots.has(coord):
			grid_ui_slots[coord].set_effect_preview_role("Target Slot")

# --- UI Generation ---

func _generate_grid_ui() -> void:
	_clear_rune_read_focus()
	_panel_inscription.reset_panel()
	# Clear existing children if any (useful for restarts)
	for child in grid_container.get_children():
		child.queue_free()
	grid_ui_slots.clear()
	
	# Get current panel to determine which slots are unlocked
	var panel: PanelInstance = null
	if _panel_manager:
		panel = _panel_manager.get_panel(_current_panel_index)
	
	for y in range(GridManager.GRID_SIZE):
		for x in range(GridManager.GRID_SIZE):
			var coord = Vector2i(x, y)
			var slot_ui = _create_slot_ui()
			grid_container.add_child(slot_ui)
			
			# Apply default tooltip settings if available
			if default_tooltip_label_settings:
				slot_ui.tooltip_label_settings = default_tooltip_label_settings
			
			slot_ui.set_slot_context(SlotUI.SlotContext.PANEL)
			slot_ui.grid_coord = coord
			
			# Set locked/unlocked state based on panel
			if panel:
				var is_unlocked = panel.is_slot_unlocked(coord)
				slot_ui.set_locked_state(is_unlocked)
			
			# Connect signals
			slot_ui.rune_dropped.connect(_on_rune_dropped)
			slot_ui.modifier_dropped.connect(_on_modifier_dropped)
			slot_ui.piece_dropped.connect(_on_piece_dropped)
			
			grid_ui_slots[coord] = slot_ui

	_refresh_grid_ui_from_logic()
	_update_slot_preview_roles([])

	if movement_link_overlay:
		movement_link_overlay.set_slot_map(grid_ui_slots)
		movement_link_overlay.clear_links()

	# Update JuiceManager with new grid references
	var juice = get_node_or_null("/root/JuiceManager")
	if juice:
		juice.register_grid_ui_slots(grid_ui_slots)


func _refresh_grid_ui_from_logic() -> void:
	_panel_inscription.invalidate()
	if not _panel_manager:
		return
	var panel = _panel_manager.get_panel(_current_panel_index)
	if not panel or not panel.grid_manager:
		return

	for coord in grid_ui_slots.keys():
		var slot_ui = grid_ui_slots[coord]
		var logic_slot = panel.grid_manager.get_slot(coord)
		slot_ui.set_locked_state(panel.is_slot_unlocked(coord))
		if logic_slot:
			slot_ui.set_rune(logic_slot.rune)
			slot_ui.update_slot_info(logic_slot)
		else:
			slot_ui.set_rune(null)

func _generate_inventory_ui() -> void:
	inventory_ui_slots.clear()
	_extra_item_slot_map.clear()
	
	# Use the existing slots from the scene
	for slot_node in inventory_container.get_children():
		var slot_ui = slot_node as SlotUI
		if not slot_ui:
			continue
		
		if default_tooltip_label_settings:
			slot_ui.tooltip_label_settings = default_tooltip_label_settings
		
		slot_ui.set_slot_context(SlotUI.SlotContext.INVENTORY)
		# Connect signals
		if not slot_ui.rune_dropped.is_connected(_on_rune_dropped):
			slot_ui.rune_dropped.connect(_on_rune_dropped)
		if not slot_ui.extra_item_dropped.is_connected(_on_extra_item_returned):
			slot_ui.extra_item_dropped.connect(_on_extra_item_returned)
		
		inventory_ui_slots.append(slot_ui)


func _build_extra_item_entry(item_type: String, data: Variant, instance: Variant, key_counters: Dictionary) -> Dictionary:
	var base_key := _make_extra_item_base_key(item_type, data, instance)
	var key_index := int(key_counters.get(base_key, 0))
	key_counters[base_key] = key_index + 1
	return {
		"key": "%s#%d" % [base_key, key_index],
		"type": item_type,
		"data": data,
		"instance": instance
	}


func _make_extra_item_base_key(item_type: String, data: Variant, instance: Variant) -> String:
	var item_id := ""
	if instance is Object:
		item_id = "inst:%d" % instance.get_instance_id()
	elif data is Object:
		item_id = "data:%d" % data.get_instance_id()
	elif data is Dictionary and data.has("id"):
		item_id = "dict:%s" % String(data["id"])
	elif data != null:
		item_id = "val:%s" % str(data)
	else:
		item_id = "none"
	return "%s|%s" % [item_type, item_id]


func _collect_extra_inventory_items() -> Array:
	var extras: Array = []
	if not _extra_inventory:
		return extras

	var key_counters: Dictionary = {}

	for relic in _extra_inventory.relics:
		extras.append(_build_extra_item_entry("relic", relic.data, relic, key_counters))

	for modifier in _extra_inventory.modifiers:
		extras.append(_build_extra_item_entry("modifier", modifier, null, key_counters))

	for piece in _extra_inventory.slot_pieces:
		extras.append(_build_extra_item_entry("piece", piece.data, piece, key_counters))

	return extras


func _cleanup_extra_item_slot_map(extras: Array, slot_count: int) -> void:
	var active_keys: Dictionary = {}
	for extra in extras:
		active_keys[extra["key"]] = true

	var keys_to_remove: Array = []
	for key in _extra_item_slot_map.keys():
		var slot_index := int(_extra_item_slot_map[key])
		if not active_keys.has(key) or slot_index < 0 or slot_index >= slot_count:
			keys_to_remove.append(key)

	for key in keys_to_remove:
		_extra_item_slot_map.erase(key)


func _build_next_extra_item_key(item_type: String, data: Variant, instance: Variant) -> String:
	var base_key := _make_extra_item_base_key(item_type, data, instance)
	if base_key.is_empty():
		return ""

	var next_index := 0
	var prefix := "%s#" % base_key
	for extra in _collect_extra_inventory_items():
		var key := String(extra.get("key", ""))
		if key.begins_with(prefix):
			var index_text := key.get_slice("#", 1)
			if index_text.is_valid_int():
				next_index = maxi(next_index, int(index_text) + 1)

	return "%s#%d" % [base_key, next_index]


func _reserve_extra_item_target_slot(item_type: String, data: Variant, instance: Variant, target_slot_index: int) -> String:
	if target_slot_index < 0 or target_slot_index >= inventory_ui_slots.size():
		return ""

	var item_key := _build_next_extra_item_key(item_type, data, instance)
	if item_key.is_empty():
		return ""

	_extra_item_slot_map[item_key] = target_slot_index
	return item_key


func _find_first_empty_visual_slot(occupied_slots: Array) -> int:
	for i in range(occupied_slots.size()):
		if not occupied_slots[i]:
			return i
	return -1


func _render_extra_item_at(slot_index: int, extra: Dictionary) -> void:
	if slot_index < 0 or slot_index >= inventory_ui_slots.size():
		return
	var slot_ui = inventory_ui_slots[slot_index]
	slot_ui.inventory_index = -1
	slot_ui.set_extra_item(extra["type"], extra["data"], extra["instance"])
	if slot_ui.item_ui and not slot_ui.item_ui.piece_rotated.is_connected(_on_dragged_piece_rotated):
		slot_ui.item_ui.piece_rotated.connect(_on_dragged_piece_rotated)

func _create_slot_ui() -> SlotUI:
	if slot_scene:
		return slot_scene.instantiate() as SlotUI
	else:
		# Fallback if no scene assigned: Create programmatically
		var slot = SlotUI.new()
		slot.custom_minimum_size = Vector2(40, 40)
		var sprite := Sprite2D.new()
		sprite.name = "Sprite2D"
		sprite.position = Vector2(20, 20)
		sprite.texture = load("res://sprites/slots/base_slot-export.png") as Texture2D
		slot.add_child(sprite)
		return slot

# --- Signal Handlers ---

func _on_inventory_updated() -> void:
	_update_other_inventory_display()

func _on_grid_slot_changed(coord: Vector2i) -> void:
	_panel_inscription.invalidate()
	if grid_ui_slots.has(coord):
		var slot_ui = grid_ui_slots[coord]
		var logic_slot = grid_manager.get_slot(coord)
		slot_ui.set_rune(logic_slot.rune)
		slot_ui.update_slot_info(logic_slot)
		_restore_rune_read_focus(coord)


func _on_rune_dropped(rune: RuneInstance, target_slot_ui: SlotUI, source_slot_ui: SlotUI) -> void:
	var source_label := _slot_ui_log_label(source_slot_ui)
	var target_label := _slot_ui_log_label(target_slot_ui)
	var rune_label := _rune_log_label(rune)

	var success := false
	var target_is_grid := target_slot_ui and target_slot_ui.grid_coord != Vector2i(-1, -1)
	var target_inventory_index := _get_inventory_visual_slot_index(target_slot_ui)
	var target_is_inventory := target_inventory_index != -1

	# Case 1: Drop on Grid
	if target_is_grid:
		if inventory_manager.has_rune(rune):
			# Move from Inventory -> Grid (keep RuneInstance to preserve permanent buffs)
			if grid_manager.place_rune_instance(rune, target_slot_ui.grid_coord):
				inventory_manager.remove_rune(rune)
				success = true
		else:
			# Move from Grid -> Grid (Swap/Move)
			var source_coord = _find_rune_coord(rune)
			if source_coord != Vector2i(-1, -1):
				grid_manager.move_rune(source_coord, target_slot_ui.grid_coord)
				success = true

	# Case 2: Drop on Inventory (strict target slot)
	elif target_is_inventory:
		if not _is_inventory_drop_target_empty(target_slot_ui):
			_log_inventory_event("rune_drop_blocked_slot_occupied", {
				"rune": rune_label,
				"source": source_label,
				"target": target_label
			})
			success = false
		else:
			var source_inventory_index := _find_inventory_rune_index(rune)

			# Inventory -> Inventory: move only to empty target slot (no swap)
			if source_inventory_index != -1:
				if source_inventory_index != target_inventory_index:
					var moved_rune := inventory_manager.remove_rune_at(source_inventory_index)
					if moved_rune and inventory_manager.add_rune_at(moved_rune, target_inventory_index):
						success = true
						_log_inventory_event("rune_move_inventory_to_inventory", {
							"from_slot": source_inventory_index,
							"result": "ok",
							"rune": rune_label,
							"source": source_label,
							"target": target_label,
							"to_slot": target_inventory_index
						})
					elif moved_rune:
						# Roll back when destination insertion fails unexpectedly.
						inventory_manager.add_rune_at(moved_rune, source_inventory_index)
						_log_inventory_event("rune_move_inventory_to_inventory", {
							"from_slot": source_inventory_index,
							"result": "rollback",
							"rune": rune_label,
							"source": source_label,
							"target": target_label,
							"to_slot": target_inventory_index
						})
			else:
				# Grid -> Inventory: reserve target slot first, remove from grid only after success.
				var source_coord := _find_rune_coord(rune)
				if source_coord != Vector2i(-1, -1) and inventory_manager.add_rune_at(rune, target_inventory_index):
					var slot = grid_manager.get_slot(source_coord)
					if slot and slot.rune == rune:
						slot.remove_rune()
						grid_manager.slot_changed.emit(source_coord)
						success = true
						_log_inventory_event("rune_move_grid_to_inventory", {
							"from_coord": source_coord,
							"result": "ok",
							"rune": rune_label,
							"source": source_label,
							"target": target_label,
							"to_slot": target_inventory_index
						})
					else:
						# Roll back to avoid duplicate ownership if source changed unexpectedly.
						inventory_manager.remove_rune(rune)
						_log_inventory_event("rune_move_grid_to_inventory", {
							"from_coord": source_coord,
							"result": "rollback",
							"rune": rune_label,
							"source": source_label,
							"target": target_label,
							"to_slot": target_inventory_index
						})
				elif source_coord != Vector2i(-1, -1):
					_log_inventory_event("rune_move_grid_to_inventory", {
						"from_coord": source_coord,
						"result": "add_failed",
						"rune": rune_label,
						"source": source_label,
						"target": target_label,
						"to_slot": target_inventory_index
					})

	# Notify EventBus for SFX
	var event_bus = get_node_or_null("/root/EventBus")
	if event_bus:
		event_bus.drag_ended.emit(success)

	# Juice: drop impact or return settle
	var juice = get_node_or_null("/root/JuiceManager")
	if juice:
		if success and target_slot_ui.grid_coord != Vector2i(-1, -1):
			juice.notify_rune_dropped_on_slot(target_slot_ui)
		elif not success or target_slot_ui.grid_coord == Vector2i(-1, -1):
			juice.notify_rune_returned_to_inventory(target_slot_ui)


## Handle modifier dropped on a grid slot
func _on_modifier_dropped(modifier: SlotModifierData, target_slot_ui: SlotUI) -> void:
	if not modifier or not _panel_manager or not _extra_inventory:
		return
	
	var coord = target_slot_ui.grid_coord
	if coord == Vector2i(-1, -1):
		return
	
	var panel = _panel_manager.get_panel(_current_panel_index)
	if not panel or not panel.is_slot_unlocked(coord):
		print("Cannot apply modifier: slot is not unlocked")
		return
	
	# Get the GridSlot and apply the modifier
	var grid_slot = grid_manager.get_slot(coord) if grid_manager else null
	if grid_slot and grid_slot.slot:
		if grid_slot.slot.apply_modifier(modifier):
			# Remove from extra inventory
			_extra_inventory.remove_modifier(modifier)
			# Update visuals
			_on_grid_slot_changed(coord)
			_update_other_inventory_display()
			print("Modifier '%s' applied to slot at %s" % [modifier.display_name, coord])
		else:
			print("Failed to apply modifier '%s'" % modifier.display_name)


## Handle piece dropped on a locked grid slot
func _on_piece_dropped(piece: SlotPieceInstance, target_slot_ui: SlotUI) -> void:
	if not piece or not piece.data or not _panel_manager or not _extra_inventory:
		return
	
	var coord = target_slot_ui.grid_coord
	if coord == Vector2i(-1, -1):
		return
	
	var panel = _panel_manager.get_panel(_current_panel_index)
	if not panel:
		return

	var piece_shape := piece.get_current_shape()
	
	# Check if piece can be placed (must be adjacent to existing slots)
	if not panel.can_place_piece(piece_shape, coord):
		print("Cannot place piece: invalid position")
		return
	
	# Clear the drag preview before modifying the grid
	clear_piece_drag_preview()
	
	# Unlock slots from the piece
	var unlocked_count = panel.unlock_slots_from_piece(piece.data, coord, piece_shape, piece)
	if unlocked_count > 0:
		# Remove piece from extra inventory
		_extra_inventory.remove_piece(piece)
		
		# Regenerate grid UI to show newly unlocked slots
		_generate_grid_ui()
		_update_other_inventory_display()
		print("Piece '%s' placed at %s, unlocked %d slots" % [piece.data.display_name, coord, unlocked_count])
	else:
		print("No slots were unlocked from piece")


## Show drag preview highlighting the grid slots a piece would cover.
func _on_dragged_piece_rotated(piece: SlotPieceInstance, pointer_position: Vector2) -> void:
	# Recompute immediately even when the pointer has not changed cells.
	var coord := _piece_preview_last_coord
	clear_piece_drag_preview()
	var slot: SlotUI = grid_ui_slots.get(coord)
	if slot and slot.get_global_rect().has_point(pointer_position):
		show_piece_drag_preview(piece, piece.data, coord)


## Called from SlotUI._can_drop_data during piece drag.
func show_piece_drag_preview(piece: SlotPieceInstance, piece_data: SlotPieceData, base_coord: Vector2i) -> void:
	# Skip redundant updates for the same coord
	if base_coord == _piece_preview_last_coord:
		return
	
	clear_piece_drag_preview()
	_piece_preview_last_coord = base_coord
	
	if not _panel_manager:
		return
	var panel := _panel_manager.get_panel(_current_panel_index)
	if not panel:
		return

	var shape: Array[Vector2i] = []
	if piece:
		shape = piece.get_current_shape()
	elif piece_data:
		shape = piece_data.shape
	if shape.is_empty():
		return
	
	var is_valid := panel.can_place_piece(shape, base_coord)
	var color := Color(0.2, 0.8, 0.2, 0.4) if is_valid else Color(0.8, 0.2, 0.2, 0.4)
	
	for offset in shape:
		var coord := base_coord + offset
		_piece_preview_coords.append(coord)
		var slot_ui: SlotUI = grid_ui_slots.get(coord) as SlotUI
		if slot_ui:
			slot_ui.set_buff_highlight(color)


## Check whether a slot piece can be placed at a coordinate using its effective shape.
## This intentionally validates by covered cells, not by the anchor slot lock state.
func can_place_piece_at_coord(piece: SlotPieceInstance, piece_data: SlotPieceData, base_coord: Vector2i) -> bool:
	if not _panel_manager:
		return false
	var panel := _panel_manager.get_panel(_current_panel_index)
	if not panel:
		return false

	var shape: Array[Vector2i] = []
	if piece:
		shape = piece.get_current_shape()
	elif piece_data:
		shape = piece_data.shape

	if shape.is_empty():
		return false

	return panel.can_place_piece(shape, base_coord)


## Clear all piece drag preview highlights from the grid.
func clear_piece_drag_preview() -> void:
	for coord in _piece_preview_coords:
		var slot_ui: SlotUI = grid_ui_slots.get(coord) as SlotUI
		if slot_ui:
			slot_ui.set_buff_highlight(Color(0, 0, 0, 0))
	_piece_preview_coords.clear()
	_piece_preview_last_coord = Vector2i(-999, -999)


# --- Legacy handlers removed - now handled by Shop ---

func _on_upgrade_confirmed(rune: RuneInstance) -> void:
	game_manager.confirm_upgrade(rune)
	
	# Force refresh of all UI slots to reflect the data change (new texture/stats)
	_on_inventory_updated()
	for coord in grid_ui_slots:
		_on_grid_slot_changed(coord)

func _find_rune_coord(rune: RuneInstance) -> Vector2i:
	for y in range(GridManager.GRID_SIZE):
		for x in range(GridManager.GRID_SIZE):
			var coord = Vector2i(x, y)
			var slot = grid_manager.get_slot(coord)
			if slot.rune == rune:
				return coord
	return Vector2i(-1, -1)


func _find_inventory_rune_index(rune: RuneInstance) -> int:
	if not inventory_manager:
		return -1
	for i in range(inventory_manager.max_slots):
		if inventory_manager.get_rune_at(i) == rune:
			return i
	return -1


func _get_inventory_visual_slot_index(target_slot_ui: SlotUI) -> int:
	if not target_slot_ui:
		return -1
	return inventory_ui_slots.find(target_slot_ui)


func _is_inventory_drop_target_empty(target_slot_ui: SlotUI) -> bool:
	if not target_slot_ui or not inventory_manager:
		return false
	var target_inventory_index := _get_inventory_visual_slot_index(target_slot_ui)
	if target_inventory_index < 0:
		return false
	if target_inventory_index >= inventory_manager.max_slots:
		return false
	if target_slot_ui.grid_coord != Vector2i(-1, -1):
		return false
	if target_slot_ui.inventory_index != -1:
		return false
	if target_slot_ui.has_extra_item():
		return false
	return target_slot_ui.rune_ui == null

# --- Visual Feedback ---

func _on_loop_heat_changed(cells: Array, repeats: int) -> void:
	if cells.is_empty() or repeats < 2 or repeats >= InfiniteLoopDetector.MIN_REPETITIONS:
		if is_instance_valid(_loop_warning):
			_loop_warning.clear_warning()
			_loop_warning = null
	elif is_instance_valid(grid_container):
		if not is_instance_valid(_loop_warning):
			_loop_warning = LOOP_SCREEN.for_canvas(grid_container.get_parent())
		var predicted_lap := reader._get_dynamic_step_delay()*cells.size() if reader else 0.5
		_loop_warning.show_lap(repeats,predicted_lap)
	for coord in grid_ui_slots:
		var slot: SlotUI = grid_ui_slots[coord]
		if is_instance_valid(slot):
			slot.set_loop_heat(repeats if cells.has(coord) else 0)


func _on_reader_step(coord: Vector2i) -> void:
	_clear_rune_read_focus()
	if rune_read_focus_mode > 0 and grid_ui_slots.has(coord):
		_reading_rune_ui = grid_ui_slots[coord].rune_ui
		if is_instance_valid(_reading_rune_ui):
			_reading_rune_instance = _reading_rune_ui.rune_instance
			_reading_rune_coord = coord
			_reading_rune_ui.set_read_focus(true, reader, rune_read_focus_mode == 2)

func _on_reader_step_done(_coord: Vector2i) -> void:
	_clear_rune_read_focus()

func _on_score_updated(new_total: int) -> void:
	if score_label and game_manager.current_phase == GameEnums.GamePhase.BATTLE:
		score_label.set_value(new_total)


## --- Relic visual highlight callbacks ---

func _on_relic_step_started(_relic_index: int, _relic: RelicInstance) -> void:
	pass

func _on_relic_activation_pulse(relic_index: int, relic: RelicInstance, _unit_index: int, _unit_count: int, duration: float) -> void:
	if relic_index<0 or relic_index>=_relic_slot_uis.size():return
	var slot_ui:SlotUI=_relic_slot_uis[relic_index]
	if not slot_ui.item_ui or slot_ui._relic_instance!=relic:return
	var visual:Node=_relic_activation_visuals.get(relic_index)
	if not is_instance_valid(visual) or visual.target!=slot_ui.item_ui or visual.bound_texture!=slot_ui.item_ui.texture:
		if is_instance_valid(visual):
			visual.clear()
			visual.queue_free()
		visual=preload("res://scripts/ui/relic_activation_visual.gd").new()
		slot_ui.item_ui.add_child(visual)
		visual.bind(slot_ui.item_ui)
		_relic_activation_visuals[relic_index]=visual
	visual.play_unit(duration,_bound_reader)

func _on_relic_step_completed(relic_index: int, _relic: RelicInstance, _multiplier: float) -> void:
	var visual:Node=_relic_activation_visuals.get(relic_index)
	if is_instance_valid(visual):visual.clear()

func _clear_relic_activation_visuals() -> void:
	for visual in _relic_activation_visuals.values():
		if is_instance_valid(visual):visual.clear()

func _on_relic_processing_finished(_combined_multiplier: float) -> void:
	_clear_relic_activation_visuals()


func _on_economy_changed(_event) -> void:
	_update_money_display()


func _update_money_display() -> void:
	if money_label:
		var stats = get_node_or_null("/root/Stats")
		var money = stats.get_money() if stats else 0
		money_label.text = "%d Mana" % money
		money_label.mouse_filter = Control.MOUSE_FILTER_STOP
		# Connect hover signals once for tooltip
		if not money_label.mouse_entered.is_connected(_on_money_hover):
			money_label.mouse_entered.connect(_on_money_hover)
			money_label.mouse_exited.connect(_on_money_hover_end)


func _on_money_hover() -> void:
	var tooltip_manager = get_tree().get_first_node_in_group("tooltip_manager")
	if not tooltip_manager:
		return
	var stats = get_node_or_null("/root/Stats")
	var money = stats.get_money() if stats else 0
	var interest = mini(money / 5, ShopConfig.MAX_INTEREST)
	var text = "[color=yellow]+ %d[/color] de geração espontânea" % interest
	tooltip_manager.show_tooltip(text)


func _on_money_hover_end() -> void:
	var tooltip_manager = get_tree().get_first_node_in_group("tooltip_manager")
	if tooltip_manager:
		tooltip_manager.hide_tooltip()


func _on_level_started(level: int, target: int) -> void:
	if level_label:
		level_label.text = "Level %d" % level
	if target_value_label:
		target_value_label.set_value(target)


func _on_phase_changed(new_phase: GameEnums.GamePhase) -> void:
	# The battle view follows each Reader without changing the player's panel selection.
	if new_phase != GameEnums.GamePhase.BATTLE and _panel_manager and _current_panel_index != _panel_manager.active_panel_index:
		_show_panel(_panel_manager.active_panel_index)
	match new_phase:
		GameEnums.GamePhase.BATTLE:
			# Hide shop during battle
			_hide_shop()
			if score_label:
				score_label.set_value(0)
			# Hide enter shop button during battle
			if enter_shop_button:
				enter_shop_button.visible = false
		GameEnums.GamePhase.RESOLUTION:
			pass  # BattleResultScreen handles end-of-round display
		GameEnums.GamePhase.PLANNING:
			if score_label:
				score_label.clear_value()
			# Hide shop view when planning starts (player can reopen it)
			_hide_shop()
			# Show enter shop button during planning
			if enter_shop_button:
				enter_shop_button.visible = true
		_:
			pass


## Called when the player loses the game - reset panels to initial 3x3 state
func _on_game_lost(_final_level: int) -> void:
	_reset_run_ui()


## Refresh the board and extra inventory for either terminal outcome.
func _reset_run_ui() -> void:
	if _panel_manager:
		_panel_manager.full_reset_all_panels()
		_current_panel_index = 0
		if _bound_grid_manager != _panel_manager.get_panel(0).grid_manager:
			_bind_active_panel_nodes()
		_generate_grid_ui()
		_generate_relic_slots()
		_update_panel_navigation()
	
	# Clear extra inventory (relics, modifiers, pieces)
	if _extra_inventory:
		_extra_inventory.clear_all()
		_update_other_inventory_display()


func _on_enter_shop_pressed() -> void:
	# Allow entering shop during PLANNING phase
	if game_manager and game_manager.current_phase == GameEnums.GamePhase.PLANNING:
		_show_shop()


func _show_shop() -> void:
	# Hide only the grid and battle-specific elements
	# Keep inventories and money visible!
	if grid_container:
		grid_container.visible = false
	
	# Hide battle/panel-specific elements
	if score_label:
		score_label.visible = false
	if target_value_label:
		target_value_label.visible = false
	if level_label:
		level_label.visible = false
	if activator_node:
		activator_node.visible = false
	if previous_panel_button:
		previous_panel_button.visible = false
	if next_panel_button:
		next_panel_button.visible = false
	
	# Hide the EnterShop button while in shop
	if enter_shop_button:
		enter_shop_button.visible = false
	
	# Hide relic slots while in shop (they're panel-specific)
	if relic_slots_container:
		relic_slots_container.visible = false
	
	# Keep inventory container visible
	if inventory_container:
		inventory_container.visible = true
	
	# Keep money label visible
	if money_label:
		money_label.visible = true
	
	# ShopManager is now created in _initialize_panel_system()
	if not _shop_manager:
		push_error("MainController._show_shop() called but _shop_manager was not initialized!")
		return
	
	# Use shop UI from scene (assigned via @export)
	if shop_ui:
		# Connect shop signals if not already connected
		if not shop_ui.rune_purchased.is_connected(_on_shop_rune_purchased):
			shop_ui.rune_purchased.connect(_on_shop_rune_purchased)
		if not shop_ui.piece_purchased.is_connected(_on_shop_piece_purchased):
			shop_ui.piece_purchased.connect(_on_shop_piece_purchased)
		if not shop_ui.modifier_purchased.is_connected(_on_shop_modifier_purchased):
			shop_ui.modifier_purchased.connect(_on_shop_modifier_purchased)
		if not shop_ui.relic_purchased.is_connected(_on_shop_relic_purchased):
			shop_ui.relic_purchased.connect(_on_shop_relic_purchased)
		if not shop_ui.upgrade_completed.is_connected(_on_shop_upgrade_completed):
			shop_ui.upgrade_completed.connect(_on_shop_upgrade_completed)
		if not shop_ui.view_panel_requested.is_connected(_on_view_panel_requested):
			shop_ui.view_panel_requested.connect(_on_view_panel_requested)
		
		# Initialize with shop manager (but don't refresh shop items yet)
		var level = game_manager.current_level if game_manager else 1
		shop_ui.initialize(_shop_manager, level, false)
		shop_ui.visible = true
	else:
		push_warning("MainController: shop_ui not assigned in scene!")


func _hide_shop() -> void:
	if shop_ui:
		shop_ui.visible = false
	
	# Show the grid again
	if grid_container:
		grid_container.visible = true
	
	# Show battle/panel-specific elements
	if score_label:
		score_label.visible = true
	if target_value_label:
		target_value_label.visible = true
	if level_label:
		level_label.visible = true
	if activator_node:
		activator_node.visible = true
	if previous_panel_button:
		previous_panel_button.visible = true
	if next_panel_button:
		next_panel_button.visible = true
	
	# Show the EnterShop button when in GameUI during PLANNING phase
	if enter_shop_button:
		var in_planning_phase = game_manager and game_manager.current_phase == GameEnums.GamePhase.PLANNING
		enter_shop_button.visible = in_planning_phase
	
	# Show relic slots again (they're panel-specific)
	if relic_slots_container:
		relic_slots_container.visible = true
	
	# Keep inventory container visible (always visible)
	if inventory_container:
		inventory_container.visible = true
	
	# Keep money label visible
	if money_label:
		money_label.visible = true


func _on_shop_rune_purchased(rune: RuneInstance) -> void:
	if inventory_manager:
		inventory_manager.add_rune(rune)
		_on_inventory_updated()


func _on_shop_piece_purchased(piece: SlotPieceInstance) -> void:
	# Slot pieces go to ExtraInventory for placement on panels
	if _extra_inventory:
		_extra_inventory.add_slot_piece(piece)
		print("Piece added to inventory: %s" % piece.data.display_name)
	else:
		push_warning("No ExtraInventory to store piece")


func _on_shop_modifier_purchased(modifier: SlotModifierData) -> void:
	# Modifiers go to ExtraInventory for application on slots
	if _extra_inventory:
		_extra_inventory.add_modifier(modifier)
		print("Modifier added to inventory: %s" % modifier.display_name)
	else:
		push_warning("No ExtraInventory to store modifier")


func _on_shop_relic_purchased(relic: RelicInstance) -> void:
	# Relics go to ExtraInventory for attachment to panels
	if _extra_inventory:
		_extra_inventory.add_relic(relic)
		print("Relic added to inventory: %s" % relic.data.display_name)
	else:
		push_warning("No ExtraInventory to store relic")


func _on_shop_upgrade_completed(new_rune: RuneInstance) -> void:
	if inventory_manager:
		inventory_manager.add_rune(new_rune)
		_on_inventory_updated()


func _on_free_pick_granted(count: int) -> void:
	if _shop_manager:
		_shop_manager.grant_free_pick(count)


# --- View Toggle: Shop vs Panel (using existing buttons) ---

func _on_view_panel_requested() -> void:
	# Called when "Manage Runes" button is pressed in ShopUI
	# Switch from ShopUI to GameUI (panel view)
	_hide_shop()
	
	# Show the EnterShop button so user can go back to shop
	if enter_shop_button:
		enter_shop_button.visible = true


func _create_stats_display() -> void:
	if _stats_display:
		return  # Already exists
	
	var ui_parent = get_tree().get_first_node_in_group("ui_layer")
	if not ui_parent:
		ui_parent = self
	
	_stats_display = StatsDisplay.create_panel(ui_parent, Vector2(10, 270))


func _remove_stats_display() -> void:
	if _stats_display:
		_stats_display.queue_free()
		_stats_display = null


## Check if the shared inventory is full (runes + extra items >= absolute limit of 8)
func is_inventory_full() -> bool:
	var total_items: int = inventory_manager.get_rune_count()
	if _extra_inventory:
		# Relics do not enter the bag storage limit check per Design Spec
		total_items += _extra_inventory.modifiers.size()
		total_items += _extra_inventory.slot_pieces.size()
	return total_items >= 8


# --- Extra Inventory (Pieces, Modifiers, Relics) Display ---

func _on_extra_inventory_updated() -> void:
	_update_other_inventory_display()


## Update InventoryContainer to show runes and extra items from both inventories
func _update_other_inventory_display() -> void:
	if inventory_ui_slots.is_empty():
		return

	var slot_count := inventory_ui_slots.size()
	var occupied_slots: Array = []
	occupied_slots.resize(slot_count)

	# Always start from fixed empty cells, then fill runes/extras.
	for i in range(slot_count):
		occupied_slots[i] = false
		var slot_ui = inventory_ui_slots[i]
		slot_ui.inventory_index = -1
		slot_ui.clear_display()

	# Runes always occupy their fixed index from InventoryManager.
	var rune_slots := mini(slot_count, inventory_manager.max_slots)
	for i in range(rune_slots):
		var rune = inventory_manager.get_rune_at(i)
		if rune:
			var slot_ui = inventory_ui_slots[i]
			slot_ui.inventory_index = i
			slot_ui.set_rune(rune)
			occupied_slots[i] = true

	# Extras keep stable visual slots when possible, without compacting.
	var extras := _collect_extra_inventory_items()
	_cleanup_extra_item_slot_map(extras, slot_count)

	var pending_extras: Array = []
	for extra in extras:
		var key: String = extra["key"]
		var mapped_slot := int(_extra_item_slot_map.get(key, -1))
		if mapped_slot >= 0 and mapped_slot < slot_count and not occupied_slots[mapped_slot]:
			_render_extra_item_at(mapped_slot, extra)
			occupied_slots[mapped_slot] = true
		else:
			pending_extras.append(extra)

	for extra in pending_extras:
		var next_empty := _find_first_empty_visual_slot(occupied_slots)
		if next_empty == -1:
			continue
		var key: String = extra["key"]
		_extra_item_slot_map[key] = next_empty
		_render_extra_item_at(next_empty, extra)
		occupied_slots[next_empty] = true


## Add initial extra inventory items (called by GameManager)
func add_initial_extra_items(relics: Array[RelicData], modifiers: Array[SlotModifierData], pieces: Array[SlotPieceData]) -> void:
	if not _extra_inventory:
		push_warning("MainController.add_initial_extra_items: _extra_inventory is null")
		return

	# Start every run from a clean extra inventory state.
	_extra_inventory.clear_all()
	
	for relic_data in relics:
		var instance = RelicInstance.new(relic_data)
		_extra_inventory.add_relic(instance)
	
	for modifier in modifiers:
		_extra_inventory.add_modifier(modifier)
	
	for piece_data in pieces:
		var instance = SlotPieceInstance.new(piece_data)
		_extra_inventory.add_slot_piece(instance)

## Handle item returned to other_inventory (e.g., relic dragged from relic slot)
func _on_extra_item_returned(item_type: String, item_data: Variant, item_instance: Variant, target_slot_ui: SlotUI) -> void:
	if item_type != "relic" or not (item_instance is RelicInstance):
		return
	if not target_slot_ui or not _extra_inventory:
		return

	var relic = item_instance as RelicInstance
	var relic_label := _relic_log_label(relic)
	var target_label := _slot_ui_log_label(target_slot_ui)

	var target_slot_index := _get_inventory_visual_slot_index(target_slot_ui)
	if target_slot_index == -1:
		return

	# Keep strict drop rules: only accept returns into an empty visual inventory slot.
	if not _is_inventory_drop_target_empty(target_slot_ui):
		_log_inventory_event("relic_return_blocked_slot_occupied", {
			"relic": relic_label,
			"target": target_label,
			"target_slot": target_slot_index
		})
		return

	var source_panel_index: int = int(relic.attached_panel_index)

	# Remove from the panel it was attached to.
	if _panel_manager and relic.attached_panel_index >= 0:
		var panel = _panel_manager.get_panel(relic.attached_panel_index)
		if panel:
			panel.detach_relic(relic)

	# Clear panel attachment and reserve the exact visual slot before adding back.
	relic.detach_from_panel()
	var reserved_key := _reserve_extra_item_target_slot("relic", item_data, relic, target_slot_index)
	var add_success := _extra_inventory.add_relic(relic)

	if not add_success and not reserved_key.is_empty():
		_extra_item_slot_map.erase(reserved_key)

	_log_inventory_event("relic_return_to_inventory", {
		"from_panel": source_panel_index,
		"relic": relic_label,
		"result": "ok" if add_success else "failed",
		"target": target_label,
		"target_slot": target_slot_index
	})

	_update_other_inventory_display()
	_update_relic_slots_display()


## Get the shop manager instance.
func get_shop_manager() -> ShopManager:
	return _shop_manager
