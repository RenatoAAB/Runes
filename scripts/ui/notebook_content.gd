class_name NotebookContent
extends RefCounted
## Read-only view of a card. Measurements and conditions come from the same
## instances used by gameplay. A store/inventory card has no board prediction.

const RuneEntries = preload("res://scripts/ui/notebook_rune_entries.gd")
const PAPER_ICONS := "res://sprites/ui/notebook/icons/"
const ICONS := ["activation", "anomaly", "heat", "multiplier", "passive", "permanent", "residue", "score", "soul", "stone"]
const ELEMENT_TOKENS := ["fire", "water", "earth", "air", "spirit"]
const ELEMENT_NAMES := ["Fogo", "Água", "Pedra", "Ar", "Espírito"]
const LIFE_INK := "#694180"
static var _color_tags := RegEx.create_from_string("(?i)\\[/?(?:color(?:=[^\\]]+)?|mana_residue_fx|mana_anomaly_fx)\\]")
static var _living_word := RegEx.create_from_string("(?i)\\bse viv[ao]\\b")
static var _living_bold := RegEx.create_from_string("(?i)\\[b\\](se viv[ao])\\[/b\\]")
const ACCENTS := {
	"Acido":"Ácido", "Conveccao":"Convecção", "Ebulicao":"Ebulição", "Erupcao":"Erupção",
	"Estagnacao":"Estagnação", "Furacao":"Furacão", "Pressao":"Pressão", "Sedimentacao":"Sedimentação", "Topazio":"Topázio"
}

# A cell's resource ID identifies the behavior even when an offer is an
# anomalous duplicate, or its slot effects are constructed by SlotEffectFactory.
const MODIFIERS := {
	"slot_accumulator": [
		"{score}Some o bônus guardado aos pontos da runa deste slot.\n\n{permanent}Guarde o maior bônus permanente de pontos da runa.",
		"[b]Ao ativar[/b]\nAplique o bônus guardado à runa que ativar neste slot.\n\n[b]Após a leitura[/b]\nSe o bônus permanente de pontos da runa superar o valor guardado, o slot guarda o novo valor.",
		"{permanent}maior bônus → slot → {score}runa"],
	"slot_catalyzer": [
		"Dispare todas as ativações restantes da runa deste slot em uma leitura. Gaste metade das cargas, arredondando para cima.",
		"Conte as cargas da runa no início da leitura. Com três restantes, ela ativa até três vezes e paga duas cargas.",
		"{activation}cargas → ativações em série"],
	"slot_charger": [
		"No início da rodada, dê +1 ativação à runa deste slot.",
		"A runa precisa estar no slot quando a rodada começa. O bônus dura essa rodada.",
		"slot → {activation}+1 ativação"],
	"slot_condenser": [
		"Reponha o {residue}Resíduo Mânico ou a {anomaly}Anomalia Mânica deste slot logo após sua leitura ou consumo.",
		"A marca ainda produz seu efeito de leitura ou paga o custo da runa. Reponha no mesmo slot a marca física que foi gasta.",
		"marca consumida → mesmo slot"],
	"slot_conector": [
		"Após a leitura da runa deste slot, ative as runas nos outros conectores.",
		"Cada outra runa que puder ativar dispara uma vez. Esses disparos não iniciam outra sequência de conectores.",
		"este conector → outros conectores"],
	"slot_dispenser": [
		"Se este slot estiver vazio ao fim da rodada, crie nele uma runa aleatória.",
		"O sorteio usa o catálogo de runas. Um slot ocupado mantém a runa que já está nele.",
		"slot vazio → runa criada"],
	"slot_enhancer": [
		"Dobre os bônus de pontos, de ativações e de recuo que os efeitos concedem à runa neste slot.",
		"O ganho adicional acompanha a duração do bônus original. Um bônus permanente de +10 pontos concedido por um efeito de pontuação passa a +20.",
		"bônus recebido → {multiplier}×2"],
	"slot_igniter": [
		"Se a runa deste slot tiver {fire}Fogo, triplique os pontos dela nesta ativação.",
		"Híbridas com Fogo também recebem ×3.",
		"{fire}runa de Fogo → {multiplier}×3"],
	"slot_pressurizer": [
		"Uma runa de {air}Ar neste slot ativa duas vezes por leitura e só gasta uma carga.",
		"A repetição também vale para híbridas com Ar. Ela preserva a carga que seria gasta na segunda execução.",
		"{air}runa de Ar → 2 ativações"],
	"slot_purifier": [
		"Quando o leitor recolher uma {anomaly}Anomalia Mânica deste slot ocupado, triplique os pontos da runa nessa leitura.",
		"Com uma runa, o Purifier recolhe a Anomalia antes da ativação, evita o gasto de mana e aplica ×3. Em um slot vazio, você perde 2 de mana se tiver pelo menos 2.",
		"{anomaly}Anomalia → {multiplier}×3"],
	"slot_refractor": [
		"Dispense as condições dos efeitos neste slot. Alvos, custos e Alma continuam obrigatórios quando exigidos.",
		"Uma runa pode ativar o efeito mesmo com vizinhas de outro elemento ou fora da Formação Rochosa.",
		"condição dispensada → efeito"],
	"slot_resonator": [
		"Em uma ativação simultânea, triplique os pontos da runa deste slot.",
		"A runa precisa participar do grupo que ativa junto.",
		"{activation}disparo simultâneo → {multiplier}×3"],
	"slot_stabilizer": [
		"Se a runa deste slot pertencer a uma Formação Rochosa, dobre os pontos dela nesta ativação.",
		"Uma Formação Rochosa reúne pelo menos duas runas de Pedra ligadas pelos lados.",
		"Formação Rochosa → {multiplier}×2"],
	"slot_transmuter": [
		"A runa deste slot ganha permanentemente um elemento da última runa ativada que ela ainda não tenha.",
		"Sorteie entre os elementos novos disponíveis na runa anterior. O elemento escolhido acompanha a runa mesmo depois de ela sair do slot.",
		"runa anterior → elemento permanente"]
}

