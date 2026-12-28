extends Control
## Transparent movable ink for the shelf book. The binding, hand and page
## turn belong to the parent. Hit regions stay in the 640 × 360 stage.

const Catalog := preload("res://scripts/ui/grimoire_catalog.gd")
const Page := preload("res://scripts/ui/grimoire_layout.gd")
const PLATES := preload("res://sprites/ui/grimoire_shelf/illustrations.png")
const PLATE_SIZE := Vector2(172, 84)
const LEFT := 214
const RIGHT := 426
const INK := RuneNotebookPage.INK
const WINE := RuneNotebookPage.RUBRIC
const RED := Color("9e4539")
const SAND := Color("c28263")
const FOLIOS := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII"]
const ROW_STEP := [0, 69, 69, 53, 39, 32]
const INTRO := [
	["Una runas de Pedra", "pelos lados e acumule", "pontos permanentes."],
	["Aproxime as runas de", "Fogo. A Lava consome", "o Calor acumulado e", "petrifica a própria casa."],
	["Dê cargas extras à", "Queimadura. Use Sopro", "para voltar e ler a", "mesma runa de novo."],
	["Deixe a Fênix pontuar", "antes de sacrificá-la.", "A cada renascimento,", "ela volta mais forte."],
	["Ative várias runas ao", "mesmo tempo. Quanto", "maior a corrente, mais", "pontos o Raio rende."],
	["Uma Anomalia pode", "valer Mana ou alimentar", "o Plasma. Onde você vai", "colocar a Mudança?"],
	["Deixe cargas no Gelo", "para acumular pontos", "permanentes. Quando", "vale a pena gastá-las?"],
]
const ROLES := {
	"quartzo": "Fortalece o grupo.", "ametista": "Fortalece vizinhas.",
	"rocha": "Cresce com o grupo.", "topazio": "Amplia seus bônus.",
	"calor": "Gera Calor.", "labareda": "Pontua com Fogo.", "lava": "Consome Calor.",
	"fluxo": "Dá cargas extras.", "queimadura": "Deixa Anomalia.", "sopro": "Recua o leitor.",
	"fenix": "Renasce mais forte.", "trevas": "Sacrifica a anterior.",
	"eletricidade": "Gera Calor.", "raio": "Consome Calor.", "chuva": "Deposita Mana.",
	"redemoinho": "Ativa as vizinhas.", "brisa": "Recua o leitor.",
	"borbulhar": "Mana e Anomalia.", "plasma": "Consome Anomalias.", "mudanca": "Anomalia vale Mana.",
	"gelo": "Premia a reserva.", "pressao": "Esgota as cargas.", "nuvem": "Soma Água e Ar.",
}

var _index := -1
var _spread := 0
var _hover := -1
var _cards: Array[Dictionary] = []
var _rows: Array[Rect2] = []
var _portraits: Array[TextureRect] = []
var _left := Page.new()
var _right := Page.new()
var _body := FontVariation.new()


func _ready() -> void:
	size = Vector2(640, 360)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	_body.base_font = preload("res://text/fonts/RunesEntalhe.res")
	_body.spacing_glyph = -1
	for page in [_left, _right]:
		page.size = Vector2(Page.PRINT_WIDTH, Page.PRINT_HEIGHT)
		add_child(page)
	for i in ROW_STEP.size() - 1:
		var icon := TextureRect.new()
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		icon.material = _left.portrait.material
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = Vector2.ONE * Page.PRINT_SIZE
		add_child(icon)
		_portraits.append(icon)


func _load_book(index: int) -> void:
	_index = index
	_cards.clear()
	_rows.clear()
	var runes: Array = Catalog.RUNES[index]
	var count := runes.size()
	var step: int = ROW_STEP[count]
	var center := 149 if count == 5 else 148
	for i in count:
		var pages: Array[Dictionary] = []
		var card := NotebookContent.rune(RuneInstance.new(runes[i]), pages)
		_cards.append(card)
		var y := roundi(center + (i - (count - 1) * 0.5) * step)
		_rows.append(Rect2(340, y - floori(step * 0.5), 176, step))
		_portraits[i].position = Vector2(345, y - 16)
		_portraits[i].texture = card.icon


