extends RefCounted
## A row describes a player outcome. Its gestures are recognized directly on the board.
const A := Vector2i(0, 0)
const B := Vector2i(1, 0)
const C := Vector2i(2, 0)
const D := Vector2i(0, 1)
const E := Vector2i(1, 1)
const F := Vector2i(2, 1)
const G := Vector2i(0, 2)
const H := Vector2i(1, 2)
const I := Vector2i(2, 2)

const RUNES := {
	"tempo": preload("res://resources/runes/common/rune_tempo.tres"),
	"chuva": preload("res://resources/runes/common/rune_chuva.tres"),
	"borbulhar": preload("res://resources/runes/uncommon/rune_borbulhar.tres"),
	"calor": preload("res://resources/runes/uncommon/rune_calor.tres"),
	"queimadura": preload("res://resources/runes/common/rune_queimadura.tres"),
	"fluxo": preload("res://resources/runes/common/rune_fluxo.tres"),
	"brisa": preload("res://resources/runes/uncommon/rune_brisa.tres"),
	"eletricidade": preload("res://resources/runes/rare/rune_eletricidade.tres"),
	"incendio": preload("res://resources/runes/uncommon/rune_incendio.tres"),
	"labareda": preload("res://resources/runes/common/rune_labareda.tres"),
	"redemoinho": preload("res://resources/runes/common/rune_redemoinho.tres"),
	"rocha": preload("res://resources/runes/common/rune_rocha.tres"),
	"explosao": preload("res://resources/runes/common/rune_explosao.tres"),
	"vacuo": preload("res://resources/runes/uncommon/rune_vacuo.tres"),
	"vida": preload("res://resources/runes/epic/rune_vida.tres"),
	"mudanca": preload("res://resources/runes/uncommon/rune_mudanca.tres"),
}

const ALL := [
	{
		"title": "Runas e elementos", "icon": "score", "mana": 3,
		"intro": true, "steps": [],
	},
	{
		"title": "A fonte de Mana", "shelf_title": "Loja", "icon": "residue",
		"rule": "A fonte troca runas por Mana. Ofereça 1 de Mana a um pedestal para atrair runas do seu elemento.",
		"shop": true, "bag": ["chuva"],
		"steps": [["Venda Chuva na fonte", ["sell"]], ["Compre uma runa", ["pedestal", "buy_rune"]]],
	},
	{
		"title": "A fornalha", "shelf_title": "Fornalha", "icon": "heat",
		"rule": "O Igniter triplica os pontos da runa de Fogo na casa gravada. A expansão abre uma casa nova.",
		"shop": true, "grid": {A: "queimadura"}, "piece": true,
		"steps": [["Compre o Igniter", ["buy_mod"]], ["Teste o Igniter", ["expand", "install_mod", "fire_mod"]], ["Use o overclock", ["overclock"]]],
	},
	{
		"title": "O altar de fogo", "shelf_title": "Altar", "icon": "multiplier",
		"rule": "Cada ativação de Fogo fortalece O Inferno. A relíquia multiplica os pontos após a última runa.",
		"shop": true, "grid": {A: "queimadura"},
		"steps": [["Equipe O Inferno", ["buy_relic", "equip"]], ["Teste a relíquia", ["multiply"]]],
	},
	{
		"title": "Prática livre", "icon": "score", "mana": 80,
		"rule": "Experimente combinações no seu ritmo.",
		"grid": {A: "redemoinho", Vector2i.RIGHT: "rocha", Vector2i(2, 0): "rocha", D: "eletricidade"},
		"bag": ["vacuo", "vida", "explosao", "mudanca", "chuva", "brisa"],
		"steps": [],
	},
]

const TIPS := {
	"sell": "Arraste Chuva da bolsa e solte na água da fonte.",
	"pedestal": "Clique no pedestal de Fogo ou escolha outro elemento. O pedestal neutro mantém as chances atuais.",
	"buy_rune": "Escolha uma das três runas sobre a fonte. Passe o cursor para conferir o preço.",
	"buy_mod": "Compre o Igniter na prateleira de cima. A peça de expansão já está na bolsa.",
	"expand": "Arraste a peça de expansão da bolsa até a casa fechada indicada.",
	"install_mod": "Solte o Igniter na casa de Queimadura. Se já instalou o Igniter, leve Queimadura até ele.",
	"fire_mod": "Acione o disco para ver quantos pontos Queimadura marca sobre o Igniter.",
	"overclock": "Acenda a fornalha por 1 de Mana. O overclock revela duas ofertas.",
	"buy_relic": "Compre O Inferno no altar. Os cristais acima servem para reservar a oferta.",
	"equip": "No painel, arraste O Inferno da bolsa para um dos três suportes abaixo das runas.",
	"multiply": "Acione o disco. Depois da última runa, acompanhe O Inferno e o placar.",
}
