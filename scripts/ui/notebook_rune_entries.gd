extends RefCounted
## Copy is authored per reading unit. $0, $1… are amounts from the corresponding
## GameEffect. $cN comes from its condition, $growth/$rebirth from RuneData.
## Text in braces names the illustration, not another rule.

const ENTRIES := {
	"oleo": [
		"Consuma todo o Calor\nPróxima pontuação\npositiva\n× Calor consumido.",
		"[b]Ao ativar[/b]\nConsuma todo o Calor. O fator é igual ao Calor consumido.\n\n[b]Próxima pontuação[/b]\nA próxima runa a marcar pontos positivos usa o fator. Fatores guardados se multiplicam e expiram ao fim da rodada.",
		"{heat}Calor → {multiplier}próxima pontuação"],
	"incendio": [
		"Consuma todo o Calor\n{score}Pontue $0 por\n\tvizinha de {air}Ar ou\n\t{fire}Fogo, inclusive\n\tna diagonal,\n× Calor consumido.",
		"[b]Runas ao redor[/b]\nPontue $0 por vizinha com Ar ou Fogo, inclusive na diagonal. Uma híbrida conta uma vez.\n\n[b]Calor[/b]\nConsuma todo o Calor, mesmo sem vizinhas válidas. Multiplique os pontos de Incêndio pelo Calor consumido.",
		"8 slots → {score}esta runa"],
	"derretimento": [
		"{stone}Petrifique o slot.\n\n{heat}+$1 de Calor por\n\tslot petrificado\n\tno painel.",
		"[b]Este slot[/b]\nPrimeiro, petrifique este slot. A runa fica presa nele e ainda pode ativar.\n\n[b]Painel inteiro[/b]\nDepois, gere $1 de Calor por slot petrificado, mesmo vazio. Conte este slot uma única vez.",
		"{stone}slots petrificados → {heat}Calor"],
	"mudanca": [
		"Nos 4 lados, cada\n{anomaly}Anomalia também\nvale como {residue}Mana.",
		"[b]Ao lado desta runa[/b]\nCada Anomalia nos quatro lados também conta como Mana enquanto Mudança estiver ali. A passiva não gasta cargas.\n\n[b]Leitura ou consumo[/b]\nO leitor recolhe a marca por 1 de mana. Ela também pode pagar um custo de Mana. Cada depósito é uma só marca.",
		"{anomaly}Anomalia nos 4 lados → {residue}Mana"],
	"ninfa": [
		"Consuma 1 {residue}Mana\nnos 4 lados para\nganhar +$0 carga\npermanente.\n\nSe viva,\n{score}pontue $1.",
		"[b]Ao ativar[/b]\nAbsorva a Alma solta deste slot antes dos efeitos. [b]Se viva[/b], pontue $1. Uma runa viva não pode ser vendida.\n\n[b]Mana[/b]\nO ganho permanente independe da Alma. Se o leitor recolher a Mana antes, ela rende 1 de mana.",
		"{residue}Mana → {permanent}carga\n{soul}Alma → {score}pontos"],

	"acido": ["Destrua a runa do slot anterior para dar +$1 cargas à runa do próximo slot nesta rodada.",
		"Anterior e próximo seguem o percurso do leitor. O ganho depende de o primeiro efeito encontrar alvo."],
	"ametista": ["{score}Pontue $0.\n\nEm Formação Rochosa, dê +$1 pontos permanentes às runas nos 4 lados.",
		"Uma Formação Rochosa reúne pelo menos duas runas de Pedra ligadas pelos lados. As vizinhas que recebem pontos podem ser de qualquer elemento."],
	"areia": ["{score}Pontue $0.\n\n{permanent}+$1 pontos permanentes por carga de {air}Ar nesta rodada.",
		"Conte cada vez que uma runa de Ar ativar na rodada. O ganho fica em Areia para pontuações futuras."],
	"bolha": ["Recue à {residue}Mana anterior mais próxima.",
		"Procure para trás no percurso. Se nenhum slot anterior contiver a marca, o leitor segue sua leitura."],
	"borbulhar": ["Deposite {residue}Mana acima, à esquerda e à direita. Deposite {anomaly}Anomalia abaixo.\n{heat}Gere $4 de Calor.",
		"Em cada direção, deposite no primeiro slot construído, mesmo vazio. Gere Calor mesmo que falte algum desses slots."],
	"brisa": ["Recue $0 slot.\n\nSe ativar junto com outra runa, recupere a carga.",
		"O recuo segue o percurso do painel. A devolução só ocorre se a runa tiver gasto uma carga ao ativar junto com outra."],
	"cachoeira": ["Com $c0+ runas de {earth}Pedra nos 4 lados, deposite {residue}Mana no restante da coluna.",
		"Conte as vizinhas pelos lados. O depósito alcança os outros slots construídos da coluna, inclusive os vazios."],
	"calor": ["{heat}Gere $0 de Calor por runa de {fire}Fogo nos 4 lados.",
		"Uma vizinha híbrida com Fogo também conta. O Calor fica no painel até um efeito consumi-lo ou a rodada terminar."],
	"caos": ["Consuma 1 {residue}Mana e 1 {anomaly}Anomalia nos 4 lados para dar +1 carga nesta rodada à metade aleatória das runas.",
		"São necessárias duas marcas distintas. Sem as duas, ambas ficam no painel. Arredonde a quantidade de runas sorteadas para cima. Caos participa do sorteio."],
	"chuva": ["Deposite 1 de {residue}Mana na casa abaixo.",
		"Chuva deposita Mana na primeira casa aberta abaixo dela, mesmo que esteja vazia. Quando o leitor passa por essa casa, você ganha 1 de Mana."],
	"conveccao": ["Recue $0 slots por runa de {fire}Fogo nos 4 lados.",
		"Cada vizinha com Fogo acrescenta passos ao mesmo recuo no percurso do leitor."],
	"corrente": ["Recue $0 slot por carga restante após pagar.",
		"O recuo usa as cargas que restam em Corrente. O leitor pode voltar até o início do painel."],
	"diamante": ["{score}Pontue $0.\n\nCentro da Formação Rochosa → +$1 pontos permanentes.\n\n{stone}Petrifique este slot.",
		"O centro exige uma runa de Pedra em cada um dos quatro lados. A petrificação acontece mesmo fora do centro e mantém Diamante preso ao slot."],
	"djinn": ["Reapareça sem gastar carga num slot vazio aleatório.\n\n[b]Se vivo[/b], consuma 1 {residue}Mana ao seu lado para ativar os 4 lados gratuitamente.",
		"Djinn procura a Mana nos quatro lados do slot em que ficou. Se não se moveu, procure ao redor do slot original. Cada vizinha elegível ativa uma vez, mesmo esgotada."],
	"ebulicao": ["Por runa de {fire}Fogo nos 4 lados, dê +$0 carga a cada vizinha desses lados nesta rodada.",
		"Primeiro conte as vizinhas com Fogo. Cada vizinha, de qualquer elemento, recebe o bônus inteiro."],
	"eletricidade": ["{heat}Gere $0 de Calor.\n\nSe ativar junto com outra runa, recupere a carga.",
		"Gere Calor mesmo ao ativar sozinha. Recupere a carga apenas se a gastou ao ativar junto com outra runa."],
	"empatia": ["Consuma 1 {residue}Mana nos 4 lados. Se conseguir, repita os efeitos de leitura da última runa ativada.",
		"Empatia usa seu próprio slot ao repetir os efeitos. Se for a primeira runa a ativar, gasta a Mana sem copiar efeito. Ao copiar outra Empatia, gaste mais 1 Mana para repetir os efeitos da runa que a antecedeu."],
	"entropia": ["Consuma 1 {anomaly}Anomalia e 1 {residue}Mana nos 4 lados → {heat}+$0 de Calor.",
		"As duas marcas precisam existir ao mesmo tempo. A equivalência dada por Mudança permite pagar um dos custos com uma Anomalia. O mesmo depósito só paga um deles."],
	"erupcao": ["Destrua a runa abaixo.\n\nDeposite {anomaly}Anomalia acima.\n\n{score}Pontue $2.",
		"Procure o primeiro slot construído em cada direção. Depósito e pontos ainda ocorrem se não houver uma runa para destruir."],
	"esmeralda": ["{score}Pontue $0 por runa da sua Formação Rochosa.",
		"A formação reúne pelo menos duas runas de Pedra ligadas pelos lados. Conte também Esmeralda quando fizer parte dela."],
	"estagnacao": ["Da $c0ª carga em\ndiante nesta rodada,\ncada runa de\n{earth}Pedra\t+$0 pontos\n\tpermanentes\n{water}Água\t+$1 carga\n\tnesta rodada",
		"Conte cada vez que esta cópia de Estagnação ativar na rodada, inclusive de graça. Uma runa com Pedra e Água recebe os dois ganhos."],
	"estalactite": ["{score}Pontue $0.\n\nNa borda da Formação Rochosa, ganhe +$1 pontos permanentes.",
		"A borda inclui os cantos. Estalactite precisa pertencer à formação e ter menos de quatro vizinhas de Pedra nos lados."],
	"explosao": ["{score}Pontue $0.\n\n{heat}Gere $1 de Calor.\n\n{stone}Petrifique este slot.",
		"Resolva os efeitos nessa ordem. O Calor fica disponível para as próximas runas. A runa fica presa no slot e ainda pode ativar."],
	"fenix": ["{score}Pontue $0. Ao morrer, preserve a {soul}Alma e renasça com +$rebirth pontos permanentes.\n\n[b]Se viva[/b], gere $1 de Calor por renascimento próprio nesta rodada.",
		"A Alma acompanha a Fênix em cada renascimento. Se ela morrer sem Alma, renasce sem Alma e pode absorver uma ao ativar. A contagem de renascimentos recomeça a cada rodada."],
	"fluxo": ["Dê +$0 cargas à runa do próximo slot nesta rodada.",
		"O próximo slot segue o percurso do leitor. Se estiver vazio, o ganho não é transferido a uma runa mais distante."],
	"furacao": ["Com $c0+ runas de {air}Ar nos 4 lados, ative juntas as runas dos 8 slots ao redor.",
		"Conte só as quatro vizinhas ortogonais para abrir a condição. O disparo alcança também as diagonais e cada alvo precisa poder ativar."],
	"geada": ["Na coluna, ative juntas as demais runas aptas. Esgotadas ganham +$0 carga nesta rodada.",
		"A runa esgotada pode usar a nova carga mais tarde."],
	"gelo": ["{score}Pontue $0.\n\n{permanent}Ganhe +$1 pontos permanentes por carga restante.",
		"Gelo recebe os pontos permanentes depois de pontuar. O ganho vale para as próximas pontuações de Gelo."],
	"golem": ["{score}Pontue $0.\n\n[b]Se vivo[/b] e em Formação Rochosa, consuma as {anomaly}Anomalias nos 4 lados. Cada uma dá +$1 pontos permanentes a toda a formação.",
		"Golem pontua mesmo sem Alma. Se estiver vivo mas fora de uma Formação Rochosa, não consome as Anomalias. Cada integrante da formação, inclusive Golem, recebe o ganho inteiro."],
	"gota": ["Runa abaixo ganha +$0 carga permanente.\nDeposite {residue}Mana aqui. Destrua-se.",
		"O bônus fica na runa do primeiro slot construído abaixo. A Mana fica no slot de Gota depois de sua destruição."],
	"gravidade": ["Destrua a runa imediatamente acima para dobrar o {heat}Calor.",
		"O alvo precisa ocupar o slot que toca Gravidade por cima. Uma Fênix que renasce ainda conta como destruída. O sacrifício pode ocorrer mesmo com zero Calor."],
	"humano": ["Se vivo, sacrifique-se\ncom sua {soul}Alma para\ncriar The Machine\nneste slot.",
		"Humano absorve uma Alma solta antes de resolver a leitura. No sacrifício, essa Alma desaparece. The Machine passa a devolver o leitor ao início do painel."],
	"instabilidade": ["Sacrifique uma {soul}Alma solta nos 4 lados para copiar a runa imediatamente acima no slot vazio imediatamente abaixo.",
		"A Alma só é gasta se houver modelo e destino. A cópia herda os elementos e bônus permanentes da runa de cima e começa sem Alma."],
	"labareda": ["{score}Pontue $0 e gere $1 de {heat}Calor por runa de {fire}Fogo nos 4 lados.",
		"Cada vizinha de Fogo nos quatro lados vale $0 pontos e gera $1 de Calor. Uma híbrida com Fogo conta uma vez. O Calor acumulado fica disponível."],
	"lago": ["Com $c0+ runas de {earth}Pedra nos 4 lados, dê +$0 carga a cada vizinha desses lados nesta rodada.",
		"As vizinhas com Pedra abrem a condição. Todas as runas nos quatro lados são alvos, inclusive as de outros elementos."],
	"lama": ["Nos 4 lados, runas de {earth}Pedra ganham +$0 carga permanente.\n\nDestrua-se.",
		"Cada Pedra vizinha guarda o próprio ganho para as próximas rodadas. A destruição acontece mesmo sem vizinhas elegíveis."],
	"lava": ["{stone}Petrifique este slot.\n\n{score}Pontue $1.\n\nConsuma todo o Calor\nGanhe +$2 pontos permanentes por Calor consumido.",
		"A primeira pontuação acontece antes do ganho permanente. Esse ganho aumenta as próximas pontuações de Lava."],
	"luz": ["{score}Pontue $0 mais seus bônus.\n\nEnquanto Luz estiver no painel, ela ganha +$growth pontos permanentes por runa criada.",
		"Luz ganha esse bônus mesmo que não tenha criado a runa."],
	"mar": ["Com $c0+ runas de {earth}Pedra nos 4 lados, dê +$0 carga às runas dos 8 slots ao redor nesta rodada.",
		"As diagonais recebem o bônus. Só as vizinhas nos quatro lados contam para a condição."],
	"nuvem": ["{score}Pontue $0 por carga de {water}Água e $extra por carga de {air}Ar nesta rodada.",
		"As contagens de Água e de Ar são separadas. Uma runa que combine os dois elementos conta para ambos ao ativar."],
	"obsidiana": ["{stone}Petrifique este slot.\n\n{permanent}Ganhe +$1 pontos permanentes por slot petrificado.",
		"Petrifique primeiro e conte depois. Um slot petrificado vazio também conta, e o próprio slot só entra uma vez."],
	"ordem": ["Consuma todo o Calor\nEscolha outras runas desde o início, uma por Calor consumido. Ative-as juntas sem gastar carga.",
		"Percorra o painel a partir do início. Pule a própria Ordem, slots vazios, passivas e runas impedidas. Runas esgotadas podem disparar. Cada alvo ativa uma vez, mesmo quando sobra Calor."],
	"plasma": ["Consuma todas as {anomaly}Anomalias nos 4 lados. Gere $0 de Calor por marca consumida.\n\n{stone}Petrifique este slot.",
		"Uma Anomalia consumida conta uma vez, mesmo que seu slot a restaure. A petrificação ocorre também quando não há Anomalias ao lado."],
	"pleroma": ["Sacrifique uma {soul}Alma solta nos 4 lados para depositar {residue}Mana em cada slot construído e destruir-se.",
		"Deposite em todos os slots construídos, vazios ou ocupados, inclusive no próprio slot. Sem Alma solta ao lado, Pleroma permanece."],
	"poeira": ["Recue $0 slot.\n\nGanhe +$1 passo permanente de recuo.",
		"Primeiro use o recuo atual. O passo extra fica com Poeira e aumenta seus recuos seguintes."],
	"praia": ["Sua Formação Rochosa ganha +$0 carga nesta rodada, exceto Praia.",
		"Conte as runas de Pedra ligadas pelos lados, inclusive através de outras Pedras. Praia não recebe o bônus que distribui."],
	"pressao": ["Ative a runa do slot anterior até esgotar suas cargas.",
		"O slot anterior segue a ordem de leitura. A runa precisa estar presente e apta a ativar."],
	"quartzo": ["Dê +$0 pontos permanentes a toda a sua Formação Rochosa.",
		"A formação exige pelo menos duas runas de Pedra ligadas pelos lados. Cada integrante guarda seus pontos nas próximas rodadas."],
	"queimadura": ["{score}Pontue $0.\n\nDeposite {anomaly}Anomalia à esquerda.",
		"O depósito procura o primeiro slot construído à esquerda, mesmo vazio. Queimadura pontua mesmo sem esse slot."],
	"raio": ["Consuma todo o Calor\nAtive os 4 lados juntos.\n\n{score}Pontue $0 por runa ativada simultaneamente\n× Calor consumido.",
		"Cada Raio conta uma vez cada outra runa que ativou direta ou indiretamente. Uma runa sem carga que não ativou não conta. Multiplique apenas os pontos deste Raio pelo Calor que ele consumiu."],
	"redemoinho": ["Ative juntas as runas nos 4 lados.",
		"Cada vizinha apta a ativar dispara uma vez. Esses disparos pertencem ao mesmo grupo simultâneo."],
	"rio": ["Com $c0+ runas de {earth}Pedra nos 4 lados, dê +$0 carga às demais runas da linha nesta rodada.",
		"Conte as vizinhas com Pedra nos quatro lados. Cada outra runa da mesma linha é elegível para o ganho, mesmo longe de Rio."],
	"rocha": ["{score}Pontue $0.\n\n{permanent}+$1 pontos permanentes por runa da sua Formação Rochosa.",
		"A formação começa com duas runas de Pedra ligadas por um lado. Conte cada integrante uma vez, inclusive Rocha."],
	"rubi": ["{score}Pontue $0.\n\nCom $c1+ runas na sua Formação Rochosa, ganhe +$1 pontos permanentes.",
		"As Pedras precisam estar ligadas pelos lados. Rubi conta para o tamanho da própria formação."],
	"sedimentacao": ["{score}Pontue $0.\n\nAtive juntas as demais runas da sua Formação Rochosa.",
		"O grupo inclui as outras Pedras ligadas pelos lados, mesmo longe de Sedimentação. Só as que podem ativar disparam."],
	"sopro": ["Recue $0 slot.\n\nDa $c1ª carga em\ndiante nesta rodada,\nrecue mais $1 slots.",
		"Os dois recuos se somam no mesmo percurso. Conte cada vez que esta cópia de Sopro ativar na rodada, inclusive de graça."],
	"supernova": ["Consuma todo o Calor\n{score}Pontue $0\n× Calor consumido.\n\n{stone}Petrifique o slot.\n\n{anomaly}Deposite Anomalia\n\tnos 4 lados.",
		"Supernova usa o fator nos próprios pontos. Resolva a pontuação antes de petrificar e depositar as marcas."],
	"tempo": ["A runa abaixo ativa de graça na próxima vez.",
		"O efeito prepara a runa do primeiro slot construído abaixo. Ela pode ativar de graça mesmo esgotada."],
	"the_machine": ["Leitura gratuita. Devolva o leitor ao início do painel.",
		"O retorno também funciona quando as demais runas estão esgotadas. The Machine pode sustentar um loop no percurso do leitor."],
	"topazio": ["{score}Pontue $0.\n\nCada outro bônus permanente recebido rende +$1 pontos permanentes.",
		"O ganho reativo fica com esta runa. Esse ganho próprio não volta a disparar a mesma reação."],
	"trevas": ["Sacrifique a runa do slot anterior → {residue}Mana nos 4 lados.",
		"O alvo da destruição segue a ordem de leitura. Os depósitos ficam ao lado de Trevas, inclusive em slots vazios."],
	"vacuo": ["Deposite uma {soul}Alma aqui. Destrua Nascimento.",
		"A Alma permanece no slot depois da destruição, inclusive entre rodadas. Uma runa capaz de absorvê-la poderá se tornar viva ao ativar ali."],
	"vendaval": ["Com $c0+ runas de {air}Ar nos 4 lados, recue $0 slots.",
		"A condição conta cada vizinha com Ar uma vez, inclusive híbridas. O leitor recua no próprio percurso."],
	"vento": ["Recue $0 slots.",
		"O recuo segue a ordem de leitura e pode levar o leitor até o início do painel. Cada runa visitada novamente ainda precisa poder ativar."],
	"vida": ["{heat}Gere $0 de Calor.\n\nSe viva, copie-se\nnum slot vazio em\num dos 4 lados.",
		"A cópia ocupa o primeiro slot vazio ao lado. Ela herda os bônus e elementos permanentes e começa sem Alma. Vida gera Calor mesmo se faltar espaço."]
}

