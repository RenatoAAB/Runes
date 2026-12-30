class_name BattleResultScreen
extends Control
## The approved notebook presents the completed round snapshot, never live rune state.

signal continue_pressed

const INK := Color("492716")
const SECONDARY := Color("71361f")
const TEAL := Color("763322")
const GREEN := Color("643121")
const RED := Color("b33831")
const RULE := Color("96502d99")
const PAPER := Color("fdcbb0")
const BODY_SIZE := 28
const TITLE_SIZE := 15
const TEXT_SCALE := 0.5
const LINE_HEIGHT := 16
const CONTENT_WIDTH := 176.0
const COLUMN_STEP := 210
const PAGE_HEIGHT := 155
const BOOK_SCALE := 1.32
const COVER := preload("res://sprites/ui/notebook/grimoire/cover.png")
var spread := 0
var spread_count := 1
var row_spreads: Array[int] = []
var _folio: Label
var _leaf := preload("res://scripts/ui/grimoire_leaf.gd").new()
var _turn: Tween
var _faces: Array[SubViewport] = []
var _heading := Control.new()
const ResidueFX = preload("res://scripts/ui/tooltip_fx_mana_residue.gd")
const AnomalyFX = preload("res://scripts/ui/tooltip_fx_mana_anomaly.gd")
const Ink := preload("res://scripts/ui/keyword_ink.gd")
const Motion := preload("res://scripts/ui/book_motion.gd")
const PORTRAIT_INK := preload("res://resources/shaders/engraved_portrait.gdshader")
var _engraving := ShaderMaterial.new()
var _atmosphere := ColorRect.new()
var _reveal: Tween
const HEAT_ICON = preload("res://sprites/ui/notebook/icons/heat.png")

@export var title_label: Label
@export var score_label: RichTextLabel
@export var stats_container: VBoxContainer # Kept for scene/API compatibility.
@export var continue_button: Button

var _is_victory := false
var _is_run_complete := false
var _continue_emitted := false
var _font: Font = preload("res://text/fonts/body.tres")
var _title_font: Font = preload("res://text/fonts/title.tres")
var modal_layer: CanvasLayer
var modal: Control
var page: Control
var content: Control
var status_label: Label
var target_label: Label
var heat_bar: Control
var heat_generated_label: Label
var heat_consumed_label: Label
var row_bounds: Array[Rect2] = []
var summary: Dictionary = {}
var _suspended_input: Array[Dictionary] = []
var legend_button: Button
var legend_panel: Control
var flow_records: Array[Dictionary] = []
var relic_top := 0.0
var mana_label: Label
var score_icon: TextureRect
var badge_records: Array[Dictionary] = []
const Inscription := preload("res://scripts/ui/grimoire_layout.gd")
var notebook := Inscription.new()
var _inspect_regions: Array[Dictionary] = []
var _inspect_index := -1
var _note_grace := 0.0
var _inspect_data: Dictionary = {}
var _inspect_pages: Array[Dictionary] = []
var _selection: Control
var _pointer := Vector2(-1, -1)
const BOOK_REST := Vector2(91, 8)
const PALM := preload("res://sprites/ui/notebook/grimoire/palm.png")
const THUMB := preload("res://sprites/ui/notebook/grimoire/thumb.png")
var reviewing_panel := false
var _panel_rect := Rect2()
var _review_faces: Dictionary = {}
var _book_move: Tween
var _return_lock := false
var _peek_delay := 0.0
var _bookmark := -1

func _prepare_review() -> void:
	_reset_review()
	var board := get_parent()
	while board and not board is MainController:
		board = board.get_parent()
	if not board:
		return
	for slot: SlotUI in board.grid_ui_slots.values():
		if not slot.is_visible_in_tree():
			continue
		var box := slot.get_global_rect()
		_panel_rect = _panel_rect.merge(box) if _panel_rect.has_area() else box
		if slot.rune_ui and slot.rune_ui.rune_instance:
			_review_faces[slot.rune_ui.rune_instance.get_instance_id()] = slot.rune_ui

func _reset_review() -> void:
	if _book_move: _book_move.kill()
	for face in _review_faces.values():
		if is_instance_valid(face): face.set_review_hover(false)
	_review_faces.clear()
	_panel_rect = Rect2()
	reviewing_panel = false
	_return_lock = false
	_peek_delay = 0.0
	_bookmark = -1
	if is_instance_valid(page): page.position = BOOK_REST

func _sync_review() -> void:
	var visible_ids := {}
	if reviewing_panel:
		for region in _inspect_regions:
			if region.kind == "rune" and region.spread == spread:
				visible_ids[region.row.get("instance_id",0)] = true
	for id in _review_faces:
		var face: RuneUI = _review_faces[id]
		if is_instance_valid(face):
			face.set_review_hover(visible_ids.has(id))

