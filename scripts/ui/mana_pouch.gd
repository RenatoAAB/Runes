extends Control
## The levels are visual. Interest caps at 25 Mana, the balance never does.
const MANA := preload("res://sprites/ui/mana_pouch.png")
const BALANCE_FONT: FontFile = preload("res://text/fonts/RunesEntalhe.res")
const DIGITS := preload("res://sprites/ui/heat_pressure/algarismos.png")
const TIERS := [0, 1, 3, 5, 10, 15, 20, 25]
const CELL := Vector2(128, 80)
const ICE := Color("#8ff8e2")
const DUST := Color("#4d9be6")
const GLINTS := [Vector2(65, 2), Vector2(82, 4), Vector2(45, 7)]

var _mask := BitMap.new()
var readout := DiegeticNumerals.new()
var _shadow := DiegeticNumerals.new()
var amount := -1
var tier := 0
var hovering := false
var _guided := false
var _pulse := 0.0
var _clock := 0.0
var _breath_time := 0.0
var _hover_light := 0.0
var _gained := false
var _interest_left := 0.0
var _interest_paid := false
const BREATH_SECONDS := 2.4
const THREAD_LIGHT := Color("#7097bb")
const THREAD_FACE := Color("#3e3546")
const THREAD := [Vector2(33, 27), Vector2(56, 31), Vector2(83, 20), Vector2(114, 40)]
const INTEREST_TIME := 0.55
const LANDING_TIME := 0.21
var _landing := 0.0

func _ready() -> void:
	_mask.create_from_image_alpha(MANA.get_image())
	readout.name = "Balance"
	readout.atlas = DIGITS
	readout.cell = Vector2i(10, 16)
	readout.mouse_filter = MOUSE_FILTER_IGNORE
	readout.position = Vector2(42, -15)
	readout.size = Vector2(46, 20)
	_shadow.atlas = DIGITS
	_shadow.cell = readout.cell
	_shadow.mouse_filter = MOUSE_FILTER_IGNORE
	_shadow.position = readout.position + Vector2(1, 1)
	_shadow.size = readout.size
	_shadow.self_modulate = Color("#2e222f")
	_shadow.hide()
	add_child(_shadow)
	readout.hide()
	add_child(readout)
	mouse_entered.connect(_hover.bind(true))
	mouse_exited.connect(_hover.bind(false))
	visibility_changed.connect(_clear_hover)
	set_process(false)

func ink_bounds() -> Rect2:
	return Rect2(4, -13, 124, 88)

func _has_point(point: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, CELL).has_point(point):
		return false
	return _mask.get_bitv(Vector2i(point + Vector2(tier * CELL.x, 0)))

func _clear_hover() -> void:
	if not is_visible_in_tree():
		_hover(false)
		clear_receipt()

func _hover(on: bool) -> void:
	hovering = on
	set_process(amount >= 0 or _pulse > 0 or _landing > 0 or _interest_left > 0)
	readout.visible = _guided and not hovering
	_shadow.visible = readout.visible
	queue_redraw()

func set_guided(active: bool) -> void:
	if active != _guided:
		_guided = active
		readout.visible = active and not hovering
		_shadow.visible = readout.visible

func set_balance(value: int) -> void:
	if value == amount:
		return
	_gained = value > amount
	_pulse = 0.0 if amount < 0 else 0.38
	amount = value
	tier = 0
	while tier + 1 < TIERS.size() and amount >= TIERS[tier + 1]:
		tier += 1
	accessibility_name = "%d de Mana, juros de %d" % [amount, ShopConfig.get_round_interest(amount)]
	for label: DiegeticNumerals in [readout, _shadow]:
		label.set_value(amount)
		label.finish_inscription()
	set_process(amount >= 0 or _pulse > 0 or _landing > 0 or _interest_left > 0)
	queue_redraw()

# Follow the four existing stitches only for a real payout or a newly earned band.
func show_interest(event: EconomyEvent) -> void:
	var paid := event.transaction_type == EconomyEvent.TransactionType.INTEREST
	if not paid and ShopConfig.get_round_interest(event.balance_after) <= ShopConfig.get_round_interest(event.balance_before):
		return
	_interest_left = INTEREST_TIME
	_interest_paid = paid
	get_node("/root/SoundManager").play_detail(&"interest_paid" if paid else &"interest_band")
	set_process(true)
	queue_redraw()