func present(index: int, spread: int, hover: int = -1) -> void:
	if _index != index:
		_load_book(index)
	_spread = spread
	_hover = hover if spread == 0 and hover >= 0 and hover < _cards.size() else -1
	for i in _portraits.size():
		_portraits[i].visible = spread == 0 and i < _cards.size()
	var first := (spread - 1) * 2
	_left.position = Vector2(LEFT - Page.PRINT_WIDTH * 0.5, 44 if spread == 0 else 47)
	_right.position = Vector2(RIGHT - Page.PRINT_WIDTH * 0.5, 47)
	_left.present(_cards[_hover] if _hover >= 0 else (_cards[first] if first >= 0 else {}))
	_right.present(_cards[first + 1] if first >= 0 and first + 1 < _cards.size() else {})
	queue_redraw()


func hit_rune(point: Vector2) -> int:
	if _spread == 0:
		for i in _rows.size():
			if _rows[i].has_point(point):
				return i
	return -1


func _draw() -> void:
	if _index < 0:
		return
	if _spread == 0:
		if _hover < 0:
			_draw_intro()
		_draw_list()
	for page in [_left, _right]:
		if page.visible:
			_draw_tail(page)
	_folio(LEFT, _spread * 2)
	if _spread == 0 or _right.visible:
		_folio(RIGHT, _spread * 2 + 1)


func _word(value: String, x: int, y: int, px: int, color: Color, centered := true) -> int:
	var font: Font = Page.TITLE_FONT if px >= 17 else _body
	var width := roundi(font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	if centered:
		x -= roundi(width * 0.5)
	draw_string(font, Vector2(x, y + 5), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	return width


func _draw_intro() -> void:
	_word(Catalog.NAMES[_index], LEFT, 49, 22, WINE)
	var region := Rect2(Vector2(_index * PLATE_SIZE.x, 0), PLATE_SIZE)
	draw_texture_rect_region(PLATES, Rect2(Vector2(LEFT, 110) - PLATE_SIZE * 0.5, PLATE_SIZE), region)
	var lines: Array = INTRO[_index]
	var top := 172 if lines.size() == 3 else 165
	for i in lines.size():
		_word(lines[i], LEFT, top + 16 * i, 14, INK)


func _draw_list() -> void:
	var full := _cards.size() == 5
	_word("Runas iniciais", RIGHT, 44 if full else 49, 17, WINE)
	_rule(60 if full else 66, 77)
	if _cards.size() == 2:
		_rule(148, 46)
	for i in _cards.size():
		var y := int(_portraits[i].position.y) + 16
		if i == _hover:
			_jewel(340, y, 2, WINE)
		_word(_cards[i].title, 384, y - 7, 14, RED if i == _hover else WINE, false)
		_word(ROLES.get(Catalog.RUNES[_index][i].id, ""), 384, y + 8, 13, INK, false)


func _draw_tail(page: Page) -> void:
	var end := page.label.get_global_rect().end.y
	if page.result.visible:
		end = page.result.get_global_rect().end.y
	if end >= 199 or page.page_count > 1:
		return
	var x := LEFT if page == _left else RIGHT
	var y := roundi((end + 218) * 0.5)
	for side in [-1, 1]:
		draw_line(Vector2(x + 6 * side, y), Vector2(x + 22 * side, y), SAND)
		draw_line(Vector2(x + 22 * side, y), Vector2(x + 31 * side, y - 3), RED)
		draw_line(Vector2(x + 23 * side, y), Vector2(x + 30 * side, y + 2), RED)
	_jewel(x, y, 2, WINE)


func _folio(x: int, number: int) -> void:
	var width := _word(FOLIOS[number], x, 241, 13, RED)
	var delta := 9 + roundi(width * 0.5)
	for side in [-1, 1]:
		var tip: int = x + side * (delta + 24)
		draw_line(Vector2(x + side * delta, 241), Vector2(tip, 241), SAND)
		_jewel(tip, 241, 1, RED)


func _rule(y: int, half: int) -> void:
	for side in [-1, 1]:
		draw_line(Vector2(RIGHT + 8 * side, y), Vector2(RIGHT + half * side, y), SAND)
		_jewel(RIGHT + 8 * side, y, 1, RED)
	_jewel(RIGHT, y, 2, WINE)


func _jewel(x: int, y: int, radius: int, color: Color) -> void:
	for j in range(-radius, radius + 1):
		var extent := radius - absi(j)
		draw_rect(Rect2(x - extent, y + j, 2 * extent + 1, 1), color)