func _move_book(down: bool) -> void:
	if down == reviewing_panel: return
	reviewing_panel = down
	_peek_delay = 0.0
	_clear_inspection()
	_sync_review()
	if _book_move: _book_move.kill()
	_book_move = create_tween()
	var end_y := maxf(285.0, _panel_rect.end.y + 12.0) if down else BOOK_REST.y
	_book_move.tween_property(page, "position:y", end_y, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _panel_motion(delta: float) -> bool:
	if not _panel_rect.has_area() or legend_panel.visible: return false
	var inside := _pointer.x >= _panel_rect.position.x - 4 and _pointer.x < _panel_rect.end.x + 4 and _pointer.y >= 0 and _pointer.y <= _panel_rect.end.y + 7
	if not inside:
		_return_lock = false
		_peek_delay = 0.0
		if reviewing_panel: _move_book(false)
	elif not _return_lock and not reviewing_panel and not _leaf.visible:
		# The exposed upper edge and spine let the reader reach the board.
		# An actual entry takes priority over the panel under its ink.
		var local := content.get_global_transform().affine_inverse() * _pointer
		var in_ink := false
		for region in _inspect_regions:
			if region.spread == spread and region.box.has_point(local):
				in_ink = true
				break
		if _pointer.y < 45 or (not in_ink and not notebook.visible and _pointer.y < BOOK_REST.y + 236):
			_peek_delay += delta
			if _peek_delay >= 0.16: _move_book(true)
		else:
			_peek_delay = 0.0
	return reviewing_panel or (_book_move != null and _book_move.is_running())

func _select_panel_rune(at: Vector2) -> void:
	for id in _review_faces:
		var face: RuneUI = _review_faces[id]
		if not is_instance_valid(face) or not face.rune_instance or face.rune_instance.get_instance_id() != id:
			continue
		var cell := face.get_parent() as SlotUI
		if not cell or not cell.get_global_rect().has_point(at): continue
		for index in row_spreads.size():
			if summary.runes[index].get("instance_id",-1) != id: continue
			_return_lock = true
			_move_book(false)
			set_spread(row_spreads[index], true)
			_pointer = at
			_bookmark = index
			_selection.position = row_bounds[index].position
			_selection.size = row_bounds[index].size
			_selection.queue_redraw()
			_selection.show()
			return
		return


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build()
	visibility_changed.connect(_sync_visibility)
	hide()

func _sync_visibility() -> void:
	if modal_layer:
		modal_layer.visible = is_visible_in_tree()
	if not is_visible_in_tree():
		_reset_review()
		_clear_inspection()
		_restore_input()

func _exit_tree() -> void:
	_reset_review()
	_restore_input()

func _suspend_input(node: Node) -> void:
	if node == self or node.is_in_group("rune_console"): return
	# Some production sprites consume _input before GUI hit testing. Suspend those
	# listeners while this modal owns input, preserving each original setting.
	if not node is Viewport and (node.is_processing_input() or node.is_processing_unhandled_input() or node.is_processing_unhandled_key_input()):
		_suspended_input.append({"node":weakref(node),"input":node.is_processing_input(),"unhandled":node.is_processing_unhandled_input(),"key":node.is_processing_unhandled_key_input()})
		node.set_process_input(false)
		node.set_process_unhandled_input(false)
		node.set_process_unhandled_key_input(false)
	for child in node.get_children(): _suspend_input(child)

func _restore_input() -> void:
	for state in _suspended_input:
		var node = state.node.get_ref()
		if node:
			node.set_process_input(state.input)
			node.set_process_unhandled_input(state.unhandled)
			node.set_process_unhandled_key_input(state.key)
	_suspended_input.clear()

func _lock_note(active: bool) -> void:
	notebook.investigate(active)
	var facing := 1 if notebook.position.x < COLUMN_STEP else -1
	notebook.definition.position = Vector2(COLUMN_STEP * facing, 0)
	content.visible = not active
	heat_bar.visible = not active and summary.has("heat_generated") and summary.has("heat_consumed")


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if notebook.visible and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ALT or (event.keycode == KEY_ESCAPE and notebook.definition.visible):
			_lock_note(not notebook.definition.visible)
			get_viewport().set_input_as_handled()
			return
	if notebook.definition.visible:
		if event is InputEventMouseMotion:
			_pointer = event.position
			notebook.inspect_at(_pointer)
		else:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch and event.pressed and _panel_rect.has_area() and not legend_panel.visible:
		_pointer = event.position
		if reviewing_panel:
			if _panel_rect.has_point(_pointer): _select_panel_rune(_pointer)
			else: _move_book(false)
			get_viewport().set_input_as_handled()
			return
		if _pointer.y < _panel_rect.position.y and absf(_pointer.x - _panel_rect.get_center().x) < _panel_rect.size.x * 0.5:
			_return_lock = false
			_move_book(true)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouse:
		_pointer = event.position
		if event is InputEventMouseMotion and _return_lock and (_pointer.y < _panel_rect.position.y or not _panel_rect.has_point(_pointer)):
			_return_lock = false
		if event is InputEventMouseMotion and _bookmark >= 0 and not _return_lock:
			_bookmark = -1
			_selection.hide()
			_selection.queue_redraw()
	if reviewing_panel and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed: _select_panel_rune(event.position)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
		var direction := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		if notebook.visible and notebook.page_count > 1 and notebook.get_global_rect().has_point(event.position):
			_turn_note(direction)
		elif (reviewing_panel or page.get_global_rect().has_point(event.position)) and not legend_panel.visible:
			set_spread(spread + direction, true)
		get_viewport().set_input_as_handled()
		return
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and event.get_keycode_with_modifiers() == KEY_TAB:
		get_viewport().set_input_as_handled()
		get_tree().call_group("rune_console", "toggle")
		return
	if event is InputEventKey and not event.is_action("ui_accept"):
		var focus := get_viewport().gui_get_focus_owner()
		var console := get_tree().get_first_node_in_group("rune_console")
		if focus and console and console.is_ancestor_of(focus):
			return
		get_viewport().set_input_as_handled()

func _turn_note(direction: int) -> void:
	var previous := notebook.page_index
	if not notebook.turn_page(direction): return
	if _turn: _turn.kill()
	# Carry the inscription across the fold; the ledger beneath stays on its spread.
	var reverse := direction < 0
	var front := (notebook.position.x < COLUMN_STEP) == reverse
	var face := _faces[0]
	for child in face.get_children(): child.free()
	var copy := Inscription.new()
	face.add_child(copy)
	copy.present(_inspect_data)
	copy.page_index = previous if front else notebook.page_index
	copy._show_page()
	copy.position = Vector2(21,36)
	face.render_target_update_mode = SubViewport.UPDATE_ONCE
	var ink := face.get_texture()
	_leaf.show()
	_turn = create_tween()
	_turn.tween_method(func(t: float): _leaf.show_fold(t,reverse,ink if front else null,null if front else ink),0.0,1.0,0.28)
	_turn.tween_callback(_leaf.hide)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()

func _clear_inspection() -> void:
	if is_instance_valid(notebook) and notebook.is_node_ready() and notebook.definition.visible:
		_lock_note(false)
	_inspect_index = -1
	_inspect_data = {}
	_inspect_pages = []
	_bookmark = -1
	if is_instance_valid(_selection):
		_selection.hide()
		_selection.queue_redraw()
	if content: _show_columns()
	if is_instance_valid(notebook):
		notebook.hide()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pointer = Vector2(-1, -1)
		if is_node_ready():
			_move_book(false)
			_clear_inspection()

func _process(_delta: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(_selection):
		return
	if notebook.definition.visible: return
	if _panel_motion(_delta) or (_bookmark >= 0 and _return_lock): return
	var selected := -1
	var over_note := notebook.visible and notebook.get_global_rect().has_point(_pointer)
	# Let the pointer cross the spine without dropping a long inscription.
	if over_note or (_leaf.visible and notebook.visible):
		_note_grace = 0.3
		return
	if not legend_panel.visible and not _leaf.visible and content.get_global_rect().has_point(_pointer):
		var local := content.get_global_transform().affine_inverse() * _pointer
		# Modifier and relic rows take precedence over their enclosing rune.
		for i in range(_inspect_regions.size() - 1, -1, -1):
			if _inspect_regions[i].spread == spread and _inspect_regions[i].box.has_point(local):
				selected = i
				break
	if selected == _inspect_index:
		_note_grace = 0.3
		return
	if selected < 0:
		if notebook.visible and notebook.page_count > 1 and content.get_global_rect().has_point(_pointer) and _note_grace > 0.0:
			_note_grace -= _delta
			return
		_clear_inspection()
		return
	# Keep the book raised between rows, but never reuse another row's snapshot.
	_inspect_data = {}
	_inspect_pages = []
	_inspect_index = selected
	var region := _inspect_regions[selected]
	var row: Dictionary = region.row
	var data: Resource = row.get("notebook_definition")
	var outcome := ""
	match region.kind:
		"rune":
			if data == null:
				for rarity in ["common", "uncommon", "rare", "epic", "legendary"]:
					var path := "res://resources/runes/%s/rune_%s.tres" % [rarity, row.get("rune_id", "")]
					if ResourceLoader.exists(path):
						data = load(path)
						break
			if data is RuneData:
				var snapshot := RuneInstance.new(data)
				snapshot.alive = row.get("notebook_alive", false)
				snapshot.history_by_level.assign(row.get("notebook_history_by_level", []))
				snapshot.permanent_buffs.score_bonus = row.get("notebook_score_gain", 0)
				snapshot.permanent_buffs.activation_bonus = row.get("notebook_charge_gain", 0)
				snapshot.stat_modifiers.activation_bonus = row.get("notebook_charge_extra", 0)
				if row.has("notebook_elements"):
					var elements: Array[GameEnums.Element] = []
					elements.assign(row.notebook_elements)
					snapshot.set_element_override(elements)
				snapshot.set_max_activations_override(int(row.get("charges_remaining", 0)) + int(row.get("charges_consumed", 0)))
				_inspect_pages = TooltipBuilder.build_rune_effect_pages(snapshot, null, false)
				_inspect_data = NotebookContent.rune(snapshot, _inspect_pages)
			var points := int(row.get("points", 0))
			var spent := int(row.get("charges_consumed", 0))
			outcome = "%s %s · %d %s" % [_number(points), _plural(points, "ponto", "pontos"), spent, _plural(spent, "carga", "cargas")]
			for note in _heat_notes(row):
				outcome += "\n" + NotebookContent.rich("{heat}" + note)
		"relic":
			if data == null:
				var path := "res://resources/relics/%s.tres" % row.get("relic_id", "")
				if ResourceLoader.exists(path): data = load(path)
			if data is RelicData:
				_inspect_data = NotebookContent.relic(data)
				_inspect_data.history = row.get("notebook_history_by_level", [])
			outcome = "×%s nos pontos do painel" % _decimal(row.get("multiplier", 1.0))
		"modifier":
			if data == null:
				data = _modifier_from_catalog(row)
			if data is SlotModifierData: _inspect_data = NotebookContent.modifier(data)
			for part in _modifier_atom(row).parts:
				if part.has("text"): outcome += str(part.text) + " "
	if _inspect_data.is_empty():
		_inspect_data = {"title":_rune_name(row) if region.kind == "rune" else row.get("name", "Anotação"), "icon":row.get("icon"), "meta":"", "compact":"", "details":""}
	_inspect_data.result = "[b]Nesta rodada[/b]\n" + outcome.strip_edges()
	# Only a panel jump leaves a mark in the margin. Hover opens the facing leaf.
	_selection.hide()
	notebook.present(_inspect_data)
	_note_grace = 0.3
	# Use the facing leaf for inspection. The selected line never moves.
	var facing := 1 if region.box.position.x < COLUMN_STEP else 0
	_show_columns(facing)
	notebook.position = content.position + Vector2(COLUMN_STEP * facing + 21, -24)

func _modifier_from_catalog(row: Dictionary) -> SlotModifierData:
	# Earlier reports stored the variant's ID and name while the shop created
	# its definition in memory. Rebuild that variant for this inspection only.
	var id := str(row.get("id", ""))
	var base_id := id.trim_prefix("anomalous_")
	var path := "res://resources/slot_modifiers/%s.tres" % base_id
	if not ResourceLoader.exists(path): return null
	var base := load(path) as SlotModifierData
	if id == base_id: return base
	var variant := base.duplicate(false) as SlotModifierData
	variant.id = id
	variant.display_name = row.get("name", base.display_name)
	variant.is_anomalous = true
	return variant

func _build() -> void:
	modal_layer = CanvasLayer.new()
	modal_layer.layer = 100
	add_child(modal_layer)
	modal = Control.new()
	# CanvasLayer starts a new CanvasItem chain; set filtering on this side too.
	modal.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.mouse_force_pass_scroll_events = false
	modal.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton: modal.accept_event())
	modal_layer.add_child(modal)
	_engraving.shader = PORTRAIT_INK
	_atmosphere.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_atmosphere.color = Color.TRANSPARENT
	modal.add_child(_atmosphere)
	_atmosphere.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page = Control.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal.add_child(page)
	page.size = Vector2(458, 352)
	page.position = BOOK_REST
	var hand := Sprite2D.new()
	hand.name = "Palm"
	hand.centered = false
	hand.texture = PALM
	hand.scale = Vector2.ONE * BOOK_SCALE
	page.add_child(hand)
	var cover := Sprite2D.new()
	cover.centered = false
	cover.texture = COVER
	cover.scale = Vector2.ONE * BOOK_SCALE
	page.add_child(cover)
	page.add_child(_heading)
	_heading.position = Vector2(40,23)
	_heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label = _text(_heading, "Anotações da rodada", Vector2(0,0), 176, TITLE_SIZE,INK,false,1.0)
	status_label = _text(_heading, "", Vector2(0,22), 176, BODY_SIZE, TEAL)
	_symbol(_heading,"mana",Vector2(310,0))
	mana_label = _text(_heading,"",Vector2(327,0),59,BODY_SIZE,TEAL)
	score_icon = _symbol(_heading,"laser",Vector2(210,0))
	target_label = _text(_heading, "", Vector2(COLUMN_STEP,20), CONTENT_WIDTH, BODY_SIZE, SECONDARY)
	target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_label = RichTextLabel.new()
	score_label.position = Vector2(228,0)
	score_label.size = Vector2(79,20)
	score_label.bbcode_enabled = true
	score_label.scroll_active = false
	score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_label.add_theme_font_override("normal_font", _title_font)
	score_label.add_theme_font_size_override("normal_font_size",TITLE_SIZE)
	score_label.add_theme_color_override("default_color", TEAL)
	_heading.add_child(score_label)
	heat_bar = Control.new()
	heat_bar.position = Vector2(0,41)
	heat_bar.mouse_filter = MOUSE_FILTER_IGNORE
	_heading.add_child(heat_bar)
	_symbol(heat_bar,"heat",Vector2.ZERO)
	heat_generated_label = _text(heat_bar,"",Vector2(18,0),158)
	_symbol(heat_bar,"heat",Vector2(210,0))
	heat_consumed_label = _text(heat_bar,"",Vector2(228,0),158)
	content = Control.new()
	content.position = Vector2(40,85)
	content.size = Vector2(COLUMN_STEP+CONTENT_WIDTH,PAGE_HEIGHT)
	content.mouse_filter = MOUSE_FILTER_IGNORE
	page.add_child(content)
	_folio = _text(page,"",Vector2(116,245),100,BODY_SIZE,SECONDARY)
	_folio.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	continue_button = Button.new()
	continue_button.position = Vector2(260,244)
	continue_button.size = Vector2(164,18)/TEXT_SCALE
	continue_button.scale = Vector2.ONE*TEXT_SCALE
	continue_button.add_theme_font_override("font", _font)
	continue_button.add_theme_font_size_override("font_size",BODY_SIZE)
	for state in ["normal", "hover", "pressed", "focus"]:
		continue_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		continue_button.add_theme_color_override(state, TEAL)
	continue_button.pressed.connect(_on_continue_pressed)
	page.add_child(continue_button)
	_build_legend()
	_leaf.paper = COVER
	_leaf.scale = Vector2.ONE * BOOK_SCALE
	_leaf.hide()
	page.add_child(_leaf)
	for i in 2:
		var face := SubViewport.new()
		face.size = Vector2i(177,243)
		face.disable_3d = true
		face.transparent_bg = true
		face.gui_disable_input = true
		face.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_faces.append(face)
		page.add_child(face)
	notebook.size = Vector2(134,184)
	page.add_child(notebook)
	page.move_child(_leaf,-1)
	var thumb := Sprite2D.new()
	thumb.name = "Thumb"
	thumb.position.y = -5
	thumb.texture = THUMB
	thumb.centered = false
	thumb.scale = Vector2.ONE * BOOK_SCALE
	page.add_child(thumb)

func show_result(is_victory: bool, final_score: int, target_score: int, run_completed: bool = false) -> void:
	var opening := not visible or _is_victory != is_victory or _is_run_complete != run_completed
	_pointer = Vector2(-1, -1)
	_is_victory = is_victory
	_is_run_complete = run_completed
	_continue_emitted = false
	continue_button.disabled = false
	continue_button.text = "Nova partida >" if run_completed else ("Continuar >" if is_victory else "Tentar de novo >")
	title_label.text = "Vitória!" if run_completed else ("Anotações da rodada" if is_victory else "Fim da jornada")
	var stats := get_node_or_null("/root/Stats")
	summary = stats.get_round_summary() if stats and stats.has_method("get_round_summary") else {}
	var outcome := "Jornada concluída" if run_completed else ("Meta alcançada" if is_victory else "Meta não alcançada")
	status_label.text = "Rodada %d · %s" % [summary.get("round_number",1), outcome]
	mana_label.text = "("+signed_number(summary.get("mana_round_net",summary.get("mana_net",0)))+")"
	var displayed_score := _compact_number(final_score,score_label.size.x,TITLE_SIZE,1.0)
	score_label.text = "[right]" + displayed_score + "[/right]"
	score_icon.position.x = 307-_width(displayed_score,TITLE_SIZE,1.0)-18
	target_label.text = "meta " + _compact_number(target_score,84,BODY_SIZE)
	_prepare_review()
	_populate(final_score,target_score)
	set_spread(0)
	if _suspended_input.is_empty(): _suspend_input(get_viewport())
	show()
	continue_button.grab_focus()
	if opening:
		_present_outcome()

func _present_outcome() -> void:
	# The round is already frozen. Only presentation changes on opening a report.
	if _reveal:
		_reveal.kill()
	var cue: StringName = &"run_won" if _is_run_complete else (&"level_clear" if _is_victory else &"level_loss")
	var audio := get_node("/root/SoundManager")
	audio.play_detail(cue)
	Motion.turn(page)
	_atmosphere.color = Color.TRANSPARENT
	var tint := Color(0.18, 0.13, 0.20, 0.25)
	if _is_victory:
		tint = Color(0.56, 0.97, 0.89, 0.11 if _is_run_complete else 0.05)
	status_label.add_theme_color_override("font_color", TEAL if _is_victory else RED)
	_reveal = create_tween()
	_reveal.tween_property(_atmosphere, "color", tint, 0.30).set_trans(Tween.TRANS_SINE)

func _populate(_final_score: int, _target_score: int) -> void:
	_clear_inspection()
	_inspect_regions.clear()
	for child in content.get_children(): child.free()
	flow_records.clear()
	badge_records.clear()
	row_bounds.clear()
	legend_panel.hide()
	_heading.show()
	content.show()
	legend_button.text = "Símbolos"
	var y := 0.0
	heat_bar.visible = summary.has("heat_generated") and summary.has("heat_consumed")
	if heat_bar.visible:
		heat_generated_label.text = "Calor gerado " + _compact_number(summary.heat_generated,159-_width("Calor gerado "),BODY_SIZE)
		heat_consumed_label.text = "Calor consumido " + _compact_number(summary.heat_consumed,164-_width("Calor consumido "),BODY_SIZE)
	row_spreads.clear()
	for rune in summary.get("runes",[]):
		var first_child := content.get_child_count()
		var first_flow := flow_records.size()
		var first_badge := badge_records.size()
		var card_height := _rune_entry(rune,2)
		for index in range(first_child,content.get_child_count()):
			content.get_child(index).position.y += y
			content.get_child(index).set_meta("card_index",row_bounds.size())
		for index in range(first_flow,flow_records.size()):
			flow_records[index].y += y
			flow_records[index].card_index=row_bounds.size()
		for index in range(first_badge,badge_records.size()):
			badge_records[index].card_index=row_bounds.size()
		row_bounds.append(Rect2(0,y,CONTENT_WIDTH,card_height))
		y += card_height + 5
	for event in _aggregate_modifiers(summary.get("modifier_events",[])):
		y = _flow([_modifier_atom(event)],y+8)
	relic_top = y
	var relics: Array = summary.get("relics",[])
	if not relics.is_empty():
		y = _line("Relíquias",y,TEAL)+4
		content.get_child(-1).set_meta("keep_with_next", true)
		for relic in relics:
			y = _flow([{"parts":[{"icon":relic.get("icon"),"size":32.0},{"text":"×"+_decimal(relic.get("multiplier",1.0)),"color":TEAL},{"text":str(relic.get("name",""))}],"type":"relic","inspect":relic}],y)
	_paginate()
	_selection = Control.new()
	_selection.draw.connect(_draw_bookmark)
	_selection.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_selection)
	_selection.hide()

