extends "res://scripts/ui/panel_inscription.gd"

## A suspended retort empties into a shallow assay cup beneath the active rune.
## The copper worm, glass reflections and liquid all use the scene's 64-colour palette.
const RETORT_PIXELS := [
	"      dd            ",
	"     dccd           ",
	"     dggd           ",
	"     dccdddd        ",
	"     dggdcccd       ",
	"     dggd  dcd      ",
	"    dhsssd  dcd     ",
	"   dhhgsssd  dcd    ",
	"  dhhggsssvd dggd   ",
	" dhhgggsssvd dccd   ",
	" dhgggggsssvd dcd   ",
	"dshdsssssssvd dcd   ",
	"dshsssaaaaavd dcd   ",
	"dsvvaaooooavd dcd   ",
	"dsvaooooocoadddcd   ",
	" dsvaooooccad dcd   ",
	" dsvaaooocad  dccd  ",
	"  dsvvvaaad    dgcd ",
	"   ddvvvvdd     dcd ",
	"   dccggccd     dgd ",
	"    dcccdd      ddd ",
	"   ddcccccdd        ",
	"  ddcgggggcccdd     ",
	"  ddddddddddddd     ",
]
const RETORT_INK := Color("#2e222f")
const RETORT_COPPER := Color("#cd683d")
const RETORT_BRASS := Color("#fbb954")
const RETORT_LIGHT := Color("#fbff86")
const RETORT_PAINT := {
	"d": RETORT_INK, "c": RETORT_COPPER, "g": Color("#9babb2"),
	"h": Color("#c7dcd0"), "s": Color("#625565"), "v": Color("#694f62"),
	"a": Color("#9e4539"), "o": RETORT_BRASS,
}
var _retort_sprite: ImageTexture

func _retort_texture() -> ImageTexture:
	if not _retort_sprite:
		var glass := Image.create(20, RETORT_PIXELS.size(), false, Image.FORMAT_RGBA8)
		for y in RETORT_PIXELS.size():
			var row: String = RETORT_PIXELS[y]
			for x in row.length():
				var pigment := row.substr(x, 1)
				if pigment != " ":
					glass.set_pixel(x, y, RETORT_PAINT[pigment])
		_retort_sprite = ImageTexture.create_from_image(glass)
	return _retort_sprite

func _draw_guide(x: float, first: Vector2, _last: Vector2, half: Vector2) -> void:
	var mount := Vector2(x - 15, first.y - half.y + 4)
	draw_texture(_retort_texture(), mount)
	if step.x >= 0:
		var bubble := Vector2(7, 15 - roundi(5 * read_progress))
		draw_rect(Rect2(mount + bubble, Vector2(2, 1)), RETORT_LIGHT)

func _draw_reader(rail_x: float, half: Vector2) -> void:
	var cup := center_at(step) + Vector2(0, half.y - 5)
	var outlet := Vector2(rail_x + 2, center_at(Vector2i.ZERO).y - half.y + 24)
	var elbow := Vector2(outlet.x, cup.y - 4)
	var lip := cup - Vector2(0, 4)
	var phase := read_progress
	# A meniscus and an open lip identify the current socket from the very first frame.
	var cup_outline := PackedVector2Array([
		cup + Vector2(-12,-4), cup + Vector2(-7,-1), cup + Vector2(-4,1),
		cup + Vector2(3,1), cup + Vector2(8,-2), cup + Vector2(12,-4),
		cup + Vector2(8,1), cup + Vector2(4,3), cup + Vector2(-5,3), cup + Vector2(-9,1)
	])
	draw_colored_polygon(cup_outline, RETORT_INK)
	var rim := PackedVector2Array([cup + Vector2(-11,-3), cup + Vector2(-5,1), cup + Vector2(3,1), cup + Vector2(11,-3)])
	draw_polyline(rim, RETORT_COPPER, 2.0)
	draw_rect(Rect2(cup + Vector2(-4, 2), Vector2(7, 1)), RETORT_BRASS)
	# Condensate follows the existing stone joints. Its destination stays fixed even on a jump.
	var feeder_length := outlet.distance_to(elbow)
	var seam_length := elbow.distance_to(lip)
	var travel := smoothstep(0.0, 0.65, phase) * (seam_length + feeder_length)
	var bead := outlet.move_toward(elbow, travel)
	if travel > feeder_length:
		bead = elbow.move_toward(lip, travel - feeder_length)
	bead = bead.round()
	if phase < 0.69:
		diamond(bead, 3, RETORT_INK)
		diamond(bead, 2, RETORT_BRASS)
		draw_rect(Rect2(bead - Vector2(1, 1), Vector2.ONE), RETORT_LIGHT)
	else:
		var spread := 1 + roundi(smoothstep(0.65, 0.94, phase) * 8)
		draw_line(cup - Vector2(spread, 1), cup + Vector2(spread, -1), RETORT_BRASS)
		for side in [-1, 1]:
			var splash := cup + Vector2(float(side * spread), -2 - roundi(3 * sin(PI * smoothstep(0.65, 1.0, phase))))
			draw_rect(Rect2(splash, Vector2(2, 2)), RETORT_LIGHT)
