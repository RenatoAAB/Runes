extends AtlasTexture
## Shared by the kit (shop, bag, drag and book) and by mounted equipment.
## A 3.2 s loop, independent of charge, residue and the Reader's pace.
const DIRECTORY := "res://sprites/slots/modifiers/anomalous/"
static var _cache := {}

static func texture_for(key: String, mounted: bool, fallback: Texture2D) -> Texture2D:
	var suffix := "-painel.png" if mounted else "-loja.png"
	var path := DIRECTORY + key.trim_prefix("slot_") + suffix
	if not _cache.has(path):
		if not ResourceLoader.exists(path):
			return fallback
		var sheet := load(path) as Texture2D
		if not sheet or sheet.get_width() != 5 * sheet.get_height():
			return fallback
		var anim := new()
		anim.atlas = sheet
		anim.filter_clip = true
		anim._advance()
		var tree := Engine.get_main_loop() as SceneTree
		if tree:
			tree.process_frame.connect(anim._advance)
		_cache[path] = anim
	return _cache[path]

static func frame_at(ms: int) -> int:
	if ms < 2800: return 0
	if ms < 2867: return 1
	if ms < 3000: return 2
	if ms < 3067: return 3
	if ms < 3133: return 4
	return 1

func _advance() -> void:
	var side := atlas.get_height()
	var frame := frame_at(Time.get_ticks_msec() % 3200)
	var rect := Rect2(frame * side, 0, side, side)
	if region != rect:
		region = rect
