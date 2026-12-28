extends Node

## Central audio coordinator (Autoload).
## Listens to EventBus/GameManager/ShopManager signals and dispatches audio
## to its child players: RunicSymphony, SFXPlayer, AmbientPlayer.
## Supports two battle audio modes: SYMPHONY and BATTLE_TRACK.

signal cue_played(id: StringName)

const Foley := preload("res://scripts/audio/runic_foley.gd")
var _sounds := {}
var _trade: StringName = &"purchase_success"
var _sold_at := -1
var _last_powder := -1000
var _detail_at := {}
var _detail_frame := -1
var _detail_count := 0
var _drag_kind := ""
# Each repeated physical gesture keeps its own sequence. Interleaving another
# action cannot return the next contact to the exact same pitch.
const VARIATIONS := [1.0, 0.988, 1.007, 0.995, 1.014, 0.985, 1.004, 0.991, 1.011]
const TOUCHES := [
	&"mana_gain", &"mana_spent",
	&"drag_start", &"drop_success", &"drop_fail", &"rotate",
	&"objective_ink", &"reroll", &"purchase_success", &"socket_ready",
	&"socket_open", &"modifier_fit", &"water_ring", &"blood_drip", &"lift_gear",
	&"set_gear", &"socket_crack", &"stone_resist", &"purchase_piece", &"purchase_modifier",
	&"rune_swap", &"rune_shift", &"petrify_set", &"petrify_break", &"sell_item",
	&"offer_emerge", &"read_earth", &"read_water", &"read_fire", &"oil_burn",
]
var _variation: Dictionary[StringName, int] = {}
const SOFT_DETAILS := [&"mark_restore", &"charge_shift", &"rune_shift", &"rune_copy",
		&"rune_rebirth", &"machine_awake", &"condition_miss", &"stone_resist"]


enum BattleAudioMode {
	SYMPHONY,      ## Runic symphony IS the battle music (elemental chords)
	BATTLE_TRACK   ## Dedicated battle music + simple ticks per rune
}

# ---------------------------------------------------------------------------
# Exports
# ---------------------------------------------------------------------------
@export var element_bank: ElementSoundBank
@export var sfx_bank: SFXBank
@export var ambient_config: AmbientConfig
@export var reading_pace: ReadingPaceConfig

@export_group("Volume")
@export var master_volume: float = 1.0
@export var music_volume: float = 1.0
@export var sfx_volume: float = 1.0

@export_group("Toggles")
@export var symphony_enabled: bool = true
@export var sfx_enabled: bool = true
@export var ambient_enabled: bool = true
@export var battle_audio_mode: BattleAudioMode = BattleAudioMode.SYMPHONY

# ---------------------------------------------------------------------------
# Child players (created at runtime)
# ---------------------------------------------------------------------------
var runic_symphony: RunicSymphony
var sfx_player: SFXPlayer
var ambient_player: AmbientPlayer

# ---------------------------------------------------------------------------
# Cached references
# ---------------------------------------------------------------------------
var _event_bus: Node
var _game_manager: Node
var _panel_manager: Node
var _shop_manager: Node

## Currently connected Reader instance (changes per-panel)
var _connected_reader: Reader

## True once some rune has sounded during the current reader step.
## Used to decide between cutting the previous note and stacking a chord.
var _step_has_sound: bool = false


func _ready() -> void:
	# Try to load default resources if none assigned
	if not element_bank:
		element_bank = load("res://resources/audio/element_bank_default.tres") as ElementSoundBank
	if not sfx_bank:
		sfx_bank = load("res://resources/audio/sfx_bank_default.tres") as SFXBank
	if not ambient_config:
		ambient_config = load("res://resources/audio/ambient_config_default.tres") as AmbientConfig
	if not reading_pace:
		reading_pace = load("res://resources/audio/reading_pace_default.tres") as ReadingPaceConfig

	# Keep authored resources untouched and prefer any supplied audio.
	var pcm := Foley.read_pcm()
	for id: StringName in Foley.VOICES:
		var authored := sfx_bank.get_sfx(id) if sfx_bank else null
		_sounds[id] = authored if authored else Foley.render(id, pcm)
	element_bank = preload("res://scripts/audio/local_audio_lab.gd").apply(_sounds, element_bank)
	_create_child_players()
	_load_volume_settings()
	# The entrance has no managers. Bind each playable board when it is ready,
	# including a fresh board after restarting a practice lesson.
	get_tree().node_added.connect(_watch_board)
	# Defer signal connections so all autoloads/managers are ready
	call_deferred("_connect_signals")
	# Apply initial volumes
	_apply_bus_volumes()


