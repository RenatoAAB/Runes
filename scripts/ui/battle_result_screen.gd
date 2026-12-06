class_name BattleResultScreen
extends Control
## The approved notebook presents the completed round snapshot, never live rune state.

signal continue_pressed

const INK := Color("2e222f")
const SECONDARY := Color("45293f")
const TEAL := Color("0b5e65")
const GREEN := Color("165a4c")
const RED := Color("b33831")
const RULE := Color("ab947a")
const PAPER := Color("fdcbb0")
const BODY_SIZE := 28
const TITLE_SIZE := 28
const TEXT_SCALE := 0.5
const LINE_HEIGHT := 16
const CONTENT_WIDTH := 458.0
const ResidueFX = preload("res://scripts/ui/tooltip_fx_mana_residue.gd")
const AnomalyFX = preload("res://scripts/ui/tooltip_fx_mana_anomaly.gd")
const NOTEBOOK = preload("res://sprites/ui/round_result_notebook.png")

@export var title_label: Label
@export var score_label: RichTextLabel
@export var stats_container: VBoxContainer # Kept for scene/API compatibility.
@export var continue_button: Button

var _is_victory := false
var _is_run_complete := false
var _continue_emitted := false
var _font: FontFile = preload("res://text/Born2bSportyFS.otf")
var _title_font: FontFile
var modal_layer: CanvasLayer
var modal: Control
var page: Control
var scroll: ScrollContainer
var content: Control
var status_label: Label
var target_label: Label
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
var card_records: Array[Dictionary] = []
var separator_records: Array[Rect2] = []

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_font = _font.duplicate()
	_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	_font.hinting = TextServer.HINTING_NORMAL
	# Preserve the authored pixel shapes instead of forcing the outline auto-hinter.
	_font.force_autohinter = false
	_font.oversampling = 1.0
	_title_font = _font.duplicate()
	# Rasterize at the transformed pixel density; keep the requested logical 28px.
	_font.oversampling = TEXT_SCALE
	_build()
	visibility_changed.connect(_sync_visibility)
	hide()

func _sync_visibility() -> void:
	if modal_layer:
		modal_layer.visible = is_visible_in_tree()
	if not is_visible_in_tree(): _restore_input()

func _exit_tree() -> void:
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

func _input(event: InputEvent) -> void:
	if visible and OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and event.get_keycode_with_modifiers() == KEY_TAB:
		get_viewport().set_input_as_handled()
		get_tree().call_group("rune_console", "toggle")
		return
	if visible and event is InputEventKey and not event.is_action("ui_accept"):
		var focus := get_viewport().gui_get_focus_owner()
		var console := get_tree().get_first_node_in_group("rune_console")
		if focus and console and console.is_ancestor_of(focus):
			return
		get_viewport().set_input_as_handled()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()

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
	page = Control.new()
	page.set_anchors_preset(Control.PRESET_CENTER)
	page.position = Vector2(-270, -158)
	page.size = Vector2(540, 316)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal.add_child(page)
	_icon(page, NOTEBOOK, Vector2.ZERO, Vector2(540,316))
	title_label = _text(page, "Anotações da rodada", Vector2(30,8), 338, TITLE_SIZE,INK,true,1.0)
	status_label = _text(page, "", Vector2(30,46), 270, BODY_SIZE, TEAL)
	_symbol(page,"mana",Vector2(306,46))
	mana_label = _text(page,"",Vector2(326,46),70,BODY_SIZE,TEAL)
	score_icon = _symbol(page,"laser",Vector2(375,17))
	target_label = _text(page, "", Vector2(398,46), 112, BODY_SIZE, SECONDARY)
	target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_label = RichTextLabel.new()
	score_label.position = Vector2(375,8)
	score_label.size = Vector2(135,36)
	score_label.bbcode_enabled = true
	score_label.scroll_active = false
	score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_label.add_theme_font_override("normal_font", _title_font)
	score_label.add_theme_font_size_override("normal_font_size",TITLE_SIZE)
	score_label.add_theme_color_override("default_color", TEAL)
	page.add_child(score_label)
	scroll = ScrollContainer.new()
	scroll.position = Vector2(30,69)
	scroll.size = Vector2(480,197)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.mouse_force_pass_scroll_events = false
	page.add_child(scroll)
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 7
	bar.add_theme_stylebox_override("scroll", _flat(RULE))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, _flat(TEAL))
	for state in ["increment", "increment_highlight", "increment_pressed", "decrement", "decrement_highlight", "decrement_pressed"]:
		bar.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	content = Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(content)
	continue_button = Button.new()
	continue_button.position = Vector2(352,277)
	continue_button.size = Vector2(157,23)/TEXT_SCALE
	continue_button.scale = Vector2.ONE*TEXT_SCALE
	continue_button.add_theme_font_override("font", _font)
	continue_button.add_theme_font_size_override("font_size",BODY_SIZE)
	for state in ["normal", "hover", "pressed", "focus"]:
		continue_button.add_theme_stylebox_override(state, _flat(TEAL))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		continue_button.add_theme_color_override(state, PAPER)
	continue_button.pressed.connect(_on_continue_pressed)
	page.add_child(continue_button)
	_build_legend()