func _draw_thread(origin: Vector2) -> void:
	var t := 1.0 - _interest_left / INTEREST_TIME
	var path := t * 4.0 if _interest_paid else t
	var stitch: Vector2 = THREAD[mini(3, floori(path))] if _interest_paid else THREAD[clampi(ShopConfig.get_round_interest(amount) - 1, 0, 3)]
	var accent := Vector2(0, roundf(5.0 * fposmod(path, 1.0)))
	draw_rect(Rect2(origin + stitch + accent, Vector2(1, 3)), DUST)
	draw_rect(Rect2(origin + stitch + accent, Vector2.ONE), ICE)

func _surface() -> int:
	return 69 - floori(3.25 * tier)

func _lift() -> float:
	return roundf(sin((1.0 - _pulse / 0.38) * PI) * (2 if _gained else -1))

# Local to the painted surface. The reserve rises with its tier and the
# embroidery moves a couple of pixels while a transaction settles.
func intake_point() -> Vector2:
	return Vector2(65, _surface() + 2 - _lift())

# Presentation only. The economy already credited the pickup at its socket.
func receive_mana() -> void:
	_landing = LANDING_TIME
	set_process(true)
	queue_redraw()

func clear_receipt() -> void:
	_landing = 0.0
	queue_redraw()

func _draw_receipt() -> void:
	var t := 1.0 - _landing / LANDING_TIME
	var p := intake_point()
	for side in [-1, 1]:
		for i in 3:
			var spread: float = side * (2 + t * (5 + 4*i))
			var spray := Vector2(spread, -sin(t*PI) * (4 + 3*i) - t * (1 + i))
			var pos := (p + spray).round()
			draw_rect(Rect2(pos, Vector2.ONE), ICE if i == 1 else DUST)
			if t < 0.48 and i == 1:
				draw_rect(Rect2(pos + Vector2.DOWN, Vector2.ONE), DUST)
	var reach := roundf(5 * (1.0-t))
	if reach > 0:
		draw_rect(Rect2(p - Vector2(reach, 0), Vector2(2*reach + 1, 1)), ICE)
		draw_rect(Rect2(p - Vector2(0, reach+2), Vector2(1, reach+3)), ICE)

func _process(delta: float) -> void:
	_landing = maxf(0, _landing - delta)
	_interest_left = maxf(0, _interest_left - delta)
	_clock = fposmod(_clock + delta, 120.0)
	_pulse = maxf(0, _pulse - delta)
	_breath_time = fposmod(_breath_time + delta, BREATH_SECONDS)
	_hover_light = move_toward(_hover_light, 1.0 if hovering else 0.0, delta / (0.18 if hovering else 0.32))
	queue_redraw()

# The embroidery stays still. Only one point on the surface catches the light at a time.
func _shimmer(origin: Vector2) -> void:
	var surface := _surface()
	var count := mini(3, ceili(tier * 0.5))
	var age := fposmod(_clock, 1.25)
	if age < 0.55:
		var point: Vector2 = GLINTS[floori(_clock / 1.25) % count] + Vector2(0, surface) + origin
		var ray := 2 if age > 0.16 and age < 0.34 else 1
		draw_rect(Rect2(point - Vector2(0, ray), Vector2(1, ray * 2 + 1)), Color("#8fd3ff"))
		draw_rect(Rect2(point - Vector2(1, 0), Vector2(3, 1)), ICE)
	# Sparse drifting grains use the same two blues as the solid reserve.
	for i in 2 + floori(tier * 0.5):
		var t := fposmod(_clock * (0.25 if i % 2 else 0.375) + i * 0.41, 1.0)
		if t > 0.90:
			continue
		var dust := Vector2(44 + (i * 31) % 52 + 3 * sin(t * TAU + i), surface - t * (surface + 16 + (i * 11) % 17)).round()
		if readout.visible and dust.y < 6:
			continue
		var lit := fposmod(_clock + i * 0.37, 2.5) < 0.20
		draw_rect(Rect2(dust, Vector2.ONE), ICE if lit else DUST)
		if lit:
			draw_rect(Rect2(dust + Vector2.UP, Vector2.ONE), DUST)