# Indexed by calculator property instead of display name. Factory duplicates
# and alternate parameter values retain the equation their calculator executes.
const RELIC_UNITS := {
	"per_activation_multiplier": ["ativação restante nas runas do painel", "Some as ativações que ainda restam em todas as runas deste painel.", "Duas ativações restantes"],
	"per_formation_multiplier": ["Formação Rochosa no painel", "Conte cada conjunto de pelo menos duas runas de Pedra ligadas pelos lados.", "Duas Formações Rochosas"],
	"per_condition_multiplier": ["execução de efeito com condição satisfeita", "Cada execução conta uma vez, mesmo com vários alvos. Condições dispensadas pelo Refractor ficam fora da contagem.", "Duas execuções com condição satisfeita"],
	"per_anomaly_multiplier": ["Anomalia Mânica criada na rodada", "Conte cada criação de Anomalia Mânica registrada nesta rodada.", "Duas Anomalias criadas"],
	"per_residue_multiplier": ["slot com estado ativo ao fim da rodada", "Conte uma vez cada slot com estado ativo, incluindo marcas e petrificação. Vários estados no mesmo slot contam uma vez.", "Dois slots com estado ativo"],
	"per_rare_plus_multiplier": ["runa rara, épica ou lendária no painel", "Conte as runas presentes ao fim da leitura. A raridade vem de cada runa.", "Duas runas de raridade rara ou superior"],
	"per_simultaneous_multiplier": ["cópia de runa que ativou em grupo na rodada", "Conte cada cópia uma vez na rodada, mesmo que ela participe de vários grupos.", "Duas cópias que ativaram em grupo"],
	"per_created_multiplier": ["runa criada na rodada", "Conte os eventos de criação registrados nesta rodada, inclusive cópias criadas por outras runas.", "Duas runas criadas"],
	"per_destroyed_multiplier": ["runa destruída na rodada", "Conte os eventos de destruição registrados nesta rodada.", "Duas runas destruídas"],
	"per_type_multiplier": ["tipo diferente de modificador aplicado no painel", "Conte cada tipo instalado uma vez. O modificador comum e a versão anômala contam separadamente.", "Dois tipos de modificador"],
	"per_loop_multiplier": ["loop infinito confirmado na rodada", "Conte os loops infinitos confirmados pelo leitor durante a rodada.", "Dois loops confirmados"],
	"per_empty_multiplier": ["slot sem runa, inclusive os bloqueados", "Conte todas as posições sem runa quando o leitor terminar, mesmo que estejam bloqueadas.", "Dois slots sem runa"],
	"per_unique_multiplier": ["tipo diferente de runa ativada na rodada", "Duas cópias do mesmo tipo contam uma vez.", "Dois tipos de runa ativados"],
	"per_unmoved_multiplier": ["runa que não foi movida na preparação", "Use a contagem de runas que permaneceram em seu lugar durante a preparação.", "Duas runas que ficaram no lugar"]
}

