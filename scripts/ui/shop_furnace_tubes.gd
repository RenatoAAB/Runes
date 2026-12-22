extends Sprite2D
## Keep the original tube sheet. Vent wisps are short-lived marks tied to the
## exact same surge as the flame, independent of the purchased flag.
const VENTS := [Vector2(16, 60), Vector2(40, 62)]
var vent_time := -1.0
const SHEET := preload("res://sprites/scenes/shop/tubes/tubes-sheet.png")
const PLAYBACK := preload("res://sprites/scenes/shop/tubes/playback.json")
var playback: Dictionary = PLAYBACK.data
var animation := "idle"
var phase_ms := 0.0

func _ready() -> void:
	name = "FurnaceTubes"
	centered = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	position = Vector2(playback.origin[0],playback.origin[1])
	texture = SHEET
	hframes = int(playback.sheet_grid[0])
	vframes = int(playback.sheet_grid[1])
	_select_frame()

func update_playback(delta: float, surge_elapsed: float) -> void:
	var next := "surge" if surge_elapsed >= 0.0 else "idle"
	if vent_time != surge_elapsed:
		vent_time = surge_elapsed
		queue_redraw()
	if next != animation:
		animation = next
		phase_ms = 0.0
	elif animation != "surge":
		phase_ms += delta*1000.0
	if animation == "surge":
		# No second activation clock: the 2400ms authored tag follows room heat.
		phase_ms = surge_elapsed*1000.0
	_select_frame()

func _select_frame() -> void:
	var tag: Dictionary = playback.tags[animation]
	var time := fposmod(phase_ms,float(tag.duration_ms)) if tag.loop else clampf(phase_ms,0.0,float(tag.duration_ms)-0.001)
	for index in range(int(tag.from),int(tag.to)+1):
		var duration := float(playback.frames[index].duration_ms)
		if time < duration:
			frame = index
			return
		time -= duration
	frame = int(tag.to)

func _draw() -> void:
	if vent_time < 0.0:
		return
	for index in VENTS.size():
		for jet in 3:
			var t := (vent_time - 0.22 - index*0.12 - jet*0.48) / 0.96
			if t <= 0.0 or t >= 1.0:
				continue
			var color := Color("#c7dcd0", 0.82 * sin(PI*t))
			for j in 5:
				var phase := t - j*0.055
				if phase < 0.0:
					break
				var drift := sin(phase*10.0 + index*PI) * (1.5 + phase*4.0)
				var pixel: Vector2 = VENTS[index] + Vector2(drift, -phase*28).round()
				draw_rect(Rect2(pixel, Vector2(2 + roundi(phase*2), 2)), color)