## Switches between SYMPHONY and BATTLE_TRACK mode at runtime.
func set_battle_audio_mode(mode: BattleAudioMode) -> void:
	battle_audio_mode = mode


# ---------------------------------------------------------------------------
# Internal setup
# ---------------------------------------------------------------------------

func _create_child_players() -> void:
	# Runic Symphony
	runic_symphony = RunicSymphony.new()
	runic_symphony.name = "RunicSymphony"
	runic_symphony.element_bank = element_bank
	runic_symphony.reading_pace = reading_pace
	add_child(runic_symphony)

	# SFX Player
	sfx_player = SFXPlayer.new()
	sfx_player.name = "SFXPlayer"
	add_child(sfx_player)

	# Ambient Player
	ambient_player = AmbientPlayer.new()
	ambient_player.name = "AmbientPlayer"
	ambient_player.ambient_config = ambient_config
	add_child(ambient_player)


func _connect_signals() -> void:
	# EventBus
	_event_bus = get_node_or_null("/root/EventBus")
	if _event_bus:
		_safe_connect(_event_bus, "economy_transaction", _on_economy)
		_safe_connect(_event_bus, "battle_started", _on_battle_started)
		_safe_connect(_event_bus, "battle_ended", _on_battle_ended)
		_safe_connect(_event_bus, "rune_destroyed", _on_rune_destroyed)
		_safe_connect(_event_bus, "rune_created", _on_rune_created)
		_safe_connect(_event_bus, "relic_activated", _on_relic_activated)
		_safe_connect(_event_bus, "infinite_loop_detected", _on_infinite_loop)
		_safe_connect(_event_bus, "slot_read", _on_slot_read)
		_safe_connect(_event_bus, "rune_activation_started", _on_rune_activation_started)

	# GameManager (may not exist immediately; retry once after a short delay)
	_game_manager = get_tree().get_first_node_in_group("game_manager")
	if _game_manager:
		_safe_connect(_game_manager, "phase_changed", _on_phase_changed)

	# PanelManager
	_panel_manager = get_tree().get_first_node_in_group("panel_manager")
	if _panel_manager:

		_safe_connect(_panel_manager, "panel_battle_started", _on_panel_battle_started)

	# ShopManager
	_shop_manager = _find_node_by_class("ShopManager")
	if _shop_manager:
		_safe_connect(_shop_manager, "transaction_completed", _on_transaction_completed)
		_safe_connect(_shop_manager, "insufficient_funds", _on_insufficient_funds)

	# If managers weren't found yet, try again next frame (scene may still be loading)
	if not _game_manager or not _panel_manager:
		get_tree().process_frame.connect(_retry_connect, CONNECT_ONE_SHOT)


func _retry_connect() -> void:
	if not _game_manager:
		_game_manager = get_tree().get_first_node_in_group("game_manager")
		if _game_manager:
			_safe_connect(_game_manager, "phase_changed", _on_phase_changed)

	if not _panel_manager:
		_panel_manager = get_tree().get_first_node_in_group("panel_manager")
		if _panel_manager:

			_safe_connect(_panel_manager, "panel_battle_started", _on_panel_battle_started)

	if not _shop_manager:
		_shop_manager = _find_node_by_class("ShopManager")
		if _shop_manager:
			_safe_connect(_shop_manager, "transaction_completed", _on_transaction_completed)
			_safe_connect(_shop_manager, "insufficient_funds", _on_insufficient_funds)


func _watch_board(node: Node) -> void:
	if node is MainController:
		node.initialization_complete.connect(_retry_connect, CONNECT_ONE_SHOT)
		node.tree_exiting.connect(_release_board, CONNECT_ONE_SHOT)


func _release_board() -> void:
	_variation.clear()
	_detail_at.clear()
	_drag_kind = ""
	_sold_at = -1
	_trade = &"purchase_success"
	_last_powder = -1000
	_bind_reader(null)
	runic_symphony.stop_current_sound()
	ambient_player.stop_track()
	_game_manager = null
	_panel_manager = null
	_shop_manager = null


func _find_node_by_class(class_name_str: String) -> Node:
	# Walk the tree looking for the named node added as child of MainController
	var main = get_tree().get_first_node_in_group("main_controller")
	if main:
		for child in main.get_children():
			if child.name == class_name_str:
				return child
	return null


func _safe_connect(source: Object, signal_name: StringName, callable: Callable) -> void:
	if source.has_signal(signal_name) and not source.is_connected(signal_name, callable):
		source.connect(signal_name, callable)


