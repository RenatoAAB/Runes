extends RefCounted
const Page := preload("res://scripts/ui/notebook_page.gd")
const PORTRAITS := {"place0":"Aquecimento","place1":"Labareda","place2":"Lava"}
const draft := {
	"place0": {
		"label": "Aquecimento",
		"group": "Fogo",
		"title": "Aquecimento",
		"body": "Ponha Aquecimento\nna casa indicada.\nEla gera 2 de Calor\npor vizinha de Fogo.",
		"limit": 4,
		"art": "place0"
	},
	"place1": {
		"label": "Labareda",
		"group": "Fogo",
		"title": "Labareda",
		"body": "Junte Labareda.\nPor vizinha de Fogo,\nela pontua 100 e\ngera 1 de Calor.",
		"limit": 4,
		"art": "place1"
	},
	"place2": {
		"label": "Lava",
		"group": "Fogo",
		"title": "Lava",
		"body": "Ponha Lava à direita.\nEla consome todo\no Calor acumulado.",
		"limit": 4,
		"art": "place2"
	},
	"hybrid": {
		"label": "Dois elementos",
		"group": "Fogo",
		"title": "Dois elementos",
		"body": "Lava possui mais de um elemento: Fogo e\nPedra. ",
		"limit": 4,
		"art": "hybrid"
	},
	"meter": {
		"label": "O medidor",
		"group": "Primeiro ritual",
		"title": "O medidor",
		"body": "Você pode acompanhar quanto Calor há no painel.\nZera ao final da rodada.",
		"limit": 4,
		"art": "meter"
	},
	"seal": {
		"label": "O ritual",
		"group": "Primeiro ritual",
		"title": "O ritual",
		"body": "\nInicie o ritual.",
		"limit": 4,
		"art": "seal"
	},
	"heat": {
		"label": "A leitura",
		"group": "Primeiro ritual",
		"title": "A leitura",
		"body": "Labareda e\nAquecimento geram\nCalor. Lava consome\ntudo ao ser lida.",
		"limit": 4,
		"art": "heat"
	},
	"bonus": {
		"label": "Ganho da Lava",
		"group": "Primeiro ritual",
		"title": "Lava",
		"body": "Lava pontuou 50.\nCada Calor consumido\nrende mais 10 pontos\nnas próximas leituras.",
		"limit": 4,
		"art": "bonus"
	},
	"crystal": {
		"label": "Cristalizado",
		"group": "Primeiro ritual",
		"title": "Cristalizado",
		"body": "Lava cristalizou\nseu slot. Ela não pode\nmais mudar de lugar.",
		"limit": 4,
		"art": "crystal"
	},
	"trial": {
		"label": "Sua vez",
		"group": "Desafio",
		"title": "Sua vez",
		"body": "Jogue duas rodadas.\nOrganize as runas\ncomo quiser e\ninicie o ritual.",
		"limit": 4,
		"art": "meta"
	},
	"hint": {
		"label": "Dica",
		"group": "Desafio",
		"title": "Última rodada",
		"body": "Você fez {pontos} pontos.\nExperimente outra\nformação para chegar\na {meta} pontos.",
		"limit": 4,
		"art": "hint"
	},
	"final": {
		"label": "Última rodada",
		"group": "Desafio",
		"title": "Última rodada",
		"body": "Você fez {pontos} pontos.\nAgora, alcance\n{meta} pontos em\numa só rodada.",
		"limit": 4,
		"art": "meta"
	},
	"retry": {
		"label": "Outra chance",
		"group": "Desafio",
		"title": "Outra chance",
		"body": "Você fez {pontos} pontos.\nA meta era {meta}.\nPonha Labareda entre\nAquecimento e Lava.",
		"limit": 4,
		"art": "retry"
	},
	"next": {
		"label": "Cientista",
		"group": "Desafio",
		"title": "Cientista",
		"body": "Você superou a meta!\nUm novo grimório\nse revelou.",
		"limit": 4,
		"art": "next"
	},
	"exit": {
		"label": "A estante",
		"group": "Desafio",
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

const EXAMPLE := {"pontos":250,"meta":340}
const RESULTS := ["hint","final","retry"]

func rows(id: String, numbers: Dictionary = EXAMPLE) -> Array:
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
