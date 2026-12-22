class_name TooltipFormatter
extends Object

## Centralized BBCode formatter for all tooltip text in the game.
##
## RESPONSABILIDADES:
##  1. Registro único de termos de domínio → BBCode (Mana Residue, Mana Anomaly, elementos)
##  2. format(text) — post-processor que substitui termos em qualquer string de texto
##  3. Helpers de colorização reutilizáveis (cor de efeito, condição, raridade, etc.)
##  4. Geração de ícones de elemento
##
## COMO USAR:
##  - Em get_description() de actions/conditions/selectors: retorne texto simples, sem BBCode.
##  - Em game_effect.get_description_colored(): chame TooltipFormatter.format() no resultado.
##  - Em tooltip_builder.gd: use os helpers daqui em vez de montar BBCode inline.
##
## ADICIONAR NOVO TERMO:
##  Registre uma entrada no dicionário TERMS abaixo. O format() aplica automaticamente.

# ---------------------------------------------------------------------------
# Termos de domínio: texto simples → BBCode
# A inicial maiúscula distingue a marca Mana do saldo de mana.
# ---------------------------------------------------------------------------
const TERMS: Dictionary = {
	"Mana Residue": TooltipTexts.RESIDUE_LABEL,
	"Mana Anomaly": TooltipTexts.ANOMALY_LABEL,
	"Anomalia de Mana": TooltipTexts.ANOMALY_LABEL,
	"anomalia de mana": TooltipTexts.ANOMALY_LABEL,
	"Anomalias": TooltipTexts.ANOMALIES_LABEL,
	TooltipTexts.MANA_RESIDUE: TooltipTexts.RESIDUE_LABEL,
	TooltipTexts.MANA_ANOMALY: TooltipTexts.ANOMALY_LABEL,
}

# ---------------------------------------------------------------------------
# format() — aplica todas as substituições de termos em uma string de texto.
# Chame este método no final do pipeline de construção de descrição.
# ---------------------------------------------------------------------------
static var _terms_pattern: RegEx

static func format(text: String) -> String:
	# Ignore marcas já formatadas e tags como caminhos de ícones.
	if _terms_pattern == null:
		_terms_pattern = RegEx.create_from_string(
			r"\[mana_(?:anomaly|residue)_fx\].*?\[/mana_(?:anomaly|residue)_fx\]|\[[^\]]+\]|\b(%s)\b" % "|".join(TERMS.keys()))
	var result := ""
	var cursor := 0
	for found: RegExMatch in _terms_pattern.search_all(text):
		result += text.substr(cursor, found.get_start() - cursor)
		result += str(TERMS.get(found.get_string(1), found.get_string()))
		cursor = found.get_end()
	return result + text.substr(cursor)

# ---------------------------------------------------------------------------
# Ícones de elemento
# ---------------------------------------------------------------------------

## Retorna BBCode de ícone para um único elemento.
static func element_icon(element: GameEnums.Element, size: int = 9) -> String:
	return ElementIcons.get_bbcode(element, size)

## Retorna BBCode de ícones para um array de elementos, separados por separator.
static func element_icons(elements: Array[GameEnums.Element], size: int = 9, sep: String = " ") -> String:
	return ElementIcons.join(elements, size, sep)

# ---------------------------------------------------------------------------
# Colorização de texto
# ---------------------------------------------------------------------------

## Coloca texto em [color=#HEX]...[/color].
static func colorize(text: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), text]

## Coloriza usando a paleta de efeitos (mesmo índice do highlight do grid).
static func colorize_effect(text: String, effect_index: int) -> String:
	return EffectColors.colorize_text(text, effect_index)

## Coloriza uma condição (verde/vermelho/cinza dependendo do estado).
static func colorize_condition(text: String, is_met: bool, can_evaluate: bool = true) -> String:
	return EffectColors.colorize_condition(text, is_met, can_evaluate)

## Retorna o marcador colorido de efeito (●).
static func effect_marker(effect_index: int) -> String:
	return EffectColors.get_color_marker(effect_index)

## The notebook and the planning plate use the same symbolic vocabulary.
## New actions inherit symbols from their keywords. Unmapped actions keep their effect marker.
const ACTION_SYMBOLS := {
	Keywords.SCORE: "laser",
	Keywords.HEAT: "heat",
	Keywords.SOUL: "soul",
	Keywords.CHARGED: "lightning",
	Keywords.TRIGGER: "lightning",
	Keywords.DESTROY: "destroyed_x",
	Keywords.CREATE: "plus",
	Keywords.MOVE: "arrow",
	&"repeat": "arrow_self",
	Keywords.PETRIFIED: "petrified",
}