static func rune_title(stored: String) -> String:
	return str(ACCENTS.get(stored, stored))

static func rune(instance: RuneInstance, pages: Array[Dictionary], stats: String = "", price: String = "", ctx: EffectContext = null) -> Dictionary:
	if not instance or not instance.data:
		return {}
	var data := instance.data
	var entry := RuneEntries.text_for(data)
	var catalog_rules := not entry.is_empty()
	if not catalog_rules:
		entry = _fallback_rune(data, pages)
	var title := rune_title(data.rune_name)
	var card := _card(data.id, title, "Runa", data.rarity, _portrait(data), price)
	var elements := PackedStringArray()
	for element in GameEnums.normalize_elements(instance.get_elements()):
		elements.append(_element(element))
	card.elements_text = "  ".join(elements) if not elements.is_empty() else "Sem elemento"
	var maximum := instance.get_max_activations()
	card.uses_text = rich("{activation}%d %s" % [maximum, "ativação" if maximum == 1 else "ativações"])
	if data.anomaly_aura:
		card.uses_text = rich("{passive}Passiva")
	elif data.free_reads:
		card.uses_text = rich("{activation}Leituras grátis")
	card.tier_text = "Grau %d" % data.tier
	var board := ctx and ctx.can_evaluate and ctx.battle and ctx.battle.grid and ctx.source_slot and ctx.source_slot.rune == instance
	card.meta = "%s\n%s · %s · %s" % [card.elements_text, card.uses_text, card.rarity_text, card.tier_text]
	if data.accepts_soul:
		var soul_status := "Pode absorver Alma"
		card.life_text = "Sem Alma"
		if instance.alive:
			soul_status = "Alma vinculada · venda bloqueada"
			card.life_text = "Vivo" if data.id in ["golem", "djinn", "humano"] else "Viva"
		elif board:
			soul_status = "Alma neste slot" if ctx.source_slot.loose_souls > 0 else "Sem Alma neste slot"
			if ctx.source_slot.loose_souls > 0:
				card.life_text = "Alma no slot"
		card.meta += "\n" + rich("{soul}" + soul_status)
	_append_price(card)
	card.compact = rich(entry[0])
	card.focus_texts = _focus_texts(data, pages, entry[0], catalog_rules)
	var notes := PackedStringArray([rich(entry[1])])
	var marks := _mark_notes(entry[0], entry[1], data.id)
	if not marks.is_empty():
		notes.append(marks)
	if data.accepts_soul and data.id != "ninfa":
		notes.append(rich("[b]Alma[/b]\nAo ativar sobre uma Alma solta, a runa a absorve antes dos efeitos. Uma runa viva não pode ser vendida."))
	var buffs := _instance_notes(instance)
	if not buffs.is_empty():
		notes.append(buffs)
	if catalog_rules:
		card.overview = _overview(data, ctx if board else null)
	var preview := _preview(instance, pages, ctx, card.overview) if board else ""
	if not card.overview.is_empty():
		for page in pages:
			var status := str(page.get("condition_status", ""))
			if not status.is_empty():
				notes.append(ink(status))
	card.details = "\n\n".join(notes)
	if entry.size() >= 3:
		card.diagram_text = rich(entry[2])
	card.result = rich("[b]Prévia no painel[/b]\n" + preview) if not preview.is_empty() else ""
	if not stats.is_empty():
		var past := ink(stats).strip_edges()
		card.result = past if card.result.is_empty() else card.result + "\n" + past
	return card

