extends SceneTree

var book: RuneNotebookPage
var rows: Array[Dictionary] = []
var viewport: SubViewport

func _initialize() -> void:
	call_deferred("run")

func collect(group: String, mode: String, card: Dictionary) -> void:
	book.present(card, false, [], -1)
	var row := {"grupo":group, "modo":mode, "id":card.entity_id}
	for field: String in ["header", "meta", "life", "label", "result"]:
		var label := book.get(field) as RichTextLabel
		row[field] = label.get_parsed_text() if label.visible else ""
	row.footer = book.keycap.text + " " + book.hint.text
	rows.append(row)

func rune_view(instance: RuneInstance, ctx: EffectContext = null) -> Dictionary:
	var pages := TooltipBuilder.build_rune_effect_pages(instance, ctx, ctx != null)
	return NotebookContent.rune(instance, pages, TooltipBuilder.build_rune_stats_tooltip(instance), "", ctx)

func run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(640, 360)
	root.add_child(viewport)
	book = RuneNotebookPage.new()
	viewport.add_child(book)
	var runes := RuneLibrary.get_all_runes().duplicate()
	for file in DirAccess.get_files_at("res://resources/generated_runes"):
		if file.ends_with(".tres"):
			var generated := load("res://resources/generated_runes/" + file) as RuneData
			if generated and not runes.has(generated):
				runes.append(generated)
	for data: RuneData in runes:
		var instance := RuneInstance.new(data)
		collect("Runas", "Base", rune_view(instance))
		var grid := GridManager.new()
		root.add_child(grid)
		var cell := grid.get_slot(Vector2i(2, 2))
		cell.set_rune(instance)
		var ctx := EffectContext.new(instance, cell, BattleContext.new(grid))
		ctx.can_evaluate = true
		collect("Runas", "Painel", rune_view(instance, ctx))
		if data.id == "oleo":
			cell.slot.apply_residue("mana_residue")
			cell.slot.apply_residue("mana_anomaly")
			cell.add_state("burning", 2, 7)
			collect("Runas", "Painel com marcas", rune_view(instance, ctx))
		grid.free()
	for file in DirAccess.get_files_at("res://resources/relics"):
		if file.ends_with(".tres"):
			var data: RelicData = load("res://resources/relics/" + file)
			collect("Relíquias", "Base", NotebookContent.relic(data))
	for file in DirAccess.get_files_at("res://resources/slot_modifiers"):
		if file.ends_with(".tres"):
			var data: SlotModifierData = load("res://resources/slot_modifiers/" + file)
			collect("Modificadores", "Base", NotebookContent.modifier(data))
			if data.slot_data_override and not data.is_anomalous:
				var variant := data.duplicate() as SlotModifierData
				variant.is_anomalous = true
				variant.id = "anomalous_" + data.id
				variant.display_name = "Anômalo " + data.display_name
				collect("Modificadores", "Overclock", NotebookContent.modifier(variant))
	for file in DirAccess.get_files_at("res://resources/slot_pieces"):
		if file.ends_with(".tres"):
			var data: SlotPieceData = load("res://resources/slot_pieces/" + file)
			collect("Peças", "Base", NotebookContent.piece(data))
			var variant := data.duplicate() as SlotPieceData
			variant.set_meta("can_receive_modifiers", false)
			collect("Peças", "Overclock", NotebookContent.piece(variant))
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not OS.get_user_data_dir().contains("runes-victory-tests"):
		push_error("Execute com o runner de testes e um destino para o catálogo.")
		quit(1)
		return
	var output := FileAccess.open(args[0], FileAccess.WRITE)
	if not output:
		push_error("Falha ao abrir o arquivo de catálogo.")
		quit(1)
		return
	output.store_string(JSON.stringify(rows))
	output.close()
	var failures := 0
	for row in rows:
		if row.id.is_empty() or row.header.strip_edges().is_empty() or row.label.strip_edges().is_empty():
			failures += 1
			push_error("Ficha editorial sem identidade ou regra: %s" % row)
	print("TOOLTIPS: %d checks, %d failures" % [rows.size(), failures])
	quit(1 if failures else 0)