func show_result(is_victory: bool, final_score: int, target_score: int, run_completed: bool = false) -> void:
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
	var displayed_score := _compact_number(final_score,115,TITLE_SIZE,1.0)
	score_label.text = "[right]" + displayed_score + "[/right]"
	score_icon.position.x = 510-_width(displayed_score,TITLE_SIZE,1.0)-20
	target_label.text = "meta " + _compact_number(target_score,84,BODY_SIZE)
	_populate(final_score,target_score)
	scroll.scroll_vertical = 0
	if _suspended_input.is_empty(): _suspend_input(get_viewport())
	show()
	continue_button.grab_focus()

func _populate(_final_score: int, _target_score: int) -> void:
	for child in content.get_children(): child.free()
	flow_records.clear()
	badge_records.clear()
	card_records.clear()
	separator_records.clear()
	row_bounds.clear()
	legend_panel.hide()
	legend_button.text = "Como ler os símbolos"
	var y := 0.0
	var shelf_x := 0.0
	var shelf_height := 0.0
	var shelves: Array[Array] = []
	var shelf: Array[Rect2] = []
	for rune in summary.get("runes",[]):
		var card_width := _card_width(rune)
		if shelf_x>0 and shelf_x+card_width>CONTENT_WIDTH:
			shelves.append(shelf)
			shelf = []
			y += shelf_height+8
			shelf_x=0
			shelf_height=0
		var first_child := content.get_child_count()
		var first_flow := flow_records.size()
		var first_badge := badge_records.size()
		var card_height := _rune_entry(rune,7,card_width-14)+3
		for index in range(first_child,content.get_child_count()):
			content.get_child(index).position += Vector2(shelf_x+7,y)
			content.get_child(index).set_meta("card_index",row_bounds.size())
		for index in range(first_flow,flow_records.size()):
			flow_records[index].x += shelf_x+7
			flow_records[index].y += y
			flow_records[index].card_index=row_bounds.size()
		for index in range(first_badge,badge_records.size()):
			badge_records[index].card_index=row_bounds.size()
		var bounds := Rect2(shelf_x,y,card_width,card_height)
		row_bounds.append(bounds)
		shelf.append(bounds)
		card_records.append({"name":rune.get("name",""),"x":shelf_x,"y":y,"width":card_width,"height":card_height})
		shelf_x+=card_width+8
		shelf_height=maxf(shelf_height,card_height)
	if not shelf.is_empty(): shelves.append(shelf)
	# A shared rule belongs to the gap, never to either card's outer edge.
	for shelf_index in shelves.size():
		var cards: Array = shelves[shelf_index]
		var bottom := 0.0
		for card in cards: bottom=maxf(bottom,card.end.y)
		for index in range(1,cards.size()):
			_dashed_rule(Rect2(cards[index-1].end.x+4,cards[0].position.y+4,1,bottom-cards[0].position.y-8))
		if shelf_index<shelves.size()-1:
			_dashed_rule(Rect2(0,bottom+4,CONTENT_WIDTH,1))
	y += shelf_height
	for event in _aggregate_modifiers(summary.get("modifier_events",[])):
		y = _flow([_modifier_atom(event)],y+8)
	relic_top = y
	var relics: Array = summary.get("relics",[])
	if not relics.is_empty():
		if not shelves.is_empty():
			_dashed_rule(Rect2(0,y+4,CONTENT_WIDTH,1))
			y += 12
		y = _line("Relíquias",y,TEAL)+4
		for relic in relics:
			y = _flow([{"parts":[{"text":str(relic.get("activations",0))+" ×"},{"icon":relic.get("icon"),"size":32.0},{"text":"×"+_decimal(relic.get("multiplier",1.0)),"color":TEAL},{"text":str(relic.get("name",""))}],"type":"relic"}],y)
	# Trim only the final shelf's bookkeeping padding, preserving all actual data.
	var last_bottom := 0.0
	for node in content.get_children():
		if node is Label or node is TextureRect:
			last_bottom=maxf(last_bottom,node.position.y+node.size.y*node.scale.y)
	content.custom_minimum_size = Vector2(465,last_bottom+8)