## Tokens are shared by the illustrated seal, the board stamp and full text.
const GLYPH_DIR := "res://sprites/ui/notebook_icons/"

static func action_glyphs(action: EffectAction) -> PackedStringArray:
	var marks := PackedStringArray()
	if not action:
		return marks
	if "actions" in action:
		for part in action.actions:
			marks.append_array(action_glyphs(part))
		return marks
	var keys := action.get_keywords()
	for keyword in keys:
		var symbol: String = ACTION_SYMBOLS.get(keyword, "")
		if not symbol.is_empty() and not marks.has(symbol):
			marks.append(symbol)
	if "residue_id" in action and action.residue_id in ["mana_residue", "mana_anomaly"]:
		marks.append("−" if keys.has(Keywords.ABSORB) else "+")
		marks.append(action.residue_id)
	elif "from_residue_id" in action and "to_residue_id" in action:
		for id in [action.from_residue_id, "›", action.to_residue_id]:
			if id in ["mana_anomaly", "mana_residue", "›"]:
				marks.append(id)
	elif "specific_residue_ids" in action:
		marks.append_array(["−", "mana"])
	return marks


static func glyph_texture(mark: String) -> Texture2D:
	if mark in ["−", "+", "›"]:
		return null
	return load(_glyph_path(mark))

static func _glyph_path(mark: String) -> String:
	match mark:
		"heat": return "res://sprites/ui/notebook/icons/heat.png"
		"soul": return "res://sprites/icons/elements/spirit-element-icon.png"
	return GLYPH_DIR + mark + ".png"


static func glyph_text(marks: PackedStringArray, size := 13) -> String:
	var parts := PackedStringArray()
	for mark in marks:
		if mark in ["−", "+", "›"]:
			parts.append(mark)
		else:
			parts.append("[img=%dx%d]%s[/img]" % [size, size, _glyph_path(mark)])
	return "".join(parts)


static func action_symbols(action: EffectAction) -> String:
	return glyph_text(action_glyphs(action))


## Coloca texto em negrito.
static func bold(text: String) -> String:
	return "[b]%s[/b]" % text

## Coloca texto em negrito e colorido com cor nomeada do BBCode (ex: "gold", "gray").
static func bold_color(text: String, color_name: String) -> String:
	return "[color=%s][b]%s[/b][/color]" % [color_name, text]

# ---------------------------------------------------------------------------
# Raridade
# ---------------------------------------------------------------------------

## Retorna BBCode de raridade no formato "(Incomum)" colorido.
static func rarity_tag(rarity: GameEnums.Rarity) -> String:
	var color := TooltipTexts.get_rarity_color_name(rarity)
	var name := TooltipTexts.get_rarity_name(rarity)
	return "[color=%s](%s)[/color]" % [color, name]

# ---------------------------------------------------------------------------
# Resíduos
# ---------------------------------------------------------------------------

## Retorna o BBCode de nome de resíduo (com efeito visual se disponível).
## Usa TooltipTexts como fonte de verdade para os dados de resíduo.
static func residue_name(residue_id: String) -> String:
	var info := TooltipTexts.get_residue_info(residue_id)
	if info.is_empty():
		return residue_id
	var bbcode: String = info.get("name_bbcode", "")
	if not bbcode.is_empty():
		return bbcode
	var color: String = info.get("color", "#FFFFFF")
	var name: String = info.get("name", residue_id)
	return "[color=%s]%s[/color]" % [color, name]

## Linha de resíduo completa para uso em slot tooltip:
## "[b]Resíduo: <nome colorido>[/b]\n<descrição>\n"
static func residue_line(residue_id: String) -> String:
	var info := TooltipTexts.get_residue_info(residue_id)
	if info.is_empty():
		return ""
	var name_part := residue_name(residue_id)
	var desc: String = info.get("description", "")
	var result := bold("Marca: %s" % name_part) + "\n"
	if not desc.is_empty():
		result += colorize(desc, Color.SILVER) + "\n"
	return result

# ---------------------------------------------------------------------------
# Separador
# ---------------------------------------------------------------------------

static func separator() -> String:
	return TooltipTexts.SEPARATOR