## Bind to the Reader from the currently active panel.
func _bind_reader(panel: Object) -> void:
	# Disconnect old reader
	if _connected_reader:
		if _connected_reader.step_started.is_connected(_on_step_started):
			_connected_reader.step_started.disconnect(_on_step_started)
		if _connected_reader.step_completed.is_connected(_on_step_completed):
			_connected_reader.step_completed.disconnect(_on_step_completed)
		if _connected_reader.rune_skipped.is_connected(_on_rune_skipped):
			_connected_reader.rune_skipped.disconnect(_on_rune_skipped)
		_connected_reader = null

	if panel == null:
		return

	var reader_ref = panel.get("reader") as Reader
	if reader_ref:
		_connected_reader = reader_ref
		_connected_reader.step_started.connect(_on_step_started)
		_connected_reader.step_completed.connect(_on_step_completed)
		_connected_reader.rune_skipped.connect(_on_rune_skipped)


func _get_active_grid_manager() -> GridManager:
	if _connected_reader and _connected_reader.grid_manager:
		return _connected_reader.grid_manager
	if _panel_manager and _panel_manager.has_method("get_active_panel"):
		var panel = _panel_manager.get_active_panel()
		if panel:
			return panel.grid_manager
	return null


# ---------------------------------------------------------------------------
# Volume helpers
# ---------------------------------------------------------------------------

func _apply_bus_volumes() -> void:
	_set_bus_volume("Master", master_volume)
	_set_bus_volume("Music", music_volume)
	_set_bus_volume("SFX", sfx_volume)


func set_master_volume(linear: float) -> void:
	master_volume = clampf(linear, 0.0, 1.0)
	_set_bus_volume("Master", master_volume)
	_save_volume_settings()


func set_music_volume(linear: float) -> void:
	music_volume = clampf(linear, 0.0, 1.0)
	_set_bus_volume("Music", music_volume)
	_save_volume_settings()


func set_sfx_volume(linear: float) -> void:
	sfx_volume = clampf(linear, 0.0, 1.0)
	_set_bus_volume("SFX", sfx_volume)
	_save_volume_settings()


func _set_bus_volume(bus_name: String, linear: float) -> void:
	var idx = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	if linear <= 0.0:
		AudioServer.set_bus_mute(idx, true)
	else:
		AudioServer.set_bus_mute(idx, false)
		AudioServer.set_bus_volume_db(idx, linear_to_db(linear))


# ===========================================================================
# Signal handlers — Reader step events (connected per-panel)
# ===========================================================================

## Reader entered a slot. Only empty slots make noise here — runes are handled by
## _on_rune_activation_started, so an exhausted/disabled rune stays silent.
func _on_step_started(coord: Vector2i) -> void:
	_step_has_sound = false

	var gm = _get_active_grid_manager()
	if not gm:
		return

	var slot = gm.get_slot(coord)
	if not slot:
		return

	if slot.is_empty():
		if sfx_bank and sfx_bank.play_empty_slot_sound and sfx_bank.empty_slot_tick:
			_play_sfx(sfx_bank.empty_slot_tick)


## A rune actually started activating — this is what makes sound.
## Fired for every activation source: reader step, triggered activation,
## simultaneous batch and connector chain.
func _on_rune_activation_started(_slot: GridSlot, rune: RuneInstance, _batch_id: int) -> void:
	if not rune:
		return

	var activation_count: int = 0
	if _connected_reader:
		activation_count = _connected_reader._activation_count

	match battle_audio_mode:
		BattleAudioMode.SYMPHONY:
			if symphony_enabled and runic_symphony:
				# The first activation of a step cuts the previous note; extra
				# activations in the same step stack into a chord.
				runic_symphony.play_rune_sound(rune, activation_count, _step_has_sound)
		BattleAudioMode.BATTLE_TRACK:
			# One beat per step: chained activations don't machine-gun the tick
			if not _step_has_sound and sfx_bank and sfx_bank.rune_beat_tick:
				_play_sfx(sfx_bank.rune_beat_tick)

	_step_has_sound = true


## The reader passed a rune that could not activate (exhausted, disabled, skipped).
## Silent by default; opt-in via SFXBank.play_inert_rune_sound.
func _on_rune_skipped(_coord: Vector2i, _rune: RuneInstance, _reason: StringName) -> void:
	if sfx_bank and sfx_bank.play_inert_rune_sound and sfx_bank.inert_rune_tick:
		_play_sfx(sfx_bank.inert_rune_tick)


func _on_step_completed(_coord: Vector2i) -> void:
	if battle_audio_mode == BattleAudioMode.SYMPHONY and runic_symphony:
		runic_symphony.stop_current_sound()


# ===========================================================================
# Signal handlers — EventBus
# ===========================================================================