func _dashed_rule(bounds: Rect2) -> void:
	separator_records.append(bounds)
	var horizontal := bounds.size.y==1
	var length := bounds.size.x if horizontal else bounds.size.y
	for offset in range(0,int(length),7):
		var dash := ColorRect.new()
		dash.color = RULE
		dash.position = bounds.position+(Vector2(offset,0) if horizontal else Vector2(0,offset))
		var run := minf(3,length-offset)
		dash.size = Vector2(run,1) if horizontal else Vector2(1,run)
		dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dash.set_meta("shared_separator",true)
		content.add_child(dash)

# Intrinsic group widths guide shelf packing; dense content may grow to full width.
func _card_width(rune: Dictionary) -> float:
	var total := int(rune.get("charges_consumed",0))+int(rune.get("charges_remaining",0))
	var needed := ceilf(_width(str(rune.get("name",""))))+ceilf(_width(_number(rune.get("points",0))))+ceilf(_width(str(total)))+ceilf(_width(str(rune.get("activations",0))))+140
	if not rune.get("buffs_received",[]).is_empty(): needed=maxf(needed,224)
	for buff in rune.get("buffs_received",[]):
		var group := _gain_atom(str(buff.get("attribute","")),float(buff.get("amount",0)),int(buff.get("count",1)),buff,int(rune.get("instance_id",-1)))
		var group_width := -3.0
		for part in group.parts: group_width += _part_width(part)+3
		needed=maxf(needed,group_width+14)
	if int(rune.get("charges_consumed",0))!=int(rune.get("activations",0)):
		needed=maxf(needed,ceilf(_width("%d consumidas" % rune.get("charges_consumed",0)))+14)
	for affected in rune.get("destroyed",[]):
		needed=maxf(needed,32+3+ceilf(_width(str(affected.get("name",""))+" (própria)"))+14)
	for affected in rune.get("created",[]):
		needed=maxf(needed,36+3+ceilf(_width(str(affected.get("name",""))))+14)
	return minf(CONTENT_WIDTH,ceilf(maxf(174,needed)/2)*2)

func _rune_entry(rune: Dictionary, y: float, available_width := CONTENT_WIDTH) -> float:
	var start := y
	_icon(content,rune.get("icon"),Vector2(0,y))
	var total := int(rune.get("charges_consumed",0))+int(rune.get("charges_remaining",0))
	var head: Array = [{"text":str(rune.get("name",""))},
		{"symbol":"laser","text":_number(rune.get("points",0)),"color":TEAL},
		{"parts":[{"symbol":"lightning"},{"text":str(total)},{"symbol":"arrow"},{"text":str(rune.get("activations",0)),"color":GREEN}],"type":"lightning"}]
	var spent := int(rune.get("charges_consumed",0))
	var effects: Array = []
	# A batch may spend 20 charges in one execution: never infer remaining from executions.
	if spent != int(rune.get("activations",0)):
		effects.append({"text":"%d consumidas" % spent,"type":"batch"})

	for attribute in rune.get("permanent_gains",{}):
		var amount: float = rune.permanent_gains[attribute]
		if not is_zero_approx(amount):
			if spent==int(rune.get("activations",0)): head.append(_gain_atom(attribute,amount,1,{"own_gain":true},int(rune.get("instance_id",-1))))
			else: effects.append(_gain_atom(attribute,amount,1,{"own_gain":true},int(rune.get("instance_id",-1))))
	y = maxf(start+32,_flow(head,y,42,available_width-42))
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
				var state_parts: Array = [{"text":("petrificou" if event[1]=="produced" else "removeu") if kind=="petrified" else ("produziu" if event[1]=="produced" else "consumiu")}]
				if kind in ["petrified","mana_residue","mana_anomaly"]:
					state_parts.append({"symbol":str(kind)})
				else:
					# Real states without authored notebook art keep their canonical name.
					state_parts.append({"text":str(TooltipTexts.get_residue_info(kind).get("name",str(kind).replace("_"," ")))})
				state_parts.append({"text":str(count)})
				effects.append({"parts":state_parts,"type":event[0],"kind":kind})
	for event in [["created","created_plus"],["destroyed","destroyed_x"]]:
		for affected in rune.get(event[0],[]):
			effects.append({"parts":[{"icon":affected.get("icon"),"overlay":event[1],"size":32.0},{"text":str(affected.get("name",""))+(" (própria)" if event[0]=="destroyed" and affected.get("instance_id",-1)==rune.get("instance_id",-2) else "")}],"type":event[0]})
	if not effects.is_empty(): y = _flow(effects,y,0,available_width)
	return y+4