func _draw_bookmark() -> void:
	if _bookmark < 0: return
	var h := _selection.size.y
	var ink := Color("8a2d22")
	for offset in range(-4,5):
		var width := 5 - absi(offset)
		_selection.draw_rect(Rect2(-5-width, floorf(h/2)+offset, width, 1), ink)

func _rune_name(row: Dictionary) -> String:
	return NotebookContent.rune_title(str(row.get("name", "Anotação")))

func _heat_notes(rune: Dictionary) -> PackedStringArray:
	var notes := PackedStringArray()
	var generated := int(rune.get("heat_generated", 0))
	var consumed := int(rune.get("heat_consumed", 0))
	if generated > 0:
		notes.append("Gerou %s de Calor" % _number(generated))
	if consumed > 0:
		notes.append("Consumiu %s de Calor" % _number(consumed))
	if notes.is_empty() and rune.has("heat_generated") and rune.has("heat_consumed") and int(rune.get("activations", 0)) > 0:
		var definition := rune.get("notebook_definition") as RuneData
		if definition:
			for effect in definition.effects:
				if effect and Keywords.HEAT in effect.get_keywords():
					notes.append("Gerou 0 e consumiu 0 de Calor")
					break
	return notes

func _rune_entry(rune: Dictionary, y: float) -> float:
	var start := y
	_icon(content,rune.get("icon"),Vector2(0,y)).material = _engraving
	var spent := int(rune.get("charges_consumed",0))
	var total := spent + int(rune.get("charges_remaining",0))
	var head: Array = [{"text":_rune_name(rune)},
		{"symbol":"laser","text":_number(rune.get("points",0)),"color":TEAL},
		{"parts":[{"symbol":"lightning"},{"text":str(total)},{"symbol":"arrow"},{"text":_number(spent),"color":GREEN}],"type":"lightning"}]
	var effects: Array = []
	for attribute in rune.get("permanent_gains",{}):
		var amount: float = rune.permanent_gains[attribute]
		if not is_zero_approx(amount):
			head.append(_gain_atom(attribute,amount,1,{"own_gain":true},int(rune.get("instance_id",-1))))
	y = maxf(start+32,_flow(head,y,42,CONTENT_WIDTH-42))
	for note in _heat_notes(rune):
		effects.append({"parts":[{"symbol":"heat"}, {"text":note}], "type":"heat"})
	if int(rune.get("passive_points",0))!=0: effects.append({"symbol":"laser","text":signed_number(rune.passive_points)+" extra"})
	for buff in rune.get("buffs_received",[]):
		if not is_zero_approx(float(buff.get("amount",0))) and int(buff.get("count",0))>0:
			effects.append(_gain_atom(str(buff.get("attribute","")),float(buff.amount),int(buff.count),buff,int(rune.get("instance_id",-1))))
	for modifier in _aggregate_modifiers(rune.get("modifiers",[])):
		if modifier.get("kind","")!="buff_multiplier": effects.append(_modifier_atom(modifier))
	for event in [["residues_produced","produced"],["residues_consumed","consumed"]]:
		for kind in rune.get(event[0],{}):
			var count := int(rune[event[0]][kind])
			if count>0:
				var state_parts: Array = [{"text":("cristalizou" if event[1]=="produced" else "removeu") if kind=="petrified" else ("produziu" if event[1]=="produced" else "consumiu")}]
				if kind in ["petrified","mana_residue","mana_anomaly"]:
					state_parts.append({"symbol":str(kind)})
				else:
					# Real states without authored notebook art keep their canonical name.
					state_parts.append({"text":str(TooltipTexts.get_residue_info(kind).get("name",str(kind).replace("_"," ")))})
				state_parts.append({"text":str(count)})
				effects.append({"parts":state_parts,"type":event[0],"kind":kind})
	for event in [["created","created_plus"],["destroyed","destroyed_x"]]:
		for affected in rune.get(event[0],[]):
			effects.append({"parts":[{"icon":affected.get("icon"),"overlay":event[1],"size":32.0},{"text":_rune_name(affected)+(" (própria)" if event[0]=="destroyed" and affected.get("instance_id",-1)==rune.get("instance_id",-2) else "")}],"type":event[0]})
	if not effects.is_empty(): y = _flow(effects,y)
	return y+4

