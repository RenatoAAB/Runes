extends Node
## Bordão. O coro acompanha a carga, cada unidade tem um ataque e só o
## contato com o cristal toca a reabsorção de Catedral.

const CHOIR := preload("res://resources/audio/relic_bordao/choir.res")
const CATHEDRAL := preload("res://resources/audio/relic_bordao/cathedral.res")
const EARTH := preload("res://resources/audio/relic_bordao/earth.res")
const FIRE := preload("res://resources/audio/relic_bordao/fire.res")
const FIRST_SPECIAL := 5
const BANK_SIZE := 25
const VOICES := 10

var _choir: AudioStreamPlayer
var _crystal: AudioStreamPlayer
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _level := 0.0
var _target := 0.0


func _ready() -> void:
	_choir = _player(CHOIR)
	_crystal = get_parent().get_node("Absorption")
	_crystal.stream = CATHEDRAL
	_crystal.bus = &"SFX"
	_crystal.volume_db = 0.0
	_crystal.pitch_scale = 1.0
	for i in VOICES:
		_voices.append(_player(null))
	set_process(false)


func _player(stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = &"SFX"
	add_child(player)
	return player


func start_spell() -> void:
	if not SoundManager.sfx_enabled:
		clear()
		return
	_target = 0.46
	if not _choir.playing:
		_level = 0.0
		_choir.volume_linear = 0.0
		_choir.play()
	set_process(true)


func strike(fire: bool, index: int, count: int) -> void:
	if not SoundManager.sfx_enabled or index < 0 or index >= count:
		return
	_target = 0.62 + 0.52 * (1.0 - exp(-float(index + 1) / 6.0))
	var special := count >= FIRST_SPECIAL and index == count - 1
	# A primeira série guarda unidades 1–25, a segunda, finais 5–25.
	# Acima de 25, prolonga a curva de carga com a última amostra do banco.
	var unit := mini(index, BANK_SIZE - 1)
	var slot := unit + (BANK_SIZE - FIRST_SPECIAL + 1 if special else 0)
	var bank: AudioStreamPlaylist = FIRE if fire else EARTH
	var voice := _voices[_next]
	_next = (_next + 1) % VOICES
	voice.stream = bank.get_list_stream(slot)
	var charge := 1.0 - exp(-float(index) / 6.4)
	var recorded := 1.0 - exp(-float(unit) / 6.4)
	voice.pitch_scale = (1.0 + 0.062 * charge) / (1.0 + 0.062 * recorded)
	voice.volume_linear = 1.0 if special else (0.9 + 0.33 * charge) / (0.9 + 0.33 * recorded)
	voice.play()
	SoundManager.cue_played.emit(&"relic_activate")


func release_spell() -> void:
	_target = 0.0


func crystal() -> void:
	clear()
	if SoundManager.sfx_enabled:
		_crystal.play()
		set_process(true)


func clear() -> void:
	set_process(false)
	_target = 0.0
	_level = 0.0
	_next = 0
	if _choir:
		_choir.stop()
		_crystal.stop()
	for voice in _voices:
		voice.stop()


func _process(delta: float) -> void:
	if not SoundManager.sfx_enabled:
		clear()
		return
	if not _choir.playing:
		if not _crystal.playing:
			set_process(false)
		return
	var seconds := 0.074 if _level < _target else 0.183
	_level = lerpf(_level, _target, 1.0 - exp(-delta / seconds))
	_choir.volume_linear = _level
	if _target == 0.0 and _level < 0.0001:
		_choir.stop()
		set_process(false)