static func modifier(data: SlotModifierData, price: String = "", slot: SlotData = null, slot_instance: SlotInstance = null) -> Dictionary:
	if not data:
		return {}
	var base := data.slot_data_override
	if base and slot and base.id == slot.id:
		base = slot
	var slot_id := base.id if base else ""
	var entry: Array = MODIFIERS.get(slot_id, [])
	if entry.is_empty():
		entry = _generic_modifier(data)
	var card := _card(data.id, data.display_name, "Modificador", data.rarity, data.icon, price)
	var anomalous := data.is_anomalous or (slot_instance and slot_instance.has_anomalous_flag())
	if anomalous and not card.title.begins_with("Anômalo "):
		card.title = "Anômalo " + card.title
	card.compact = rich(entry[0])
	card.details = rich(entry[1])
	card.diagram_text = rich(entry[2])
	if anomalous:
		card.compact += rich("\n\nAo passar por este slot, o leitor deposita uma {anomaly}Anomalia Mânica, mesmo com o slot vazio.")
		card.details += rich("\n\n[b]Anômalo[/b]\nO leitor recolhe as marcas presentes antes de depositar a nova Anomalia.")
	var marks := _mark_notes(card.compact, card.details, slot_id)
	if not marks.is_empty():
		card.details += "\n\n" + marks
	if slot_instance and slot_id == "slot_accumulator":
		var stored := int(slot_instance.get_meta("accumulator_score_bonus", 0))
		card.result = rich("{permanent}Bônus guardado · %+d pontos" % stored)
	_append_price(card)
	return card

static func piece(data: SlotPieceData, instance: SlotPieceInstance = null, price := "") -> Dictionary:
	if not data:
		return {}
	var defective := not bool(data.get_meta("can_receive_modifiers", true))
	var title := data.display_name.trim_prefix("Defective ") if defective else data.display_name
	var card := _card(data.id, title, "Peça de slot", data.rarity, data.icon, price)
	var cells := instance.get_current_shape() if instance else data.get_rotated_shape(0)
	var count_text := "%d %s" % [cells.size(), "slot" if cells.size() == 1 else "slots"]
	card.compact = "Abra %s no painel." % count_text
	card.details = "Posicione a peça sobre slots bloqueados. Pelo menos um deles deve tocar um slot aberto por um lado.\n\nDurante o arraste, clique com o botão direito para girar 90°."
	if defective:
		card.meta += " · Defeituosa"
		var restriction := "Este slot recusa modificadores." if cells.size() == 1 else "Estes slots recusam modificadores."
		card.compact += "\n\n" + restriction
		card.details += "\n\n" + restriction
	if not cells.is_empty():
		var side := 1
		for cell in cells:
			side = maxi(side, maxi(cell.x, cell.y) + 1)
		card.overview = {"scope":"Formato da peça", "caption":count_text, "cells":cells, "side":side, "known":false, "source":Vector2i(-1,-1)}
	_append_price(card)
	return card