## Presentation-only totals: the ledger retains all observations for auditing.
## Stored score and charges are balances, not gains.
func _aggregate_modifiers(entries: Array) -> Array:
	var result: Array = []
	var groups: Dictionary = {}
	for entry in entries:
		var kind: String = entry.get("kind", "")
		if kind not in ["score_bonus", "stored_score", "stored_charges"]:
			result.append(entry)
			continue
		var key := [entry.get("id", ""), kind, entry.get("detail", "")]
		var amount: float = entry.get("amount", 0)
		if kind == "score_bonus": amount *= int(entry.get("count", 1))
		if groups.has(key):
			var aggregate: Dictionary = groups[key]
			aggregate.amount = aggregate.amount + amount if kind == "score_bonus" else maxf(aggregate.amount, amount)
		else:
			var aggregate: Dictionary = entry.duplicate(true)
			aggregate.amount = amount
			aggregate.count = 1
			groups[key] = aggregate
			result.append(aggregate)
	return result.filter(func(entry): return entry.get("kind", "") != "score_bonus" or not is_zero_approx(float(entry.amount)))

func _modifier_atom(modifier: Dictionary) -> Dictionary:
	var kind: String = modifier.get("kind", "buff_multiplier" if modifier.get("buff_multiplier",1)!=1 else "score_multiplier")
	var amount: float = modifier.get("amount", modifier.get("buff_multiplier",1) if kind=="buff_multiplier" else modifier.get("multiplier",1))
	var parts: Array = []
	match kind:
		"score_multiplier", "slot_multiplier": parts = [{"symbol":"laser"},{"text":"×"+_decimal(amount)}]
		"score_bonus": parts = [{"symbol":"laser","badge":amount>0},{"text":_number(amount)+" "+_plural(int(amount), "ponto aplicado", "pontos aplicados")}]
		"score_set": parts = [{"symbol":"laser"},{"text":"fator = "+_decimal(amount)}]
		"buff_multiplier": parts = [{"text":"bônus ×"+_decimal(amount)}]
		"stored_score": parts = [{"symbol":"laser"},{"text":_number(amount)+" "+_plural(int(amount), "ponto guardado", "pontos guardados")}]
		"stored_charges": parts = [{"symbol":"lightning"},{"text":_number(amount)+" "+_plural(int(amount), "carga guardada", "cargas guardadas")}]
		"effects": parts = [{"text":"efeitos ×"+_decimal(amount)}]
		"batch": parts = [{"symbol":"lightning"},{"text":"%s %s · %s" % [_number(amount), _plural(int(amount), "carga", "cargas"), _spent_label(int(modifier.get("detail",0)))]}]
		"charges_preserved": parts = [{"symbol":"lightning"},{"text":"cargas preservadas"}]
		"connected": parts = [{"symbol":"lightning"},{"text":"ativada por conexão"}]
		"wide_sides": parts = [{"text":"alcançou as diagonais"}]
		"element": parts = [{"icon":load(ElementIcons.ICON_PATHS[int(amount)]),"badge":true},{"text":"elemento"}]
		"created": parts = [{"text":"criada"}]
		"restored_residue": parts = [{"symbol":modifier.get("detail","")},{"text":"reposta"}]
		_: parts = [{"text":kind}]
	parts.append({"symbol":"arrow_left"})
	if modifier.get("icon")!=null: parts.append({"icon":modifier.icon})
	parts.append({"text":modifier.get("name","")})
	if int(modifier.get("count",1))>1: parts.append({"text":"(%d vezes)" % modifier.count,"color":SECONDARY})
	return {"parts":parts,"type":"modifier","kind":kind,"inspect":modifier}

