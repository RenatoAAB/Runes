extends RefCounted
## Cover order on the authored shelf, from left to right.
const CHOICE := &"grimoire_choice"
const NAMES := ["Lapidário", "Magmático", "Cientista", "Cinzento", "Tempestuoso", "Alquímico", "Invernal"]
const RUNES := [
	[ # Lapidário
		preload("res://resources/runes/common/rune_quartzo.tres"),
		preload("res://resources/runes/common/rune_ametista.tres"),
		preload("res://resources/runes/common/rune_rocha.tres"),
		preload("res://resources/runes/uncommon/rune_topazio.tres"),
	],
	[ # Magmático
		preload("res://resources/runes/uncommon/rune_calor.tres"),
		preload("res://resources/runes/common/rune_labareda.tres"),
		preload("res://resources/runes/uncommon/rune_lava.tres"),
	],
	[ # Cientista
		preload("res://resources/runes/common/rune_fluxo.tres"),
		preload("res://resources/runes/common/rune_queimadura.tres"),
		preload("res://resources/runes/common/rune_sopro.tres"),
	],
	[ # Cinzento
		preload("res://resources/runes/rare/rune_fenix.tres"),
		preload("res://resources/runes/uncommon/rune_trevas.tres"),
	],
	[ # Tempestuoso
		preload("res://resources/runes/rare/rune_eletricidade.tres"),
		preload("res://resources/runes/uncommon/rune_raio.tres"),
		preload("res://resources/runes/common/rune_chuva.tres"),
		preload("res://resources/runes/common/rune_redemoinho.tres"),
		preload("res://resources/runes/uncommon/rune_brisa.tres"),
	],
	[ # Alquímico
		preload("res://resources/runes/common/rune_labareda.tres"),
		preload("res://resources/runes/uncommon/rune_borbulhar.tres"),
		preload("res://resources/runes/uncommon/rune_plasma.tres"),
		preload("res://resources/runes/uncommon/rune_mudanca.tres"),
	],
	[ # Invernal
		preload("res://resources/runes/common/rune_fluxo.tres"),
		preload("res://resources/runes/uncommon/rune_gelo.tres"),
		preload("res://resources/runes/common/rune_pressao.tres"),
		preload("res://resources/runes/uncommon/rune_nuvem.tres"),
	],
]