## These cards combine several effects in one paragraph for the compact view.
## The focused variants follow the index of each GameEffect in RuneData.
const FOCUSED_RULES := {
	"labareda": [
		"{score}Pontue $0 por runa de {fire}Fogo nos 4 lados.",
		"Gere $1 de {heat}Calor por runa de {fire}Fogo nos 4 lados."],
	"borbulhar": [
		"Deposite {residue}Mana no slot acima.",
		"Deposite {residue}Mana no slot à direita.",
		"Deposite {residue}Mana no slot à esquerda.",
		"Deposite uma {anomaly}Anomalia no slot abaixo.",
		"{heat}Gere $4 de Calor."],
	"estagnacao": [
		"A partir da $c0ª carga desta runa na rodada, dê +$0 pontos permanentes às runas de {earth}Pedra do painel.",
		"A partir da $c1ª carga desta runa na rodada, dê +$1 carga às runas de {water}Água do painel nesta rodada."],
	"gota": [
		"Dê +$0 carga permanente à runa abaixo.",
		"Deposite {residue}Mana neste slot.",
		"Destrua Gota."]
}

static func text_for(data: RuneData) -> PackedStringArray:
	var output := PackedStringArray()
	var entry: Array = ENTRIES.get(data.id, [])
	if entry.is_empty() or not _matches_catalog(data):
		return output
	for line: String in entry:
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
			if "min_previous_activations" in condition:
				line = line.replace(condition_token, str(int(condition.get("min_previous_activations")) + 1))
			elif "min_size" in condition:
				line = line.replace(condition_token, str(condition.get("min_size")))
			elif "min_count" in condition:
				line = line.replace(condition_token, str(condition.get("min_count")))
		if line.contains("$extra") and effect.action and "value" in effect.action:
			var value := effect.action.get("value") as ValueResolver
			if value and value.per.size() > 1:
				line = line.replace("$extra", number(value.per[1].per_value * value.final_multiplier))
	if data.id == "luz":
		line = line.replace("Pontue 0 mais seus bônus.", "Pontue seus bônus.")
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
	for key in ["mode", "direction", "include_diagonals", "include_self", "required_elements", "basis", "payment", "residue_id", "scale", "is_permanent", "apply_mode", "simultaneous", "drain_all_activations"]:
		if key in actual and actual.get(key) != original.get(key):
			return false
	return true

## The caller provides the resolved compact text and keeps live preview data.
static func focused_rule(data: RuneData, compact: String, index: int) -> String:
	if index == -1 and not data.description_override.is_empty():
		return compact
	if index < 0 or index >= data.effects.size():
		return ""
	var focused: Array = FOCUSED_RULES.get(data.id, [])
	if not focused.is_empty():
		if focused.size() != data.effects.size():
			return ""
		return _resolve_copy(data, focused[index])
	if data.effects.size() == 1:
		return compact
	var units := compact.split("\n\n", false)
	if units.size() == data.effects.size():
		return units[index]
	return ""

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
