extends RefCounted
## Copy is authored per reading unit. $0, $1… are amounts from the corresponding
## GameEffect. $cN comes from its condition, $growth/$rebirth from RuneData.
## Text in braces names the illustration, not another rule.

const ENTRIES := {
	"oleo": [
		"{heat}Consuma todo o Calor.\n{multiplier}Multiplique a próxima pontuação positiva pelo Calor gasto, com mínimo [b]×1[/b].",
		"[b]Ao ativar[/b]\nConsuma todo o Calor. O fator é igual ao Calor consumido, com mínimo ×1.\n\n[b]Próxima pontuação[/b]\nA próxima runa a marcar pontos positivos usa o fator. Fatores guardados se multiplicam e expiram ao fim da rodada.",
		"{heat}Calor → {multiplier}próxima pontuação"],
	"incendio": [
		"{heat}Consuma todo o Calor.\n{score}Pontue [b]$0[/b] por runa de {air}Ar ou {fire}Fogo nos [b]8[/b] slots ao redor.\nMultiplique esses pontos pelo Calor gasto, com mínimo [b]×1[/b].",
		"[b]Runas ao redor[/b]\nCada vizinha com Ar ou Fogo vale $0 pontos, inclusive na diagonal. Uma híbrida conta uma vez.\n\n[b]Calor[/b]\nConsuma todo o Calor, mesmo sem vizinhas válidas. Multiplique os pontos de Incêndio pelo Calor gasto, com mínimo ×1.",
		"8 slots → {score}esta runa"],
	"derretimento": [
		"{stone}Petrifique este slot.\n\n{heat}Gere [b]$1[/b] de Calor\npor slot petrificado\nno painel, incluindo este.",
		"[b]Este slot[/b]\nPrimeiro, petrifique este slot. A runa fica presa nele e ainda pode ativar.\n\n[b]Painel inteiro[/b]\nDepois, gere $1 de Calor por slot petrificado, mesmo vazio. Conte este slot uma única vez.",
		"{stone}slots petrificados → {heat}Calor"],
	"mudanca": [
		"Nos [b]4[/b] lados desta runa,\ncada {anomaly}Anomalia Mânica\ntambém vale como\n{residue}Resíduo Mânico.",
		"[b]Ao lado desta runa[/b]\nCada Anomalia Mânica nos quatro lados também conta como Resíduo Mânico enquanto Mudança estiver ali. A passiva não gasta cargas.\n\n[b]Leitura ou consumo[/b]\nO leitor recolhe a marca por 1 de mana. Ela também pode pagar um custo de Resíduo Mânico. Cada depósito é uma só marca.",
		"{anomaly}Anomalia nos 4 lados → {residue}Resíduo"],
	"ninfa": [
		"Consuma {residue}1 Resíduo Mânico de um dos 4 lados para ganhar {permanent}[b]+$0[/b] ativação permanente.\n\n{score}[b]Se viva[/b], pontue [b]$1[/b].",
		"[b]Ao ativar[/b]\nAbsorva a Alma solta deste slot antes dos efeitos. [b]Se viva[/b], pontue $1 mesmo sem Resíduo. Uma runa viva não pode ser vendida.\n\n[b]Resíduo Mânico[/b]\nO ganho permanente independe da Alma. Se o leitor recolher o Resíduo antes, ele rende 1 de mana.",
		"{residue}Resíduo → {permanent}ativação\n{soul}Alma → {score}pontos"],

	"acido": ["Destrua a runa no slot anterior.\n\nSe conseguir, dê +$1 ativações à runa do próximo slot nesta rodada.",
		"Anterior e próximo seguem o percurso do leitor. O ganho depende de o primeiro efeito encontrar alvo."],
	"ametista": ["{score}Pontue $0.\n\nSe estiver em uma Formação Rochosa, dê +$1 pontos permanentes a cada runa nos 4 lados.",
		"Uma Formação Rochosa reúne pelo menos duas runas de Pedra ligadas pelos lados. As vizinhas que recebem pontos podem ser de qualquer elemento."],
	"areia": ["{score}Pontue $0.\n\n{permanent}Ganhe +$1 pontos permanentes por ativação de {air}Ar nesta rodada.",
		"Conte cada ativação registrada de uma runa com Ar. O ganho fica em Areia para pontuações futuras."],
	"bolha": ["Recue o leitor até o {residue}Resíduo Mânico anterior mais próximo.",
		"Procure para trás no percurso. Se nenhum slot anterior contiver a marca, o leitor segue sua leitura."],
	"borbulhar": ["Deposite um {residue}Resíduo Mânico acima, à direita e à esquerda.\n\nDeposite uma {anomaly}Anomalia Mânica abaixo.\n\n{heat}Gere $4 de Calor.",
		"Em cada direção, deposite no primeiro slot construído, mesmo vazio. Gere Calor mesmo que falte algum desses slots."],
	"brisa": ["Recue o leitor em $0 slot.\n\nEm uma ativação simultânea, recupere a carga gasta.",
		"O recuo segue o percurso do painel. A devolução só ocorre se esta ativação simultânea tiver gasto uma carga."],
	"cachoeira": ["Com pelo menos $c0 runas de {earth}Pedra nos 4 lados, deposite um {residue}Resíduo Mânico em cada outro slot da coluna.",
		"Conte as vizinhas pelos lados. O depósito alcança os outros slots construídos da coluna, inclusive os vazios."],
	"calor": ["{heat}Gere $0 de Calor por runa de {fire}Fogo nos 4 lados.",
		"Uma vizinha híbrida com Fogo também conta. O Calor fica no painel até um efeito consumi-lo ou a rodada terminar."],
	"caos": ["Consuma 1 {residue}Resíduo Mânico e 1 {anomaly}Anomalia Mânica nos 4 lados.\n\nSe conseguir, sorteie metade das runas do painel. Cada sorteada ganha +1 ativação nesta rodada.",
		"São necessárias duas marcas distintas. Sem as duas, ambas ficam no painel. Arredonde a quantidade de runas sorteadas para cima. Caos participa do sorteio."],
	"chuva": ["Deposite um {residue}Resíduo Mânico no slot abaixo.",
		"Procure o primeiro slot construído abaixo, inclusive se estiver vazio. O leitor recolhe o Resíduo por 1 de mana."],
	"conveccao": ["Recue o leitor em $0 slots por runa de {fire}Fogo nos 4 lados.",
		"Cada vizinha com Fogo acrescenta passos ao mesmo recuo no percurso do leitor."],
	"corrente": ["Depois de pagar esta ativação, recue o leitor em $0 slot por carga restante nesta runa.",
		"O recuo usa as cargas que restam em Corrente. O leitor pode voltar até o início do painel."],
	"diamante": ["{score}Pontue $0.\n\nNo centro de uma Formação Rochosa, ganhe +$1 pontos permanentes.\n\n{stone}Petrifique este slot.",
		"O centro exige uma runa de Pedra em cada um dos quatro lados. A petrificação acontece mesmo fora do centro e mantém Diamante preso ao slot."],
	"djinn": ["Reapareça em um slot vazio aleatório sem gastar carga.\n\n[b]Se vivo[/b], consuma 1 {residue}Resíduo Mânico ao seu lado para ativar as vizinhas sem gastar cargas.",
		"Djinn procura o Resíduo nos quatro lados do slot em que ficou. Se não se moveu, procure ao redor do slot original. Cada vizinha elegível ativa uma vez, mesmo esgotada."],
	"ebulicao": ["Para cada runa de {fire}Fogo nos 4 lados, dê +$0 ativação a cada runa nesses lados nesta rodada.",
		"Primeiro conte as vizinhas com Fogo. Cada vizinha, de qualquer elemento, recebe o bônus inteiro."],
	"eletricidade": ["{heat}Gere $0 de Calor.\n\nEm uma ativação simultânea, recupere a carga gasta.",
		"O Calor também é gerado em uma ativação comum. A devolução de carga exige uma ativação simultânea que tenha gasto carga."],
	"empatia": ["{residue}Consuma 1 Resíduo Mânico em um dos 4 lados.\n\nSe conseguir, repita os efeitos de leitura da última runa que ativou.",
		"Empatia usa seu próprio slot ao repetir os efeitos. Se for a primeira runa a ativar, gasta o Resíduo sem copiar efeito. Ao copiar outra Empatia, gaste mais 1 Resíduo para repetir os efeitos da runa que a antecedeu."],
	"entropia": ["Consuma 1 {anomaly}Anomalia Mânica e 1 {residue}Resíduo Mânico nos 4 lados para gerar $0 de Calor.",
		"As duas marcas precisam existir ao mesmo tempo. A equivalência dada por Mudança permite pagar um dos custos com uma Anomalia. O mesmo depósito só paga um deles."],
	"erupcao": ["Destrua a runa abaixo.\n\nDeposite uma {anomaly}Anomalia Mânica no slot acima.\n\n{score}Pontue $2.",
		"Procure o primeiro slot construído em cada direção. Depósito e pontos ainda ocorrem se não houver uma runa para destruir."],
	"esmeralda": ["{score}Pontue $0 por runa da sua Formação Rochosa.",
		"A formação reúne pelo menos duas runas de Pedra ligadas pelos lados. Conte também Esmeralda quando fizer parte dela."],
	"estagnacao": ["A partir da $c0ª ativação desta runa na rodada\n\nDê +$0 pontos permanentes a cada runa de {earth}Pedra no painel.\nDê +$1 ativação nesta rodada a cada runa de {water}Água no painel.",
		"Conte as ativações desta cópia de Estagnação. Uma runa com Pedra e Água recebe os dois ganhos."],
	"estalactite": ["{score}Pontue $0.\n\nNa borda de uma Formação Rochosa, ganhe +$1 pontos permanentes.",
		"A borda inclui os cantos. Estalactite precisa pertencer à formação e ter menos de quatro vizinhas de Pedra nos lados."],
	"explosao": ["{score}Pontue $0.\n\n{heat}Gere $1 de Calor.\n\n{stone}Petrifique este slot.",
		"Resolva os efeitos nessa ordem. O Calor fica disponível para as próximas runas. A petrificação prende a runa no slot e permite novas ativações."],
	"fenix": ["{score}Pontue $0. Ao ser destruída, renasça com +$rebirth pontos permanentes e conserve a {soul}Alma vinculada.\n\n[b]Se viva[/b], gere $1 de Calor por renascimento desta Fênix na rodada.",
		"A Alma acompanha a Fênix em cada renascimento. Se ela morrer sem Alma, renasce sem Alma e pode absorver uma ao ativar. A contagem de renascimentos recomeça a cada rodada."],
	"fluxo": ["Dê +$0 ativações à runa do próximo slot nesta rodada.",
		"O próximo slot segue o percurso do leitor. Se estiver vazio, o ganho não é transferido a uma runa mais distante."],
	"furacao": ["Com pelo menos $c0 runas de {air}Ar nos 4 lados, ative juntas as runas dos 8 slots ao redor.",
		"Conte só as quatro vizinhas ortogonais para abrir a condição. O disparo alcança também as diagonais e cada alvo precisa poder ativar."],
	"geada": ["Ative juntas as outras runas aptas da coluna. Cada runa esgotada ganha +$0 ativação nesta rodada em vez de ativar agora.",
		"A runa esgotada pode usar a nova carga mais tarde."],
	"gelo": ["{score}Pontue $0.\n\n{permanent}Após pagar a ativação, ganhe +$1 pontos permanentes por carga restante.",
		"Gelo recebe os pontos permanentes depois de pontuar. O ganho vale para as próximas pontuações de Gelo."],
	"golem": ["{score}Pontue $0.\n\n[b]Se vivo[/b] e em uma Formação Rochosa, consuma as {anomaly}Anomalias Mânicas nos 4 lados. Por marca consumida, dê +$1 pontos permanentes a cada runa da formação.",
		"Golem pontua mesmo sem Alma. Se estiver vivo mas fora de uma Formação Rochosa, não consome as Anomalias. Cada integrante da formação, inclusive Golem, recebe o ganho inteiro."],
	"gota": ["Dê +$0 ativação permanente à runa abaixo.\n\nDeposite um {residue}Resíduo Mânico neste slot e destrua Gota.",
		"O bônus fica na runa do primeiro slot construído abaixo. O Resíduo fica no slot de Gota depois de sua destruição."],
	"gravidade": ["Destrua a runa imediatamente acima.\n\nSe conseguir, dobre o {heat}Calor acumulado.",
		"O alvo precisa ocupar o slot que toca Gravidade por cima. Uma Fênix que renasce ainda conta como destruída. O sacrifício pode ocorrer mesmo com zero Calor."],
	"humano": ["[b]Se vivo[/b], sacrifique Humano e a {soul}Alma vinculada para criar The Machine neste slot.",
		"Humano absorve uma Alma solta antes de resolver a leitura. No sacrifício, essa Alma desaparece. The Machine passa a devolver o leitor ao início do painel."],
	"instabilidade": ["Mate uma {soul}Alma solta nos 4 lados para copiar a runa imediatamente acima no slot vazio imediatamente abaixo.",
		"A Alma só é gasta se houver modelo e destino. A cópia herda os elementos e bônus permanentes da runa de cima e começa sem Alma."],
	"labareda": ["{heat}Consuma todo o Calor.\n\n{score}Pontue $0 por runa de Fogo nos 4 lados. Multiplique esses pontos pelo Calor gasto, com mínimo ×1.",
		"O multiplicador pertence a Labareda. Uma vizinha híbrida com Fogo vale uma vez. Mesmo sem Fogo ao lado, todo o Calor é consumido."],
	"lago": ["Com pelo menos $c0 runas de {earth}Pedra nos 4 lados, dê +$0 ativação a cada runa nesses lados nesta rodada.",
		"As vizinhas com Pedra abrem a condição. Todas as runas nos quatro lados são alvos, inclusive as de outros elementos."],
	"lama": ["Dê +$0 ativação permanente às runas de {earth}Pedra nos 4 lados.\n\nDestrua Lama.",
		"Cada Pedra vizinha guarda o próprio ganho para as próximas rodadas. A destruição acontece mesmo sem vizinhas elegíveis."],
	"lava": ["{stone}Petrifique este slot.\n\n{score}Pontue $1.\n\n{heat}Consuma todo o Calor e ganhe +$2 pontos permanentes por Calor gasto.",
		"A primeira pontuação acontece antes do ganho permanente. Esse ganho aumenta as próximas pontuações de Lava."],
	"luz": ["{score}Pontue $0 mais seus bônus.\n\nEnquanto Luz estiver no painel, cada runa criada dá +$growth pontos permanentes a Luz.",
		"Luz recebe esse bônus mesmo fora de sua própria ativação."],
	"mar": ["Com pelo menos $c0 runas de {earth}Pedra nos 4 lados, dê +$0 ativação a cada runa nos 8 slots ao redor nesta rodada.",
		"As diagonais recebem o bônus. Só as vizinhas nos quatro lados contam para a condição."],
	"nuvem": ["{score}Pontue $0 por ativação de {water}Água e $extra por ativação de {air}Ar nesta rodada.",
		"As contagens de Água e de Ar são separadas. Uma ativação que reúna os dois elementos contribui para ambas."],
	"obsidiana": ["{stone}Petrifique este slot.\n\n{permanent}Ganhe +$1 pontos permanentes por slot petrificado no painel, incluindo este.",
		"Petrifique primeiro e conte depois. Um slot petrificado vazio também conta, e o próprio slot só entra uma vez."],
	"ordem": ["{heat}Consuma todo o Calor. Por Calor gasto, ative outra runa na ordem de leitura. Elas ativam juntas, sem gastar carga.",
		"Percorra o painel a partir do início. Pule a própria Ordem, slots vazios, passivas e runas impedidas. Runas esgotadas podem disparar. Cada alvo ativa uma vez, mesmo quando sobra Calor."],
	"plasma": ["Consuma todas as {anomaly}Anomalias Mânicas nos 4 lados. Gere $0 de Calor por Anomalia consumida.\n\n{stone}Petrifique este slot.",
		"Uma Anomalia consumida conta uma vez, mesmo que seu slot a restaure. A petrificação ocorre também quando não há Anomalias ao lado."],
	"pleroma": ["Mate uma {soul}Alma solta nos 4 lados. Se conseguir, deposite {residue}Resíduo Mânico em todos os slots construídos e destrua Pleroma.",
		"Deposite em todos os slots construídos, vazios ou ocupados, inclusive no próprio slot. Sem Alma solta ao lado, Pleroma permanece."],
	"poeira": ["Recue o leitor em $0 slot.\n\nGanhe +$1 passo permanente de recuo.",
		"Primeiro use o recuo atual. O passo extra fica com Poeira e aumenta seus recuos seguintes."],
	"praia": ["Dê +$0 ativação a cada outra runa da sua Formação Rochosa nesta rodada.",
		"Conte as runas de Pedra ligadas pelos lados, inclusive através de outras Pedras. Praia não recebe o bônus que distribui."],
	"pressao": ["Ative a runa do slot anterior até ela gastar todas as ativações restantes.",
		"O slot anterior segue a ordem de leitura. A runa precisa estar presente e apta a ativar."],
	"quartzo": ["Dê +$0 pontos permanentes a cada runa da sua Formação Rochosa, incluindo Quartzo.",
		"A formação exige pelo menos duas runas de Pedra ligadas pelos lados. Cada integrante guarda seus pontos nas próximas rodadas."],
	"queimadura": ["{score}Pontue $0.\n\nDeposite uma {anomaly}Anomalia Mânica no slot à esquerda.",
		"O depósito procura o primeiro slot construído à esquerda, mesmo vazio. Queimadura pontua mesmo sem esse slot."],
	"raio": ["{heat}Consuma todo o Calor. Ative juntas as runas nos 4 lados.\n\n{score}Pontue $0 por runa ativada assim. Multiplique os pontos de Raio pelo Calor gasto, com mínimo ×1.",
		"Conte as vizinhas que realmente ativaram. Os pontos das próprias vizinhas são resolvidos por elas. Raio usa o Calor na sua pontuação após os disparos."],
	"redemoinho": ["Ative juntas as runas nos 4 lados.",
		"Cada vizinha apta a ativar dispara uma vez. Esses disparos pertencem ao mesmo grupo simultâneo."],
	"rio": ["Com pelo menos $c0 runas de {earth}Pedra nos 4 lados, dê +$0 ativação às outras runas da linha nesta rodada.",
		"Conte as vizinhas com Pedra nos quatro lados. Cada outra runa da mesma linha é elegível para o ganho, mesmo longe de Rio."],
	"rocha": ["{score}Pontue $0.\n\n{permanent}Ganhe +$1 pontos permanentes por runa da sua Formação Rochosa.",
		"A formação começa com duas runas de Pedra ligadas por um lado. Conte cada integrante uma vez, inclusive Rocha."],
	"rubi": ["{score}Pontue $0.\n\nCom pelo menos $c1 runas na sua Formação Rochosa, ganhe +$1 pontos permanentes.",
		"As Pedras precisam estar ligadas pelos lados. Rubi conta para o tamanho da própria formação."],
	"sedimentacao": ["{score}Pontue $0.\n\nAtive juntas as outras runas da sua Formação Rochosa.",
		"O grupo inclui as outras Pedras ligadas pelos lados, mesmo longe de Sedimentação. Só as que podem ativar disparam."],
	"sopro": ["Recue o leitor em $0 slot.\n\nA partir da $c1ª ativação desta runa na rodada, recue mais $1 slots.",
		"Os dois recuos se somam no mesmo percurso. A condição conta as ativações anteriores desta cópia de Sopro."],
	"supernova": ["{heat}Consuma todo o Calor. {score}Pontue $0 e multiplique esses pontos pelo Calor gasto, com mínimo ×1.\n\n{stone}Petrifique este slot.\n\nDeposite uma {anomaly}Anomalia Mânica em cada um dos 4 lados.",
		"Supernova usa o fator nos próprios pontos. Resolva a pontuação antes de petrificar e depositar as marcas."],
	"tempo": ["A próxima ativação da runa abaixo preserva sua carga.",
		"O efeito prepara a runa do primeiro slot construído abaixo. Ela pode usar essa ativação gratuita mesmo esgotada."],
	"the_machine": ["A cada leitura, devolva o leitor ao início do painel sem gastar carga.",
		"O retorno também funciona quando as demais runas estão esgotadas. The Machine pode sustentar um loop no percurso do leitor."],
	"topazio": ["{score}Pontue $0.\n\nAo receber outro bônus permanente, ganhe +$1 pontos permanentes.",
		"O ganho reativo fica com esta runa. Esse ganho próprio não volta a disparar a mesma reação."],
	"trevas": ["Destrua a runa do slot anterior.\n\nSe conseguir, deposite um {residue}Resíduo Mânico em cada um dos 4 lados.",
		"O alvo da destruição segue a ordem de leitura. Os depósitos ficam ao lado de Trevas, inclusive em slots vazios."],
	"vacuo": ["Deposite uma {soul}Alma neste slot. Destrua Nascimento.",
		"A Alma permanece no slot depois da destruição, inclusive entre rodadas. Uma runa capaz de absorvê-la poderá se tornar viva ao ativar ali."],
	"vendaval": ["Com pelo menos $c0 runas de {air}Ar nos 4 lados, recue o leitor em $0 slots.",
		"A condição conta cada vizinha com Ar uma vez, inclusive híbridas. O leitor recua no próprio percurso."],
	"vento": ["Recue o leitor em $0 slots.",
		"O recuo segue a ordem de leitura e pode levar o leitor até o início do painel. Cada runa visitada novamente ainda precisa poder ativar."],
	"vida": ["{heat}Gere $0 de Calor.\n\n[b]Se viva[/b], crie uma cópia de Vida em um slot vazio nos 4 lados.",
		"A cópia ocupa o primeiro slot vazio ao lado. Ela herda os bônus e elementos permanentes e começa sem Alma. Vida gera Calor mesmo se faltar espaço."]
}

## These cards combine several effects in one paragraph for the compact view.
## The focused variants follow the index of each GameEffect in RuneData.
const FOCUSED_RULES := {
	"borbulhar": [
		"Deposite um {residue}Resíduo Mânico no slot acima.",
		"Deposite um {residue}Resíduo Mânico no slot à direita.",
		"Deposite um {residue}Resíduo Mânico no slot à esquerda.",
		"Deposite uma {anomaly}Anomalia Mânica no slot abaixo.",
		"{heat}Gere $4 de Calor."],
	"estagnacao": [
		"A partir da $c0ª ativação desta runa na rodada, dê +$0 pontos permanentes às runas de {earth}Pedra do painel.",
		"A partir da $c1ª ativação desta runa na rodada, dê +$1 ativação às runas de {water}Água do painel nesta rodada."],
	"gota": [
		"Dê +$0 ativação permanente à runa abaixo.",
		"Deposite um {residue}Resíduo Mânico neste slot.",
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
