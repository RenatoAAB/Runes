extends "res://tests/test_rune_interactions.gd"
## Real production scene and popup, plus deterministic report fixtures confined to tests.

var continued := 0
var background_events := 0
var reached: Dictionary = {}

class InputProbe extends Node:
	var clicks := 0
	func _input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed: clicks += 1

class BuffTarget extends EffectSelector:
	var slot: GridSlot
	func select(_context: EffectContext) -> Array[GridSlot]:
		return [slot]

func wheel(point: Vector2, direction := MOUSE_BUTTON_WHEEL_DOWN) -> void:
	await move_mouse(point)
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = direction
	event.pressed = true
	viewport.push_input(event,true)
	await settle()
	event = event.duplicate()
	event.pressed = false
	viewport.push_input(event,true)
	await settle()

func visible_report_label(popup: BattleResultScreen, value: String) -> Label:
	for node in popup.content.get_children():
		if node is Label and node.text == value and node.is_visible_in_tree():
			return node
	return null

func inspect_ending(popup: BattleResultScreen, ending: String) -> void:
	await settle()
	var point := popup.content.get_global_transform() * (popup.row_bounds[0].position + Vector2(22, 18))
	await move_mouse(point)
	check(popup.notebook.is_visible_in_tree() and popup.notebook.result.get_parsed_text().contains("450 pontos"), ending + " opens the book with the selected contribution")
	await capture_pair("round-result-hover-" + ending)
	await move_mouse(center(popup.continue_button))
	check(not popup.notebook.visible, ending + " clears the book on exit")

func inspect_top_rows(popup: BattleResultScreen) -> void:
	var rune_point := popup.content.get_global_transform() * (popup.row_bounds[0].position + Vector2(22, 18))
	await move_mouse(rune_point)
	check(popup.notebook.visible and popup.notebook.header.get_parsed_text() == "Rocha", "Hover on the first physical rune opens its journal entry")
	check(popup.notebook.result.get_parsed_text().contains("450 pontos · 3 cargas"), "The hovered copy shows its own frozen round contribution")
	check(popup.notebook.is_visible_in_tree(), "Report hover raises the same grimoire used on the board")
	check(not popup._selection.visible and popup._bookmark == -1, "Hover reads the record without setting a panel bookmark")
	await capture_pair("round-result-hover-rune")
	await move_mouse(Vector2(20,20))
	popup.set_spread(popup.row_spreads[1])
	var modifier := visible_report_label(popup, popup.summary.runes[1].modifiers[0].name)
	check(modifier != null, "The modifier name is visible in the second rune's report")
	if modifier:
		await move_mouse(center(modifier))
		check(popup.notebook.header.get_parsed_text() == modifier.text and popup.notebook.result.get_parsed_text().contains("×2"), "The nested modifier takes precedence over its enclosing rune and shows its recorded factor")
		check(not popup.notebook.label.get_parsed_text().is_empty(), "The historical modifier also supplies its catalog rule")
		await capture_pair("round-result-hover-modifier")
	await move_mouse(center(popup.legend_button))
	check(not popup.notebook.visible, "Leaving the report clears both the entry and its book without dismissing the modal")

func inspect_last_relic(popup: BattleResultScreen) -> void:
	var row: Dictionary = popup.summary.relics.back()
	var name_label := visible_report_label(popup, row.name)
	check(name_label != null, "The last relic is reachable in the scrolled report")
	if not name_label: return
	await move_mouse(center(name_label))
	check(popup.notebook.header.get_parsed_text() == row.name and not popup.notebook.label.get_parsed_text().is_empty(), "The last relic opens its own catalog sheet")
	var outcome := popup.notebook.result.get_parsed_text()
	check(outcome.contains("×1,1 nos pontos do painel") and not outcome.contains("ativação"), "Relic hover identifies the final score factor actually applied")
	await capture_pair("round-result-hover-relic")
	for page in popup.notebook.effect_pages:
		await wheel(center(popup.notebook))
	check(popup.notebook.header.get_parsed_text() == "Histórico" and popup.notebook.engraving.rows == row.notebook_history_by_level, "The report opens the selected relic's frozen history")
	await capture_pair("round-result-hover-relic-history")

func texts(node: Node) -> Array[String]:
	var result: Array[String] = []
	if node is Label or node is RichTextLabel: result.append(node.text)
	for child in node.get_children(): result.append_array(texts(child))
	return result

func all_controls(node: Node) -> Array[Control]:
	var result: Array[Control] = []
	if node is Control: result.append(node)
	for child in node.get_children(): result.append_array(all_controls(child))
	return result

func record_reached(popup: BattleResultScreen) -> void:
	var bounds: Rect2 = popup.content.get_global_rect()
	for label in popup.content.get_children():
		if (label is Label or label is RichTextLabel) and label.is_visible_in_tree() and bounds.encloses(label.get_global_rect()): reached[label.get_instance_id()]=true

func fixture_row(id: int, rune: String, points: int, executions: int, remaining: int, scores: Array) -> Dictionary:
	var path := "res://resources/runes/common/rune_"+rune+".tres"
	if rune=="caos": path = "res://resources/runes/rare/rune_caos.tres"
	var data: RuneData = load(path)
	var history: Array = []
	for score in scores: history.append({"score":score,"batch_id":1 if scores.size()==20 else 0})
	return {"instance_id":id,"name":data.rune_name,"icon":data.textures[0],"rune_id":data.id,"points":points,"activations":executions,"charges_consumed":executions,"charges_remaining":remaining,"history":history,"permanent_gains":{},"buffs_received":[],"modifiers":[],"residues_produced":{},"residues_consumed":{},"created":[],"destroyed":[]}

