extends RefCounted
const Page := preload("res://scripts/ui/notebook_page.gd")
const PORTRAITS := {"place0":"Queimadura","place1":"Sopro","charges":"Fluxo","buy":"Tempo"}
const draft := {
	"place0": {
		"label": "Queimadura",
		"group": "O recuo",
		"title": "Queimadura",
		"body": "Ponha Queimadura\nna casa indicada.\nEla pontua 200 e\ncria uma Anomalia.",
		"limit": 4,
		"art": "place0"
	},
	"place1": {
		"label": "Sopro",
		"group": "O recuo",
		"title": "Sopro",
		"body": "Ponha Sopro à direita.\nEle faz o leitor\nrecuar um slot.",
		"limit": 4,
		"art": "place1"
	},
	"seal": {
		"label": "O ritual",
		"group": "O recuo",
		"title": "O ritual",
		"body": "\nInicie o ritual.",
		"limit": 4,
		"art": "seal"
	},
	"read": {
		"label": "O recuo",
		"group": "O recuo",
		"title": "O recuo",
		"body": "\nAcompanhe a luz.",
		"limit": 4,
		"art": "read"
	},
	"spent": {
		"label": "Sem cargas",
		"group": "O recuo",
		"title": "Sem cargas",
		"body": "A luz recuou, mas\nQueimadura já gastou\nsua única carga.",
		"limit": 4,
		"art": "spent"
	},
	"charges": {
		"label": "Fluxo",
		"group": "O experimento",
		"title": "Fluxo",
		"body": "Fluxo dá 2 cargas\nà runa do próximo\nslot nesta rodada.",
		"limit": 4,
		"art": "charges"
	},
	"trial": {
		"label": "Sua vez",
		"group": "O experimento",
		"title": "Sua vez",
		"body": "\nAlcance 400 pontos!",
		"limit": 4,
		"art": "trial"
	},
	"hint_fluxo": {
		"label": "As cargas",
		"group": "O experimento",
		"title": "As cargas",
		"body": "Você fez {pontos} pontos.\nA meta é {meta}.\nQual runa recebeu\nas cargas de Fluxo?",
		"limit": 4,
		"art": "hint_fluxo"
	},
	"hint_sopro": {
		"label": "O caminho",
		"group": "O experimento",
		"title": "O caminho",
		"body": "Você fez {pontos} pontos.\nA meta é {meta}.\nA luz recuou à\nQueimadura?",
		"limit": 4,
		"art": "hint_sopro"
	},
	"retry": {
		"label": "Outra chance",
		"group": "O experimento",
		"title": "Outra chance",
		"body": "Você fez {pontos} pontos.\nA meta é {meta}.\nQue tal assim?",
		"limit": 4,
		"art": "retry"
	},
	"solved": {
		"label": "Duas vezes",
		"title": "Duas vezes",
		"body": "Queimadura pontuou\nduas vezes!\nVocê fez 400 pontos.",
		"art": "double",
		"group": "O experimento",
		"limit": 4
	},
	"limit": {
		"label": "Nova meta",
		"title": "Nova meta",
		"body": "Com estas três runas,\né impossível chegar\na 600 pontos. Devemos\nadquirir outra runa.",
		"art": "trial",
		"group": "A primeira compra",
		"limit": 4
	},
	"prize": {
		"label": "A vitória",
		"title": "A vitória",
		"group": "A Mana",
		"art": "prize",
		"body": "A cada vitória,\nvocê gera 5 de Mana.",
		"limit": 4
	},
	"pouch": {
		"label": "Saco de Mana",
		"group": "A Mana",
		"title": "Saco de Mana",
		"body": "Sua Mana é guardada na bolsa mágica.\nO número bordado\nmostra quanto tem.",
		"limit": 4,
		"art": "pouch"
	},
	"interest": {
		"label": "Os juros",
		"group": "A Mana",
		"title": "Os juros",
		"body": "A cada 5 de Mana,\nacende uma estrela.\nCada uma é 1 geração extra, até 5.",
		"limit": 4,
		"art": "interest"
	},
	"passage": {
		"label": "A loja",
		"group": "A primeira compra",
		"title": "A loja",
		"body": "Use Mana para\ncomprar runas.\nEntre na loja clicando no canto inferior esquerdo",
		"limit": 4,
		"art": "passage"
	},
	"shop": {
		"label": "A loja",
		"group": "A primeira compra",
		"title": "A loja",
		"body": "Eis onde buscamos!\nA loja contém diversos itens e interações.",
		"limit": 4,
		"art": "shop"
	},
	"fountain": {
		"label": "Fonte de Mana",
		"group": "A primeira compra",
		"title": "Fonte de Mana",
		"body": "As runas flutuando \nsobre a fonte de Mana podem ser adquiridas",
		"limit": 4,
		"art": "fountain"
	},
	"buy": {
		"label": "Tempo",
		"group": "A primeira compra",
		"title": "Tempo",
		"body": "Clique em Tempo para\ncomprar a runa por\n2 de Mana.",
		"limit": 4,
		"art": "buy"
	},
	"return": {
		"label": "O painel",
		"group": "A primeira compra",
		"title": "O painel",
		"body": "Tempo está no\ninventário.\nVolte ao painel.",
		"limit": 4,
		"art": "return"
	},
	"tempo": {
		"label": "Tempo",
		"title": "Tempo",
		"body": "A próxima ativação\nda runa abaixo de\nTempo não consome\ncarga.",
		"art": "tempo",
		"group": "O segundo recuo",
		"limit": 4
	},
	"try600": {
		"label": "Sua vez",
		"title": "Sua vez",
		"body": "Reorganize as runas\npara alcançar 600\npontos em uma rodada.",
		"art": "trial",
		"group": "O segundo recuo",
		"limit": 4
	},
	"left": {
		"label": "As cargas",
		"title": "As cargas",
		"body": "Você fez {pontos} pontos.\nA meta é {meta}.\nQuantas cargas ainda\nrestam em Queimadura?",
		"art": "double",
		"group": "O segundo recuo",
		"limit": 4
	},
	"again_sopro": {
		"label": "Outro recuo",
		"title": "Outro recuo",
		"body": "Você fez {pontos} pontos.\nA meta é {meta}.\nE se Sopro pudesse\nativar outra vez?",
		"art": "hint_sopro",
		"group": "O segundo recuo",
		"limit": 4
	},
	"solution": {
		"label": "Outra chance",
		"title": "Outra chance",
		"body": "Você fez {pontos} pontos.\nA meta é {meta}.\nPonha Tempo acima\nde Sopro.",
		"art": "solution",
		"group": "O segundo recuo",
		"limit": 4
	},
	"win": {
		"label": "O Cientista",
		"group": "O experimento",
		"title": "O Cientista",
		"body": "Queimadura pontuou\ntrês vezes!\nJogue uma partida!\nExplore e aprenda.",
		"limit": 4,
		"art": "win"
	},
	"exit": {
		"label": "A estante",
		"group": "O experimento",
		"title": "A estante",
		"body": "Clique no grimório\npara voltar à estante.\nVocê pode retomar\nesta lição.",
		"limit": 4,
		"art": "mountain"
	}
}

func ids() -> Array:
	return draft.keys()

func _width(value: String, px: int, font: Font = Page.BODY_FONT) -> float:
	return font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x

const EXAMPLE := {"pontos":200,"meta":400}
const RESULTS := ["hint_fluxo","hint_sopro","retry","left","again_sopro","solution"]

func rows(id: String, numbers: Dictionary = EXAMPLE) -> Array:
	if id in ["left","again_sopro","solution"] and numbers==EXAMPLE:
		numbers={"pontos":400,"meta":600}
	var px := 14
	var lines := []
	var width := 132
	var body: String = draft[id].body
	if id in RESULTS: body = body.format(numbers)
	for paragraph in body.split("\n"):
		var line := ""
		for word in paragraph.split(" ",false):
			var attempt: String = word if line.is_empty() else line+" "+word
			if line != "" and _width(attempt,px) > width:
				lines.append(line)
				line = word
			else:
				line = attempt
		lines.append(line)
	return lines

func render(id: String, guide, unlocked: bool, value: Variant) -> void:
	var item: Dictionary = draft[id]
	var lines := rows(id,value if value is Dictionary else EXAMPLE).slice(0,int(item.limit))
	guide.present(item.title,lines,item.art,unlocked,str(value))
