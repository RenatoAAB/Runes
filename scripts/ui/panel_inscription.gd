extends Node2D

# Board-only animation. Rune resources supply their ordinary readout through TooltipBuilder.
var resonance := preload("res://scripts/ui/panel_resonance.gd").new()
var main: Node
var manager: TooltipManager
var _reader: Reader
var marks := preload("res://scripts/ui/reading_marks.gd").new()
var _description_dirty := true

## Tint the visited socket red for inspection. F3 toggles this in debug builds.
@export var debug_reader_highlight := false:
	set(enabled):
		debug_reader_highlight = enabled and OS.is_debug_build()
		if is_node_ready():
			_sync_debug_highlight()
@onready var light := $ReaderLight
@onready var crystal_entity := $CrystalEntity
@onready var _debug_fill: ColorRect = $DebugReaderHighlight

var source := Vector2i(-1, -1)
var source_rune: RuneInstance
var source_name: String:
	get:
		return source_rune.data.rune_name if source_rune else ""
var preview := false
var targets: Array[Vector2i] = []
var lit_cells: Array[Vector2i] = []
var attuned_cells: Array[Vector2i] = []
var _affinity_elements: Dictionary[Vector2i, int] = {}
var step := Vector2i(-1, -1)
var previous := Vector2i(-1, -1)
var elapsed := 0.0
var duration := 0.45
var _reader_generation := -1
var _had_note := false
var _entity_released := false
var read_progress: float:
	get:
		return clampf(elapsed / maxf(duration, 0.001), 0.0, 1.0)

var vortex := preload("res://scripts/ui/relic_vortex.gd").new()

func _present_relic(index: int, relic: RelicInstance, entering: bool) -> Tween:
	if not entering:
		return vortex.depart()
	if not _had_note or not light.orb.visible or not main.grid_container.is_visible_in_tree():
		return null
	if index >= main._relic_slot_uis.size():
		return null
	var slot = main._relic_slot_uis[index]
	if slot._relic_instance != relic or not slot.item_ui or not slot.item_ui.texture:
		return null
	marks.clear(true)
	return vortex.approach(light, main.score_label, slot.item_ui, relic.data.id)

func setup(game: Node) -> void:
	add_child(vortex)
	vortex.z_index = 180
	main = game
	resonance.name = "PanelResonance"
	add_child(resonance)
	if main.activator_node:
		light.crystal_progress.connect(main.activator_node.follow_crystal)
		light.absorption_changed.connect(main.activator_node.on_absorption_changed)
	marks.name = "ReadingMarks"
	add_child(marks)
	move_child(marks, 0)
	manager = main.get_node("UI/TooltipManager")
	main.grid_container.visibility_changed.connect(_board_layout_changed)
	main.grid_container.sort_children.connect(_board_layout_changed)
	main.game_manager.phase_changed.connect(_phase_changed)
	EventBus.rune_activation_started.connect(_rune_sounded)
	set_process_unhandled_key_input(OS.is_debug_build())

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.get_keycode_with_modifiers() == KEY_F3:
		debug_reader_highlight = not debug_reader_highlight
		get_viewport().set_input_as_handled()

func _board_layout_changed() -> void:
	if not main.grid_container.is_visible_in_tree():
		_return_entity(true)
		vortex.reset()
		light.clear()
		marks.clear()
	_sync_debug_highlight()
	queue_redraw()

func _sync_debug_highlight() -> void:
	_debug_fill.hide()
	if not debug_reader_highlight or not _reader or not _reader.is_running or not main.grid_container.is_visible_in_tree():
		return
	var cell: SlotUI = main.grid_ui_slots.get(step)
	if cell:
		_debug_fill.position = to_local(cell.global_position)
		_debug_fill.size = cell.size
		_debug_fill.show()

