extends RefCounted
const Page := preload("res://scripts/ui/notebook_page.gd")
const PORTRAITS := {"quartzo":"Quartzo","place1":"Ametista","place2":"Rocha","place3":"Topázio"}
const draft := {
	"panel": {
		"label": "Painel rúnico",
		"group": "Primeiros passos",
		"title": "Painel rúnico",
		"body": "Aqui você organiza\nsuas runas. Passe o\ncursor no espaço central.",
		"art": "panel",
		"limit": 4
	},
	"wheel": {
		"label": "Virar a página",
		"group": "Primeiros passos",
		"title": "",
		"body": "Rolar para baixo, avança.\nPara cima, volta.",
		"art": "wheel",
		"limit": 2
	},
	"quartzo": {
		"label": "Conheça o Quartzo",
		"group": "Primeiros passos",
		"title": "Uma runa",
		"body": "Runas são pedras\nmágicas. Passe o\ncursor no Quartzo,\nno inventário à direita.",
		"art": "quartzo",
		"limit": 4
	},
	"name": {
		"label": "Nome",
		"group": "Ficha do Quartzo",
		"title": "",
		"body": "O título mostra\no nome da runa.",
		"art": "entry",
		"limit": 2
	},
	"element": {
		"label": "Elemento",
		"group": "Ficha do Quartzo",
		"title": "",
		"body": "O elemento do\nQuartzo é Pedra.",
		"art": "entry",
		"limit": 2
	},
	"elements": {
		"label": "Cinco elementos",
		"group": "Ficha do Quartzo",
		"title": "Elementos",
		"body": "Há cinco elementos",
		"art": "elements",
		"limit": 3
	},
	"charge": {
		"label": "Cargas",
		"group": "Ficha do Quartzo",
		"title": "",
		"body": "O raio indica as cargas disponíveis.\nAo ativar, a runa gasta 1.",
		"art": "entry",
		"limit": 3
	},
	"effect": {
		"label": "Efeito",
		"group": "Ficha do Quartzo",
		"title": "",
		"body": "Aqui você vê o efeito\nde cada ativação.",
		"art": "entry",
		"limit": 2
	},
	"place0": {
		"label": "Quartzo",
		"group": "Formação rochosa",
		"title": "Quartzo",
		"body": "Segure o botão\nesquerdo e arraste\no Quartzo até a\ncasa marcada.",
		"art": "place0",
		"limit": 4
	},
	"place1": {
		"label": "Ametista",
		"group": "Formação rochosa",
		"title": "Ametista",
		"body": "Arraste a Ametista\npara a direita do\nQuartzo.",
		"art": "place1",
		"limit": 4
	},
	"place2": {
		"label": "Rocha",
		"group": "Formação rochosa",
		"title": "Rocha",
		"body": "Pedras lado a lado formam uma\nFormação Rochosa.\nJunte Rocha ao painel.",
		"art": "place2",
		"limit": 4
	},
	"place3": {
		"label": "Topázio",
		"group": "Formação rochosa",
		"title": "Topázio",
		"body": "Junte o Topázio.\nNa diagonal, as pedras\nnão se conectam à formação rochosa",
		"art": "place3",
		"limit": 4
	},
	"meta": {
		"label": "Meta da rodada",
		"group": "Primeiro ritual",
		"title": "A meta",
		"body": "O cristal à esquerda\nmostra quantos pontos\nvocê precisa alcançar\nnesta rodada.",
		"art": "meta",
		"limit": 4
	},
	"seal": {
		"label": "Selo",
		"group": "Primeiro ritual",
		"title": "O ritual",
		"body": "\nClique no selo para\niniciar o ritual.",
		"art": "seal",
		"limit": 4
	},
	"path": {
		"label": "Leitura",
		"group": "Primeiro ritual",
		"title": "A leitura",
		"body": "A luz ativa as runas\nda esquerda para a\ndireita. Veja o placar\nno alto do painel.",
		"art": "path",
		"limit": 4
	},
	"rocha": {
		"label": "Bônus da Rocha",
		"group": "Primeiro ritual",
		"title": "A Rocha",
		"body": "Você superou a meta!\nPasse o cursor sobre\na Rocha para ver\no bônus ganho.",
		"art": "rocha",
		"limit": 4
	},
	"restore": {
		"label": "Bônus permanentes",
		"group": "Próximas rodadas",
		"title": "Nova rodada",
		"body": "As cargas voltam.\nBônus permanentes\nse acumulam até\no fim da partida.",
		"art": "restore",
		"limit": 4
	},
	"again": {
		"label": "Segundo ritual",
		"group": "Próximas rodadas",
		"title": "Novo ritual",
		"body": "\nA meta aumentou.\nInicie outro ritual.",
		"art": "seal",
		"limit": 4
	},
	"growth": {
		"label": "Nova leitura",
		"group": "Próximas rodadas",
		"title": "A Rocha",
		"body": "A Rocha guardou\no bônus da rodada\nanterior. Veja como\nela pontua agora.",
		"art": "growth",
		"limit": 4
	},
	"trial": {
		"label": "Rodada livre",
		"group": "Próximas rodadas",
		"title": "Sua vez",
		"body": "Até onde suas pedras\nconseguem chegar?\nExperimente uma\nnova formação.",
		"art": "trial",
		"limit": 4
	},
	"loss": {
		"label": "Abaixo da meta",
		"group": "Encerramento",
		"title": "Lapidário",
		"body": "Você dominou a Terra.\nAté a pedra mais\nresistente encontra\nseu limite.",
		"art": "mountain",
		"limit": 4
	},
	"next": {
		"label": "Desbloqueio",
		"group": "Encerramento",
		"title": "Magmático",
		"body": "Um novo grimório\nse revelou.",
		"art": "next",
		"limit": 4
	},
	"exit": {
		"label": "Voltar à estante",
		"group": "Encerramento",
		"title": "A estante",
		"body": "Clique no grimório\npara voltar à estante.\nVocê pode retomar\nesta lição.",
		"art": "mountain",
		"limit": 4
	}
}

func ids() -> Array:
	return draft.keys()

func _width(value: String, px: int, font: Font = Page.BODY_FONT) -> float:
	return font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x

func size_for(id: String) -> int:
	if id == "wheel": return 12
	if draft[id].art == "entry": return 13
	return 14

func rows(id: String) -> Array:
	var px := size_for(id)
	var lines := []
	var width := 108 if id == "wheel" else 132
	for paragraph in draft[id].body.split("\n"):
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

func render(id: String, guide, page, runes: Dictionary, unlocked: bool, remaining: int) -> void:
	page.reset_lesson()
	page.hide()
	guide.wheel_lines = rows("wheel").slice(0,2)
	if id == "wheel": id = "panel"
	if id == "bonus":
		guide.present("",[],"entry",unlocked)
		page.present(NotebookContent.rune(runes.rocha,[]))
		return
	var item: Dictionary = draft[id]
	var lines := rows(id).slice(0,int(item.limit))
	guide.present(item.title,lines,item.art,unlocked)
	if item.art == "entry":
		page.teach(runes.quartzo,id,lines,size_for(id))
	elif id in ["path","restore"]:
		guide.set_charge(remaining,id=="restore")