func _gain_atom(attribute: String, amount: float, count: int, buff: Dictionary, recipient_id := -1) -> Dictionary:
	var is_charge := attribute in ["max_activations","activation_bonus","activations"]
	# permanent_gains is the ledger's own-only aggregate. Received buffs require
	# two valid instance IDs; matching names or rune types never establish origin.
	# RefCounted ObjectIDs use the high bit, so valid RuneInstance IDs may be
	# negative in GDScript. Zero and our absent sentinel are the invalid values.
	var source_id := int(buff.get("source_instance_id",recipient_id if (buff.is_empty() or buff.get("own_gain",false)) else -1))
	var own: bool = (buff.is_empty() or buff.get("own_gain",false)) or (recipient_id not in [0,-1] and source_id not in [0,-1] and source_id==recipient_id)
	var operation: String = buff.get("operation", "add")
	var value_text := _number(amount*count)
	if operation=="multiply": value_text = "×"+_decimal(pow(amount,count))
	elif operation=="set": value_text = "fator = "+_decimal(amount)
	var symbol := "arrow_self" if attribute=="reader_return_bonus" else ("lightning" if is_charge else "laser")
	var parts: Array = [{"symbol":symbol,"badge":operation=="add" and amount>0},{"text":value_text,"color":TEAL}]
	if attribute == "reader_return_bonus": parts.append({"text":_plural(absi(int(amount*count)), "passo de recuo", "passos de recuo")})
	if count>1:
		var repetition := "(%d × %s)" % [count,_number(amount)]
		if operation=="multiply": repetition = "(%d aplicações de ×%s)" % [count,_decimal(amount)]
		elif operation=="set": repetition = "(%d definições)" % count
		parts.append({"text":repetition})
	parts.append({"symbol":"arrow_self" if own else "arrow_left"})
	if not own:
		if buff.get("source_icon")!=null: parts.append({"icon":buff.source_icon})
		var source_name := NotebookContent.rune_title(str(buff.get("source_name","")))
		parts.append({"text":source_name if not source_name.is_empty() else "fonte não registrada","color":SECONDARY})
	if buff.get("duration","permanent")!="permanent": parts.append({"text":"nesta rodada","color":SECONDARY})
	var amplification: Dictionary = buff.get("amplification",{})
	if not amplification.is_empty():
		var factor := float(amplification.get("amount", 2))
		var modifier := {"id":amplification.get("rune_id", ""), "name":amplification.name, "icon":amplification.icon, "notebook_definition":amplification.get("notebook_definition"), "kind":"buff_multiplier", "amount":factor, "count":count}
		for part: Dictionary in [{"text":"bônus ×" + _decimal(factor)}, {"symbol":"arrow_left"}, {"icon":amplification.icon}, {"text":amplification.name}]:
			part.modifier = modifier
			parts.append(part)
	return {"parts":parts,"type":"buff" if not buff.is_empty() and not buff.get("own_gain",false) else "own_gain","own":own,"source_instance_id":source_id,"recipient_instance_id":recipient_id}