## Presentation-only totals: the ledger retains all observations for auditing.
## Stored score is a monotonically increasing balance, not points earned.
func _aggregate_modifiers(entries: Array) -> Array:
	var result: Array = []
	var groups: Dictionary = {}
	for entry in entries:
		var kind: String = entry.get("kind", "")
		if kind not in ["score_bonus", "stored_score"]:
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
		"score_bonus": parts = [{"symbol":"laser","badge":amount>0},{"text":_number(amount)+" aplicados no total"}]
		"score_set": parts = [{"symbol":"laser"},{"text":"fator = "+_decimal(amount)}]
		"buff_multiplier": parts = [{"text":"buff ×"+_decimal(amount)}]
		"stored_score": parts = [{"symbol":"laser"},{"text":_number(amount)+" armazenado"}]
		"effects": parts = [{"text":"efeitos ×"+_decimal(amount)}]
		"batch": parts = [{"symbol":"lightning"},{"text":"%s execuções / %s consumidas" % [_number(amount),modifier.get("detail","")]}]
		"charges_preserved": parts = [{"symbol":"lightning"},{"text":"preservadas"}]
		"connected": parts = [{"symbol":"lightning"},{"text":"ativada por conexão"}]
		"condition_bypassed": parts = [{"text":"condição dispensada"}]
		"element": parts = [{"icon":load(ElementIcons.ICON_PATHS[int(amount)]),"badge":true},{"text":"elemento"}]
		"created": parts = [{"text":"criada"}]
		"restored_residue": parts = [{"symbol":modifier.get("detail","")},{"text":"restaurado"}]
		_: parts = [{"text":kind}]
	parts.append({"symbol":"arrow_left"})
	if modifier.get("icon")!=null: parts.append({"icon":modifier.icon})
	parts.append({"text":modifier.get("name","")})
	if int(modifier.get("count",1))>1: parts.append({"text":"(%d vezes)" % modifier.count,"color":SECONDARY})
	return {"parts":parts,"type":"modifier","kind":kind}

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
	if attribute == "reader_return_bonus": parts.append({"text":"retornos"})
	if count>1:
		var repetition := "(%d × %s)" % [count,_number(amount)]
		if operation=="multiply": repetition = "(%d aplicações de ×%s)" % [count,_decimal(amount)]
		elif operation=="set": repetition = "(%d definições)" % count
		parts.append({"text":repetition})
	parts.append({"symbol":"arrow_self" if own else "arrow_left"})
	if not own:
		if buff.get("source_icon")!=null: parts.append({"icon":buff.source_icon})
		var source_name := str(buff.get("source_name",""))
		parts.append({"text":source_name if not source_name.is_empty() else "fonte não registrada","color":SECONDARY})
	if buff.get("duration","permanent")!="permanent": parts.append({"text":"nesta rodada","color":SECONDARY})
	var amplification: Dictionary = buff.get("amplification",{})
	if not amplification.is_empty():
		parts.append_array([{"text":"buff ×2"},{"symbol":"arrow_left"},{"icon":amplification.icon},{"text":amplification.name}])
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
			if part.has("symbol"):
				var base := _symbol(content,str(part.symbol),Vector2(part_x,part_y))
				if part.get("badge",false): _badge(base,8)
			elif part.has("icon"):
				var source := _icon(content,part.icon,Vector2(part_x,part_y),Vector2.ONE*float(part.get("size",16)))
				source.set_meta("flow_source",true)
				if part.get("overlay","")=="created_plus": _badge(source,16)
				if part.get("badge",false): _badge(source,8)
				if part.get("overlay","")=="destroyed_x": _symbol(content,"destroyed_x",Vector2(part_x,part_y),Vector2(32,32))
			else:
				var label := _text(content,str(part.get("text","")),Vector2(part_x,part_y),part_width,BODY_SIZE,part.get("color",INK))
				line_height=maxf(line_height,_visual_height(label))
			part_x+=part_width+3
		line_height=maxf(line_height,atom_height)
		flow_records.append({"text":str(atom.get("text","")),"x":cursor,"y":y,"width":measured,"type":atom.get("type",""),"kind":atom.get("kind",""),"height":atom_height,"own":atom.get("own",false),"source_instance_id":atom.get("source_instance_id",-1),"recipient_instance_id":atom.get("recipient_instance_id",-1),"parts":parts.duplicate(true)})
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
	var path := "res://sprites/ui/notebook_icons/"+symbol+".png"
	var texture: Texture2D = load(path) if ResourceLoader.exists(path) else null
	var node := _icon(parent,texture,pos,dimensions)
	node.set_meta("notebook_symbol",symbol)
	return node

