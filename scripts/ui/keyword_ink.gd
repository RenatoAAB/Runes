extends RefCounted
## The card keeps its original text for catalog rules and accessibility. Apply
## ink only when typesetting it, using darker tones on paper than on the HUD.
const BODY := preload("res://text/fonts/body.tres")
const BOLD := preload("res://text/fonts/bold.tres")
const MANA := preload("res://scripts/ui/tooltip_fx_mana_residue.gd")
const ANOMALY := preload("res://scripts/ui/tooltip_fx_mana_anomaly.gd")

const Manuscript := preload("res://scripts/ui/manuscript.gd")
const KeywordEffect := preload("res://scripts/ui/tooltip_fx_keyword.gd")
static var _page := Manuscript.new()
static var _compact := Manuscript.new(true)

static func surface(small := false) -> StyleBox:
	return _compact if small else _page

const PALETTE := {
	"cristal": ["#006066", "#90efea"],
	"runa": ["#583088", "#cbb2ff"],
	"mana": ["#004687", "#80daff"],
	"anomalia": ["#861054", "#ff94d6"],
	"calor": ["#a2290f", "#ff975f"],
	"passiva": ["#126453", "#80dabb"],
	"pontos": ["#11603e", "#9ceaba"],
	"recuo": ["#583088", "#cbb2ff"],
	"ativação": ["#704304", "#ffda85"],
	"multiplicador": ["#77255d", "#ffacf0"],
	"alma": ["#694180", "#deb2ff"],
	"fogo": ["#a2290f", "#ff975f"],
	"água": ["#004687", "#80daff"],
	"ar": ["#006066", "#90efea"],
	"pedra": ["#644429", "#eec393"],
	"espírito": ["#694180", "#deb2ff"],
	"overclock": ["#861054", "#ff94d6"],
	"relíquia": ["#633283", "#dfb0ff"],
	"modificador": ["#72430a", "#ffda85"],
	"expansão": ["#006066", "#90efea"],
}
# A shared visual vocabulary for the glossary, the player guide and live cards.
# Effects belong to the action, e.g. a second pulse for repeated activations.
const MOTIFS := {
	"cristal": "gem", "runa": "seal", "calor": "heat", "passiva": "tide", "pontos": "score",
	"recuo": "rewind", "ativação": "spark", "multiplicador": "echo",
	"alma": "soul", "fogo": "flame", "água": "tide", "ar": "wind",
	"pedra": "stone", "espírito": "soul", "overclock": "surge",
	"relíquia": "relic", "modificador": "forge", "expansão": "expand",
	"sequência": "chain", "penalidade": "fade", "prismático": "prism",
}
const TONES := {"sequência": "ativação", "penalidade": "anomalia", "prismático": "runa"}
const FORMS := {
	"formação rochosa": "pedra", "formações rochosas": "pedra",
	"combo": "sequência", "limiar": "cristal", "adjacente": "expansão",
	"posição": "pedra", "sincronia": "runa", "recurso": "cristal", "multiplicar": "multiplicador",
	"escalável": "expansão", "corrente": "sequência", "gatilho": "ativação",
	"absorver": "recuo", "destruir": "penalidade", "criar": "ativação", "mover": "ar",
	"bônus": "pontos", "renda": "pontos", "custo": "penalidade", "próprio": "runa",
	"linha": "sequência", "coluna": "pedra", "elemento": "prismático",
	"aleatório": "prismático", "todos": "runa", "frágil": "overclock",
	"cristalizado": "pedra", "cristalizada": "pedra", "queimando": "fogo", "molhado": "água",
	"molhada": "água", "iluminado": "cristal", "iluminada": "cristal", "permanente": "pedra",
	"permanentes": "pedra", "prismática": "prismático", "amaldiçoado": "penalidade",
	"amaldiçoada": "penalidade", "desativado": "penalidade", "desativada": "penalidade",
	"carregado": "ativação", "carregada": "ativação", "deteriorando": "penalidade",
	"simultâneo": "runa", "consecutivo": "sequência", "ativação livre": "ativação",
	"volátil": "overclock", "eco": "multiplicador", "mimetizar": "prismático",
	"inverso": "recuo", "meta": "cristal", "vizinhas": "expansão", "vizinha": "expansão",
	"adjacentes": "expansão", "multiplica": "multiplicador", "multiplicou": "multiplicador",
	"multiplicaram": "multiplicador", "ativa": "ativação", "ativou": "ativação",
	"vizinhos": "expansão", "vizinho": "expansão", "recua": "recuo", "recuam": "recuo",
	"runas": "runa",
	"anomalias": "anomalia", "anômalo": "anomalia", "anômala": "anomalia",
	"ponto": "pontos", "pontue": "pontos", "pontuação": "pontos", "pontuam": "pontos",
	"recue": "recuo", "recuar": "recuo", "recuou": "recuo",
	"passivas": "passiva", "carga livre": "ativação", "carga": "ativação", "cargas": "ativação", "ativações": "ativação",
	"almas": "alma", "multiplicadores": "multiplicador",
	"relíquias": "relíquia", "modificadores": "modificador", "expansões": "expansão",
}
# Consume BBCode and image paths as units. Existing authored colors, effects
# and the conditional "Se viva" notation already own their spans.
static var _tokens := RegEx.create_from_string(
	r"(*UCP)(?i)\[img[^\]]*\].*?\[/img\]|\[(color|mana_residue_fx|mana_anomaly_fx|rune_ink)[^\]]*\].*?\[/\1\]|\[[^\]]*\]|pontos percentuais|\bformaç(?:ão|ões)[ \x{a0}]rochosa[s]?\b|\b(?:ativação|carga)[\s\x{a0}]livre\b|\b[\p{L}]+\b")