func _part_width(part: Dictionary) -> float:
	if not part.has("symbol") and not part.has("icon"): return ceilf(_width(str(part.get("text",""))))
	var base := float(part.get("size",16))
	if part.get("overlay","")=="created_plus": return base+4
	if part.get("badge",false) and part.get("symbol","")!="lightning": return base+2
	return base

func _flow(atoms: Array, y: float, x := 0.0, width := CONTENT_WIDTH) -> float:
	var cursor := x
	var line_height := 16.0
	for atom in atoms:
		var parts: Array = atom.get("parts",[])
		if parts.is_empty():
			if atom.has("symbol"): parts.append({"symbol":atom.symbol})
			if atom.has("icon"): parts.append({"icon":atom.icon})
			parts.append({"text":str(atom.get("text","")),"color":atom.get("color",INK)})
		var measured := 0.0
		var atom_height := 16.0
		for part in parts:
			measured += _part_width(part)+3
			atom_height = maxf(atom_height,_part_height(part))
		measured -= 3
		if cursor>x and cursor+measured>x+width:
			y += line_height+3
			cursor=x
			line_height=16
		var part_x := cursor
		for part in parts:
			var part_width := minf(_part_width(part),width)
			# Only an oversized real-content group may split across lines. Normal
			# approved groups remain together; a long name wraps at native text scale.
			if measured>width and part_x>x and part_x+part_width>x+width:
				y += line_height+3
				part_x=x
				line_height=16
			var part_y := y
			var drawn: Control
			if part.has("symbol"):
				var base := _symbol(content,str(part.symbol),Vector2(part_x,part_y))
				if part.get("badge",false): _badge(base,8)
				drawn = base
			elif part.has("icon"):
				var source := _icon(content,part.icon,Vector2(part_x,part_y),Vector2.ONE*float(part.get("size",16)))
				source.material = _engraving
				source.set_meta("flow_source",true)
				if part.get("overlay","")=="created_plus": _badge(source,16)
				if part.get("badge",false): _badge(source,8)
				if part.get("overlay","")=="destroyed_x": _symbol(content,"destroyed_x",Vector2(part_x,part_y),Vector2(32,32))
				drawn = source
			else:
				var label := _text(content,str(part.get("text","")),Vector2(part_x,part_y),part_width,BODY_SIZE,part.get("color",INK))
				line_height=maxf(line_height,_visual_height(label))
				drawn = label
			if part.has("modifier"):
				drawn.set_meta("report_inspection", {"kind":"modifier", "row":part.modifier})
			elif atom.has("inspect"):
				drawn.set_meta("report_inspection", {"kind":atom.type, "row":atom.inspect})
			line_height = maxf(line_height, _part_height(part))
			part_x+=part_width+3
		line_height=maxf(line_height,atom_height)
		flow_records.append({"text":str(atom.get("text","")),"x":cursor,"y":y,"width":measured,"type":atom.get("type",""),"kind":atom.get("kind",""),"height":atom_height,"own":atom.get("own",false),"source_instance_id":atom.get("source_instance_id",-1),"recipient_instance_id":atom.get("recipient_instance_id",-1),"parts":parts.duplicate(true),"inspect":atom.get("inspect",{})})
		cursor=part_x+9
	return y+line_height+3

func _part_height(part: Dictionary) -> float:
	var base := float(part.get("size",16))
	if part.get("overlay","")=="created_plus": return base+4
	if part.get("badge",false) and part.get("symbol","")!="lightning": return base+2
	return base

func _badge(base: TextureRect, badge_size: float) -> void:
	# The lightning silhouette tapers left: attach to its lower-right ink edge.
	var offset := base.size-Vector2.ONE*badge_size*0.75
	if base.get_meta("notebook_symbol","")=="lightning": offset=Vector2(6,8)
	var badge := _symbol(base.get_parent(),"plus",base.position+offset,Vector2.ONE*badge_size)
	badge.set_meta("positive_badge",true)
	badge_records.append({"base":base,"badge":badge,"size":badge_size})

func _symbol(parent: Node, symbol: String, pos: Vector2, dimensions := Vector2(16,16)) -> TextureRect:
	var path := HEAT_ICON.resource_path if symbol == "heat" else "res://sprites/ui/notebook_icons/"+symbol+".png"
	var texture: Texture2D = load(path) if ResourceLoader.exists(path) else null
	var node := _icon(parent,texture,pos,dimensions)
	node.set_meta("notebook_symbol",symbol)
	return node

