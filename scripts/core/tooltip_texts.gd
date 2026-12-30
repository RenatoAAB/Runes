class_name TooltipTexts
extends Object

## Centralized text constants for the entire game (PT-BR).
## All labels, rarity names, state descriptions, modifier types, and UI text
## are defined here to avoid duplication and ensure consistency.


const ANOMALY_READING := "O leitor recolhe a Anomalia. Se houver saldo, você perde 1 de mana."
const MANA_RESIDUE := "Mana"
const MANA_ANOMALY := "Anomalia"
const RESIDUE_LABEL := "[mana_residue_fx][color=#66B3FF]Mana[/color][/mana_residue_fx]"
const ANOMALY_LABEL := "[mana_anomaly_fx][color=#EAF2FF]Anomalia[/color][/mana_anomaly_fx]"
const ANOMALIES_LABEL := "[mana_anomaly_fx][color=#EAF2FF]Anomalias[/color][/mana_anomaly_fx]"

# --- Rarities ---

static func get_rarity_name(rarity: GameEnums.Rarity) -> String:
	match rarity:
		GameEnums.Rarity.COMMON: return "Comum"
		GameEnums.Rarity.UNCOMMON: return "Incomum"
		GameEnums.Rarity.RARE: return "Rara"
		GameEnums.Rarity.EPIC: return "Épica"
		GameEnums.Rarity.LEGENDARY: return "Lendária"
		_: return "Desconhecida"


static func get_rarity_color_name(rarity: GameEnums.Rarity) -> String:
	match rarity:
		GameEnums.Rarity.COMMON: return "gray"
		GameEnums.Rarity.UNCOMMON: return "green"
		GameEnums.Rarity.RARE: return "blue"
		GameEnums.Rarity.EPIC: return "purple"
		GameEnums.Rarity.LEGENDARY: return "orange"
		_: return "white"


# --- Modifier Types ---

static func get_modifier_type_name(type: SlotModifierData.ModifierType) -> String:
	match type:
		SlotModifierData.ModifierType.MULTIPLIER: return "Multiplicador"
		SlotModifierData.ModifierType.TRIGGER: return "Gatilho"
		SlotModifierData.ModifierType.ECONOMY: return "Economia"
		SlotModifierData.ModifierType.PRESERVATION: return "Preservação"
		SlotModifierData.ModifierType.PROTECTION: return "Proteção"
		SlotModifierData.ModifierType.STATE: return "Estado"
		_: return "Desconhecido"


static func get_modifier_auto_description(data: SlotModifierData) -> String:
	match data.modifier_type:
		SlotModifierData.ModifierType.MULTIPLIER:
			return "Adiciona +%.1fx multiplicador a este slot." % data.value
		SlotModifierData.ModifierType.TRIGGER:
			return "Slot dispara %d vez(es) extra." % int(data.value)
		SlotModifierData.ModifierType.ECONOMY:
			return "Gera $%d por carga." % int(data.value)
		SlotModifierData.ModifierType.PRESERVATION:
			return "Runas neste slot não consomem cargas."
		SlotModifierData.ModifierType.PROTECTION:
			return "Protege runas frágeis de quebrar."
		SlotModifierData.ModifierType.STATE:
			return "Aplica um estado especial ao slot."
		_:
			return ""


# --- Slot State Descriptions ---

static func get_state_description(state_id: String) -> String:
	match state_id:
		"petrified":
			return "A runa fica presa neste slot e ainda pode ativar."
		"descompassado":
			return "Runa é pulada na primeira passagem do leitor a cada rodada."
		"obscurecido":
			return "Runa não tem elementos enquanto neste slot."
		"desestabilizado":
			return "50% de chance da runa não fazer nada quando lida."
		"gosmento":
			return "Runa recebe -5 de pontuação permanente por carga."
		"vitrificado":
			return "Runa não pode receber buffs neste slot."
		"descarregado":
			return "Runa só pode ativar uma vez por rodada."
		"faminto":
			return "Runa é destruída no final da rodada."
		"lead_residue":
			return "Bloqueia efeito dourado. Slot contaminado."
		"illuminated":
			return "Concede cargas bônus para runas."
		"burning":
			return "Aumenta pontuação das runas."
		"wet":
			return "Concede cargas bônus."
		"electrified":
			return "Habilita sinergias especiais de metal."
		"prismatic":
			return "Refrata luz em todas as direções."
		_:
			return ""


## Returns residue display info: { "name": String, "name_bbcode": String, "description": String, "color": String }
static func get_residue_info(residue_id: String) -> Dictionary:
	match residue_id:
		"mana_residue":
			return {
				"name": MANA_RESIDUE,
				"name_bbcode": RESIDUE_LABEL,
				"description": "Ao ler este slot, recolha a marca e ganhe 1 de mana.",
				"color": "#66B3FF"
			}
		"mana_anomaly":
			return {
				"name": MANA_ANOMALY,
				"name_bbcode": ANOMALY_LABEL,
				"description": ANOMALY_READING,
				"color": "#E61A99"
			}
		"petrified":
			return {
				"name": "Cristalizado",
				"description": "A runa fica presa neste slot e ainda pode ativar.",
				"color": "#888888"
			}
		"faminto":
			return {
				"name": "Faminto",
				"description": "Runa é destruída no final da rodada.",
				"color": "#CC3333"
			}
		_:
			return {}


# --- Slot Tooltip Labels ---

const LABEL_MULTIPLIER := "x%.1f Multiplicador"
const LABEL_UPGRADE_LEVEL := "Upgrade Nv.%d"
const LABEL_TRIGGERS := "Dispara %dx"
const LABEL_PRESERVES_CHARGES := "Preserva Cargas"
const LABEL_PROTECTS_FRAGILE := "Protege Frágeis"
const LABEL_BROKEN := "QUEBRADO (x0.5)"
const LABEL_PERMANENT := "(permanente)"
const LABEL_DURATION := "(%d turnos)"
const LABEL_SCORE_BONUS := "+%d Pontuação"
const LABEL_ACTIVATION_BONUS := "+%d Cargas"
const LABEL_READER_RETURN_BONUS := "+%d no recuo do leitor"
const LABEL_MULTIPLIER_BONUS := "+%.1fx Mult"
const LABEL_ACCUMULATED_BUFF := "Buff Acumulado Atual: +%.1f"
const LABEL_STORED_CHARGES := "Cargas guardadas: %d"

# --- Rune Tooltip Labels ---

const LABEL_ACTIVATIONS := "Cargas: %d"
const LABEL_ACTIVATIONS_BUFFED := "Cargas: [color=yellow]%d[/color]"
const LABEL_TIER := "Grau %d"
const LABEL_SLOTS := "%d slots"

# --- Separator ---

const SEPARATOR := "[color=gray]----------------[/color]"