static func relic(data: RelicData, instance: RelicInstance = null, price: String = "") -> Dictionary:
	if not data:
		return {}
	var card := _card(data.id, data.display_name, "Relíquia", data.rarity, data.icon, price)
	var calc := data.calculator
	var rules := _relic_rules(calc, data.description)
	card.compact = rich(rules[0])
	card.details = rich(rules[1])
	card.diagram_text = rich("painel → {multiplier}multiplicador")
	if instance:
		if not instance.is_active:
			card.meta += " · Inativa"
		if instance.triggered_this_battle or not is_equal_approx(instance.last_calculated_multiplier, 1.0):
			card.result = rich("{multiplier}Último multiplicador · ×" + _number(instance.last_calculated_multiplier))
	_append_price(card)
	return card

static func _relic_rules(calc: RelicMultiplierCalculator, fallback: String) -> PackedStringArray:
	if calc is RelicCalcLargestFormationThreshold:
		var threshold := str(calc.threshold_size)
		var factor := _number(calc.threshold_multiplier)
		return ["Ao fim da leitura, multiplique os pontos por %s se a maior Formação Rochosa tiver mais de %s runas." % [factor, threshold],
			"Conte as Pedras ligadas pelos lados na maior formação. Com %s runas ou menos, aplique ×1. Acima disso, aplique ×%s uma única vez." % [threshold, factor]]
	if calc:
		if calc is RelicCalcElementActivations:
			var element := _element(calc.element)
			return _relic_power(calc.per_activation_multiplier, "ativação de " + element + " na rodada", "Conte cada ativação de uma runa com " + element + ", inclusive híbridas.", "Duas ativações de " + element)
		if calc is RelicCalcElementRowColumn:
			var element := _element(calc.element)
			return _relic_power(calc.per_line_multiplier, "linha ou coluna inteira de " + element, "Todos os slots da linha ou coluna precisam conter runas com esse elemento.", "Duas linhas ou colunas completas")
		for key: String in RELIC_UNITS:
			if key in calc:
				var unit: Array = RELIC_UNITS[key]
				return _relic_power(float(calc.get(key)), unit[0], unit[1], unit[2])
		var description := calc.get_description()
		if not description.is_empty():
			return [description, fallback if not fallback.is_empty() else "Aplique o multiplicador ao terminar a leitura do painel."]
	return [fallback, "Aplique a regra depois da leitura do painel."]

static func _relic_power(factor: float, unit: String, note: String, example_subject: String) -> PackedStringArray:
	var value := _number(factor)
	var compact := "Ao fim da leitura, multiplique os pontos por %s para cada %s." % [value, unit]
	if unit.begins_with("ativação restante"):
		compact = "Ao fim da leitura, cada {activation}ativação restante multiplica os pontos por %s." % value
	var example := "%s dão ×%s." % [example_subject, _number(factor * factor)]
	return ["{multiplier}" + compact, note + "\n\n" + example]

static func _generic_modifier(data: SlotModifierData) -> Array:
	var text: String
	match data.modifier_type:
		SlotModifierData.ModifierType.MULTIPLIER:
			text = "Some %s ao multiplicador de pontos deste slot." % _number(data.value)
		SlotModifierData.ModifierType.TRIGGER:
			var count := int(data.value)
			text = "Acrescente %d %s à leitura da runa deste slot." % [count, "disparo" if count == 1 else "disparos"]
		SlotModifierData.ModifierType.ECONOMY:
			text = "Ganhe %d de mana por ativação neste slot." % int(data.value)
		SlotModifierData.ModifierType.PRESERVATION:
			text = "Preserve as cargas da runa ao ativar neste slot."
		SlotModifierData.ModifierType.PROTECTION:
			text = "Proteja as runas frágeis deste slot."
		_:
			text = "Aplique o estado %s a este slot." % data.display_name
	if data.slot_data_override and not data.description.is_empty():
		text = data.description
	var detail := "O efeito acompanha o slot quando a runa é trocada."
	if not data.description.is_empty() and data.description != text:
		detail = data.description + "\n\n" + detail
	if data.stacks:
		detail += " Pode ser aplicado até %d vezes." % data.max_stacks
	return [text, detail, "modificador → slot"]