func _build_legend() -> void:
	legend_button = Button.new()
	legend_button.text = "Símbolos"
	legend_button.position = Vector2(40,244)
	legend_button.size = Vector2(75,18)/TEXT_SCALE
	legend_button.scale = Vector2.ONE*TEXT_SCALE
	legend_button.add_theme_font_override("font",_font)
	legend_button.add_theme_font_size_override("font_size",BODY_SIZE)
	for state in ["normal","hover","pressed","focus"]: legend_button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]: legend_button.add_theme_color_override(state,TEAL)
	legend_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	page.add_child(legend_button)
	legend_panel = Control.new()
	legend_panel.position = Vector2(40,28)
	legend_panel.size = Vector2(386,220)
	legend_panel.mouse_filter = MOUSE_FILTER_IGNORE
	page.add_child(legend_panel)
	var items := [["laser","Pontos · + soma e × multiplica"],
		["lightning","Total de cargas"],
		["arrow_left","← Fonte do ganho, permanente por padrão"],
		["arrow_self","Ganho da própria runa"],
		["arrow","Cargas gastas à direita"],
		["plus","+ na runa: criada; X: destruída"],
		["petrified","Slot cristalizado"],
		["mana_residue",TooltipTexts.MANA_RESIDUE],
		["mana_anomaly",TooltipTexts.MANA_ANOMALY],
		["heat","Calor gerado ou consumido pela runa"]]
	for i in items.size():
		var pos := Vector2(COLUMN_STEP if i>=5 else 0, (i%5)*36)
		_symbol(legend_panel,items[i][0],pos)
		if items[i][0] in ["mana_residue","mana_anomaly"]:
			_mana_term(legend_panel,items[i][0],pos+Vector2(20,0),CONTENT_WIDTH-20)
		else:
			_text(legend_panel,items[i][1],pos+Vector2(20,0),CONTENT_WIDTH-20)
	_text(legend_panel,"Passe o mouse no topo\npara ver o painel.",Vector2(0,181),CONTENT_WIDTH,BODY_SIZE,SECONDARY)
	_text(legend_panel,"Roda · virar página\nRuna · ir ao registro",Vector2(COLUMN_STEP,181),CONTENT_WIDTH,BODY_SIZE,SECONDARY)
	legend_panel.hide()
	legend_button.pressed.connect(func():
		_clear_inspection()
		legend_panel.visible = not legend_panel.visible
		_heading.visible = not legend_panel.visible
		content.visible = not legend_panel.visible
		legend_button.text = "Voltar" if legend_panel.visible else "Símbolos")

# Start each copy on a new leaf. Long records can continue between lines,
# but a continuation never shares its leaf with the following rune.
func _paginate() -> void:
	for child in content.get_children():
		if not child is Label or _visual_height(child) <= PAGE_HEIGHT:
			continue
		# A long player-authored name can exceed a leaf by itself.
		var lines: PackedStringArray = child.text.split("\n")
		var step: float = child.size.y * child.scale.y / lines.size()
		child.text = lines[0]
		child.size.y = step / child.scale.y
		for i in range(1, lines.size()):
			var segment := child.duplicate() as Label
			segment.text = lines[i]
			segment.position.y += i * step
			content.add_child(segment)
	var nodes := content.get_children()
	nodes.sort_custom(func(a,b): return a.position.y < b.position.y)
	var column := 0
	var origin := 0.0
	var cards := {}
	var cursor := 0
	var targets: Array[Dictionary] = []
	_inspect_regions.clear()
	while cursor < nodes.size():
		var first := cursor
		var top: float = nodes[first].position.y
		var bottom := top + 1
		while cursor < nodes.size() and nodes[cursor].position.y < bottom:
			var item: Control = nodes[cursor]
			bottom = maxf(bottom,item.position.y + _visual_height(item))
			cursor += 1
		var row := int(nodes[first].get_meta("card_index",-1))
		var next := bottom
		# Reserve the first relic line with its title when changing leaves.
		if nodes[first].has_meta("keep_with_next") and cursor < nodes.size():
			next = maxf(next, nodes[cursor].position.y + 32.0)
		if row >= row_spreads.size():
			if row > 0:
				column += 1
			origin = row_bounds[row].position.y
			row_spreads.append(column >> 1)
		elif top > origin and next - origin > PAGE_HEIGHT:
			column += 1
			origin = top
		var offset := Vector2((column%2)*COLUMN_STEP,-origin)
		for i in range(first,cursor):
			var node: Control = nodes[i]
			node.position += offset
			node.set_meta("page",column)
			var box := Rect2(node.position,node.size*node.scale)
			var index := int(node.get_meta("card_index",-1))
			if index >= 0:
				var key := Vector2i(index,column)
				if not cards.has(key):
					cards[key] = Rect2(offset.x,box.position.y,CONTENT_WIDTH,box.size.y)
				cards[key] = cards[key].merge(box)
			if node.has_meta("report_inspection"):
				var target: Dictionary = node.get_meta("report_inspection")
				targets.append({"box":box,"kind":target.kind,"row":target.row,"spread":column>>1})
	spread_count = (column>>1)+1
	row_bounds.fill(Rect2())
	for key: Vector2i in cards:
		var box: Rect2 = cards[key]
		if row_spreads[key.x] == key.y>>1 and not row_bounds[key.x].has_area():
			row_bounds[key.x] = box
		_inspect_regions.append({"box":box,"kind":"rune","row":summary.runes[key.x],"spread":key.y>>1})
	_inspect_regions.append_array(targets)

func _show_columns(exclude := -1) -> void:
	for item in heat_bar.get_children():
		item.visible = exclude != (1 if item.position.x >= COLUMN_STEP else 0)
	for node in content.get_children():
		if not node.has_meta("page"): continue
		var column := int(node.get_meta("page"))
		node.visible = column>>1 == spread and column%2 != exclude

func _copy_ink(face: SubViewport, column: int) -> void:
	for old in face.get_children(): old.free()
	for node in content.get_children():
		if node.get_meta("page",-1) != column: continue
		var copy := node.duplicate() as Control
		copy.position += Vector2(-(column%2)*COLUMN_STEP,60)
		copy.show()
		face.add_child(copy)
	face.render_target_update_mode = SubViewport.UPDATE_ONCE

func set_spread(index: int, animate := false) -> void:
	var target := clampi(index,0,spread_count-1)
	if target == spread and animate: return
	if _turn: _turn.kill()
	_leaf.hide()
	_clear_inspection()
	_bookmark = -1
	if not reviewing_panel: _pointer = Vector2(-1,-1)
	var reverse := target < spread
	if animate:
		_copy_ink(_faces[0],spread*2+(0 if reverse else 1))
		_copy_ink(_faces[1],target*2+(1 if reverse else 0))
	spread = target
	_sync_review()
	_folio.text = "‹  %d / %d  ›" % [spread+1,spread_count] if spread_count>1 else ""
	_show_columns()
	if animate and not reviewing_panel:
		_leaf.show()
		_turn = create_tween()
		_turn.tween_method(func(t: float): _leaf.show_fold(t,reverse,_faces[0].get_texture(),_faces[1].get_texture()),0.0,1.0,0.32)
		_turn.tween_callback(_leaf.hide)

func _mana_term(parent: Node, kind: String, pos: Vector2, width: float) -> RichTextLabel:
	var anomaly := kind=="mana_anomaly"
	var code := "mana_anomaly_fx" if anomaly else "mana_residue_fx"
	var term := TooltipTexts.MANA_ANOMALY if anomaly else TooltipTexts.MANA_RESIDUE
	var rich := RichTextLabel.new()
	rich.position=pos
	rich.size=Vector2(width,18)/TEXT_SCALE
	rich.scale=Vector2.ONE*TEXT_SCALE
	rich.bbcode_enabled=true
	rich.scroll_active=false
	rich.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rich.add_theme_font_override("normal_font",_font)
	rich.add_theme_font_size_override("normal_font_size",BODY_SIZE)
	rich.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	rich.install_effect(ResidueFX.new())
	rich.install_effect(AnomalyFX.new())
	rich.text="[%s][color=#%s]%s[/color][/%s]" % [code,(INK if anomaly else TEAL).to_html(false),term,code]
	parent.add_child(rich)
	return rich