func _on_battle_started(_panel_count: int) -> void:
	# Bind to the reader of the active panel
	if _panel_manager and _panel_manager.has_method("get_active_panel"):
		_bind_reader(_panel_manager.get_active_panel())

	play_cue(&"battle_start")

	match battle_audio_mode:
		BattleAudioMode.SYMPHONY:
			if ambient_player and ambient_config:
				ambient_player.attenuate(ambient_config.battle_attenuation_db)
		BattleAudioMode.BATTLE_TRACK:
			if ambient_player and ambient_config:
				ambient_player.attenuate(ambient_config.battle_attenuation_db)
				if ambient_config.battle_track:
					ambient_player.play_track(ambient_config.battle_track)


func _on_battle_ended(total_score: int, target_score: int, victory: bool) -> void:
	# Stop ongoing symphony sounds
	if runic_symphony:
		runic_symphony.stop_current_sound()

	# Disconnect current reader
	_bind_reader(null)

	# Stop battle track if playing
	if battle_audio_mode == BattleAudioMode.BATTLE_TRACK and ambient_player:
		ambient_player.stop_track()
	elif ambient_player:
		ambient_player.restore_volume()

	# Play victory/defeat sting
	if sfx_enabled and not (_game_manager and _game_manager.is_in_group("practice_game")):
		if victory and ambient_config and ambient_config.victory_sting:
			_play_sfx(ambient_config.victory_sting)
		elif not victory and ambient_config and ambient_config.defeat_sting:
			_play_sfx(ambient_config.defeat_sting)


func _on_rune_destroyed(_slot, _rune) -> void:
	play_cue(&"rune_destroy")


func _on_rune_created(_slot, _rune) -> void:
	play_cue(&"rune_create")


func _on_relic_activated(_event) -> void:
	if not _event or not _event.get_meta("has_unit_presentation", false):
		play_cue(&"relic_activate")


func _on_infinite_loop(_event) -> void:
	play_cue(&"infinite_loop")


func _on_slot_read(event) -> void:
	# Score pop with dynamic pitch
	if not sfx_enabled or not sfx_bank or not sfx_bank.score_pop:
		return
	if event and not event.was_empty and not event.was_disabled:
		var score_delta: int = event.score_after - event.score_before
		if score_delta > 0:
			# Pitch proportional to score delta (subtle variation)
			var pitch := clampf(1.0 + float(score_delta) / 200.0, 0.8, 1.6)
			_play_sfx(sfx_bank.score_pop, 0.0, pitch)


# ===========================================================================
# Signal handlers — GameManager
# ===========================================================================

func _on_phase_changed(new_phase) -> void:
	if not ambient_enabled or not ambient_player:
		return
	match new_phase:
		GameEnums.GamePhase.PLANNING:
			if ambient_config and ambient_config.planning_track:
				ambient_player.crossfade_to(ambient_config.planning_track)
		GameEnums.GamePhase.REWARD, GameEnums.GamePhase.UPGRADE:
			if ambient_config and ambient_config.shop_track:
				ambient_player.crossfade_to(ambient_config.shop_track)
			elif ambient_config and ambient_config.planning_track:
				ambient_player.crossfade_to(ambient_config.planning_track)

	# Phase transition SFX
	if sfx_enabled and sfx_bank and sfx_bank.phase_transition:
		_play_sfx(sfx_bank.phase_transition)


# ===========================================================================
# Signal handlers — PanelManager
# ===========================================================================

func _on_panel_battle_started(panel_index: int) -> void:
	if _panel_manager and _panel_manager.has_method("get_panel"):
		var panel = _panel_manager.get_panel(panel_index)
		_bind_reader(panel)


# ===========================================================================
# Signal handlers — ShopManager
# ===========================================================================

func _on_economy(event: EconomyEvent) -> void:
	# One voice per real balance change. Keep the shop material under the powder.
	if event.amount > 0 and event.balance_after > event.balance_before and event.source != &"starting_bonus":
		var now := Time.get_ticks_msec()
		if now - _last_powder >= 100:
			_last_powder = now
			play_cue(&"mana_gain")
	elif event.amount < 0 and event.balance_after < event.balance_before:
		if event.transaction_type == EconomyEvent.TransactionType.COST and event.source == &"mana_anomaly":
			play_cue(&"anomaly_take")
		else:
			play_cue(&"mana_spent")

	if event.transaction_type == EconomyEvent.TransactionType.SHOP_SELL:
		# Sales at the fountain bypass ShopManager.transaction_completed.
		_sold_at = Engine.get_process_frames()
		play_cue(&"sell_item")
	elif event.transaction_type == EconomyEvent.TransactionType.SHOP_PURCHASE:
		_sold_at = -1
		var reason := String(event.source)
		if reason.begins_with("pedestal_") or reason.begins_with("scroll_"):
			_trade = &"reroll"
		elif reason == "overclock_machinery":
			_trade = &"overclock"
		elif reason.begins_with("shop_piece_"):
			_trade = &"purchase_piece"
		elif reason.begins_with("shop_modifier_"):
			_trade = &"purchase_modifier"
		elif reason.begins_with("shop_relic_"):
			_trade = &"purchase_relic"
		elif reason in ["relic_seal", "relic_unseal"]:
			_trade = &"seal"
		else:
			_trade = &"purchase_success"

