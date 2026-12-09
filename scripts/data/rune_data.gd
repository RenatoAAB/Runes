class_name RuneData
extends Resource

@export_group("Identity")
@export var id: String
@export var rune_name: String
@export_multiline var description: String = "" ## Human-readable description of what the rune does
@export var tier: GameEnums.Tier = GameEnums.Tier.TIER_1
@export var rarity: GameEnums.Rarity = GameEnums.Rarity.COMMON
@export var elements: Array[GameEnums.Element] = []
@export var upgrades_to: RuneData

@export_group("Stats")
@export var base_max_activations: int = 1
@export var is_indestructible: bool = false ## If false, the rune can be destroyed

@export_group("Visuals")
## Array of Textures corresponding to Tier 1, 2, and 3 visuals.
@export var textures: Array[Texture2D]

@export_group("Behavior")
## List of modular effects this rune possesses.
@export var effects: Array[GameEffect] = []
@export var accepts_soul := false
@export var free_reads := false
@export var anomaly_aura := false
@export var growth_per_creation := 0
@export var rebirth_score := 0
@export var keeps_soul_on_rebirth := false
## Optional manual tooltip text. When set, replaces auto-generated effect descriptions.
@export_multiline var description_override: String = ""

@export_group("Audio")
## Optional custom sound that overrides the elemental chord in Symphony mode.
## When null, the rune plays the default chord based on its elements.
@export var custom_sound: AudioStream
