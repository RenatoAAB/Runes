extends SceneTree
## Exercise the live bank and shop in the same isolated profile as the UI suites.
var checks := 0
var failures := 0
var heard: Array[StringName] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(1)
		return
	var audio := root.get_node("SoundManager")
	# Two quick crossfades reuse channel A before its old fade has ended.
	var ambient := AmbientPlayer.new()
	ambient.ambient_config = AmbientConfig.new()
	ambient.ambient_config.fade_in_duration = 0.02
	ambient.ambient_config.fade_out_duration = 0.08
	root.add_child(ambient)
	var clip := AudioStreamWAV.new()
	var silence := PackedByteArray()
	silence.resize(44100)
	clip.data = silence
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = 22050
	clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	clip.loop_end = 22050
	ambient.play_track(clip)
	ambient.crossfade_to(clip)
	ambient.crossfade_to(clip)
	await create_timer(0.16).timeout
	check(ambient._get_active_player().playing and not ambient._get_inactive_player().playing,
		"A previous fade cannot stop a reused channel")
	ambient.attenuate(-40.0)
	ambient.stop_track()
	await create_timer(0.16).timeout
	check(not ambient._get_active_player().playing and not ambient._attenuated,
		"Leaving a board clears attenuation and completes the fade")
	ambient.free()
	var begin := Time.get_ticks_usec()
	var pcm: PackedByteArray = audio.Foley.read_pcm()
	var cursor := 0
	for key: StringName in audio.Foley.VOICES:
		var bounds: Vector2i = audio.Foley.VOICES[key]
		var original: AudioStreamWAV = audio.Foley.render(key, pcm)
		check(bounds.x == cursor and bounds.y > cursor and original != null
			and original.get_length() > 0 and original.data.size() == bounds.y - bounds.x,
			"Complete, aligned PCM range for " + key)
		cursor = bounds.y
	check(cursor == pcm.size(), "The entire atlas is assigned to playable events")
	print("PCM bank read and split in ", Time.get_ticks_usec() - begin, " us")
	for removed in [&"turn_page", &"folio_shift", &"nib_touch", &"ledger_open", &"practice_open"]:
		check(not audio.Foley.VOICES.has(removed), "Leaf cue removed from bank: " + removed)
	var bank: ElementSoundBank = audio.element_bank
	var streams := {}
	for element in [GameEnums.Element.FIRE, GameEnums.Element.WATER, GameEnums.Element.EARTH,
			GameEnums.Element.AIR, GameEnums.Element.SPIRIT]:
		var note: AudioStream = audio.runic_symphony._get_stream_for_element(element)
		check(note != null and note == bank.get_sound_for_element(element) and note.get_length() > 0,
			"The symphony uses the authored element voice " + str(element))
		streams[note] = true
	check(streams.size() == 5, "Five different voices preserve the elemental chord")
	# Pitch variation belongs to physical gestures, never to the score or
	# musical playback. Check the full cycle, including the wrap-around.
	for action: StringName in audio.TOUCHES:
		var last := 0.0
		var varied := true
		for i in audio.VARIATIONS.size() + 1:
			var pitch: float = audio._touch_pitch(action)
			varied = varied and absf(pitch - 1.0) <= 0.016 and not is_equal_approx(pitch, last)
			last = pitch
		check(varied and audio.Foley.VOICES.has(action), "Small pitch steps on a real cue: " + action)
	audio._variation.clear()
	var first: float = audio._touch_pitch(&"drop_success")
	for i in audio.VARIATIONS.size() - 1:
		audio._touch_pitch(&"rotate")
	check(not is_equal_approx(first, audio._touch_pitch(&"drop_success")), "Rotating pieces cannot restart the stone sequence")
	for fixed in [&"battle_start", &"relic_activate", &"anomaly_take", &"seal"]:
		check(audio._touch_pitch(fixed) == 1.0, "Tuned sounds keep a fixed reference: " + fixed)
	check(bank.calculate_pitch(1) == 1.0 and bank.calculate_pitch(19) == 1.0, "Chains do not transpose the elemental melody")
	audio._variation.clear()
	var board: MainController = load("res://scenes/main.tscn").instantiate()
	root.add_child(board)
	current_scene = board
	await process_frame
	await process_frame
	var shop: ShopManager = board.get_shop_manager()
	var stats := root.get_node("Stats")
	var listen := func(id: StringName): heard.append(id)
	audio.cue_played.connect(listen)
	var previous: bool = audio.sfx_enabled
	audio.sfx_enabled = true
	stats.run.money = 200
	shop.set_seed(813)
	shop.refresh_shop(1)
	shop.available_modifiers.assign([load("res://resources/slot_modifiers/slot_igniter.tres")])
	shop.available_relics.assign([load("res://resources/relics/relic_inferno.tres")])
	shop.available_pieces.assign([load("res://resources/slot_pieces/piece_single.tres")])
	for pair in [[&"buy_rune", &"purchase_success"], [&"buy_piece", &"purchase_piece"],
			[&"buy_modifier", &"purchase_modifier"], [&"buy_relic", &"purchase_relic"]]:
		heard.clear()
		var bought: Variant = shop.call(pair[0], 0)
		check(heard.count(&"mana_spent") == 1 and not heard.has(&"anomaly_take"), "Paid purchase moves powder once")
		var purchases := heard.filter(func(id: StringName): return id.begins_with("purchase_"))
		check(bought != null and purchases.size() == 1 and purchases[0] == pair[1],
			"One material-specific purchase sound for " + str(pair[0]))
	heard.clear()
	check(shop.reroll_with_current_probabilities() and heard.count(&"reroll") == 1,
		"Neutral pedestal uses the pool wash")
	heard.clear()
	stats.run.money = 0
	var before := shop.available_runes.size()
	check(shop.buy_rune(0) == null and shop.available_runes.size() == before
		and heard.count(&"purchase_fail") == 1 and not heard.has(&"purchase_success") and not heard.has(&"mana_spent"),
		"Insufficient Mana never produces a stone purchase")
	heard.clear()
	var sequence_at_mute: Dictionary = audio._variation.duplicate()
	audio.sfx_enabled = false
	audio.play_cue(&"battle_start")
	audio.play_detail(&"blood_drip")
	audio.begin_drag({"item_type":"piece"})
	audio.end_drag(false)
	check(heard.is_empty(), "Muted contacts, accents and ritual stay silent")
	check(audio._variation == sequence_at_mute, "Silent touches do not advance the pitch sequence")
	audio.sfx_enabled = previous
	audio.cue_played.disconnect(listen)
	board.queue_free()
	await process_frame
	await process_frame
	print("AUDIO MATERIALS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