func _build_legend() -> void:
	legend_button = Button.new()
	legend_button.text = "Como ler os símbolos"
	legend_button.position = Vector2(30,277)
	legend_button.size = Vector2(220,23)/TEXT_SCALE
	legend_button.scale = Vector2.ONE*TEXT_SCALE
	legend_button.add_theme_font_override("font",_font)
	legend_button.add_theme_font_size_override("font_size",BODY_SIZE)
	for state in ["normal","hover","pressed","focus"]: legend_button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]: legend_button.add_theme_color_override(state,TEAL)
	legend_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	page.add_child(legend_button)
	legend_panel = Control.new()
	legend_panel.position = Vector2(30,69)
	legend_panel.size = Vector2(480,197)
	legend_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	page.add_child(legend_panel)
	var background := ColorRect.new()
	background.color = PAPER
	background.size = legend_panel.size
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend_panel.add_child(background)
	var items := [["laser","Poder do laser; × multiplica, + adiciona"],
		["lightning","Total disponível → execuções em verde"],
		["arrow_left","Ganho + ← fonte; permanente por padrão"],
		["arrow_self","Curva: a própria runa gerou o ganho"],
		["arrow","Histórico: poder por execução"],
		["plus","+ na runa: criada; X: destruída"],
		["petrified","Slot petrificado"],
		["mana_residue","Resíduo mânico"],
		["mana_anomaly","Anomalia mânica"]]
	for i in items.size():
		_symbol(legend_panel,items[i][0],Vector2(0,i*19))
		if items[i][0] in ["mana_residue","mana_anomaly"]:
			_mana_term(legend_panel,items[i][0],Vector2(24,i*19),434)
		else: _text(legend_panel,items[i][1],Vector2(24,i*19),434)
	_text(legend_panel,"Lote: cargas consumidas em uma execução.",Vector2(0,174),458,BODY_SIZE,SECONDARY)
	legend_panel.hide()
	legend_button.pressed.connect(func():
		legend_panel.visible = not legend_panel.visible
		legend_button.text = "Fechar legenda" if legend_panel.visible else "Como ler os símbolos")

func _mana_term(parent: Node, kind: String, pos: Vector2, width: float) -> RichTextLabel:
	var anomaly := kind=="mana_anomaly"
	var code := "mana_anomaly_fx" if anomaly else "mana_residue_fx"
	var term := "Anomalia mânica" if anomaly else "Resíduo mânico"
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
				return _line("Petrificou %d %s" % [count,_plural(count,"slot","slots")],y)
			return _line("Removeu petrificação de %d %s" % [count,_plural(count,"slot","slots")],y)
		_:
			var info := TooltipTexts.get_residue_info(kind)
			var canonical_name := str(info.get("name",kind.replace("_"," ")))
			return _line("%s %d · %s" % [verb,count,canonical_name],y)

func _mana_line(prefix: String, kind: String, y: float) -> float:
	var anomaly := kind == "mana_anomaly"
	var term := "Anomalia mânica" if anomaly else "Resíduo mânico"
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
	var output := ""
	var line := ""
	for character in value:
		if character == "\n" or _width(line+character,font_size,text_scale) > width:
			output += line.rstrip(" ")+"\n"
			line = "" if character == "\n" else character
		else: line += character
	return output+line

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
	var names := {"points":"pontos", "score":"pontos", "base_value":"pontos", "value":"pontos", "score_bonus":"pontos", "max_activations":"cargas", "activation_bonus":"cargas", "reader_return_bonus":"retornos", "activations":"cargas", "multiplier":"multiplicador", "score_multiplier":"multiplicador", "permanent_bonus":"pontos"}
	return str(names.get(attribute,attribute.replace("_"," ")))+(" permanentes" if duration == "permanent" else " nesta rodada")

func _plural(count: int, singular: String, plural: String) -> String:
	return singular if count == 1 else plural

func _on_continue_pressed() -> void:
	if _continue_emitted: return
	_continue_emitted = true
	continue_button.disabled = true
	hide()
	continue_pressed.emit()

static func create_popup(parent: Node, is_victory: bool, final_score: int, target_score: int, run_completed := false) -> BattleResultScreen:
	var screen := BattleResultScreen.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(screen)
	screen.show_result(is_victory,final_score,target_score,run_completed)
	return screen