func _on_transaction_completed(success: bool, _message: String) -> void:
	if success and _sold_at != Engine.get_process_frames():
		play_cue(_trade)
	_trade = &"purchase_success"


func _on_insufficient_funds(_cost: int, _balance: int) -> void:
	play_cue(&"purchase_fail")


# ===========================================================================
# Convenience
# ===========================================================================

func begin_drag(data: Variant) -> void:
	_drag_kind = str(data.get("item_type", "")) if data is Dictionary else ""
	_contact(&"drag_start")

func end_drag(accepted: bool) -> void:
	_contact(&"drop_success" if accepted else &"drop_fail")
	_drag_kind = ""

func _contact(action: StringName) -> void:
	if not sfx_enabled:
		return
	var lifting := action == &"drag_start"
	var stream_id := action
	if _drag_kind in ["piece", "modifier"]:
		stream_id = &"lift_gear" if lifting else &"set_gear"
	elif _drag_kind == "relic":
		stream_id = &"lift_relic" if lifting else &"set_relic"
	# Installation has a separate mechanical or ethereal response. Keep the
	# hand contact underneath it, especially when selling into the fountain.
	var quiet := not lifting and (action != stream_id or _sold_at == Engine.get_process_frames())
	_play_sfx(_sounds[stream_id], -10.0 if quiet else -2.0, _touch_pitch(stream_id))
	cue_played.emit(action)

func _touch_pitch(action: StringName) -> float:
	# No gameplay RNG. Notes, the crystal and ritual downbeat keep their tuning.
	if action not in TOUCHES:
		return 1.0
	var index: int = _variation.get(action, posmod(hash(action), VARIATIONS.size()))
	_variation[action] = (index + 1) % VARIATIONS.size()
	return VARIATIONS[index]

func play_cue(id: StringName) -> void:
	if sfx_enabled and _sounds.has(id):
		_play_sfx(_sounds[id], -2.5 if id == &"battle_start" else -1.0, _touch_pitch(id))
		cue_played.emit(id)

## Keep short textures under the main rune note. Limit coincident accents
## during chains without delaying the reader or emitting a cue while muted.
func play_detail(id: StringName) -> void:
	if not sfx_enabled or not _sounds.has(id):
		return
	var now := Time.get_ticks_msec()
	var soft := id in SOFT_DETAILS or id.begins_with("read_") or id.begins_with("residue_") or id.begins_with("heat_")
	var repeat_ms := 135 if soft or id in [&"socket_ready", &"water_ring", &"rare_offer"] else 0
	if repeat_ms > 0 and now - int(_detail_at.get(id, -1000)) < repeat_ms:
		return
	var frame := Engine.get_process_frames()
	if _detail_frame != frame:
		_detail_frame = frame
		_detail_count = 0
	if soft and _detail_count >= 2:
		return
	_detail_at[id] = now
	if soft:
		_detail_count += 1
	_play_sfx(_sounds[id], -13.0 if soft else -7.0, _touch_pitch(id))
	cue_played.emit(id)


func _play_sfx(stream: AudioStream, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if sfx_player:
		sfx_player.play_sfx(stream, volume_db, pitch)


# ===========================================================================
# Volume persistence
# ===========================================================================

const SETTINGS_PATH := "user://settings.cfg"

func _save_volume_settings() -> void:
	var cfg := ConfigFile.new()
	# Load existing file first to preserve other sections
	cfg.load(SETTINGS_PATH)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "battle_audio_mode", battle_audio_mode)
	cfg.save(SETTINGS_PATH)


func _load_volume_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	master_volume = cfg.get_value("audio", "master_volume", master_volume)
	music_volume = cfg.get_value("audio", "music_volume", music_volume)
	sfx_volume = cfg.get_value("audio", "sfx_volume", sfx_volume)
	var saved_mode = cfg.get_value("audio", "battle_audio_mode", battle_audio_mode)
	if saved_mode is int:
		battle_audio_mode = saved_mode as BattleAudioMode
