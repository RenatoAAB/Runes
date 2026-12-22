extends Node2D

# Board-only animation. Rune resources supply their ordinary readout through TooltipBuilder.
const FACE := preload("res://text/fonts/body.tres")
const INK := Color("#23172e")
const LIGHT := Color("#f9cf9c")
const GOLD := Color("#ffdc8f")
const MUTED := Color("#bbabb3")
const PULSE_PERIOD := 1.65
const TRAVEL_SECONDS := 1.12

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
var stamped_cells: Array[Vector2i] = []
var stamp_symbols := ""
var _stamp_glyphs := PackedStringArray()
var _stamp_textures: Array[Texture2D] = []
var _stamp_possible := false
var targets: Array[Vector2i] = []
var lit_cells: Array[Vector2i] = []
var attuned_cells: Array[Vector2i] = []
var _affinity_elements: Dictionary[Vector2i, int] = {}
var _affinities_by_effect: Array[Dictionary] = []
var pulse_time := 0.0
var affinity_time := 0.0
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

func setup(game: Node) -> void:
	main = game
	if main.activator_node:
		light.crystal_progress.connect(main.activator_node.follow_crystal)
		light.absorption_changed.connect(main.activator_node.on_absorption_changed)
	marks.name = "ReadingMarks"
	add_child(marks)
	move_child(marks, 0)
	manager = main.get_node("UI/TooltipManager")
	manager.effect_focus_changed.connect(_effect_focus_changed)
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
	main.grid_highlighter.set_effect_focus(-1)
	for coord in lit_cells:
		main.grid_ui_slots[coord].set_insight_mana_phase(Vector2i.ZERO, -1.0)
	for coord in attuned_cells:
		main.grid_ui_slots[coord].set_insight_affinity(-1, 0.0)
	lit_cells.clear()
	attuned_cells.clear()
	_affinity_elements.clear()
	_affinities_by_effect.clear()
	targets.clear()
	_clear_stamp()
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
	var had_targets := not targets.is_empty()
	if entering:
		source = slot.grid_position
		source_rune = slot.rune
		pulse_time = 0.0
		affinity_time = 0.0
	preview = true
	if entering or _description_dirty:
		_refresh_preview(slot, _description_dirty)
		_description_dirty = false
	if not had_targets and not targets.is_empty():
		pulse_time = 0.0
	else:
		pulse_time = fmod(pulse_time + delta, PULSE_PERIOD)
	affinity_time = fmod(affinity_time + delta, 2.1)
	_update_liquid()

func _refresh_preview(slot: GridSlot, grid_changed: bool) -> void:
	# Re-evaluate native text and highlights only when something under a still pointer changed.
	if grid_changed:
		var face := get_viewport().gui_get_hovered_control() as RuneUI
		face._on_mouse_entered()
	var highlighter: GridHighlighter = main.grid_highlighter
	_affinities_by_effect.clear()
	var ctx := EffectContext.new(source_rune, slot, highlighter._preview_context)
	for i in source_rune.data.effects.size():
		ctx.effect_index = i
		var effect := source_rune.data.effects[i]
		var affinities: Dictionary[Vector2i, int] = {}
		if effect:
			_collect_affinities(effect.condition, ctx, affinities)
		_affinities_by_effect.append(affinities)
	_set_board_focus(manager.focused_effect_index if source_rune == manager.inspected_rune else -1)


func _effect_focus_changed(index: int) -> void:
	if preview and source_rune == manager.inspected_rune:
		var slot := _hovered_board_slot()
		if slot and slot.rune == source_rune:
			_set_board_focus(index)
			pulse_time = 0.0
			_update_liquid()

