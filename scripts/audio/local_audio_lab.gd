extends RefCounted
## Local audition only. The original bank stays in memory unless a checked WAV
## is selected. The editor reads the selection once at game startup.
const ROOT := "res://runes_audio_lab/"
const NOTES := ["fire", "water", "earth", "air", "spirit"]
const MAX_BYTES := 44 + 32000 * 2 * 12

static func load_clip(id: String) -> AudioStreamWAV:
	var pointer := ROOT + id + ".txt"
	if not FileAccess.file_exists(pointer):
		return null
	var choice := FileAccess.open(pointer, FileAccess.READ)
	if not choice or choice.get_length() > 68:
		return null
	var digest := choice.get_as_text().strip_edges()
	if digest == "original":
		return null
	if digest.length() != 64 or not digest.is_valid_hex_number(false) or digest.contains("+") or digest.contains("-"):
		return null
	var path := ROOT + id + "-" + digest + ".wav"
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() <= 44 or file.get_length() > MAX_BYTES:
		return null
	var bytes := file.get_buffer(file.get_length())
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	if hash.finish().hex_encode() != digest:
		return null
	if bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 16).get_string_from_ascii() != "WAVEfmt " or bytes.slice(36, 40).get_string_from_ascii() != "data":
		return null
	if bytes.decode_u32(4) != bytes.size() - 8 or bytes.decode_u32(16) != 16 or bytes.decode_u16(20) != 1 or bytes.decode_u16(22) != 1:
		return null
	if bytes.decode_u32(24) != 32000 or bytes.decode_u32(28) != 64000 or bytes.decode_u16(32) != 2 or bytes.decode_u16(34) != 16:
		return null
	if bytes.decode_u32(40) != bytes.size() - 44 or bytes.size() % 2:
		return null
	var clip := AudioStreamWAV.new()
	clip.resource_name = id
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = 32000
	clip.data = bytes.slice(44)
	return clip

static func apply(sounds: Dictionary, bank: ElementSoundBank) -> ElementSoundBank:
	if not OS.has_feature("editor") or not FileAccess.file_exists(ROOT + "runes-lab.json"):
		return bank
	for id: StringName in sounds:
		var clip := load_clip(str(id))
		if clip:
			sounds[id] = clip
	if not bank:
		return bank
	var result := bank
	for note: String in NOTES:
		var clip := load_clip("note_" + note)
		if clip:
			if result == bank:
				result = bank.duplicate() as ElementSoundBank
			result.set(note + "_sound", clip)
	return result