func bind_reader(reader: Reader) -> void:
	if _reader == reader:
		return
	if is_instance_valid(_reader):
		_reader.present_crystal = Callable()
		_reader.present_relic = Callable()
		_reader.step_departing.disconnect(_step_departing)
		_reader.sequence_started.disconnect(_begin_reading)
		_reader.sequence_stopped.disconnect(_clear_step)
		_reader.step_started.disconnect(_step_started)
		_reader.step_completed.disconnect(_step_completed)
		_reader.sequence_finished.disconnect(_sequence_finished.bind(_reader))
	reset_panel()
	_reader = reader
	light.element_filter.reader = reader
	if _reader:
		_reader.present_crystal = _present_crystal
		_reader.present_relic = _present_relic
		_reader.step_departing.connect(_step_departing)
		_reader.sequence_started.connect(_begin_reading)
		_reader.sequence_stopped.connect(_clear_step)
		_reader.step_started.connect(_step_started)
		_reader.step_completed.connect(_step_completed)
		_reader.sequence_finished.connect(_sequence_finished.bind(_reader))

func reset_panel() -> void:
	_close_inscription()
	_clear_step()
	invalidate()

func invalidate() -> void:
	_description_dirty = true

func _begin_reading(_context: BattleContext) -> void:
	marks.begin(_reader)
	if main.game_manager.current_phase == GameEnums.GamePhase.BATTLE and main.grid_container.is_visible_in_tree() and crystal_entity.is_visible_in_tree():
		_reader.release_light = _release_light

func _release_light(coord: Vector2i) -> Tween:
	if not main.grid_container.is_visible_in_tree() or not main.grid_ui_slots.has(coord) or not crystal_entity.is_visible_in_tree():
		return null
	var entrance: Tween = crystal_entity.begin_reading(center_at(coord))
	_entity_released = entrance != null and entrance.is_valid()
	return entrance

func _return_entity(cancelled := false) -> void:
	if not _entity_released:
		return
	_entity_released = false
	if cancelled:
		crystal_entity.cancel_reading()
	else:
		crystal_entity.finish_reading()

func _step_started(coord: Vector2i) -> void:
	light.show()
	_close_inscription()
	if _reader_generation != _reader._sequence_generation:
		light.clear()
		_had_note = false
		previous = Vector2i(-1, -1)
		_reader_generation = _reader._sequence_generation
		if not marks.is_bound_to(_reader):
			marks.begin(_reader)
	if main.grid_container.is_visible_in_tree():
		marks.visit(coord)
	step = coord
	if main.grid_container.is_visible_in_tree() and main.grid_ui_slots.has(coord) and _reader.has_light_contact(_reader.grid_manager.get_slot(coord)):
		light.touch(center_at(coord))
		# Use the very same contact as the light, before residue collection
		# changes the slot. A silent transit or a split chord adds no beats.
		if main.activator_node:
			main.activator_node.read_contact(_reader.current_step_seconds)
	elapsed = 0.0
	_sync_debug_highlight()
	queue_redraw()

func _step_departing(destination: Vector2i, seconds: float) -> void:
	duration = seconds
	if main.grid_container.is_visible_in_tree() and main.grid_ui_slots.has(destination):
		if not light.orb.visible:
			light.touch(center_at(step) + Vector2(-26, -18))
		marks.depart(step, destination, seconds)
		light.fly_to(center_at(destination), seconds)

func _rune_sounded(slot: GridSlot, rune: RuneInstance, batch: int) -> void:
	if _reader and _reader.is_running and slot and _reader.grid_manager.get_slot(slot.grid_position) == slot:
		_had_note = true
		if rune and main.grid_container.is_visible_in_tree():
			var elements := rune.get_elements()
			marks.activate(slot, rune, elements)
			light.flash_elements(elements, batch)
			if batch >= 0 and main.grid_ui_slots.has(slot.grid_position) and light.orb.visible:
				light.split.collect(center_at(slot.grid_position), elements, light.head, _reader.current_step_seconds)

func _present_crystal() -> Tween:
	marks.clear(true)
	if not _had_note or not main.grid_container.is_visible_in_tree() or main.game_manager.current_phase != GameEnums.GamePhase.BATTLE:
		light.clear()
		_return_entity()
		return null
	var discharge: Tween = light.absorb()
	if discharge:
		discharge.finished.connect(_return_entity, CONNECT_ONE_SHOT)
	else:
		_return_entity()
	return discharge

func _step_completed(coord: Vector2i) -> void:
	if step == coord:
		previous = coord
		step = Vector2i(-1, -1)
		_debug_fill.hide()
		queue_redraw()

func _sequence_finished(_score: int, reader: Reader) -> void:
	if reader == _reader:
		_clear_step(true)