static func _card(id: String, title: String, kind: String, rarity: GameEnums.Rarity, icon: Texture2D, price: String) -> Dictionary:
	var rarity_name := TooltipTexts.get_rarity_name(rarity)
	if kind == "Modificador":
		rarity_name = {"Rara":"Raro", "Épica":"Épico", "Lendária":"Lendário"}.get(rarity_name, rarity_name)
	return {
		"entity_id": id, "title": title, "icon": icon, "kind_text": kind, "rarity_text": rarity_name,
		"elements_text":"", "tier_text":"", "uses_text":"", "life_text":"", "price_text":ink(price),
		"meta":kind + " · " + rarity_name, "compact":"", "details":"", "result":"", "diagram_text":"", "overview":{}, "focus_texts":{}
	}

static func _append_price(card: Dictionary) -> void:
	if not card.price_text.is_empty():
		card.meta += "\n" + card.price_text

static func _portrait(data: RuneData) -> Texture2D:
	for texture in data.textures:
		if texture:
			return texture
	return null

static func _mark_notes(rule: String, detail: String, id: String) -> String:
	if id in ["mudanca", "ninfa"]:
		return ""
	var notes := PackedStringArray()
	if ("Resíduo" in rule or "Resíduos" in rule) and "1 de mana" not in detail:
		notes.append("O leitor recolhe um Resíduo Mânico por 1 de mana.")
	if ("Anomalia" in rule or "Anomalias" in rule) and id != "slot_purifier":
		notes.append(TooltipTexts.ANOMALY_READING)
	if notes.is_empty():
		return ""
	return rich("[b]Leitura da marca[/b]\n" + "\n".join(notes))

static func _fallback_rune(data: RuneData, pages: Array[Dictionary]) -> PackedStringArray:
	var lines := PackedStringArray()
	if not data.description_override.is_empty():
		lines.append(data.description_override)
	elif not data.effects.is_empty():
		for index in data.effects.size():
			var effect := data.effects[index]
			if not effect:
				continue
			var line := effect.description_override
			if line.is_empty():
				for page in pages:
					if int(page.get("index", -1)) == index:
						line = str(page.get("text", ""))
						break
			if line.is_empty():
				line = effect.get_description()
			lines.append(line)
	elif not data.description.is_empty():
		lines.append(data.description)
	var detail := "Os efeitos são resolvidos na ordem em que aparecem."
	return ["\n\n".join(lines), detail]

static func _focus_texts(data: RuneData, pages: Array[Dictionary], compact: String, catalog_rules: bool) -> Dictionary:
	var result := {}
	for page in pages:
		var index := int(page.get("index", -1))
		var original := str(page.get("text", ""))
		result[index] = ink(original)
		if catalog_rules:
			var localized := RuneEntries.focused_rule(data, compact, index)
			if not localized.is_empty():
				result[index] = rich(localized)
	return result

static func _instance_notes(instance: RuneInstance) -> String:
	var values := PackedStringArray()
	for temporary in [false, true]:
		var source := instance.stat_modifiers if temporary else instance.permanent_buffs
		var duration := "nesta rodada" if temporary else "permanente"
		var bonus := int(source.get("score_bonus", 0))
		if bonus != 0:
			values.append("{score}%+d pontos · %s" % [bonus, duration])
		var charges := int(source.get("activation_bonus", 0))
		if charges != 0:
			values.append("{activation}%+d %s · %s" % [charges, "ativação" if absi(charges) == 1 else "ativações", duration])
		var steps := int(source.get("reader_return_bonus", 0))
		if steps != 0:
			values.append("%+d no recuo do leitor · %s" % [steps, duration])
		var mult := float(source.get("score_multiplier", 1.0))
		if not is_equal_approx(mult, 1.0):
			values.append("{multiplier}×%s nos pontos · %s" % [_number(mult), duration])
	if instance.next_activation_free:
		values.append("Próxima ativação gratuita.")
	if values.is_empty():
		return ""
	return rich("[b]Nesta runa[/b]\n" + "\n".join(values))

