class_name ResidueVisual
extends ColorRect

## Each deposit increases the balance on the cell. Only the sample density
## saturates. Particles have individual phases and never alter the actual count.
const SHEAR := preload("res://scripts/ui/shaders/anomaly_shear.gdshader")
const DISSONANT := [Color("#ff8b29"), Color("#00e5f6"), Color("#ff4f99")]
const ANOMALY_GRAINS := 126
const TREMOR_GRAINS := 18
const AURA_SECONDS := 0.33
const QUIET_BLUE := [Color("#397fce"), Color("#2268b2"), Color("#4d9be6"), Color("#62bfde")]
var _pickup_frame := -1
const DRAIN_SECONDS := 19.0 / 30.0
const INK := Color("#323353")
const AZURE := Color("#2268b2")
const SEA := Color("#4d9be6")
const ICE := Color("#8ff8e2")
var _current_residue_id := ""
var units := 0
var _shown := 0.0
var _draining := false
var _drain_from := 0.0
var _drain_progress := 0.0
var _clock := 0.0
var _lag := 0.0
var _seed := 0.0

var _lens: ColorRect
var _aura_source: SlotInstance
var _as_mana := false
var _aura_progress := 0.0

func _enable_shear() -> void:
	# Draw after the rune and its dust, before the next targeting overlay.
	if not _lens:
		_lens = ColorRect.new()
		_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lens.z_index = 1
		add_child(_lens)
		_lens.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var effect := ShaderMaterial.new()
	effect.shader = SHEAR
	_lens.material = effect
	_lens.show()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear()

func update_residues(ids: Array[String], count := 1, aura_source: SlotInstance = null) -> void:
	if ids.has("mana_anomaly"):
		if _current_residue_id != "mana_anomaly":
			clear()
			_current_residue_id = "mana_anomaly"
			_enable_shear()
			_seed = fposmod(global_position.x * 0.13 + global_position.y * 0.47, 11.0)
			show()
			set_process(true)
		_aura_source = aura_source
		_as_mana = _aura_source != null and _aura_source.under_anomaly_aura()
	elif ids.has("mana_residue"):
		if _current_residue_id == "mana_anomaly":
			clear()
		if _draining:
			# A new deposit owns this cell immediately, even during a previous pickup.
			_draining = false
			_drain_progress = 0.0
			_drain_from = 0.0
			_shown = minf(_shown, _grain_count(maxi(1, count)))
			queue_redraw()
		elif units == 0:
			_lag = 0.18
			_seed = fposmod(global_position.x * 0.13 + global_position.y * 0.47, 11.0)
		units = maxi(1, count)
		_current_residue_id = "mana_residue"
		material = null
		color = Color.TRANSPARENT
		show()
		set_process(true)
	elif _draining:
		# Further empty slot refreshes must not restart or cancel the pickup.
		return
	elif units > 0 and _pickup_frame == Engine.get_process_frames():
		_draining = true
		_drain_from = _shown if _shown >= 1.0 else _grain_count(units)
		_shown = _drain_from
		_drain_progress = 0.0
		_lag = 0.0
		units = 0
		_current_residue_id = ""
		set_process(true)
		queue_redraw()
	else:
		clear()

func prepare_pickup() -> void:
	# Only the synchronous reader visit should leave a fading visual.
	_pickup_frame = Engine.get_process_frames()

func clear() -> void:
	_aura_source = null
	_as_mana = false
	_aura_progress = 0.0
	if _lens:
		_lens.hide()
		_lens.material = null
	_pickup_frame = -1
	_current_residue_id = ""
	material = null
	color = Color.TRANSPARENT
	units = 0
	_draining = false
	_drain_from = 0.0
	_drain_progress = 0.0
	_clock = 0.0
	_shown = 0.0
	_lag = 0.0
	set_process(false)
	hide()
	queue_redraw()

func get_current_residue_id() -> String:
	return "mana_residue" if _as_mana else _current_residue_id

func _grain_count(count: int) -> float:
	if count <= 0:
		return 0.0
	# Half the previous grain count, rounded up at a half grain. Only the visual caps.
	return minf(625.0, roundf(2.5 * floorf(25.0 + 98.0 * log(float(count)))))

func _process(delta: float) -> void:
	_clock += delta
	if _draining:
		_drain_progress = minf(1.0, _drain_progress + delta / DRAIN_SECONDS)
		if is_equal_approx(_drain_progress, 1.0):
			clear()
			return
		_shown = maxf(1.0, _drain_from * (1.0 - smoothstep(0.0, 1.0, _drain_progress)))
		queue_redraw()
		return
	if _lag > 0:
		_lag -= delta
		return
	if _current_residue_id=="mana_anomaly":
		# A neighbour can move or become disabled without refreshing this slot.
		# Reverse the sweep in place; the anomaly never becomes a physical deposit.
		_as_mana = _aura_source != null and _aura_source.under_anomaly_aura()
		_aura_progress = move_toward(_aura_progress, 1.0 if _as_mana else 0.0, delta / AURA_SECONDS)
		_lens.visible = _aura_progress == 0.0
		if _lens.visible:
			_lens.material.set_shader_parameter("age",_clock)
			_lens.material.set_shader_parameter("phase",fposmod((_seed-2.48)*0.37,3.0))
		_shown = move_toward(_shown, ANOMALY_GRAINS, delta*3.0*ANOMALY_GRAINS)
		queue_redraw()
		return
	var displayed := units
	var density := _grain_count(displayed)
	# Reveal each new deposit in at most a third of a second after its arrival.
	var minimum_rate := maxf(220.0, (density - _grain_count(displayed - 1)) * 3.0)
	_shown = move_toward(_shown, density, delta * maxf(minimum_rate, absf(density - _shown) * 3.2))
	queue_redraw()