func _clear_step(finish_pickups := false) -> void:
	vortex.reset()
	if is_instance_valid(_reader):
		_reader.release_light = Callable()
	_return_entity(true)
	marks.clear(finish_pickups)
	_had_note = false
	light.clear()
	previous = Vector2i(-1,-1)
	step = previous
	_reader_generation = -1
	elapsed = 0.0
	_debug_fill.hide()
	queue_redraw()

func _phase_changed(phase: GameEnums.GamePhase) -> void:
	if phase != GameEnums.GamePhase.BATTLE:
		_clear_step(phase in [GameEnums.GamePhase.RESOLUTION, GameEnums.GamePhase.PLANNING])
	if phase != GameEnums.GamePhase.PLANNING:
		# Native hover and the inscription share the same effect indices. Clear
		# them before restoring overlays or starting the Reader.
		main.grid_highlighter.clear_highlights()
		manager.hide_tooltip()
		manager.clear_slot_tooltip()
		_close_inscription()

func _close_inscription() -> void:
	if not preview:
		return
	preview = false
	source_rune = null
	resonance.clear()
	lit_cells.clear()
	attuned_cells.clear()
	_affinity_elements.clear()
	targets.clear()
	for cell in main.grid_ui_slots.values():
		cell.multi_effect_overlay.show()
	queue_redraw()

func _hovered_board_slot() -> GridSlot:
	if not _reader or _reader.is_running or main.game_manager.current_phase != GameEnums.GamePhase.PLANNING:
		return null
	if not main.grid_container.is_visible_in_tree() or get_viewport().gui_is_dragging():
		return null
	var face := get_viewport().gui_get_hovered_control() as RuneUI
	if not face or not face.rune_instance:
		return null
	var cell := face.get_parent() as SlotUI
	if not cell or main.grid_ui_slots.get(cell.grid_coord) != cell:
		return null
	var slot: GridSlot = main.grid_manager.get_slot(cell.grid_coord)
	if slot and slot.rune == face.rune_instance:
		return slot
	return null

func _process(delta: float) -> void:
	if not main:
		return
	if step.x >= 0 and (not _reader or not _reader.is_running):
		_clear_step()
	if step.x >= 0 and _reader:
		elapsed += delta
	var slot := _hovered_board_slot()
	if not slot:
		_close_inscription()
		if step.x >= 0:
			queue_redraw()
		return

	var entering := not preview or source != slot.grid_position or source_rune != slot.rune
	if entering:
		source = slot.grid_position
		source_rune = slot.rune
	preview = true
	if entering or _description_dirty:
		_refresh_preview(slot, _description_dirty)
		_description_dirty = false
	resonance.advance(delta)

func _refresh_preview(slot: GridSlot, grid_changed: bool) -> void:
	# Re-evaluate native text and highlights only when something under a still pointer changed.
	if grid_changed:
		var face := get_viewport().gui_get_hovered_control() as RuneUI
		face._on_mouse_entered()
	var highlighter: GridHighlighter = main.grid_highlighter
	_affinity_elements.clear()
	var ctx := EffectContext.new(source_rune, slot, highlighter._preview_context)
	for i in source_rune.data.effects.size():
		ctx.effect_index = i
		var effect := source_rune.data.effects[i]
		if effect:
			_collect_affinities(effect.condition, ctx, _affinity_elements)
	targets.clear()
	for coord: Vector2i in main.grid_ui_slots:
		if coord != source and not highlighter.get_effects_at_position(coord).is_empty():
			targets.append(coord)
	attuned_cells.assign(_affinity_elements.keys())
	lit_cells.assign(targets)
	resonance.preview(main, source_rune, slot)

func _collect_affinities(condition: NewEffectCondition, ctx: EffectContext, affinities: Dictionary[Vector2i, int]) -> void:
	if condition is ConditionComposite:
		for part in condition.conditions:
			_collect_affinities(part, ctx, affinities)
	elif condition is ConditionElementAdjacentNew:
		for neighbor in condition.get_highlight_slots(ctx):
			for elem in neighbor.rune.get_elements():
				if elem in condition.required_elements:
					affinities[neighbor.grid_position] = elem
					break

func center_at(coord: Vector2i) -> Vector2:
	var cell: SlotUI = main.grid_ui_slots[coord]
	return (cell.global_position + cell.size * 0.5 - global_position).round()

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN and preview:
		_close_inscription()
