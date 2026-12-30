extends RefCounted
## Copy is authored per reading unit. $0, $1… are amounts from the corresponding
## GameEffect. $cN comes from its condition, $growth/$rebirth from RuneData.
## Text in braces names the illustration, not another rule.

const ENTRIES := {
	"oleo": ["Consuma todo o Calor. Multiplique a próxima pontuação pelo Calor consumido.",
		"[b]Ao ativar[/b]\nConsuma todo o Calor. O fator é igual ao Calor consumido.\n\n[b]Próxima pontuação[/b]\nA próxima runa a marcar pontos positivos usa o fator. Fatores guardados se multiplicam e expiram ao fim da rodada.",
		"{heat}Calor → {multiplier}próxima pontuação"],
	"incendio": ["Consuma todo o Calor.\n\n{score}Pontue $0{gain} × Calor por runa de {air}Ar ou {fire}Fogo nos 4 lados.",
		"[b]Nos 4 lados[/b]\nCada vizinha com Ar ou Fogo vale $0 pontos. Uma híbrida conta uma vez.\n\n[b]Calor[/b]\nMultiplique esses pontos pelo Calor consumido. O Calor é gasto mesmo sem vizinhas válidas. Sem Calor, os pontos não se multiplicam.",
		"4 lados → {score}esta runa"],
	"derretimento": [
		"{stone}Cristalize o slot.\n\n{heat}+$1 de Calor por\n\tslot cristalizado\n\tno painel.",
		"[b]Este slot[/b]\nPrimeiro, cristalize este slot. A runa fica presa nele e ainda pode ativar.\n\n[b]Painel inteiro[/b]\nDepois, gere $1 de Calor por slot cristalizado, mesmo vazio. Conte este slot uma única vez.",
		"{stone}slots cristalizados → {heat}Calor"],
	"mudanca": [
		"Nos 4 lados, cada\n{anomaly}Anomalia também\nvale como {residue}Mana.",
		"[b]Ao lado desta runa[/b]\nCada Anomalia nos quatro lados também conta como Mana enquanto Mudança estiver ali. A passiva não gasta cargas.\n\n[b]Leitura ou consumo[/b]\nO leitor recolhe a marca por 1 de mana. Ela também pode pagar um custo de Mana. Cada depósito é uma só marca.",
		"{anomaly}Anomalia nos 4 lados → {residue}Mana"],
	"ninfa": [
		"Consuma 1 {residue}Mana nos 4 lados para ganhar +$0 carga permanente.\n\nSe viva, pontue $1{gain}.",
		"[b]Ao ativar[/b]\nAbsorva a Alma solta deste slot antes dos efeitos. [b]Se viva[/b], pontue $1. Uma runa viva não pode ser vendida.\n\n[b]Mana[/b]\nO ganho permanente independe da Alma. Se o leitor recolher a Mana antes, ela rende 1 de mana.",
		"{residue}Mana → {permanent}carga\n{soul}Alma → {score}pontos"],

	"acido": ["Destrua a runa anterior para dar +$1 cargas à próxima nesta rodada.",
		"Anterior e próxima são as runas dos slots vizinhos no percurso do leitor. O ganho depende de haver uma runa para destruir."],
	"ametista": ["{score}Pontue $0{gain}.\n\nEm Formação Rochosa, dê +$1 pontos permanentes às runas nos 4 lados.",
		"Uma Formação Rochosa reúne pelo menos duas runas de Pedra ligadas pelos lados. As vizinhas que recebem pontos podem ser de qualquer elemento."],
	"areia": ["{score}Pontue $0{gain}.\n\nGanhe {permanent}+$1 pontos permanentes a cada recuo que passar por aqui.",
		"Conte cada recuo do leitor que atravessar este slot ou parar nele. O ganho vem mesmo com Areia esgotada."],
	"bolha": ["Recue à {residue}Mana anterior mais próxima.",
		"Procure para trás no percurso. Se nenhum slot anterior contiver a marca, o leitor segue sua leitura."],
	"borbulhar": ["Deposite {residue}Mana acima e dos lados, e {anomaly}Anomalia abaixo.\n\n{heat}Gere $4 de Calor.",
		"Em cada direção, deposite no primeiro slot construído, mesmo vazio. Gere Calor mesmo que falte algum desses slots."],
	"brisa": ["Recue $0 slot.\n\nSe ativar junto com outra runa, recupere a carga.",
		"O recuo segue o percurso do painel. A devolução só ocorre se a runa tiver gasto uma carga ao ativar junto com outra."],
	"cachoeira": ["Com $c0+ {earth}Pedras vizinhas, deposite {residue}Mana no resto da coluna.",
		"Conte as runas com Pedra nos quatro lados. O depósito alcança os outros slots construídos da coluna, inclusive os vazios."],
	"calor": ["{heat}Gere $0 de Calor por runa de {fire}Fogo nos 4 lados.",
		"Uma vizinha híbrida com Fogo também conta. O Calor fica no painel até um efeito consumi-lo ou a rodada terminar."],
	"caos": ["Destrua as runas nos 4 lados. Recrie-as embaralhadas, com todas as cargas.",
		"Cada runa volta em um dos mesmos slots, com seus pontos, cargas e elementos permanentes. Bônus da rodada se perdem. Uma Alma vinculada se solta no slot onde a runa morreu. Fênix renasce sozinha e só troca de lugar."],
	"chuva": ["Deposite 1 de {residue}Mana na casa abaixo.",
		"Chuva deposita Mana na primeira casa aberta abaixo dela, mesmo que esteja vazia. Quando o leitor passa por essa casa, você ganha 1 de Mana."],
	"conveccao": ["Recue $0 slots por runa de {fire}Fogo nos 4 lados.",
		"Cada vizinha com Fogo acrescenta passos ao mesmo recuo no percurso do leitor."],
	"corrente": ["Recue $0 slot por carga restante.",
		"Conte as cargas que sobram em Corrente depois de pagar esta leitura. O leitor pode voltar até o início do painel."],
	"diamante": ["{score}Pontue $0{gain}.\n\nCom {earth}Pedra nos 4 lados, ganhe +$1 pontos permanentes.\n\n{stone}Cristalize este slot.",
		"Os quatro lados precisam ter runas de Pedra. A cristalização acontece mesmo sem elas e mantém Diamante preso ao slot."],
	"djinn": ["Reapareça no próximo slot vazio.\n\n[b]Se vivo[/b], ative ali os 4 lados de graça.",
		"O próximo slot vazio segue a ordem de leitura. Quando não houver outro à frente, Djinn fica onde está e ainda ativa os lados. Cada vizinha dispara uma vez, mesmo esgotada."],
	"ebulicao": ["Por runa de {fire}Fogo vizinha, dê +$0 carga às runas vizinhas nesta rodada.",
		"Primeiro conte as vizinhas com Fogo. Cada vizinha, de qualquer elemento, recebe o bônus inteiro."],
	"eletricidade": ["{heat}Gere $0 de Calor.\n\nSe ativar junto com outra runa, recupere a carga.",
		"Gere Calor mesmo ao ativar sozinha. Recupere a carga apenas se a gastou ao ativar junto com outra runa."],
	"empatia": ["Repita o efeito da runa do slot anterior.",
		"O slot anterior segue a ordem de leitura. Empatia repete o efeito a partir do próprio slot e com os próprios pontos. Se a anterior também for Empatia, repita a runa que vem antes dela. Efeitos de runa viva não funcionam aqui."],
	"entropia": ["Consuma 1 {anomaly}Anomalia e 1 {residue}Mana nos 4 lados → {heat}+$0 de Calor.",
		"As duas marcas precisam existir ao mesmo tempo. A equivalência dada por Mudança permite pagar um dos custos com uma Anomalia. O mesmo depósito só paga um deles."],
	"erupcao": ["Destrua a runa abaixo.\n\n{score}Pontue $1{gain}.\n\nDeposite {anomaly}Anomalia acima.\n\n{heat}Gere $3 de Calor.",
		"Procure o primeiro slot construído em cada direção. Os outros efeitos ocorrem mesmo se não houver uma runa para destruir."],
	"esmeralda": ["{score}Pontue $0{gain} por runa da sua Formação Rochosa.",
		"A formação reúne pelo menos duas runas de Pedra ligadas pelos lados. Conte também Esmeralda quando fizer parte dela."],
	"estagnacao": ["A runa do próximo slot não ativa nesta rodada. Ela ganha {permanent}+$1 carga permanente.",
		"O próximo slot segue a ordem de leitura. A runa parada volta a ativar na rodada seguinte. Se o slot estiver vazio, nada acontece."],
	"estalactite": ["{score}Pontue $0{gain}.\n\nDê {permanent}+$1 pontos permanentes à runa acima.",
		"O alvo é a runa do primeiro slot construído acima, de qualquer elemento. Se ele estiver vazio, o ganho se perde."],
	"explosao": ["{score}Pontue $0{gain}.\n\n{heat}Gere $1 de Calor.\n\n{stone}Cristalize este slot.",
		"Resolva os efeitos nessa ordem. O Calor fica disponível para as próximas runas. A runa fica presa no slot e ainda pode ativar."],
	"fenix": ["{score}Pontue $0{gain}.\n\nAo morrer, preserve a {soul}Alma e renasça com +$rebirth pontos permanentes.\n\n[b]Se viva[/b], gere $1 de Calor por renascimento.",
		"A Alma acompanha a Fênix em cada renascimento. Se ela morrer sem Alma, renasce sem Alma e pode absorver uma ao ativar. Conte os renascimentos desta rodada."],
	"fluxo": ["Dê +$0 cargas à runa do próximo slot nesta rodada.",
		"O próximo slot segue o percurso do leitor. Se estiver vazio, o ganho não é transferido a uma runa mais distante."],
	"furacao": ["Ative juntas as runas nas 4 diagonais.",
		"Cada runa nas quatro diagonais que puder ativar dispara uma vez. Esses disparos pertencem ao mesmo grupo simultâneo."],
	"geada": ["Ative juntas as demais runas da coluna. Elas ganham +$0 carga se não ativarem.",
		"Quem estiver esgotada ou impedida de ativar ganha a carga nesta rodada. Runas passivas ficam de fora."],
	"gelo": ["{score}Pontue $0{gain}.\n\n{permanent}+$1 pontos permanentes por carga restante.",
		"Gelo recebe os pontos permanentes depois de pontuar. O ganho vale para as próximas pontuações de Gelo."],
	"golem": ["{score}Pontue $0{gain}.\n\n[b]Se vivo[/b], pontue também os pontos permanentes das outras runas da sua Formação Rochosa.",
		"Some os pontos permanentes de cada outra runa da formação e pontue esse total. As outras runas não perdem nada."],
	"gota": ["Runa abaixo ganha +$0 carga permanente.\nDeposite {residue}Mana aqui. Destrua-se.",
		"O bônus fica na runa do primeiro slot construído abaixo. A Mana fica no slot de Gota depois de sua destruição."],
	"gravidade": ["Destrua a runa acima para dobrar o {heat}Calor.",
		"O alvo precisa ocupar o slot que toca Gravidade por cima. Uma Fênix que renasce ainda conta como destruída. O sacrifício pode ocorrer mesmo com zero Calor."],
	"humano": ["Se vivo, sacrifique-se\ncom sua {soul}Alma para\ncriar The Machine\nneste slot.",
		"Humano absorve uma Alma solta antes de resolver a leitura. No sacrifício, essa Alma desaparece. The Machine passa a devolver o leitor ao início do painel."],
	"instabilidade": ["Sacrifique uma {soul}Alma vizinha para copiar a runa imediatamente acima no slot vazio imediatamente abaixo.",
		"A Alma precisa estar solta em um dos quatro lados e só é gasta se houver modelo e destino. A cópia herda os elementos e bônus permanentes da runa de cima e começa sem Alma."],
	"labareda": ["Por runa de {fire}Fogo nos 4 lados, {score}pontue $0{gain} e gere $1 de {heat}Calor.",
		"Uma híbrida com Fogo conta uma vez. O Calor acumulado fica disponível para outras runas."],
	"lago": ["Com $c0+ {earth}Pedras vizinhas, dê +$0 carga às vizinhas nesta rodada.",
		"As vizinhas com Pedra abrem a condição. Todas as runas nos quatro lados são alvos, inclusive as de outros elementos."],
	"lama": ["Nos 4 lados, runas de {earth}Pedra ganham +$0 carga permanente.\n\nDestrua-se.",
		"Cada Pedra vizinha guarda o próprio ganho para as próximas rodadas. A destruição acontece mesmo sem vizinhas elegíveis."],
	"lava": ["{score}Pontue $0{gain}.\n\n{stone}Cristalize este slot.\n\nConsuma todo o Calor: {permanent}+$2 pontos permanentes por Calor.",
		"A pontuação acontece antes do ganho permanente. Esse ganho aumenta as próximas pontuações de Lava."],
	"luz": ["{score}Pontue $0{gain}.\n\nGanha {permanent}+$growth pontos permanentes por runa criada enquanto estiver no painel.",
		"Luz ganha esse bônus mesmo que não tenha criado a runa."],
	"mar": ["Com $c0+ {water}Águas vizinhas, dê +$0 carga às 8 runas do entorno nesta rodada.",
		"Só as vizinhas nos quatro lados contam para a condição. As diagonais também recebem o bônus."],
	"nuvem": ["O próximo recuo dá +1 carga às runas por onde passar.",
		"Conte os slots que o leitor atravessar e aquele onde parar. O bônus vale nesta rodada. Se nenhum recuo acontecer até o fim da rodada, ele se perde."],
	"obsidiana": ["{stone}Cristalize este slot.\n\n{permanent}Ganhe +$1 pontos permanentes por slot cristalizado.\n\n{score}Pontue $2{gain}.",
		"Cristalize primeiro, conte depois e só então pontue: o ganho desta leitura já vale. Conte todos os slots cristalizados do painel, mesmo os vazios."],
	"ordem": ["Consuma todo o Calor. Ative juntas as próximas runas, uma por Calor, de graça.",
		"Conte a partir do slot seguinte, na ordem de leitura, sem voltar ao início. Pule slots vazios, passivas e runas impedidas. Runas esgotadas também disparam."],
	"plasma": ["Consuma as {anomaly}Anomalias nos 4 lados.\n\n{heat}Gere $0 de Calor por Anomalia.",
		"Uma Anomalia consumida conta uma vez, mesmo que seu slot a restaure."],
	"pleroma": ["Consuma uma {soul}Alma nos 4 lados. Deposite {residue}Mana em todos os slots construídos do painel. Destrua-se.",
		"Deposite em slots vazios ou ocupados, inclusive no próprio. Sem Alma solta ao lado, nada acontece e Pleroma permanece."],
	"poeira": ["Recue $0 slot.\n\nGanhe +$1 passo permanente de recuo.",
		"Primeiro use o recuo atual. O passo extra fica com Poeira e aumenta seus recuos seguintes."],
	"praia": ["Sua Formação Rochosa ganha +$0 carga nesta rodada, exceto Praia.",
		"Conte as runas de Pedra ligadas pelos lados, inclusive através de outras Pedras. Praia não recebe o bônus que distribui."],
	"pressao": ["Ative a runa do slot anterior até esgotar suas cargas.",
		"O slot anterior segue a ordem de leitura. A runa precisa estar presente e apta a ativar."],
	"quartzo": ["Dê +$0 pontos permanentes a toda a sua Formação Rochosa.",
		"A formação exige pelo menos duas runas de Pedra ligadas pelos lados. Cada integrante guarda seus pontos nas próximas rodadas."],
	"queimadura": ["{score}Pontue $0{gain}.\n\nDeposite {anomaly}Anomalia à esquerda.",
		"O depósito procura o primeiro slot construído à esquerda, mesmo vazio. Queimadura pontua mesmo sem esse slot."],
	"raio": ["Consuma todo o Calor\nAtive os 4 lados juntos.\n\n{score}Pontue $0{gain} por runa ativada simultaneamente\n× Calor consumido.",
		"Cada Raio conta uma vez cada outra runa que ativou direta ou indiretamente. Uma runa sem carga que não ativou não conta. Multiplique apenas os pontos deste Raio pelo Calor que ele consumiu."],
	"redemoinho": ["Ative juntas as runas nos 4 lados.",
		"Cada vizinha apta a ativar dispara uma vez. Esses disparos pertencem ao mesmo grupo simultâneo."],
	"rio": ["Com $c0+ {earth}Pedras vizinhas, dê +$0 carga ao resto da linha nesta rodada.",
		"Conte as runas com Pedra nos quatro lados. Cada outra runa da mesma linha recebe o ganho, mesmo longe de Rio."],
	"rocha": ["{score}Pontue $0{gain}.\n\n{permanent}+$1 pontos permanentes por runa da sua Formação Rochosa.",
		"A formação começa com duas runas de Pedra ligadas por um lado. Conte cada integrante uma vez, inclusive Rocha."],
	"rubi": ["{score}Pontue $0{gain}.\n\nDê {permanent}+$1 pontos permanentes às runas {stone}cristalizadas da sua Formação Rochosa.",
		"Cristalizada é a runa que ocupa um slot cristalizado. A formação reúne as Pedras ligadas pelos lados. Rubi também ganha se estiver em um desses slots."],
	"sedimentacao": ["{score}Pontue $0{gain}.\n\nAtive juntas as demais runas da sua Formação Rochosa.",
		"O grupo inclui as outras Pedras ligadas pelos lados, mesmo longe de Sedimentação. Só as que podem ativar disparam."],
	"sopro": ["Na 1ª carga, recue $0 slot. Nas seguintes, recue $later.",
		"Conte cada vez que esta cópia de Sopro ativar na rodada, inclusive de graça."],
	"supernova": ["Consuma todo o Calor.\nPontue $0{gain} × Calor consumido.\n\nCristalize o slot.\nDeposite {anomaly}Anomalia nos 4 lados.",
		"Supernova usa o fator nos próprios pontos. Resolva a pontuação antes de cristalizar e depositar as marcas."],
	"tempo": ["A runa abaixo ativa de graça na próxima vez.",
		"O efeito prepara a runa do primeiro slot construído abaixo. Ela pode ativar de graça mesmo esgotada."],
	"the_machine": ["Leitura gratuita. Devolva o leitor ao início do painel.",
		"O retorno também funciona quando as demais runas estão esgotadas. The Machine pode sustentar um loop no percurso do leitor."],
	"topazio": ["{score}Pontue $0{gain}.\n\nAo receber outro bônus permanente, ganhe {permanent}+$1 pontos permanentes.",
		"O ganho reativo fica com esta runa. Esse ganho próprio não volta a disparar a mesma reação."],
	"trevas": ["Sacrifique a runa do slot anterior → {residue}Mana nos 4 lados.",
		"O alvo da destruição segue a ordem de leitura. Os depósitos ficam ao lado de Trevas, inclusive em slots vazios."],
	"vacuo": ["Deposite uma {soul}Alma aqui. Destrua-se.",
		"A Alma permanece no slot depois da destruição, inclusive entre rodadas. Uma runa capaz de absorvê-la poderá se tornar viva ao ativar ali."],
	"vendaval": ["Com $c0+ runas de {air}Ar vizinhas, recue à runa de Ar anterior mais próxima.",
		"Procure para trás no percurso do leitor a partir do slot atual. Híbridas com Ar contam. Se não houver nenhuma antes, o leitor segue sua leitura."],
	"vento": ["Recue $0 slots.",
		"O recuo segue a ordem de leitura e pode levar o leitor até o início do painel. Cada runa visitada novamente ainda precisa poder ativar."],
	"vida": ["{heat}Gere $0 de Calor.\n\nSe viva, copie-se num slot vazio em um dos 4 lados.",
		"A cópia ocupa o primeiro slot vazio ao lado. Ela herda os bônus e elementos permanentes e começa sem Alma. Vida gera Calor mesmo se faltar espaço."],
}

