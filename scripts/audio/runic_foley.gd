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
	&"objective_ink": Vector2i(806336, 817152),
	&"lesson_reset": Vector2i(817152, 832576),
	&"run_close": Vector2i(832576, 852672),
	&"seal": Vector2i(852672, 884800),
	&"purchase_relic": Vector2i(884800, 928000),
	&"relic_activate": Vector2i(928000, 962368),
	&"relic_fit": Vector2i(962368, 987584),
	&"relic_release": Vector2i(987584, 1009280),
	&"lift_relic": Vector2i(1009280, 1021696),
	&"set_relic": Vector2i(1021696, 1034432),
	&"rune_create": Vector2i(1034432, 1056704),
	&"infinite_loop": Vector2i(1056704, 1090688),
	&"mana_gain": Vector2i(1090688, 1129088),
	&"mana_spent": Vector2i(1129088, 1152128),
	&"chamber_wake": Vector2i(1152128, 1214592),
	&"run_open": Vector2i(1214592, 1252288),
	&"practice_free": Vector2i(1252288, 1282624),
	&"level_clear": Vector2i(1282624, 1320512),
	&"level_loss": Vector2i(1320512, 1366400),
	&"run_won": Vector2i(1366400, 1433600),
	&"rare_offer": Vector2i(1433600, 1456960),
	&"interest_band": Vector2i(1456960, 1470848),
	&"interest_paid": Vector2i(1470848, 1495424),
	&"residue_set": Vector2i(1495424, 1513088),
	&"residue_take": Vector2i(1513088, 1527744),
	&"anomaly_set": Vector2i(1527744, 1551936),
	&"anomaly_take": Vector2i(1551936, 1595456),
	&"anomaly_clear": Vector2i(1595456, 1617344),
	&"soul_release": Vector2i(1617344, 1648064),
	&"soul_take": Vector2i(1648064, 1671040),
	&"read_air": Vector2i(1671040, 1682240),
	&"read_soul": Vector2i(1682240, 1695616),
	&"read_back": Vector2i(1695616, 1708160),
	&"mark_restore": Vector2i(1708160, 1726400),
	&"charge_shift": Vector2i(1726400, 1741824),
	&"rune_copy": Vector2i(1741824, 1763200),
	&"rune_rebirth": Vector2i(1763200, 1796032),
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
