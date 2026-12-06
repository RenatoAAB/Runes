extends RefCounted
## View data for one effect. Board cells come from the gameplay preview API.
## Away from the board only illustrate spatial relationships defined by the selector.

static func empty() -> Dictionary:
	var cells: Array[Vector2i] = []
	return {"location": "Aqui", "order": 0, "affects_cell": false, "known": false, "possible": false, "caption": "", "condition_seal": "", "glyphs": PackedStringArray(), "target": "", "amount": "", "shape_source": Vector2i(-1, -1), "shape_cells": cells, "shape_size": 0}


static func portrait(rune: RuneInstance) -> String:
	if rune and rune.data:
		for texture in rune.data.textures:
			if texture and not texture.resource_path.is_empty():
				return "[img=21x21]%s[/img]" % texture.resource_path
		return TooltipFormatter.element_icons(GameEnums.normalize_elements(rune.get_elements()), 15)
	return ""


static func describe(effect: GameEffect, ctx: EffectContext, enabled: bool) -> Dictionary:
	var diagram := empty()
	var selector := effect.selector
	diagram.glyphs = TooltipFormatter.action_glyphs(effect.action)
	diagram.caption = _caption(effect.action, diagram.glyphs)
	if effect.condition is ConditionElementAdjacentNew:
		var gate := effect.condition as ConditionElementAdjacentNew
		var count := "%d+" % gate.min_count
		if ctx:
			count = "%d/%d" % [gate.get_highlight_slots(ctx).size(), gate.min_count]
		diagram.condition_seal = TooltipFormatter.element_icons(gate.required_elements, 10) + " " + count
	diagram.location = _location(selector) if selector else "Aqui"
	diagram.order = 2
	if selector is SelectorSelf:
		diagram.order = 1 if effect.action and "residue_id" in effect.action else 0
	if not selector:
		return diagram
	var affects_cell := effect.action != null and effect.action.applies_to_cell()
	diagram.affects_cell = affects_cell
	diagram.known = ctx != null and ctx.battle.grid != null
	if not diagram.known:
		diagram.target = "Esta casa" if affects_cell and selector is SelectorSelf else _scope_name(selector)
		if effect.action:
			diagram.amount = effect.action.get_preview_amount(null, [])
		_add_schematic(diagram, selector)
		return diagram
	diagram.shape_source = ctx.source_slot.grid_position
	diagram.shape_size = GridManager.GRID_SIZE
	if not enabled:
		if effect.action:
			diagram.amount = effect.action.get_preview_amount(null, [])
		diagram.target = "Condição pendente"
		return diagram
	var portraits := PackedStringArray()
	var targets := selector.get_preview(ctx)
	if effect.action and not selector.has_random_selection():
		diagram.amount = effect.action.get_preview_amount(ctx, targets)
	for slot in targets:
		if not slot or (effect.action and not effect.action.accepts_preview_target(slot)):
			continue
		if slot.grid_position in diagram.shape_cells:
			continue
		diagram.shape_cells.append(slot.grid_position)
		var icon := "" if affects_cell else portrait(slot.rune)
		if not icon.is_empty() and not portraits.has(icon) and portraits.size() < 2:
			portraits.append(icon)
	var count: int = diagram.shape_cells.size()
	if count == 0:
		if effect.action:
			diagram.amount = effect.action.get_preview_amount(null, [])
		diagram.target = "Sem alvo agora"
	elif selector.has_random_selection() or (effect.action and effect.action.has_random_preview_targets(targets.size())):
		diagram.possible = true
		diagram.target = "%d possíveis" % count if count > 1 else "1 possível"
	elif not portraits.is_empty():
		diagram.target = " ".join(portraits)
	else:
		diagram.target = "Esta casa" if selector is SelectorSelf else ("1 casa" if count == 1 else "%d casas" % count)
	return diagram


static func _location(selector: EffectSelector) -> String:
	if selector is SelectorSelf:
		return "Aqui"
	if selector is SelectorDirectional:
		return ["Acima", "Abaixo", "Esquerda", "Direita"][selector.direction]
	if selector is SelectorAdjacent:
		return "Ao redor"
	if selector is SelectorFormation:
		return "Formação"
	if selector is SelectorSequence or selector is SelectorReaderRelative:
		return "Leitura"
	if selector is SelectorRelative:
		return "Posição"
	if selector is SelectorEmpty:
		return "Vazias"
	if selector is SelectorPreviousTriggerTargets:
		return "Anteriores"
	return _scope_name(selector)


static func _caption(action: EffectAction, glyphs: PackedStringArray) -> String:
	if "›" in glyphs:
		return "transforma"
	if "−" in glyphs:
		return "consome" if action and action.get_keywords().has(Keywords.ABSORB) else "limpa"
	if "+" in glyphs:
		return "fica resíduo" if "mana_residue" in glyphs else "fica anomalia"
	if glyphs.size() != 1:
		return "efeito"
	match glyphs[0]:
		"destroyed_x": return "se desfaz"
		"petrified": return "petrifica"
		"laser": return "pontos"
		"plus": return "criação"
		"arrow": return "movimento"
		"arrow_self": return "repete"
		"lightning":
			if action.get_keywords().has(Keywords.PERMANENT):
				return "permanente"
			return "ativa" if action.get_keywords().has(Keywords.TRIGGER) else "carga"
	return "efeito"


static func _scope_name(selector: EffectSelector) -> String:
	if selector is SelectorSelf:
		return "Esta runa"
	if selector is SelectorColumn:
		return "Coluna"
	if selector is SelectorRow:
		return "Linha"
	if selector is SelectorPanel:
		return "Painel"
	if selector is SelectorAdjacent:
		return "Vizinhança"
	if selector is SelectorSequence or selector is SelectorReaderRelative:
		return "Ordem de leitura"
	if selector is SelectorPreviousTriggerTargets:
		return "Alvos anteriores"
	if selector is SelectorEmpty:
		return "Casas vazias"
	if selector is SelectorRelative:
		return "Posição relativa"
	if selector is SelectorChain:
		return "Em cadeia"
	return selector.get_description()


static func _add_schematic(diagram: Dictionary, selector: EffectSelector) -> void:
	var size := 3
	var offset := Vector2i.ZERO
	if selector is SelectorRelative:
		offset = selector.relative_position
		size = 5 if maxi(absi(offset.x), absi(offset.y)) == 2 else 3
		if maxi(absi(offset.x), absi(offset.y)) > 2:
			return
	elif selector is SelectorDirectional:
		offset = selector._get_direction_step()
	elif not (selector is SelectorSelf or selector is SelectorAdjacent or selector is SelectorRow or selector is SelectorColumn or selector is SelectorPanel):
		return
	var origin := Vector2i(size >> 1, size >> 1)
	diagram.shape_size = size
	diagram.shape_source = origin
	for y in size:
		for x in size:
			var delta := Vector2i(x, y) - origin
			var include := delta == offset
			if selector is SelectorAdjacent:
				include = selector.include_self if delta == Vector2i.ZERO else (selector.include_diagonals or absi(delta.x) + absi(delta.y) == 1)
			elif selector is SelectorRow:
				include = delta.y == 0 and (delta.x != 0 or selector.include_self)
			elif selector is SelectorColumn:
				include = delta.x == 0 and (delta.y != 0 or selector.include_self)
			elif selector is SelectorPanel:
				include = true
			if include:
				diagram.shape_cells.append(origin + delta)