# {gain} only follows a scoring amount, never the cost, a reward or a
# permanent gain.
static func text_for(data: RuneData, with_gain := false) -> PackedStringArray:
	var output := PackedStringArray()
	var entry: Array = ENTRIES.get(data.id, [])
	if entry.is_empty() or not _matches_catalog(data):
		return output
	for line: String in entry:
		if not with_gain:
			line = line.replace("{gain}", "")
		output.append(_resolve_copy(data, line))
	return output

static func _resolve_copy(data: RuneData, line: String) -> String:
	line = line.replace("$growth", number(data.growth_per_creation)).replace("$rebirth", number(data.rebirth_score))
	for index in data.effects.size():
		var effect := data.effects[index]
		if not effect:
			continue
		var amount_token := "$%d" % index
		if line.contains(amount_token):
			line = line.replace(amount_token, number(_amount(effect.action)))
		var condition_token := "$c%d" % index
		var condition := effect.condition
		if line.contains(condition_token) and condition:
			if "min_size" in condition:
				line = line.replace(condition_token, str(condition.get("min_size")))
			elif "min_count" in condition:
				line = line.replace(condition_token, str(condition.get("min_count")))
		if line.contains("$later") and effect.action is ActionMoveReader:
			line = line.replace("$later", str(effect.action.later_steps))
	return line