static func style_button(button: Button, primary := false) -> void:
	button.custom_minimum_size.y = 24
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.flat = false
	var ink := Color("#7a3045")
	var ivory := Color("#fdcbb0")
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var style := StyleBoxFlat.new()
		var selected := primary or state in ["pressed", "hover_pressed"]
		style.set_content_margin_all(2)
		style.set_border_width_all(1)
		style.anti_aliasing = false
		style.border_color = ink if selected else Color("#966c6c")
		style.bg_color = ink if selected else Color.TRANSPARENT
		if state.begins_with("hover"):
			style.bg_color = Color("#9e4539") if selected else Color("#fca790")
		if state == "focus":
			style.draw_center = false
			style.border_color = Color("#fca790") if primary else ink
		var font_key := "font_color" if state == "normal" else "font_" + state + "_color"
		button.add_theme_color_override(font_key, ivory if selected else ink)
		button.add_theme_stylebox_override(state, style)

static func install(label: RichTextLabel) -> void:
	label.install_effect(KeywordEffect.new())
	label.install_effect(MANA.new())
	var anomaly := ANOMALY.new()
	anomaly.subtle = true
	label.install_effect(anomaly)

static func setup(label: RichTextLabel, paper: bool, strong := false) -> void:
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	label.add_theme_color_override("default_color", Color("#382433") if paper else Color("#fff0d8"))
	label.add_theme_constant_override("line_separation", 0)
	label.add_theme_font_override("normal_font", BOLD if strong else BODY)
	label.add_theme_font_override("bold_font", BOLD)
	label.add_theme_font_size_override("normal_font_size", 16)
	label.add_theme_font_size_override("bold_font_size", 16)
	install(label)

# Rarity labels on parchment use the hue of the shop halo at reading contrast.
# Keep their original weight and width, including masculine modifier labels.
const RARITY_INK := {
	"Comum": "#48505a", "Incomum": "#006235",
	"Rara": "#0054a6", "Raro": "#0054a6",
	"Épica": "#752c95", "Épico": "#752c95",
	"Lendária": "#953c00", "Lendário": "#953c00",
}

static func format_text(value: String, paper := true) -> String:
	var chunks := PackedStringArray()
	var start := 0
	for token in _tokens.search_all(value):
		var word := token.get_string()
		if word.begins_with("[") or word == "água":
			# Lowercase água describes the fountain, not the elemental affinity.
			continue
		if paper and RARITY_INK.has(word):
			chunks.append(value.substr(start, token.get_start() - start))
			chunks.append("[color=%s]%s[/color]" % [RARITY_INK[word], word])
			start = token.get_end()
			continue
		var base := word.to_lower().replace("\u00a0", " ")
		if word == base and base in ["todos", "próprio", "posição", "linha", "coluna", "mover", "criar", "ar", "corrente"]:
			continue
		var key: String = FORMS.get(base, base)
		var tone: String = TONES.get(key, key)
		if not PALETTE.has(tone):
			continue
		chunks.append(value.substr(start, token.get_start() - start))
		var color: String = PALETTE[tone][0 if paper else 1]
		var span := "[color=%s][b]%s[/b][/color]" % [color, word]
		if key == "mana":
			span = "[mana_residue_fx]" + span + "[/mana_residue_fx]"
		elif key == "anomalia":
			span = "[mana_anomaly_fx]" + span + "[/mana_anomaly_fx]"
		else:
			span = "[rune_ink motif=%s]%s[/rune_ink]" % [MOTIFS[key], span]
		chunks.append(span)
		start = token.get_end()
	chunks.append(value.substr(start))
	return "".join(chunks)
