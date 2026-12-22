extends RefCounted
## Six small boards share the real practice reader, cards and drag/drop controls.
const L := preload("res://scripts/practice/practice_lessons.gd")
const PANELS := [
	{
		"grid": {}, "bag": ["chuva"], "place": {L.A: "chuva"},
		"read": "Toque o disco. A luz percorre cada linha da esquerda para a direita.",
	},
	{
		"grid": {L.A: "queimadura", L.C: "chuva", L.E: "rocha", L.G: "brisa", L.I: "tempo"},
		"elements": true,
	},
	{
		"grid": {L.A: "labareda"}, "bag": ["queimadura"], "place": {L.B: "queimadura"},
		"move": "Arraste Queimadura para o lado de Labareda.",
		"read": "Toque o disco para ver como Labareda pontua e gera Calor ao lado de Fogo.",
	},
	{
		"grid": {L.A: "calor"}, "bag": ["incendio"], "place": {L.B: "incendio"},
		"move": "Arraste Incêndio para a direita de Aquecimento.",
		"read": "Toque o disco para ver como o Calor multiplica os pontos de Incêndio.",
	},
	{
		"grid": {}, "bag": ["borbulhar"], "place": {L.C: "borbulhar"},
		"move": "Borbulhar é de Fogo e Água. Arraste a runa até a casa marcada.",
		"read": "Toque o disco para ver a Anomalia surgir abaixo de Borbulhar.",
	},
	{
		"grid": {L.A: "fluxo", L.B: "queimadura"}, "bag": ["brisa"], "place": {L.C: "brisa"},
		"move": "Arraste Brisa para a direita de Queimadura.",
		"read": "Toque o disco e acompanhe a luz quando ela chegar a Brisa.",
	},
]

var index: int
var spec: Dictionary
var targets: PracticeTargets
var seen := {}
var finished := false
var result := ""
var _held: RuneInstance
var _elapsed := 0.0


func _init(number: int, locator: PracticeTargets) -> void:
	index = number
	spec = PANELS[index]
	targets = locator


func goal() -> String:
	if finished:
		return "" if index == PANELS.size() - 1 else "next_panel"
	if spec.has("elements"):
		return "elements"
	if index == 0 and not seen.has("chuva"):
		return "inspect"
	return "read_panel" if missing() == PracticeTargets.NONE else "place"


func missing() -> Vector2i:
	# Re-evaluate both fixed and movable runes, including a misplaced starting rune.
	for layout: Dictionary in [spec.grid, spec.get("place", {})]:
		for cell: Vector2i in layout:
			if targets.rune_at(layout[cell]) != cell:
				return cell
	return PracticeTargets.NONE


func _id(cell: Vector2i) -> String:
	return spec.grid.get(cell, spec.get("place", {}).get(cell, ""))


func _source(id: String) -> Control:
	var cell := targets.rune_at(id)
	return targets.cell_at(cell) if cell != PracticeTargets.NONE else targets.bag(id)


func inspect(tip: TooltipManager, delta: float) -> void:
	var rune := tip.inspected_rune if tip.notebook.is_visible_in_tree() else null
	if not rune or rune != _held:
		_held = rune
		_elapsed = 0
	if not rune or seen.has(rune.data.id):
		return
	_elapsed += delta
	# Crossing an icon on the way to another control is not an inspection.
	if _elapsed < 0.32:
		return
	if goal() == "inspect" and rune.data.id == "chuva":
		seen["chuva"] = true
	elif goal() == "elements" and rune.data.id in spec.grid.values():
		seen[rune.data.id] = true
		if seen.size() == spec.grid.size():
			finished = true


func _elements() -> String:
	var lines := PackedStringArray()
	for id: String in spec.grid.values():
		var data: RuneData = L.RUNES[id]
		var element := int(data.elements[0])
		var name: String = NotebookContent.ELEMENT_NAMES[element]
		var label := "%s %s · %s" % [ElementIcons.get_bbcode(element, 10), name, data.rune_name]
		if seen.has(id):
			label = "[s]" + label + "[/s]"
		lines.append(label)
	return "Passe o cursor sobre as cinco runas marcadas.\n\n" + "\n".join(lines)


func prompt() -> String:
	match goal():
		"inspect": return "Chuva é uma runa de Água. Passe o cursor sobre ela para abrir a ficha."
		"elements": return _elements()
		"place":
			var cell := missing()
			var id := _id(cell)
			if spec.grid.has(cell) or targets.rune_at(id) != PracticeTargets.NONE:
				return "Mova %s para a casa marcada." % L.RUNES[id].rune_name
			return spec.get("move", "Arraste Chuva para a casa marcada.")
		"read_panel": return spec.read
	return result if not result.is_empty() else "Uma runa pode ter mais de um elemento."


func _mark_rune(boxes: Array[Rect2], id: String) -> void:
	var source := _source(id)
	if source:
		boxes.append(targets.rect(source))


func show_marks(marks: Control) -> void:
	var boxes: Array[Rect2] = []
	var linked := false
	match goal():
		"inspect":
			_mark_rune(boxes, "chuva")
		"elements":
			for id: String in spec.grid.values():
				if not seen.has(id):
					_mark_rune(boxes, id)
		"place":
			var cell := missing()
			_mark_rune(boxes, _id(cell))
			boxes.append(targets.rect(targets.cell_at(cell)))
			linked = true
		"read_panel":
			boxes = targets.for_goal("read_panel")
		_:
			if index == 0 or index == 4:
				boxes = targets.for_finding("anomalia", PracticeTargets.NONE)
			elif not spec.has("elements"):
				boxes = [targets.rect(targets.board.score_label)] as Array[Rect2]
	marks.point_to(boxes, linked, prompt() if not spec.has("elements") else "Elementos")
