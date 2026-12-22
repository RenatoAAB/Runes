class_name SFXPlayer
extends Node

## Polyphonic one-shot player for UI / gameplay sound effects.
## Outputs to the "SFX" audio bus.

const VOICE_LIMIT := 16

var _active_ids: Array[int] = []
var _player: AudioStreamPlayer
var _playback: AudioStreamPlaybackPolyphonic


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.bus = &"SFX"
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = VOICE_LIMIT
	_player.stream = poly
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback() as AudioStreamPlaybackPolyphonic


## Fire-and-forget: plays an SFX stream once.
func play_sfx(stream: AudioStream, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not stream or not _playback:
		return
	var id := _playback.play_stream(stream, 0.0, volume_db, pitch)
	if id >= 0:
		if _active_ids.size() >= VOICE_LIMIT:
			_active_ids = _active_ids.filter(_playback.is_stream_playing)
		_active_ids.append(id)


func _exit_tree() -> void:
	release_voices(_playback, _active_ids)


## Godot 4.5 defers stop_stream until the next mix. Finish those requests
## synchronously at teardown so the polyphonic player releases all WAVs,
## even when the device has no further buffers to render.
static func release_voices(playback: AudioStreamPlaybackPolyphonic, ids: Array[int]) -> void:
	if not playback:
		return
	for id in ids:
		playback.stop_stream(id)
	ids.clear()
	AudioServer.lock()
	playback.mix_audio(1.0, 1)
	AudioServer.unlock()
	playback.stop()