# Runtime duplicates can share an ID with a catalog entry and still carry
# different effects. Reuse an authored reading only for the same rule structure.
# Numeric parameters are intentionally read from the actual effect above.
static func _matches_catalog(data: RuneData) -> bool:
	var filename := "rune_" + data.id + ".tres"
	if data.resource_path.get_file() == filename and (data.resource_path.begins_with("res://resources/runes/") or data.resource_path.begins_with("res://resources/generated_runes/")):
		return true
	var reference: RuneData
	var folders := PackedStringArray(RuneLibrary.RUNE_FOLDERS)
	folders.append("res://resources/generated_runes/")
	for folder in folders:
		if ResourceLoader.exists(folder + filename):
			reference = load(folder + filename) as RuneData
			break
	if not reference or data.description_override != reference.description_override or data.effects.size() != reference.effects.size():
		return false
	if data.anomaly_aura != reference.anomaly_aura or data.free_reads != reference.free_reads or data.accepts_soul != reference.accepts_soul:
		return false
	if data.keeps_soul_on_rebirth != reference.keeps_soul_on_rebirth:
		return false
	for i in data.effects.size():
		var actual := data.effects[i]
		var original := reference.effects[i]
		if actual == original:
			continue
		if not actual or not original or actual.trigger != original.trigger or actual.requires_soul != original.requires_soul or actual.description_override != original.description_override:
			return false
		if not _same_rule_part(actual.condition, original.condition) or not _same_rule_part(actual.selector, original.selector) or not _same_rule_part(actual.action, original.action):
			return false
	return true