func _draw() -> void:
	var beat := 1.0 - _pulse / 0.38
	var origin := Vector2(0, -_lift())
	draw_texture_rect_region(MANA, Rect2(origin, CELL), Rect2(Vector2(tier * CELL.x, 0), CELL))
	if _interest_left > 0:
		_draw_thread(origin)
	if amount > 0 and not hovering:
		_shimmer(origin)
	if _landing > 0:
		_draw_receipt()
	if _pulse > 0:
		for i in 3:
			var t := beat if _gained else 1.0 - beat
			var point := Vector2(65 + (i - 1)*(8 + 6*t), 60 - t*(45 + (i*7)%21))
			draw_rect(Rect2(point.round(), Vector2.ONE), ICE if i%2 else DUST)
	if amount >= 0:
		if not readout.visible:
			_draw_balance(origin)
		_draw_interest_arc(origin)


func hover_balance() -> int:
	return amount if hovering else -1


func hover_interest() -> int:
	return ShopConfig.get_round_interest(amount) if hovering else -1


# Back lip, in the atlas' own 128 x 80 coordinates. The seam straightens
# at both folds. Keep the lower stitches clear of the changing waterline.
func _seam_y(x: int) -> int:
	return 28 - roundi(clampf((x - 67) * 0.31, -5.0, 6.0))

func _draw_balance(origin: Vector2) -> void:
	var earned := ShopConfig.get_round_interest(amount)
	var value := str(amount)
	# The entire balance shares one colour. Slow down at both ends of the cycle.
	var idle := 0.29 * (1.0 - cos(TAU * _breath_time / BREATH_SECONDS))
	var light := lerpf(idle, 1.0, smoothstep(0.0, 1.0, _hover_light))
	var ink := THREAD_FACE.lerp(THREAD_LIGHT, light)
	var advance := 10 if value.length() <= 3 else 9
	var first := 68 - floori((value.length() - 1) * advance * 0.5)
	var stitches: Dictionary[Vector2i, bool] = {}
	if value.length() > 5:
		# The long form extends into the empty part of the mouth in two lines.
		_long_balance(origin, value, ink)
	else:
		for i in value.length():
			var cut: Array = DiegeticNumerals.STITCH_DIGITS[int(value[i])]
			for row in 11:
				for column in 7:
					if not (cut[row] & (64 >> column)):
						continue
					var x := first + advance * i + column - 3 + roundi((row - 5) * 0.13)
					var point := Vector2i(x, _seam_y(x) + row - 5 + (1 if not earned else 0))
					stitches[point] = true
					# Bridge a diagonal only where the seam takes an extra pixel step.
					if row > 0 and column < 6 and (cut[row - 1] & (32 >> column)) and _seam_y(x + 1) < _seam_y(x):
						stitches[point + Vector2i.UP] = true
		for pt: Vector2i in stitches:
			draw_rect(Rect2(origin + Vector2(pt), Vector2.ONE), ink)


func _draw_interest_arc(origin: Vector2) -> void:
	var earned := ShopConfig.get_round_interest(amount)
	# Each arc sits between the lining and the changing surface of the mana.
	for point: Vector2 in INTEREST_ARCS[earned]:
		var pos := origin + point
		draw_rect(Rect2(pos - Vector2.RIGHT, Vector2(3,1)), Color("#30e1b9"))
		draw_rect(Rect2(pos - Vector2.DOWN, Vector2(1,3)), ICE)
		draw_rect(Rect2(pos, Vector2.ONE), Color("#e3eee8"))

const INTEREST_ARCS := [
	[],
	[Vector2(69,51)],
	[Vector2(59,50), Vector2(81,45)],
	[Vector2(51,51), Vector2(72,43), Vector2(93,46)],
	[Vector2(49,50), Vector2(63,45), Vector2(79,41), Vector2(97,43)],
	[Vector2(55,47), Vector2(67,43), Vector2(79,40), Vector2(91,39), Vector2(103,43)]
]

func _long_balance(origin: Vector2, value: String, ink: Color) -> void:
	var n := 10 if value.length() > 10 else value.length()
	for start in range(0, value.length(), n):
		var segment := value.substr(start, n)
		var px := 12 if segment.length() > 7 else 14
		var width := BALANCE_FONT.get_string_size(segment, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var y := 32 if value.length() <= n else (23 if start == 0 else 34)
		var at := origin + Vector2(67 - roundf(width * 0.5), y)
		draw_string(BALANCE_FONT, at + Vector2.UP, segment, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)