func fixture_summary() -> Dictionary:
	var rows := [fixture_row(1,"rocha",450,3,0,[120,150,180]),fixture_row(2,"rocha",0,0,2,[]),fixture_row(3,"rocha",4950,20,0,[]),fixture_row(4,"chuva",0,0,2,[]),fixture_row(5,"caos",0,1,1,[0]),fixture_row(6,"gota",0,1,0,[0])]
	rows[0].permanent_gains = {"score_bonus":90}
	var quartz: RuneData = load("res://resources/runes/common/rune_quartzo.tres")
	rows[1].buffs_received = [{"source_instance_id":7,"source_name":quartz.rune_name,"source_icon":quartz.textures[0],"attribute":"score_bonus","duration":"permanent","amount":20,"count":4},
		{"source_instance_id":1,"source_name":rows[1].name,"source_icon":rows[1].icon,"attribute":"activation_bonus","duration":"permanent","amount":2,"count":1},
		{"source_instance_id":2,"source_name":rows[1].name,"source_icon":rows[1].icon,"attribute":"score_bonus","duration":"round","amount":15,"count":1}]
	var enhancer: SlotModifierData = load("res://resources/slot_modifiers/slot_enhancer.tres")
	rows[1].modifiers = [{"id":enhancer.id,"name":enhancer.display_name,"icon":enhancer.icon,"multiplier":1,"buff_multiplier":2}]
	for i in 20: rows[2].history.append({"score":10+25*i,"batch_id":1})
	rows[2].permanent_gains = {"score_bonus":500}
	rows[4].residues_consumed = {"mana_anomaly":1}
	var order: RuneData = load("res://resources/runes/uncommon/rune_ordem.tres")
	rows[4].created = [{"instance_id":7,"name":order.rune_name,"icon":order.textures[0]}]
	rows[5].residues_produced = {"mana_residue":1}
	rows[5].destroyed = [{"instance_id":6,"name":rows[5].name,"icon":rows[5].icon}]
	var relics: Array = []
	for path in ["res://resources/relics/relic_anomalous.tres","res://resources/relics/relic_creator.tres"]:
		if ResourceLoader.exists(path):
			var relic: RelicData = load(path)
			relics.append({"relic_id":relic.id,"notebook_definition":relic,"name":relic.display_name,"icon":relic.icon,"activations":1,"multiplier":1.1})
	relics.back().notebook_history_by_level = [{"level":2, "units":0, "multiplier":1.0}, {"level":3, "units":1, "multiplier":1.1}]
	return {"schema_version":1,"complete":true,"round_number":3,"mana_net":6,"runes":rows,"relics":relics,"panels":[],"total_score":7128,"target_score":7000}

func capture_pair(label: String) -> void:
	if not capture: return
	if label.begins_with("round-result-hover"):
		await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	var frame := viewport.get_texture().get_image()
	frame.save_png("res://tests/"+label+"-1x.png")
	frame.resize(1280,720,Image.INTERPOLATE_NEAREST)
	frame.save_png("res://tests/"+label+"-2x.png")