## A known neighborhood uses absolute grid coordinates. The view may crop it
## around source; a 3×3 schematic outside a board is centered on (1,1).
static func _overview(data: RuneData, ctx: EffectContext) -> Dictionary:
	var caption: String
	var scope: String
	var side := 3
	match data.id:
		"oleo":
			side = 0
			scope = "Próxima runa a pontuar"
			caption = "O fator aguarda a próxima pontuação positiva."
		"incendio":
			scope = "8 slots ao redor"
			caption = "Cada runa de Ar ou Fogo conta uma vez."
		"derretimento":
			side = GridManager.GRID_SIZE
			scope = "Painel inteiro"
			caption = "Petrifique aqui antes de contar os slots."
		"mudanca":
			scope = "4 lados desta runa"
			caption = "Cada Anomalia na área também vale como Resíduo."
		"ninfa":
			scope = "4 lados desta runa"
			caption = "Um Resíduo vizinho paga o ganho permanente."
		_:
			return {}
	var source := ctx.source_slot.grid_position if ctx else Vector2i(side >> 1, side >> 1)
	var cells: Array[Vector2i] = []
	if side > 0 and not ctx:
		for y in side:
			for x in side:
				var delta := Vector2i(x, y) - source
				var in_scope := absi(delta.x) + absi(delta.y) == 1
				if data.id == "derretimento" or (data.id == "incendio" and delta != Vector2i.ZERO) or in_scope:
					cells.append(Vector2i(x, y))
	elif ctx and data.id in ["incendio", "derretimento"]:
		# The action itself owns the spatial and elemental filter.
		for effect in data.effects:
			if not effect or not effect.action:
				continue
			var action := effect.action
			if ("basis" in action and "points" in action) or ("amount" in action and "scale" in action):
				for slot in action.get_value_source_slots(ctx):
					cells.append(slot.grid_position)
				break
		if data.id == "derretimento" and not cells.has(source):
			cells.append(source)
	elif ctx and data.id in ["ninfa", "mudanca"]:
		for slot in ctx.battle.grid.get_neighbors(source):
			if slot.is_void():
				continue
			var valid := slot.slot.has_specific_residue("mana_residue") if data.id == "ninfa" else slot.slot.has_state("residue:mana_anomaly")
			if valid:
				cells.append(slot.grid_position)
	return {"caption":caption, "scope":scope, "side":side, "source":source, "cells":cells, "known":ctx != null, "kind":data.id}