func _set_board_focus(index: int) -> void:
	var highlighter: GridHighlighter = main.grid_highlighter
	highlighter.set_effect_focus(index)
	_refresh_stamp(index)
	targets.clear()
	for coord: Vector2i in main.grid_ui_slots:
		if coord != source and not highlighter.get_effects_at_position(coord).is_empty():
			targets.append(coord)
	_affinity_elements.clear()
	for i in _affinities_by_effect.size():
		if index < 0 or index == i:
			_affinity_elements.merge(_affinities_by_effect[i], true)
	# A single elemental condition already distinguishes contributors (element glow)
	# from recipients (travelling mana). Keep native markings for value sources.
	var effects := source_rune.data.effects
	var single_index := 0 if effects.size() == 1 else index
	var selected: GameEffect = effects[single_index] if single_index >= 0 and single_index < effects.size() else null
	var single_affinity := selected != null and selected.condition is ConditionElementAdjacentNew
	for cell in main.grid_ui_slots.values():
		var needs_overlay := not single_affinity or not highlighter.get_value_sources_at_position(cell.grid_coord).is_empty()
		cell.multi_effect_overlay.visible = needs_overlay
	queue_redraw()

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

func _clear_stamp() -> void:
	stamped_cells.clear()
	stamp_symbols = ""
	_stamp_glyphs.clear()
	_stamp_textures.clear()
	_stamp_possible = false


func _refresh_stamp(index: int) -> void:
	_clear_stamp()
	if index < 0 or manager.inspected_rune != source_rune:
		return
	var page := manager.focused_page()
	if page.is_empty() or not page.enabled or not page.known or page.index != index:
		return
	stamped_cells.assign(page.shape_cells)
	if stamped_cells.is_empty():
		return
	stamp_symbols = page.symbols
	_stamp_glyphs = page.glyphs.duplicate()
	_stamp_possible = page.possible
	for glyph in _stamp_glyphs:
		_stamp_textures.append(TooltipFormatter.glyph_texture(glyph))


func _update_liquid() -> void:
	var next: Array[Vector2i] = []
	if manager.focused_effect_index < 0 or not stamped_cells.is_empty() or not targets.is_empty():
		next.append(source)
		next.append_array(targets)
	for coord in lit_cells:
		if coord not in next:
			main.grid_ui_slots[coord].set_insight_mana_phase(Vector2i.ZERO,-1.0)
	var phase := minf(1.0, pulse_time / TRAVEL_SECONDS)
	for coord in next:
		main.grid_ui_slots[coord].set_insight_mana_phase(coord - source,phase)
	lit_cells = next

	for coord in attuned_cells:
		if not _affinity_elements.has(coord):
			main.grid_ui_slots[coord].set_insight_affinity(-1,0.0)
	var breath := 0.5 - 0.5*cos(TAU*affinity_time/2.1)
	for coord in _affinity_elements:
		main.grid_ui_slots[coord].set_insight_affinity(_affinity_elements[coord],0.30 + 0.62*breath)
	attuned_cells.assign(_affinity_elements.keys())

func center_at(coord: Vector2i) -> Vector2:
	var cell: SlotUI = main.grid_ui_slots[coord]
	return (cell.global_position + cell.size * 0.5 - global_position).round()

func diamond(p: Vector2, r: int, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p+Vector2(0,-r),p+Vector2(r,0),p+Vector2(0,r),p+Vector2(-r,0)]),color)

## Stamp the effect onto its actual socket, including effects whose target is
## the source itself. Reading uses its own drawing path below.
func _draw_stamps() -> void:
	for coord in stamped_cells:
		var center := center_at(coord)
		if _stamp_glyphs.size() == 1 and _stamp_glyphs[0] == "destroyed_x":
			draw_texture_rect(_stamp_textures[0], Rect2(center - Vector2(16, 16), Vector2(32, 32)), false)
			continue
		var count := maxi(1, _stamp_glyphs.size())
		var size_px := mini(14, 34 / count)
		var badge := Rect2(center + Vector2(17 - count * size_px, 3), Vector2(count * size_px, size_px))
		draw_rect(badge.grow(1), INK)
		if _stamp_possible:
			draw_rect(badge.grow(1), MUTED, false, 1.0)
		if _stamp_glyphs.is_empty():
			diamond(badge.get_center(), 3, GOLD)
		for i in _stamp_glyphs.size():
			var at := badge.position + Vector2(i * size_px, 0)
			if _stamp_textures[i]:
				draw_texture_rect(_stamp_textures[i], Rect2(at, Vector2.ONE * size_px), false)
			else:
				draw_string(FACE, at + Vector2(1, size_px - 1), _stamp_glyphs[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, LIGHT)


func _draw() -> void:
	if preview and main and main.grid_container.is_visible_in_tree():
		_draw_stamps()