func _residue_line(verb: String, count: int, kind: String, y: float) -> float:
	match kind:
		"mana_residue", "mana_anomaly":
			return _mana_line("%s %d" % [verb,count],kind,y)
		"petrified":
			if verb == "Produziu":
				return _line("Cristalizou %d %s" % [count,_plural(count,"slot","slots")],y)
			return _line("Removeu cristalização de %d %s" % [count,_plural(count,"slot","slots")],y)
		_:
			var info := TooltipTexts.get_residue_info(kind)
			var canonical_name := str(info.get("name",kind.replace("_"," ")))
			return _line("%s %d · %s" % [verb,count,canonical_name],y)

func _mana_line(prefix: String, kind: String, y: float) -> float:
	var anomaly := kind == "mana_anomaly"
	var term := TooltipTexts.MANA_ANOMALY if anomaly else TooltipTexts.MANA_RESIDUE
	var code := "mana_anomaly_fx" if anomaly else "mana_residue_fx"
	# The notebook needs dark ink on paper; retain the exact tooltip FX scripts.
	var color := INK.to_html(false) if anomaly else TEAL.to_html(false)
	var prefix_width := ceilf(_width(prefix))
	var prefix_label := _text(content,prefix,Vector2(0,y),prefix_width)
	var line_height := maxf(LINE_HEIGHT,_visual_height(prefix_label))
	var rich := RichTextLabel.new()
	rich.position = Vector2(prefix_width+8,roundf(y))
	rich.size = Vector2(CONTENT_WIDTH-rich.position.x,line_height)/TEXT_SCALE
	rich.scale = Vector2.ONE*TEXT_SCALE
	rich.bbcode_enabled = true
	rich.scroll_active = false
	rich.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rich.add_theme_font_override("normal_font",_font)
	rich.add_theme_font_size_override("normal_font_size",BODY_SIZE)
	rich.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	rich.install_effect(ResidueFX.new())
	rich.install_effect(AnomalyFX.new())
	rich.text = "[%s][color=#%s]%s[/color][/%s]" % [code,color,term,code]
	content.add_child(rich)
	return y+line_height

func _text(parent: Node, value: String, pos: Vector2, width: float, font_size := BODY_SIZE, color := INK, wrap := true, text_scale := TEXT_SCALE) -> Label:
	var label := Label.new()
	label.text = _wrap(value,width,font_size,text_scale) if wrap else value
	label.position = pos.round()
	label.size = Vector2(width/text_scale,maxi(1,label.text.count("\n")+1)*(font_size+4))
	label.scale = Vector2.ONE*text_scale
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_font_override("font",_title_font if text_scale==1.0 else _font)
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _wrap(value: String, width: float, font_size: int, text_scale: float) -> String:
	var lines := PackedStringArray()
	for paragraph in value.split("\n"):
		var line := ""
		for word in paragraph.split(" ", false):
			var next := line + " " + word if not line.is_empty() else word
			if _width(next,font_size,text_scale) <= width:
				line = next
				continue
			if not line.is_empty():
				lines.append(line)
				line = ""
			for character in word:
				if not line.is_empty() and _width(line + character,font_size,text_scale) > width:
					lines.append(line)
					line = ""
				line += character
		lines.append(line)
	return "\n".join(lines)

func _line(value: String, y: float, color := INK, x := 0.0, width := CONTENT_WIDTH) -> float:
	var label := _text(content,value,Vector2(x,y),width,BODY_SIZE,color)
	return y+maxf(LINE_HEIGHT,_visual_height(label))

func _visual_height(control: Control) -> float:
	return ceilf(control.size.y*control.scale.y)

func _icon(parent: Node, texture: Texture2D, pos: Vector2, dimensions := Vector2(32,32)) -> TextureRect:
	var node := TextureRect.new()
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.texture = texture
	node.position = pos.round()
	node.size = dimensions
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

func _rule(y: float) -> void:
	var rule := ColorRect.new()
	rule.position = Vector2(0,roundf(y))
	rule.size = Vector2(CONTENT_WIDTH,1)
	rule.color = RULE
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(rule)

func _flat(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.anti_aliasing = false
	return style

func _width(value: String, font_size := BODY_SIZE, text_scale := TEXT_SCALE) -> float:
	var font := _title_font if text_scale==1.0 else _font
	return font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x*text_scale

func _number(value) -> String:
	var digits := str(int(value))
	var formatted := ""
	for i in digits.length():
		if i > 0 and (digits.length()-i)%3 == 0 and digits[i-1] != "-": formatted += "."
		formatted += digits[i]
	return formatted

func _decimal(value) -> String:
	return ("%.2f" % float(value)).trim_suffix("0").trim_suffix("0").trim_suffix(".").replace(".",",")

func signed_number(value) -> String:
	return ("+" if float(value)>=0 else "")+_decimal(value)

func _compact_number(value, width: float, font_size: int, text_scale := TEXT_SCALE) -> String:
	var full := _number(value)
	if _width(full,font_size,text_scale) <= width: return full
	for unit in [[1000000000000.0," tri"],[1000000000.0," bi"],[1000000.0," mi"],[1000.0," mil"]]:
		if absf(float(value)) >= unit[0]:
			var compact: String = _decimal(float(value)/unit[0])+unit[1]
			if _width(compact,font_size,text_scale) <= width: return compact
	return "%.1e" % float(value)

func _attribute(attribute: String, duration: String) -> String:
	var names := {"points":"pontos", "score":"pontos", "base_value":"pontos", "value":"pontos", "score_bonus":"pontos", "max_activations":"cargas", "activation_bonus":"cargas", "reader_return_bonus":"passos de recuo", "activations":"cargas", "multiplier":"multiplicador", "score_multiplier":"multiplicador", "permanent_bonus":"pontos"}
	return str(names.get(attribute,attribute.replace("_"," ")))+(" permanentes" if duration == "permanent" else " nesta rodada")

func _spent_label(spent: int) -> String:
	return _number(spent) + " " + _plural(spent, "carga gasta", "cargas gastas")

func _plural(count: int, singular: String, plural: String) -> String:
	return singular if count == 1 else plural

func _on_continue_pressed() -> void:
	if _continue_emitted: return
	_continue_emitted = true
	continue_button.disabled = true
	var terminal := not _is_victory or _is_run_complete
	get_node("/root/SoundManager").play_detail(&"run_close" if terminal else &"level_reset")
	var board := get_parent() as MainController
	if board:
		Motion.close(board.get_node("UI/GameUI"))
	hide()
	continue_pressed.emit()

static func create_popup(parent: Node, is_victory: bool, final_score: int, target_score: int, run_completed := false) -> BattleResultScreen:
	var screen := BattleResultScreen.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(screen)
	screen.show_result(is_victory,final_score,target_score,run_completed)
	return screen