static func _preview(instance: RuneInstance, pages: Array[Dictionary], ctx: EffectContext, overview: Dictionary) -> String:
	var data := instance.data
	var cell := ctx.source_slot
	var battle := ctx.battle
	if instance.is_disabled:
		return "Desativada nesta rodada."
	var count: int = overview.get("cells", []).size()
	if overview.get("kind", "") == "mudanca":
		return "{anomaly}%d %s na área." % [count, "Anomalia" if count == 1 else "Anomalias"]
	if not instance.can_activate():
		return "Sem ativações restantes."
	match overview.get("kind", ""):
		"oleo":
			return "{multiplier}Próxima pontuação · ×%d" % (maxi(1, battle.heat) * battle.next_heat_multiplier)
		"incendio":
			for effect in data.effects:
				var action := effect.action
				if action and "basis" in action and "points" in action:
					var amount := count * instance.get_modified_score(int(action.get("points"))) * maxi(1, battle.heat)
					return _score_preview(ctx, amount, "%d %s" % [count, "vizinha" if count == 1 else "vizinhas"])
		"derretimento":
			for effect in data.effects:
				var action := effect.action
				if action and "scale" in action and "amount" in action:
					return "{heat}+%d de Calor · %d %s." % [count * int(action.get("amount")), count, "slot" if count == 1 else "slots"]
		"ninfa":
			var gain := 0
			var amount := 0
			for effect in data.effects:
				if effect.action and "reward" in effect.action and count > 0:
					var buff := effect.action.get("reward") as EffectAction
					if buff and "value" in buff:
						var value := buff.get("value") as ValueResolver
						var enhanced := cell.slot.data and cell.slot.data.id == "slot_enhancer"
						if value:
							gain = int(value.base * value.final_multiplier) * (2 if enhanced else 1)
				elif effect.requires_soul and effect.action and (instance.alive or cell.loose_souls > 0):
					amount = int(effect.action.get_preview_amount(ctx, [cell]))
			var gain_text := "{permanent}+%d %s" % [gain, "ativação permanente" if gain == 1 else "ativações permanentes"] if gain else "Sem ganho permanente"
			return gain_text + "\n" + _score_preview(ctx, amount, "")
	var parts := PackedStringArray()
	for page in pages:
		if not page.get("known", false) or not page.get("enabled", true) or page.get("possible", false):
			continue
		var amount := str(page.get("amount", ""))
		if amount.is_empty() or page.get("shape_cells", []).is_empty():
			continue
		var caption := str(page.get("caption", ""))
		var value := ""
		match caption:
			"pontos":
				value = amount.trim_prefix("+") + " pontos agora"
			"por runa ativada":
				value = amount + " por runa ativada"
			"pontos permanentes":
				if amount not in ["0", "+0"]:
					value = amount + " pontos permanentes"
			"passos de recuo":
				value = amount + (" passo de recuo" if amount == "1" else " passos de recuo")
			"carga", "calor":
				value = amount + " " + caption
		if not value.is_empty() and not parts.has(value):
			parts.append(value)
	return " · ".join(parts)

static func _score_preview(ctx: EffectContext, amount: int, count: String) -> String:
	# Slot payloads may alter the rune just before it reads. Keep the displayed
	# value explicitly scoped to the rune when that future change is unknown.
	var slot := ctx.source_slot
	var id := slot.slot.data.id if slot.slot and slot.slot.data else ""
	var provisional := id in ["slot_accumulator", "slot_igniter", "slot_purifier", "slot_resonator", "slot_stabilizer", "slot_catalyzer", "slot_pressurizer"]
	var score := amount if provisional else int(amount * slot.get_multiplier())
	if not provisional and score > 0:
		score *= ctx.battle.next_heat_multiplier
	var line := "{score}%s pontos" % _number(score)
	if provisional and amount != 0:
		line += " antes do modificador"
	return line + (" · " + count if not count.is_empty() else "")

static func _element(element: int) -> String:
	if element < 0 or element >= ELEMENT_NAMES.size():
		return ""
	return ElementIcons.get_bbcode(element, 10) + "\u00a0" + ELEMENT_NAMES[element]

static func rich(text: String) -> String:
	for token: String in ICONS:
		text = text.replace("{" + token + "}", "[img=10x10]" + PAPER_ICONS + token + ".png[/img]\u00a0")
	for i in ELEMENT_TOKENS.size():
		text = text.replace("{" + ELEMENT_TOKENS[i] + "}", ElementIcons.get_bbcode(i, 10) + "\u00a0")
	for unit in ["Resíduo Mânico", "Anomalia Mânica", "Anomalias Mânicas", "mínimo ×1", "4 lados", "8 slots", "1 slot"]:
		text = text.replace(unit, unit.replace(" ", "\u00a0"))
	return ink(text)

static func ink(bbcode: String) -> String:
	var text := _color_tags.sub(bbcode, "", true)
	text = _living_bold.sub(text, "$1", true)
	return _living_word.sub(text, "[color=" + LIFE_INK + "][b]$0[/b][/color]", true)

static func _number(value: float) -> String:
	return RuneEntries.number(value)