func finish() -> void:
	var report := FileAccess.open("res://tests/round-ui-checks.json",FileAccess.WRITE)
	report.store_string(JSON.stringify(cases,"\t"))
	print("%d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(1)
		return
	capture = "--capture" in OS.get_cmdline_user_args()
	EffectLogger.enabled = false
	main = load("res://scenes/main.tscn").instantiate()
	viewport = SubViewport.new()
	viewport.size = Vector2i(640,360)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(main)
	current_scene = viewport
	await settle()
	main._on_view_panel_requested()
	await settle()
	var stats := root.get_node("Stats")
	var probe := InputProbe.new()
	main.add_child(probe)
	stats._round_summary = fixture_summary()
	var popup := BattleResultScreen.create_popup(main,true,7128,7000)
	popup.continue_pressed.connect(func(): continued += 1)
	await settle()
	# Same regression executes on the old popup, which dismissed on any click/wheel.
	await move_mouse(Vector2(10,180))
	await button(true)
	await button(false)
	check(popup.visible and continued==0,"Background click never dismisses normal victory")
	await wheel(Vector2(10,180))
	check(popup.visible and continued==0,"Background wheel never dismisses result")
	check(probe.clicks==0,"Modal prevents background raw input handlers receiving clicks and wheel")
	check(popup.spread_count>1 and popup.spread==0,"Background wheel preserves the first spread")
	check(popup.modal_layer.layer==100,"Result canvas renders above rune and tooltip z indices")
	check(popup.title_label.text=="Anotações da rodada","Notebook identifies the round report")
	var continue_rect := popup.continue_button.get_global_rect()
	for character in "Àáãâçéêíóõú0123456789+":
		check(popup._font.has_char(character.unicode_at(0)),"Notebook font supplies glyph "+character)
	check(popup.mana_label.text=="(+6)","Header crystal displays the real round mana net")
	check(popup.score_label.text.contains("7.128"),"Header displays final score")
	check(popup.row_bounds.size()==6,"Completed snapshot supplies one card for every rune copy")
	var layout := FileAccess.open("res://tests/round-ui-layout.json",FileAccess.WRITE)
	layout.store_string(JSON.stringify({"row_heights":popup.row_bounds.map(func(bounds): return bounds.size.y),"content_height":popup.content.custom_minimum_size.y},"\t"))
	layout.close()
	for i in popup.row_bounds.size():
		check(popup.row_bounds[i].size.x<=popup.CONTENT_WIDTH,"Every fluid card stays within paper content")
	check(not "\n".join(texts(popup.content)).contains("restantes"),"Approved report omits remaining text")
	if popup.row_bounds.size()!=6:
		finish()
		return
	check(not "\n".join(texts(popup.content)).contains(" > "),"Short and long execution histories are replaced by final rune scores")
	check(texts(popup.content).has("450") and texts(popup.content).has("4.950"),"Final totals remain visible for three and twenty executions")
	check(all_controls(popup.content).all(func(n): return not n is Button),"Report rows stay readable without clicking an expansion control")
	var content_text := "\n".join(texts(popup.content))
	check(content_text.contains("80") and content_text.contains("(4 × 20)") and content_text.contains("Quartzo"),"Received buff shows actual grouped amount, count and source")
	check(content_text.contains("500") and popup.flow_records.any(func(f): return f.type=="own_gain"),"Own permanent gain is present separately from points")
	check(popup.flow_records.any(func(f): return f.type=="lightning"),"Capacity and charges spent share the lightning group")
	check(popup.flow_records.any(func(f): return f.kind=="mana_residue") and popup.flow_records.any(func(f): return f.kind=="mana_anomaly"),"Exact mana states retain distinct symbols")
	check(not content_text.contains("Poder do laser") and not content_text.contains("Contribuição das runas") and not content_text.contains("Efeitos globais") and not content_text.contains("meta "),"Redundant final total, target and contribution block is entirely absent")
	check(content_text.contains("Relíquias") and popup.target_label.text.contains("meta"),"Relics and header target remain present")
	check(not content_text.contains("permanente") and content_text.contains("nesta rodada") and texts(popup.legend_panel).any(func(t): return t.contains("permanente por padrão")),"Permanent gains stay compact; round-only gains and legend preserve duration semantics")
	check(popup.flow_records.any(func(f): return f.type=="buff" and f.source_instance_id==1 and f.recipient_instance_id==2 and not f.own),"Same rune type and name with different instance ID remains an external buff")
	check(popup.flow_records.any(func(f): return f.type=="buff" and f.source_instance_id==2 and f.recipient_instance_id==2 and f.own),"Same valid instance ID identifies a temporary self buff")
	check(popup.flow_records.filter(func(f): return f.type=="own_gain").all(func(f): return f.own),"Ledger own permanent gains use self arrows")
	check_buff_directions(popup)
	check(texts(popup.legend_panel).any(func(t): return t.contains("mana_residue_fx")) and texts(popup.legend_panel).any(func(t): return t.contains("mana_anomaly_fx")),"Mana legend uses original tooltip effects on paper")
	check(popup.flow_records.filter(func(f): return f.get("card_index",-1)==3).all(func(f): return f.type in ["","lightning"]),"Zero-event rune omits all optional effects")
	await inspect_top_rows(popup)
	await move_mouse(center(popup.legend_button))
	await button(true)
	await button(false)
	check(popup.legend_panel.visible and continued==0,"Real click opens symbol legend without continuing")
	check(texts(popup.legend_panel).any(func(t): return t.contains("Passe o mouse")), "The legend explains how to reveal the board")
	await capture_pair("round-result-legend")
	await move_mouse(center(popup.legend_button))
	await button(true)
	await button(false)
	check(not popup.legend_panel.visible,"Real click closes legend and restores report")
	popup.set_spread(0)
	await capture_pair("round-result-top")
	record_reached(popup)
	var left := popup.content.get_global_transform() * (popup.row_bounds[0].position + Vector2(22, 18))
	await wheel(left)
	check(popup.spread == 1 and not popup.notebook.visible, "Wheel over a rune advances a spread and clears the entry")
	if capture:
		await create_timer(0.08).timeout
		await capture_pair("round-result-turn")
	await wheel(Vector2(432,161), MOUSE_BUTTON_WHEEL_UP)
	check(popup.spread == 0,"Wheel on the right leaf returns to the first spread")
	await wheel(left,MOUSE_BUTTON_WHEEL_UP)
	check(popup.spread == 0,"First spread rejects backward travel")
	for i in range(1,popup.spread_count):
		await wheel(Vector2(432,161))
		record_reached(popup)
		check(popup.spread==i,"Each wheel event advances one spread")
	await wheel(Vector2(432,161))
	check(popup.spread==popup.spread_count-1,"Final spread rejects forward travel")
	check(popup.content.get_children().all(func(n): return not (n is Label or n is RichTextLabel) or reached.has(n.get_instance_id())),"Every report text line is reachable by real wheel")
	await create_timer(0.4).timeout
	await capture_pair("round-result-bottom")
	await inspect_last_relic(popup)
	check(popup.continue_button.get_global_rect()==continue_rect,"Continue stays fixed while report scrolls")
	await move_mouse(center(popup.continue_button))
	await button(true)
	await button(false)
	check(continued==1 and not popup.visible and not popup.modal_layer.visible,"Real Continue emits once and removes modal input layer")
	check(probe.is_processing_input(),"Modal restores previous background input processing")
	popup.continue_button.pressed.emit()
	check(continued==1,"Duplicate Continue emission is ignored")
	popup.show_result(false,9,100)
	check(popup.title_label.text=="Fim da jornada" and popup.continue_button.text=="Tentar de novo >","Defeat preserves restart semantics")
	await inspect_ending(popup, "defeat")
	popup.show_result(true,1000000,1000000,true)
	await inspect_ending(popup, "victory")
	check(popup.title_label.text=="Vitória!" and popup.continue_button.text=="Nova partida >","Run completion preserves distinct restart semantics")
	await move_mouse(Vector2(20,20))
	await button(true)
	await button(false)
	check(popup.visible,"Run completion also ignores background click")
	popup.queue_free()
	await settle()
	var unknown := fixture_summary()
	unknown.runes[1].buffs_received[0].erase("source_instance_id")
	unknown.runes[1].buffs_received[0].source_name=unknown.runes[1].name
	unknown.runes[1].buffs_received[0].source_icon=unknown.runes[1].icon
	unknown.runes[1].buffs_received[1].source_instance_id=0
	unknown.runes[1].instance_id=0
	stats._round_summary=unknown
	popup=BattleResultScreen.create_popup(main,true,7128,7000)
	await settle()
	check(popup.flow_records.filter(func(f): return f.type=="buff" and f.get("card_index",-1)==1).all(func(f): return not f.own),"Missing or invalid source and recipient IDs never invent a self buff")
	popup.queue_free()
	await settle()
	# Adversarial real names wrap using transformed 28px glyph measurements.
	var extreme := fixture_summary()
	extreme.runes[0].name = "Uma runa com um nome extraordinariamente longo para testar o espaço ".repeat(3)
	extreme.runes[1].buffs_received[0].source_name = "Uma fonte com um nome extraordinariamente longo ".repeat(3)
	stats._round_summary = extreme
	popup = BattleResultScreen.create_popup(main,true,900000000000,7000)
	await settle()
	var owners := {}
	for region in popup._inspect_regions:
		if region.kind != "rune": continue
		var leaf := int(region.spread) * 2 + int(region.box.position.x >= popup.COLUMN_STEP)
		var id: int = region.row.instance_id
		check(owners.get(leaf, id) == id, "An oversized entry never shares a leaf with another copy")
		owners[leaf] = id
	for label in all_controls(popup.content):
		if label is Label:
			for line in label.text.split("\n"):
				check(popup._width(line)<=label.get_global_rect().size.x,"Wrapped real-content line stays inside its transformed column")
	for control in all_controls(popup.content):
		if control is Label:
			check(fmod(control.position.x,popup.COLUMN_STEP)+control.size.x*control.scale.x<=popup.CONTENT_WIDTH,"Long real-content label remains inside notebook width")
	check(popup.content.get_children().any(func(n): return n is Label and n.text.contains("\n")),"Adversarial long name actually wraps without scaling font")
	var score_font_size := popup.score_label.get_theme_font_size("normal_font_size")
	check(popup._width(popup.score_label.get_parsed_text(),score_font_size,1.0)<=popup.score_label.size.x,"Large score header fits at its configured title size")
	popup.queue_free()
	await settle()
	await inspect_oversized_record(stats)
	var batch := fixture_summary()
	batch.runes[0].activations=1
	batch.runes[0].charges_consumed=20
	batch.runes[0].history=[{"score":1200}]
	stats._round_summary=batch
	popup=BattleResultScreen.create_popup(main,true,1200,100)
	await settle()
	var charge_rows := popup.flow_records.filter(func(f): return f.type == "lightning")
	check(charge_rows[0].parts[3].text == "20", "The right side of the arrow counts charges spent, including batches")
	await move_mouse(popup.content.get_global_transform() * (popup.row_bounds[0].position + Vector2(22, 18)))
	check(popup.notebook.result.get_parsed_text().contains("20 cargas"), "Inspection reports the whole cost of a batch")
	await capture_pair("round-result-lote")
	popup.queue_free()
	await settle()
	batch.runes[0].charges_consumed = 0
	stats._round_summary = batch
	popup = BattleResultScreen.create_popup(main,true,1200,100)
	await settle()
	await move_mouse(popup.content.get_global_transform() * (popup.row_bounds[0].position + Vector2(23, 18)))
	check(popup.notebook.result.get_parsed_text().contains("0 cargas"), "A free use spends zero charges")
	check(not "\n".join(texts(popup.content)).contains(" > "),"Batch consumption never introduces an execution score sequence")
	popup.queue_free()
	await settle()
	await production_capture()
	await production_provenance()
	await petrification_regression()
	await mana_round_regression()
	await modifier_ui_regression()
	await enhancer_ui_regression()
	await accumulator_summary_regression()
	finish()

func inspect_oversized_record(stats: Node) -> void:
	var record := fixture_summary()
	var saved := RuneData.new()
	saved.id = "historic_custom_rune"
	saved.rune_name = "Anotação antiga"
	saved.description_override = "Uma regra longa da runa registrada no fim desta rodada. ".repeat(30)
	record.runes[0].notebook_definition = saved
	record.runes[0].notebook_elements = [int(GameEnums.Element.WATER)]
	record.runes[1].modifiers[0].id = "anomalous_slot_enhancer"
	record.runes[1].modifiers[0].name = "Anômalo Enhancer"
	stats._round_summary = record
	var popup := BattleResultScreen.create_popup(main, true, 7128, 7000)
	await settle()
	var point := popup.content.get_global_transform() * (popup.row_bounds[0].position + Vector2(22, 18))
	await move_mouse(point)
	check(popup.notebook.header.get_parsed_text() == saved.rune_name and popup.notebook.meta.text.contains("[url=agua]"), "An unavailable catalog entry renders its stored definition and historical element")
	var before := popup.spread
	var sheet := center(popup.notebook)
	check(popup.notebook.page_count > 1, "The historical sheet has multiple physical pages")
	await wheel(sheet)
	check(popup.notebook.visible and popup.notebook.page_index == 1 and popup.spread == before, "Wheel over the facing sheet advances the annotation alone")
	await create_timer(0.34).timeout
	await capture_pair("round-result-note-detail")
	await wheel(sheet, MOUSE_BUTTON_WHEEL_UP)
	await create_timer(0.34).timeout
	check(popup.notebook.page_index == 0 and popup.spread == before and popup.visible, "Reverse wheel returns to the same sheet on the same spread")
	await move_mouse(Vector2(20,20))
	popup.set_spread(popup.row_spreads[1])
	var variant_label := visible_report_label(popup, "Anômalo Enhancer")
	check(variant_label != null, "The older shop variant is reachable in the historical report")
	if variant_label:
		await move_mouse(center(variant_label))
		var rule := popup.notebook.label.get_parsed_text().replace("\u00a0", " ")
		check(popup.notebook.header.get_parsed_text() == variant_label.text.trim_prefix("Anômalo ") and popup.notebook.meta.text.contains("[url=anomalo]") and not rule.contains("deposita uma Anomalia"), "The historical anomalous variant retains both its modifier rule and its anomaly")
		check(not preload("res://resources/slot_modifiers/slot_enhancer.tres").is_anomalous, "Inspecting an older variant preserves the shared catalog resource")
	popup.queue_free()
	await settle()

func production_provenance() -> void:
	# Test-only resource copies use production actions and the real Reader. Both
	# copies deliberately share the same canonical name/type/icon, never an ID.
	var grid: GridManager = main.grid_manager
	for slot in grid.grid:
		slot.remove_rune()
		slot.slot.clear_residues()
	for index in 2:
		var data: RuneData = load("res://resources/runes/common/rune_rocha.tres").duplicate(true)
		data.base_max_activations=10
		data.effects.clear()
		grid.grid[index].set_rune(RuneInstance.new(data))
	var external = load("res://scripts/effects/actions/action_score.gd").new()
	external.is_permanent=true
	external.apply_mode=external.ApplyMode.EACH_TARGET
	external.value=ValueResolver.new()
	external.value.base=20
	var own_permanent = load("res://scripts/effects/actions/action_score.gd").new()
	own_permanent.is_permanent=true
	own_permanent.value=ValueResolver.new()
	own_permanent.value.base=5
	var own_round = load("res://scripts/effects/actions/action_buff_activation.gd").new()
	own_round.value=ValueResolver.new()
	own_round.value.base=2
	for item in [[0,external],[1,own_permanent],[1,own_round]]:
		var effect := GameEffect.new()
		var selector := BuffTarget.new()
		selector.slot=grid.grid[1]
		effect.selector=selector
		effect.action=item[1]
		grid.grid[item[0]].rune.data.effects.append(effect)
	var source_id := grid.grid[0].rune.get_instance_id()
	var target_id := grid.grid[1].rune.get_instance_id()
	var bus := root.get_node("EventBus")
	bus.begin_battle(1)
	bus.begin_panel(0)
	var battle := BattleContext.new(grid)
	battle.event_bus=bus
	bus.set_battle_references(battle,grid)
	battle.round_ledger.register_grid(grid,0)
	var reader := Reader.new()
	main.add_child(reader)
	reader.grid_manager=grid
	reader.battle_context=battle
	for i in 4: reader._activate_rune(grid.grid[0],grid.grid[0].grid_position,0)
	reader._activate_rune(grid.grid[1],grid.grid[1].grid_position,0)
	bus.end_battle(100,0,0,false)
	var report: Dictionary = root.get_node("Stats").get_round_summary()
	var row: Dictionary = report.runes.filter(func(r): return r.instance_id==target_id)[0]
	check(row.permanent_gains.score_bonus==5 and row.buffs_received.size()==2,"Reader/Stats keeps permanent self gain separate from external and temporary self buffs")
	check(row.buffs_received.any(func(b): return b.source_instance_id==source_id and b.amount==20 and b.count==4 and b.duration=="permanent"),"Reader/Stats groups four actual external +20 buffs from the other identical Rocha")
	check(row.buffs_received.any(func(b): return b.source_instance_id==target_id and b.attribute=="activation_bonus" and b.duration!="permanent"),"Reader/Stats retains the actual same-instance temporary activation buff")
	var popup := BattleResultScreen.create_popup(main,true,0,100)
	await settle()
	var arrows := all_controls(popup.content).filter(func(n): return n.get_meta("notebook_symbol","") in ["arrow_left","arrow_self"])
	check(arrows.filter(func(n): return n.get_meta("notebook_symbol")=="arrow_left").size()==1 and arrows.filter(func(n): return n.get_meta("notebook_symbol")=="arrow_self").size()==2,"Actual rendered Reader/Stats controls distinguish external same-name source, own permanent and own round gains")
	check(popup.summary==report,"Provenance rendering consumes the untouched completed Stats snapshot")
	check(popup.flow_records.filter(func(f): return f.type=="own_gain").all(func(f): return f.recipient_instance_id==target_id and f.source_instance_id==target_id),"Own permanent metadata preserves the real signed RuneInstance identity")
	await capture_pair("round-result-production-provenance")
	popup.queue_free()
	for index in 2: grid.grid[index].rune.data.effects.clear()
	reader.queue_free()
	bus.set_battle_references(null,null)
	await settle()

func check_buff_directions(popup: BattleResultScreen) -> void:
	var controls := all_controls(popup.content)
	var left := controls.filter(func(n): return n.get_meta("notebook_symbol","")=="arrow_left")
	var self_arrows := controls.filter(func(n): return n.get_meta("notebook_symbol","")=="arrow_self")
	check(left.size()==3 and self_arrows.size()==3,"Rendered controls contain two external buff arrows, one modifier arrow and three own-gain arrows")
	for arrow in left:
		var previous := popup.content.get_child(arrow.get_index()-1)
		var following := popup.content.get_child(arrow.get_index()+1)
		check(previous is Label and previous.position.x<arrow.position.x and previous.position.y==arrow.position.y and following is TextureRect and following.get_meta("flow_source",false) and following.position.x>arrow.position.x and following.position.y==arrow.position.y,"External rendered group places quantity/multiplicity, left arrow, then the smaller source image on one line")
	for arrow in self_arrows:
		var previous := popup.content.get_child(arrow.get_index()-1)
		check(previous is Label and previous.position.x<arrow.position.x and previous.position.y==arrow.position.y,"Self arrow is rendered immediately after its own gain quantity")

func petrification_regression() -> void:
	# Official Diamante includes ge_petrify_self; exercise Reader -> ledger -> Stats -> UI.
	var grid: GridManager = main.grid_manager
	for slot in grid.grid:
		slot.remove_rune()
		slot.slot.clear_residues()
	var diamond: RuneData = load("res://resources/runes/rare/rune_diamante.tres")
	grid.grid[0].set_rune(RuneInstance.new(diamond))
	var bus := root.get_node("EventBus")
	bus.begin_battle(2)
	bus.begin_panel(0)
	var battle := BattleContext.new(grid)
	battle.event_bus = bus
	bus.set_battle_references(battle,grid)
	battle.round_ledger.register_grid(grid,0)
	var reader := Reader.new()
	main.add_child(reader)
	reader.grid_manager = grid
	reader.battle_context = battle
	battle.score_event.connect(reader._on_score_event)
	reader._activate_rune(grid.grid[0],grid.grid[0].grid_position,0)
	bus.end_battle(10,reader.total_score,0,false)
	var report: Dictionary = root.get_node("Stats").get_round_summary()
	check(report.runes.size()==1 and report.runes[0].residues_produced.get("petrified",0)==1,"Real Diamante records petrified, not a mana residue")
	var popup := BattleResultScreen.create_popup(main,true,reader.total_score,10)
	await settle()
	var rendered := "\n".join(texts(popup.content))
	check(popup.flow_records.filter(func(f): return f.kind=="petrified" and f.type=="residues_produced").size()==1 and rendered.contains("cristalizou"),"Real Diamante shows petrification using its dedicated state symbol")
	check(popup.flow_records.any(func(f): return f.type=="lightning") and not rendered.contains("carga gasta") and not rendered.contains("cargas gastas"),"Single execution uses capacity and charges spent without redundant consumed label")
	check(not rendered.contains("Mana") and not rendered.contains("Anomalia"),"Petrification alone never acquires a mana label or FX")
	await capture_pair("round-result-diamante")
	popup.queue_free()
	await settle()
	# Explicit presentation fixture extends the real Diamante snapshot only for
	# simultaneous typography/FX review; the real-effect regression above is separate.
	var mixed := report.duplicate(true)
	mixed.runes[0].residues_produced["mana_residue"] = 2
	mixed.runes[0].residues_consumed["mana_anomaly"] = 1
	mixed.residues_produced["mana_residue"] = 2
	mixed.residues_consumed["mana_anomaly"] = 1
	root.get_node("Stats")._round_summary = mixed
	popup = BattleResultScreen.create_popup(main,true,reader.total_score,10)
	await settle()
	await capture_pair("round-result-mixed-types-fixture")
	check(popup.flow_records.any(func(f): return f.kind=="petrified") and popup.flow_records.any(func(f): return f.kind=="mana_residue") and popup.flow_records.any(func(f): return f.kind=="mana_anomaly"),"Petrification and both mana states keep distinct symbols together")
	popup.queue_free()
	await settle()
	# Exercise removal, plural and canonical non-mana fallback in both sections.
	mixed.runes[0].residues_produced = {"faminto":2,"anomaly_echo":1}
	mixed.runes[0].residues_consumed = {"petrified":2}
	mixed.residues_produced = mixed.runes[0].residues_produced.duplicate()
	mixed.residues_consumed = mixed.runes[0].residues_consumed.duplicate()
	root.get_node("Stats")._round_summary = mixed
	popup = BattleResultScreen.create_popup(main,true,reader.total_score,10)
	await settle()
	var state_text := "\n".join(texts(popup.content))
	check(popup.flow_records.any(func(f): return f.kind=="petrified" and f.type=="residues_consumed") and state_text.contains("removeu") and state_text.contains("2"),"Consumed petrification preserves removal and actual count")
	check(state_text.count(TooltipTexts.get_residue_info("faminto").name)==1,"Non-mana state retains its canonical name in its real rune record")
	check(state_text.count("anomaly echo")==1 and not state_text.contains("mana_anomaly_fx") and not state_text.contains("mana_residue_fx"),"Unknown state containing anomaly never falls back to either mana kind")
	popup.queue_free()
	reader.queue_free()
	await settle()

func production_capture() -> void:
	# Populate the actual game board; run official effects through Reader, close via
	# EventBus, then let create_popup fetch Stats. No report fixture is assigned.
	var grid: GridManager = main.grid_manager
	for slot in grid.grid: slot.remove_rune()
	for index in [0,1,2,5,6,7]:
		var data: RuneData = load("res://resources/runes/common/rune_rocha.tres").duplicate()
		data.base_max_activations = 30
		grid.grid[index].set_rune(RuneInstance.new(data))
	for coordinate in main.grid_ui_slots: main._on_grid_slot_changed(coordinate)
	var bus := root.get_node("EventBus")
	bus.begin_battle(1)
	bus.begin_panel(0)
	var battle := BattleContext.new(grid)
	battle.event_bus = bus
	bus.set_battle_references(battle,grid)
	grid.grid[0].rune.permanent_buffs.score_bonus = 110
	battle.round_ledger.register_grid(grid,0)
	var reader := Reader.new()
	main.add_child(reader)
	reader.grid_manager = grid
	reader.battle_context = battle
	battle.score_event.connect(reader._on_score_event)
	for i in 3: reader._activate_rune(grid.grid[0],grid.grid[0].grid_position,reader.total_score)
	for i in 20: reader._activate_rune(grid.grid[2],grid.grid[2].grid_position,reader.total_score)
	bus.end_battle(100,reader.total_score,0,false)
	var stats := root.get_node("Stats")
	var report: Dictionary = stats.get_round_summary()
	check(report.complete and report.runes.size()==6,"Real Reader produces completed per-copy report through Stats")
	check(report.runes.any(func(row): return row.activations==20 and row.history.size()==20),"Real Reader preserves every execution for internal auditing")
	var popup := BattleResultScreen.create_popup(main,true,reader.total_score,100)
	await settle()
	check(popup.summary==report,"Production notebook consumes the exact Stats snapshot")
	check(popup.spread_count == 3 and popup.row_spreads == [0,0,1,1,2,2], "Six separate copies occupy three spreads in reading order")
	for i in report.runes.size():
		var leaf := 0 if popup.row_bounds[i].position.x < popup.COLUMN_STEP else 1
		check(popup.row_spreads[i]*2 + leaf == i, "Each physical rune has its own leaf: %d" % i)
	await capture_pair("round-result-production-top")
	await move_mouse(Vector2(310,14))
	await create_timer(0.52).timeout
	check(popup.reviewing_panel and popup.page.position.y >= popup._panel_rect.end.y, "Reaching the upper panel exposes all sockets")
	var other := -1
	for i in report.runes.size():
		var row: Dictionary = report.runes[i]
		var face: RuneUI = main.grid_ui_slots[row.slot_coord].rune_ui
		check(face.review_hover == (popup.row_spreads[i] == popup.spread), "Only copies on this spread hover: %d" % i)
		if popup.row_spreads[i] == 1: other = i
	await capture_pair("round-result-review")
	check(other >= 0, "Production example has a second spread")
	if other >= 0:
		var dest: RuneUI = main.grid_ui_slots[report.runes[other].slot_coord].rune_ui
		await wheel(Vector2(310,110))
		check(popup.reviewing_panel and popup.spread == 1 and dest.review_hover, "Turning with the book down updates the suspended copies")
		await wheel(Vector2(310,110))
		check(popup.reviewing_panel and popup.spread == 2 and not dest.review_hover, "Third pair replaces the previous two copies")
		for i in report.runes.size():
			var face: RuneUI = main.grid_ui_slots[report.runes[i].slot_coord].rune_ui
			check(face.review_hover == (i >= 4), "Only the final two copies are suspended: %d" % i)
		await wheel(Vector2(310,110),MOUSE_BUTTON_WHEEL_UP)
		await wheel(Vector2(310,110),MOUSE_BUTTON_WHEEL_UP)
		check(popup.spread == 0 and not dest.review_hover, "Returning lowers the exact same copies")
		await move_mouse(center(dest))
		await button(true)
		await button(false)
		await create_timer(0.55).timeout
		check(not popup.reviewing_panel and popup.spread==popup.row_spreads[other] and popup._bookmark == other, "Touching a second copy opens its own page")
		check(popup._selection.visible and not dest.review_hover and popup.visible and not viewport.gui_is_dragging(), "Bookmark stays on the chosen copy without starting a drag or closing")
		await capture_pair("round-result-bookmark")
		await move_mouse(Vector2(45,150))
		popup.set_spread(0)
		await settle()

	var first: RuneInstance = grid.grid[0].rune
	first.set_max_activations_override(1)
	var point := popup.content.get_global_transform() * (popup.row_bounds[0].position + Vector2(22, 18))
	await move_mouse(point)
	check(popup.notebook.meta.text.contains("[url=carga]") and popup.notebook.meta.get_parsed_text().contains("30") and popup.notebook.result.get_parsed_text().contains("3 cargas"), "Mutating the live rune after the Reader finishes preserves the sheet's historical capacity and actual executions")
	first.clear_max_activations_override()
	for i in 12: await wheel(Vector2(300,180))
	await capture_pair("round-result-production-scroll")
	await move_mouse(Vector2(310,15))
	await create_timer(0.51).timeout
	popup.hide()
	check(not popup.reviewing_panel and main.grid_ui_slots.values().all(func(cell): return not cell.rune_ui or not cell.rune_ui.review_hover), "Closing review returns every rune to its socket")
	popup.queue_free()
	reader.queue_free()
	await settle()


func mana_round_regression() -> void:
	var stats := root.get_node("Stats")
	var bus := root.get_node("EventBus")
	var manager: GameManager = main.game_manager
	var paid: Array = []
	var on_economy := func(event: EconomyEvent):
		if event.source != &"starting_bonus" and event.transaction_type in [EconomyEvent.TransactionType.ROUND_BONUS, EconomyEvent.TransactionType.INTEREST]:
			paid.append(event)
	bus.economy_transaction.connect(on_economy)
	# Normal victory tests interest on 9 before the +5 bonus; rich victory tests cap.
	# Terminal paths must report only their combat delta, with no promised payout.
	for scenario in [{"balance":8,"target":1,"finish":1000,"net":7,"interest":1,"terminal":false},
		{"balance":28,"target":1,"finish":1000,"net":11,"interest":5,"terminal":false},
		{"balance":8,"target":100,"finish":1000,"net":1,"interest":0,"terminal":true},
		{"balance":8,"target":100,"finish":10,"net":1,"interest":0,"terminal":true}]:
		var grid: GridManager = main.grid_manager
		for slot in grid.grid:
			slot.remove_rune()
			slot.set_slot(SlotInstance.new())
		var data: RuneData = load("res://resources/runes/common/rune_rocha.tres").duplicate(true)
		var scoring: GameEffect = load("res://resources/effects/rune_effects/ge_s3_score_100.tres").duplicate(true)
		scoring.action.value.base = 10
		data.effects.assign([scoring])
		grid.grid[0].set_rune(RuneInstance.new(data))
		grid.grid[0].slot.apply_residue("mana_residue")
		stats.run.money = scenario.balance
		bus.begin_battle(1)
		bus.begin_panel(0)
		var reader := Reader.new()
		main.add_child(reader)
		reader.grid_manager = grid
		reader.panel_instance = PanelInstance.new(null,0)
		reader.step_delay = 0.001
		reader.start_sequence()
		await reader.sequence_finished
		check(reader.total_score==10 and stats.get_money()==scenario.balance+1,"Real Reader collects under occupied scoring rune once")
		bus.end_battle(scenario.target,reader.total_score,scenario.finish,false)
		manager.run_victory_score = scenario.finish
		manager.current_target_score = scenario.target
		manager.current_phase = GameEnums.GamePhase.BATTLE
		var paid_before := paid.size()
		var audio := root.get_node("SoundManager")
		var heard: Array[StringName] = []
		var listen := func(id: StringName): heard.append(id)
		var was_enabled: bool = audio.sfx_enabled
		audio.sfx_enabled = true
		audio.cue_played.connect(listen)
		await manager._on_battle_finished(reader.total_score)
		await settle()
		var popup: BattleResultScreen = manager._result_screen
		var report: Dictionary = stats.get_round_summary()
		check(popup.mana_label.text=="(+%d)" % scenario.net,"Real result header includes exactly the round's combat delta and eligible passive rewards")
		check(report.get("mana_round_net",-999)==scenario.net and report.get("mana_interest",-999)==scenario.interest,"Stats publishes frozen round total and correct pre-bonus interest")
		check(report.mana_net==1 and report.runes[0].residues_consumed.is_empty(),"Combat mana remains separate and passive reader collection is absent from card")
		check(not "\n".join(texts(popup.content)).contains("consumiu"),"Occupied rune card does not claim reader consumption")
		check(paid.size()==paid_before and stats.get_money()==scenario.balance+1,"Opening result does not pay passive reward early")
		if scenario.balance==8 and not scenario.terminal:
			await capture_pair("round-result-mana-r06")
		# Re-showing must retain the same projection without credit or recalculation.
		popup.show_result(popup._is_victory,10,scenario.target,popup._is_run_complete)
		check(popup.summary==report and paid.size()==paid_before,"Reopening result retains frozen total and never pays")
		var outcome: StringName = &"run_won" if popup._is_run_complete else (&"level_clear" if popup._is_victory else &"level_loss")
		check(heard.count(&"ledger_open") == 0 and heard.count(outcome) == 1, "Reporting an outcome once survives reflow without duplicate sound")
		await move_mouse(center(popup.continue_button))
		await button(true)
		await button(false)
		await settle()
		audio.cue_played.disconnect(listen)
		audio.sfx_enabled = was_enabled
		check(heard.count(&"run_close" if scenario.terminal else &"level_reset") == 1, "Continue distinguishes a completed run from a new round")
		if scenario.terminal:
			check(paid.size()==paid_before and stats.get_money()==ShopConfig.STARTING_MANA,"Defeat and final victory restart without normal victory payout")
			check(stats.get_round_summary().is_empty(),"Terminal restart clears the previous summary and reward projection")
		else:
			check(paid.size()==paid_before+2 and stats.get_money()==scenario.balance+scenario.net,"Real Continue pays interest then passive bonus exactly once")
			check(paid[-2].amount==scenario.interest and paid[-1].amount==ShopConfig.VICTORY_MANA,"Payout matches preview and retains interest-before-bonus order")
			check(stats.get_round_summary()==report,"Paid reward does not mutate or double the frozen round total")
			var reopened := BattleResultScreen.create_popup(main,true,10,scenario.target)
			await settle()
			check(reopened.mana_label.text=="(+%d)" % scenario.net and stats.get_money()==scenario.balance+scenario.net,"After Continue reopened notebook uses original total without recomputing interest")
			reopened.queue_free()
			await settle()
		var balance_after: int = stats.get_money()
		manager._on_result_continue(true)
		check(stats.get_money()==balance_after,"Repeated Continue cannot duplicate rewards or restart")
		reader.queue_free()
		await settle()
	bus.economy_transaction.disconnect(on_economy)

func modifier_ui_regression() -> void:
	var grid: GridManager = main.grid_manager
	for slot in grid.grid:
		slot.remove_rune()
		slot.set_slot(SlotInstance.new())
	var melt: RuneData = load("res://resources/runes/rare/rune_supernova.tres")
	grid.grid[0].set_rune(RuneInstance.new(melt))
	grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_igniter.tres"))
	var bus := root.get_node("EventBus")
	bus.begin_battle(3)
	bus.begin_panel(0)
	var battle := BattleContext.new(grid)
	battle.event_bus=bus
	bus.set_battle_references(battle,grid)
	battle.round_ledger.register_grid(grid,0)
	var reader := Reader.new()
	main.add_child(reader)
	reader.grid_manager=grid
	reader.battle_context=battle
	battle.score_event.connect(reader._on_score_event)
	reader._activate_rune(grid.grid[0],grid.grid[0].grid_position,0)
	bus.end_battle(500,reader.total_score,0,false)
	var report: Dictionary = root.get_node("Stats").get_round_summary()
	check(report.runes[0].points==1800 and report.runes[0].residues_produced.get("petrified",0)==1,"Official Supernova with Igniter scores 1800 and petrifies separately")
	var popup := BattleResultScreen.create_popup(main,true,1800,500)
	await settle()
	var rendered := "\n".join(texts(popup.content))
	check(rendered.contains("×3") and rendered.count("Igniter")==1 and not rendered.contains("nesta rodada"),"Rendered Igniter factor appears once without temporary fake buffs")
	var modifiers: Array = popup.flow_records.filter(func(f):return f.type=="modifier")
	check(modifiers.size()==1 and modifiers[0].parts[0].symbol=="laser" and not modifiers[0].parts.any(func(p):return p.get("badge",false)),"Rendered multiplier uses laser, times sign, source arrow and no plus badge")
	check(popup.flow_records.any(func(f):return f.kind=="petrified") and not popup.flow_records.any(func(f):return f.type=="buff"),"Petrification remains rune effect and restore adds no buff controls")
	await capture_pair("round-result-igniter-real")
	var sample := popup._gain_atom("score_multiplier",2,2,{"operation":"multiply","source_instance_id":44,"source_name":"Runa","amount":2,"count":2},55)
	check(sample.parts[1].text=="×4" and not sample.parts[0].badge,"Repeated genuine multiplier renders product x4 rather than additive +4")
	var negative := popup._gain_atom("score_bonus",-5,2,{},55)
	check(negative.parts[1].text=="-10" and not negative.parts[0].badge,"Legitimate negative buff retains signed value without positive badge")
	popup.queue_free()
	reader.queue_free()
	bus.set_battle_references(null,null)
	await settle()

func enhancer_ui_regression() -> void:
	var grid: GridManager = main.grid_manager
	for slot in grid.grid:
		slot.remove_rune()
		slot.set_slot(SlotInstance.new())
	var data: RuneData = load("res://resources/runes/common/rune_rocha.tres").duplicate()
	data.effects=[]
	var rune := RuneInstance.new(data)
	grid.grid[0].set_rune(rune)
	grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_enhancer.tres"))
	var bus := root.get_node("EventBus")
	bus.begin_battle(3)
	bus.begin_panel(0)
	var battle := BattleContext.new(grid)
	battle.event_bus=bus
	bus.set_battle_references(battle,grid)
	battle.round_ledger.register_grid(grid,0)
	var action = load("res://scripts/effects/actions/action_score.gd").new()
	action.value=ValueResolver.new()
	action.value.base=10
	action.is_permanent=true
	var effect := GameEffect.new()
	var selector := BuffTarget.new()
	selector.slot=grid.grid[0]
	effect.selector=selector
	effect.action=action
	effect.execute(EffectContext.new(rune,grid.grid[0],battle))
	var consume = load("res://scripts/effects/actions/action_consume_residue.gd").new()
	consume.is_permanent=true
	consume.score_per_consumed=ValueResolver.new()
	consume.score_per_consumed.base=50
	grid.grid[0].slot.apply_residue("mana_residue")
	battle.round_ledger.observe()
	effect.action=consume
	effect.execute(EffectContext.new(rune,grid.grid[0],battle))
	grid.grid[1].slot.apply_modifier(load("res://resources/slot_modifiers/slot_condenser.tres"))
	grid.grid[1].slot.apply_residue("mana_residue")
	battle.round_ledger.observe()
	grid.residue_processor.on_reader_visit(grid.grid[1],battle)
	bus.end_battle(0,0,0,false)
	var popup := BattleResultScreen.create_popup(main,true,0,0)
	await settle()
	var gains: Array = popup.flow_records.filter(func(f):return f.type in ["buff","own_gain"])
	check(gains.size()==2 and gains.any(func(f):return f.parts.any(func(p):return p.get("text","")=="20") and f.parts.any(func(p):return p.get("text","")=="bônus ×2")),"Actual enhanced own +20 is visibly linked to Enhancer x2")
	check(gains.any(func(f):return f.parts.any(func(p):return p.get("text","")=="50") and not f.parts.any(func(p):return p.get("text","")=="bônus ×2")),"Unenhanced +50 remains separate with no misleading amplification")
	check("\n".join(texts(popup.content)).count("Enhancer")==1 and not popup.flow_records.any(func(f):return f.type=="modifier" and f.kind=="buff_multiplier"),"No duplicate nominal Enhancer row is rendered")
	check(popup.flow_records.any(func(f):return f.type=="modifier" and f.kind=="restored_residue"),"Empty Condenser restoration renders as a slot event without a phantom rune")
	var enhancer_label := visible_report_label(popup, "Enhancer")
	check(enhancer_label != null, "Actual linked amplifier is reachable in the report")
	if enhancer_label:
		await move_mouse(center(enhancer_label))
		check(popup.notebook.header.get_parsed_text() == "Enhancer" and popup.notebook.result.get_parsed_text().contains("bônus ×2"), "Hovering the modifier within an actual amplified gain opens its recorded effect")
	await capture_pair("round-result-enhancer-linked")
	popup.queue_free()
	bus.set_battle_references(null,null)
	await settle()

func accumulator_summary_regression() -> void:
	for charges in [6,20]:
		var grid: GridManager = main.grid_manager
		for slot in grid.grid:
			slot.remove_rune()
			slot.set_slot(SlotInstance.new())
		var data: RuneData = load("res://resources/runes/uncommon/rune_gelo.tres").duplicate()
		data.base_max_activations=charges
		var ice := RuneInstance.new(data)
		grid.grid[0].set_rune(ice)
		grid.grid[1].set_rune(RuneInstance.new(load("res://resources/runes/common/rune_pressao.tres")))
		grid.grid[2].set_rune(RuneInstance.new(data))
		grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_accumulator.tres"))
		var bus := root.get_node("EventBus")
		bus.begin_battle(3)
		bus.begin_panel(0)
		var battle := BattleContext.new(grid)
		battle.event_bus=bus
		bus.set_battle_references(battle,grid)
		battle.round_ledger.register_grid(grid,0)
		var reader := Reader.new()
		main.add_child(reader)
		reader.grid_manager=grid
		reader.battle_context=battle
		battle.score_event.connect(reader._on_score_event)
		reader._activate_rune(grid.grid[0],grid.grid[0].grid_position,0)
		reader._activate_rune(grid.grid[1],grid.grid[1].grid_position,reader.total_score)
		# Each read scores its base and both prior bonuses, then Gelo
		# grows by 10 per charge left after paying for that read.
		var permanent := 0
		var applied := 0
		for remaining in range(charges - 1,-1,-1):
			applied += permanent
			permanent += 10*remaining
		var expected: int = charges*10+2*applied
		bus.end_battle(100,reader.total_score,0,false)
		var stats := root.get_node("Stats")
		var report: Dictionary = stats.get_round_summary()
		check(reader.total_score==expected and report.runes[0].points==expected,"Ice plus Pressure preserves expected total points")
		check(report.runes[0].activations==charges and report.runes[0].history.size()==charges,"Pressure drains every Ice charge and retains internal history")
		check(report.runes[1].points==0 and report.runes[2].points==0,"Triggered points belong only to the activated Ice copy")
		var popup := BattleResultScreen.create_popup(main,true,reader.total_score,100)
		await settle()
		var modifiers: Array = popup.flow_records.filter(func(f):return f.type=="modifier" and f.get("card_index",-1)==0)
		check(modifiers.size()==2,"Accumulator has just total applied bonus and final stored value, regardless of activation count")
		var applied_rows: Array = modifiers.filter(func(f):return f.kind=="score_bonus")
		var stored_rows: Array = modifiers.filter(func(f):return f.kind=="stored_score")
		check(applied_rows.size()==1 and applied_rows[0].parts.any(func(p):return p.get("text","")==popup._number(applied)+" pontos aplicados"),"Accumulator sums applied bonuses across all executions")
		check(stored_rows.size()==1 and stored_rows[0].parts.any(func(p):return p.get("text","")==popup._number(permanent)+" pontos guardados"),"Accumulator shows final storage, never sum of cumulative snapshots")
		var rendered := "\n".join(texts(popup.content))
		check(rendered.contains("Pressão") and not rendered.contains("Pressao"), "Round notes use the same accented rune title as the notebook")
		check(not rendered.contains(" > ") and not rendered.contains("nesta ativação"),"Summary omits execution score sequences and per-activation bonus rows")
		check(popup.row_spreads == [0,0,1], "The third copy starts a fresh spread even when its neighbor is absent")
		check(popup.row_bounds.size()==3 and rendered.contains(popup._number(expected)),"One card per physical rune with final score, including inactive duplicate")
		check(report==stats.get_round_summary() and popup.summary==report,"Rendering aggregates without mutating the Stats snapshot")
		if charges==6:
			var entries: Array = [
				{"id":"a","kind":"score_bonus","amount":20,"count":2},
				{"id":"a","kind":"score_bonus","amount":30,"count":3},
				{"id":"a","kind":"stored_score","amount":20,"count":2},
				{"id":"a","kind":"stored_score","amount":30,"count":3},
				{"id":"b","kind":"score_bonus","amount":7,"count":1},
				{"id":"a","kind":"score_bonus","amount":8,"detail":"other","count":1},
				{"id":"a","kind":"score_multiplier","amount":2,"count":3}]
			var before := entries.duplicate(true)
			var totals: Array = popup._aggregate_modifiers(entries)
			check(totals.size()==5 and totals[0].amount==130 and totals[0].count==1,"Grouped applications contribute amount times count to a single bonus total")
			check(totals[1].amount==30 and totals[1].count==1,"Stored balances ignore repetition counts and retain the highest balance")
			check(totals[2].amount==7 and totals[3].amount==8,"Distinct modifier sources and details remain separate")
			check(totals[4].amount==2 and totals[4].count==3,"Independent activation multipliers are not multiplied together")
			check(entries==before and popup._aggregate_modifiers([]).is_empty(),"Aggregation preserves original entries and omits absent effects")
			check(popup._aggregate_modifiers([{"id":"a","kind":"score_bonus","amount":-5,"count":2}])[0].amount==-10,"Negative bonus totals retain their sign")
			check(popup._aggregate_modifiers([{"id":"a","kind":"score_bonus","amount":5,"count":2},{"id":"a","kind":"score_bonus","amount":-10,"count":1}]).is_empty(),"Zero net bonus does not add an empty annotation")
		await capture_pair("round-result-accumulator-"+str(charges))
		popup.queue_free()
		reader.queue_free()
		bus.set_battle_references(null,null)
		await settle()