# C keeps its staggered shiver. The two horizontal bands and the slow
# interference envelope come from mana_anomaly.gdshader. Only positions change.
func _tremor(j: int, y: float) -> Vector2:
	var beat := _clock+0.013*_seed
	var k := float(j)*2.39996
	var tick := floorf(beat*14.0)
	var burst := smoothstep(0.0,0.55,sin(beat*6.2+float(j%3)*2.094))
	var tremor := (Vector2(sin(tick*2.3+k),cos(tick*2.66+k))*burst).round()
	var t := beat*3.0
	var glitch := smoothstep(0.6,0.9,sin(t*0.7)*sin(t*1.3))
	var stripe := floorf(clampf(y,0.0,0.9999)*2.0)
	if glitch>0.25 and sin(stripe*3.7+floorf(beat*12.0)*2.1)>0.0:
		tremor.x = signf(sin(stripe*3.7+floorf(beat*20.0)*1.72))
	return tremor

func _draw() -> void:
	var bounds := Rect2(Vector2.ZERO, size.floor())
	var anomaly := _current_residue_id=="mana_anomaly"
	if (units <= 0 and not _draining and not anomaly) or not bounds.has_area():
		return
	if _aura_progress == 0.0:
		_draw_grains(bounds, anomaly, int(_shown))
		return
	var mana_grains := int(minf(_shown, _grain_count(1)))
	if _aura_progress == 1.0:
		_draw_grains(bounds, false, mana_grains)
		return
	var progress := smoothstep(0.0, 1.0, _aura_progress)
	_draw_grains(bounds, true, int(_shown), progress)
	_draw_grains(bounds, false, mana_grains, progress)
	for i in 12:
		var y := float((i * 13) % 33 - 16)
		var x := bounds.size.x * (0.5 - progress) + 3.0 * sin(y * 0.29 + progress * 3.0) + 3.0 * cos(i + progress * 12.0)
		var point := (bounds.size * 0.5 + Vector2(x, y)).round()
		var grain := Rect2(point, Vector2(1, 2 if i % 4 == 0 else 1))
		draw_rect(grain.intersection(bounds), Color(ICE if i % 3 == 0 else SEA, sin(PI * progress)))

func _draw_grains(bounds: Rect2, anomaly: bool, count: int, progress := -1.0) -> void:
	var last := bounds.size - Vector2.ONE
	var accent_start := ANOMALY_GRAINS-TREMOR_GRAINS
	var drift_time := _clock
	var recoil := 0.0
	if anomaly:
		# Grains in the two halves of the cell briefly run backwards together.
		var u := fposmod(_clock+(_seed-2.48)*0.37,3.0)
		var first := smoothstep(0.30,0.65,u)*(1.0-smoothstep(0.65,1.07,u))
		var second := smoothstep(1.72,2.09,u)*(1.0-smoothstep(2.09,2.53,u))
		drift_time += 0.56*first + 0.52*second
		recoil = first-second
	for i in count:
		var a := float(i)+_seed
		var phase := a * 4.07 + drift_time * (1.4 + 1.7 * fposmod(a*0.371,1.0))
		var shine := cos(phase * 1.92 + a*0.74)
		# Only the motion accelerates. Keep the approved pace of the glints.
		if _draining:
			phase += _drain_progress * _drain_progress * (4.0 + 2.0 * fposmod(a*0.371,1.0))
		var wave := sin(phase)
		var p := bounds.size * Vector2(fposmod(a*0.7548777,1.0),fposmod(a*0.5698403,1.0))
		p += Vector2(1.55*cos(a+0.69*phase),2.0*wave) * (1.0 + _drain_progress)
		# The last few grains are drawn on top, so a blue grain cannot cover them.
		var j := i - accent_start if anomaly else -1
		if j>=0:
			p += _tremor(j,p.y/bounds.size.y)
			p.x += roundf(recoil*float(j%3-1)*2.0)
		# Reflect the drift at all four edges without piling grains up against them.
		p = Vector2(pingpong(p.x, bounds.size.x), pingpong(p.y, bounds.size.y)).floor().min(last)
		if progress >= 0.0:
			var wave_y := p.y - bounds.size.y * 0.5
			var width := roundf(progress * (bounds.size.x + 9.0) - 4.0 + 3.0 * sin(wave_y * 0.29 + progress * 3.0))
			if (p.x >= bounds.size.x - width) == anomaly:
				continue
		if anomaly:
			# No flashing highlights, colour swaps or pulsing opacity on the anomaly.
			if p.y < last.y:
				draw_rect(Rect2(p+Vector2.DOWN,Vector2.ONE),Color(INK,0.55))
			var pigment: Color = DISSONANT[j%3] if j>=0 else QUIET_BLUE[i%4]
			draw_rect(Rect2(p,Vector2.ONE),pigment)
			continue
		if p.y < last.y:
			var shade := Color(INK,0.78 if shine>0.33 else 0.46)
			draw_rect(Rect2(p+Vector2.DOWN,Vector2.ONE),shade)
		var tint := ICE if shine>0.32 else (AZURE if i%3 else SEA)
		draw_rect(Rect2(p,Vector2.ONE),tint)
		# Extra grains shimmer individually without crowding the rune with large glints.
		if i < 114 and shine>0.91 and i%2==0:
			draw_rect(Rect2(p-Vector2(0,2),Vector2(1,5)).intersection(bounds),AZURE)
			draw_rect(Rect2(p-Vector2.RIGHT,Vector2(3,1)).intersection(bounds),SEA)
			draw_rect(Rect2(p-Vector2.DOWN,Vector2(1,3)).intersection(bounds),ICE)
			draw_rect(Rect2(p,Vector2.ONE),Color.WHITE)
