extends RefCounted
## A definition describes only the hovered component. Never resolve a second
## term inside a definition, or use an example from a different card.
const ENTRIES := {
	"carga": ["Carga", "activation", "Uma carga permite uma ativação da runa. As cargas se renovam a cada rodada.", "704304"],
	"bonus": ["Permanente", "permanent", "O ganho fica nesta runa entre rodadas. O valor em laranja é somado à base.", "bf4807"],
	"pontos": ["Pontos", "score", "Valor que a runa acrescenta à pontuação da rodada.", "11603e"],
	"alma": ["Alma", "soul", "Ao ativar, uma runa compatível absorve a Alma do slot e ganha vida.", "694180"],
	"vida": ["Viva", "soul", "Esta runa está viva e pode executar seus efeitos de vida.", "694180"],
	"mana": ["Mana", "residue", "Marca que rende 1 de mana quando o leitor a recolhe.", "004687"],
	"saldo": ["Mana", "residue", "Quantidade de mana que volta para a bolsa ao reciclar o item.", "004687"],
	"anomalia": ["Anomalia", "anomaly", "Por padrão, ler esta marca custa 1 de mana se houver saldo.", "861054"],
	"pedra": ["Pedra", "earth", "Uma runa com este símbolo conta como Pedra.", "644429"],
	"ar": ["Ar", "air", "Uma runa com este símbolo conta como Ar.", "006066"],
	"agua": ["Água", "water", "Uma runa com este símbolo conta como Água.", "004687"],
	"fogo": ["Fogo", "fire", "Uma runa com este símbolo conta como Fogo.", "a2290f"],
	"espirito": ["Espírito", "spirit", "Uma runa com este símbolo conta como Espírito.", "694180"],
	"calor": ["Calor", "heat", "Recurso que se acumula durante a leitura e pode ser consumido.", "a2290f"],
	"cristalizado": ["Cristalizado", "stone", "A runa fica presa ao slot, mas ainda pode ativar.", "61422e"],
	"mod": ["Modificador", "charger", "Altera o funcionamento de um slot e permanece nele quando a runa é trocada.", "72430a"],
	"anomalo": ["Anômalo", "anomaly", "O slot deposita uma Anomalia a cada leitura, mesmo vazio.", "861054"],
	"dano": ["Danificada", "stone", "Os slots abertos por esta peça não aceitam modificadores.", "8b3134"],
	"slot": ["Slot", "stone", "Casa do painel onde você pode colocar uma runa.", "644429"],
	"formacao": ["Formação Rochosa", "earth", "Grupo de duas ou mais runas de Pedra ligadas pelos lados.", "644429"],
	"nivel": ["Nível", "stone", "Nível da partida em que esta cópia foi usada.", "644429"],
	"vezes": ["Vezes", "multiplier", "Quantas vezes a condição desta relíquia contou no nível.", "77255d"],
	"hist": ["Pontos", "score", "Pontos que esta cópia marcou no nível.", "11603e"],
	"vizinho": ["Vizinhança", "stone", "Os quatro slots acima, abaixo, à esquerda e à direita da runa.", "006066"],
	"reciclar": ["Reciclagem", "residue", "Devolve mana à bolsa em troca do item.", "004687"],
	"runa": ["Runa", "areia", "Peça que executa seus efeitos ao ser ativada no painel.", "583088"],
	"renascer": ["Renascer", "fenix", "A runa volta ao painel depois de ser destruída.", "8b3134"],
	"gasto": ["Cargas", "activation", "Quantidade de cargas que esta cópia gastou no nível.", "704304"],
	"bolsa": ["Mana", "residue", "Recurso guardado na bolsa para pagar compras e custos.", "004687"],
	"mult": ["Multiplicador", "multiplier", "Fator pelo qual a pontuação é multiplicada.", "77255d"],
	"passiva": ["Passiva", "passive", "Efeito que atua sem gastar cargas da runa.", "126453"],
	"livre": ["Leitura grátis", "activation", "Esta leitura não gasta uma carga.", "704304"],
	"semalma": ["Sem Alma", "soul", "Esta runa ainda não está viva.", "694180"],
	"recuo": ["Recuo", "activation", "O leitor volta o número indicado de posições.", "583088"],
}

const FORMS := {
	"pedra":"pedra", "ar":"ar", "água":"agua", "fogo":"fogo", "espírito":"espirito",
	"mana":"bolsa", "anomalia":"anomalia", "anomalias":"anomalia", "calor":"calor",
	"cristalize":"cristalizado", "cristalização":"cristalizado", "cristalizados":"cristalizado", "cristalizado":"cristalizado", "cristalizada":"cristalizado", "alma":"alma", "almas":"alma",
	"viva":"vida", "vivo":"vida", "sem alma":"semalma", "modificador":"mod", "modificadores":"mod",
	"anômalo":"anomalo", "anômala":"anomalo", "danificada":"dano", "danificado":"dano",
	"carga":"carga", "cargas":"carga", "ponto":"pontos", "pontos":"pontos", "pontue":"pontos",
	"pontuação":"pontos", "permanente":"bonus", "permanentes":"bonus", "formação rochosa":"formacao",
	"slot":"slot", "slots":"slot", "runa":"runa", "runas":"runa", "renascer":"renascer",
	"vizinhas":"vizinho", "vizinhos":"vizinho", "vizinhança":"vizinho", "ao seu lado":"vizinho",
	"multiplicador":"mult", "passiva":"passiva", "leituras grátis":"livre",
	"recue":"recuo", "recuo":"recuo", "recuar":"recuo",
}
const SYMBOLS := {
	"score":"pontos", "activation":"carga", "permanent":"bonus", "stone":"cristalizado",
	"soul":"alma", "anomaly":"anomalia", "residue":"mana", "heat":"calor", "multiplier":"mult",
	"passive":"passiva", "fire":"fogo", "water":"agua", "earth":"pedra", "air":"ar", "spirit":"espirito"
}

static var _terms := RegEx.create_from_string(
	r"(*UCP)(?i)\[img[^\]]*\].*?\[/img\]|\[color=#c04a04\].*?\[/color\]|\[[^\]]*\]|\b(?:formação rochosa|sem alma|leituras grátis|ao seu lado|[\p{L}]+)\b")

static func link(term: String, value: String) -> String:
	return "[url=%s]%s[/url]" % [term, value]

## Native RichTextLabel metadata keeps the hit region on the actual shaped
## glyphs, including wrapped words, inline images and oversampled viewports.
static func annotate(value: String) -> String:
	var start := 0
	var output := ""
	for token in _terms.search_all(value):
		var word := token.get_string()
		var term: String = FORMS.get(word.to_lower(), "")
		if word.begins_with("[img"):
			var symbol := word.get_slice("[/img]", 0).get_file().get_basename().trim_suffix("-element-icon")
			term = SYMBOLS.get(symbol, "")
		elif word.begins_with("[color=#c04a04]"):
			term = "bonus"
		elif word == "Mana" and not value.substr(0, token.get_start()).strip_edges().right(1).is_valid_int():
			term = "mana"
		if term.is_empty() or word == "ar":
			continue
		output += value.substr(start, token.get_start() - start) + link(term, word)
		start = token.get_end()
	return output + value.substr(start)
