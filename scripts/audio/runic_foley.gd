extends RefCounted
## Material studies baked by bake_ritual_bank.py. Byte ranges refer to 16-bit
## mono PCM, stored without trimming or compression in a single imported WAV.
const ATLAS := "res://resources/audio/ritual/actions.wav"
const VOICES := {
# Begin PCM index
	&"drag_start": Vector2i(0, 8704),
	&"drop_success": Vector2i(8704, 21056),
	&"drop_fail": Vector2i(21056, 31296),
	&"purchase_success": Vector2i(31296, 48192),
	&"rune_destroy": Vector2i(48192, 67392),
	&"rune_swap": Vector2i(67392, 83648),
	&"rune_fuse": Vector2i(83648, 107648),
	&"rune_shift": Vector2i(107648, 120192),
	&"petrify_set": Vector2i(120192, 144384),
	&"petrify_break": Vector2i(144384, 168064),
	&"stone_resist": Vector2i(168064, 182016),
	&"read_earth": Vector2i(182016, 192256),
	&"purchase_fail": Vector2i(192256, 204672),
	&"bag_full": Vector2i(204672, 216192),
	&"condition_miss": Vector2i(216192, 222976),
	&"rotate": Vector2i(222976, 229952),
	&"socket_ready": Vector2i(229952, 237568),
	&"socket_open": Vector2i(237568, 259776),
	&"socket_crack": Vector2i(259776, 277824),
	&"modifier_fit": Vector2i(277824, 291328),
	&"modifier_release": Vector2i(291328, 302848),
	&"purchase_piece": Vector2i(302848, 323840),
	&"purchase_modifier": Vector2i(323840, 345600),
	&"mount_reject": Vector2i(345600, 357696),
	&"machine_awake": Vector2i(357696, 383680),
	&"level_reset": Vector2i(383680, 404288),
	&"overclock": Vector2i(404288, 445248),
	&"lift_gear": Vector2i(445248, 453312),
	&"set_gear": Vector2i(453312, 463296),
	&"reroll": Vector2i(463296, 506240),
	&"offer_emerge": Vector2i(506240, 521536),
	&"sell_item": Vector2i(521536, 544448),
	&"water_ring": Vector2i(544448, 557312),
	&"water_in": Vector2i(557312, 589312),
	&"water_out": Vector2i(589312, 614144),
	&"read_water": Vector2i(614144, 623360),
	&"battle_start": Vector2i(623360, 667648),
	&"blood_drip": Vector2i(667648, 687360),
	&"heat_ignite": Vector2i(687360, 705024),
	&"heat_rise": Vector2i(705024, 723264),
	&"heat_bonus": Vector2i(723264, 738496),
	&"heat_release": Vector2i(738496, 757888),
	&"heat_store": Vector2i(757888, 775104),
	&"oil_burn": Vector2i(775104, 795776),
	&"read_fire": Vector2i(795776, 806336),
	&"turn_page": Vector2i(806336, 821120),
	&"practice_open": Vector2i(821120, 842048),
	&"objective_ink": Vector2i(842048, 852864),
	&"lesson_reset": Vector2i(852864, 868288),
	&"ledger_open": Vector2i(868288, 889856),
	&"run_close": Vector2i(889856, 909952),
	&"folio_shift": Vector2i(909952, 920256),
	&"nib_touch": Vector2i(920256, 925952),
	&"seal": Vector2i(925952, 958080),
	&"purchase_relic": Vector2i(958080, 1001280),
	&"relic_activate": Vector2i(1001280, 1035648),
	&"relic_fit": Vector2i(1035648, 1060864),
	&"relic_release": Vector2i(1060864, 1082560),
	&"lift_relic": Vector2i(1082560, 1094976),
	&"set_relic": Vector2i(1094976, 1107712),
	&"rune_create": Vector2i(1107712, 1129984),
	&"infinite_loop": Vector2i(1129984, 1163968),
	&"mana_gain": Vector2i(1163968, 1202368),
	&"mana_spent": Vector2i(1202368, 1225408),
	&"chamber_wake": Vector2i(1225408, 1287872),
	&"run_open": Vector2i(1287872, 1325568),
	&"practice_free": Vector2i(1325568, 1355904),
	&"level_clear": Vector2i(1355904, 1393792),
	&"level_loss": Vector2i(1393792, 1439680),
	&"run_won": Vector2i(1439680, 1506880),
	&"rare_offer": Vector2i(1506880, 1530240),
	&"interest_band": Vector2i(1530240, 1544128),
	&"interest_paid": Vector2i(1544128, 1568704),
	&"residue_set": Vector2i(1568704, 1586368),
	&"residue_take": Vector2i(1586368, 1601024),
	&"anomaly_set": Vector2i(1601024, 1625216),
	&"anomaly_take": Vector2i(1625216, 1668736),
	&"anomaly_clear": Vector2i(1668736, 1690624),
	&"soul_release": Vector2i(1690624, 1721344),
	&"soul_take": Vector2i(1721344, 1744320),
	&"read_air": Vector2i(1744320, 1755520),
	&"read_soul": Vector2i(1755520, 1768896),
	&"read_back": Vector2i(1768896, 1781440),
	&"mark_restore": Vector2i(1781440, 1799680),
	&"charge_shift": Vector2i(1799680, 1815104),
	&"rune_copy": Vector2i(1815104, 1836480),
	&"rune_rebirth": Vector2i(1836480, 1869312),
# End PCM index
}

## Read the PCM once, then slice on complete sample boundaries. The loaded
## atlas is released after building the cache. Format and rate are part of the bake.
static func read_pcm() -> PackedByteArray:
	var atlas := load(ATLAS) as AudioStreamWAV
	if not atlas or atlas.format != AudioStreamWAV.FORMAT_16_BITS or atlas.stereo or atlas.mix_rate != 32000:
		push_error("The ritual sound bank requires uncompressed 16-bit mono PCM at 32 kHz.")
		return PackedByteArray()
	return atlas.data

static func render(id: StringName, pcm := PackedByteArray()) -> AudioStreamWAV:
	if not VOICES.has(id):
		return null
	if pcm.is_empty():
		pcm = read_pcm()
	var bounds: Vector2i = VOICES[id]
	if bounds.y > pcm.size():
		return null
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = 32000
	clip.resource_name = id
	clip.data = pcm.slice(bounds.x, bounds.y)
	return clip