static func _same_rule_part(actual: Resource, original: Resource) -> bool:
	if actual == original:
		return true
	if not actual or not original or actual.get_script() != original.get_script():
		return false
	for key in ["mode", "direction", "include_diagonals", "diagonals_only", "selection_mode", "include_self", "required_elements", "basis", "payment", "residue_id", "scale", "is_permanent", "apply_mode", "simultaneous", "drain_all_activations"]:
		if key in actual and actual.get(key) != original.get(key):
			return false
	return true

static func _amount(action: EffectAction) -> float:
	if not action:
		return 0
	if "reward" in action:
		return _amount(action.get("reward"))
	for key in ["points_per_unit", "points", "amount", "heat_per_consumed", "buff_amount"]:
		if key in action:
			return float(action.get(key))
	if "value" in action:
		var value := action.get("value") as ValueResolver
		if value:
			var unit := value.base if value.per.is_empty() else value.per[0].per_value
			return unit * value.final_multiplier
	return 0

static func number(value: float) -> String:
	if not is_finite(value):
		return str(value)
	var parts := String.num(snappedf(absf(value), 0.0001), 4).split(".")
	var digits := parts[0]
	var result := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			result += "."
		result += digits[i]
	if parts.size() > 1:
		var fraction := parts[1].rstrip("0")
		if not fraction.is_empty():
			result += "," + fraction
	return ("−" if value < 0 else "") + result
