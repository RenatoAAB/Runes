extends "res://scripts/tutorial/cientista/pagina.gd"
## Keep the Scientist's native type, turn cue and keyword ink.
const Library = preload("res://scripts/tutorial/desbloqueios/livro.res")

var print_plate := TextureRect.new()
var amulet: TextureRect
var figure: Control

func _ready() -> void:
	super()
	print_plate.position = Vector2(5,26)
	print_plate.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(print_plate)
	figure = Example.new()
	figure.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(figure)
	amulet = _portrait(preload("res://sprites/relics/squire-S1-pulse/frame-0.png"), _stones[0].material)
	amulet.size = Vector2(29,29)
	amulet.position = Vector2(53,23)

func write(key: String) -> void:
	var entry: Dictionary = Library.get_meta("pages")[key]
	var lines: Array = entry.body.duplicate()
	if lines.size() <= 2: lines.push_front("")
	present(entry.title, lines, "fountain" if key=="fonte" else key, true)
	var plates: Dictionary = Library.get_meta("plates")
	print_plate.texture = plates.get(key)
	figure.visible = key in ["sorte","suportes"]
	figure.which = 13 if key=="sorte" else 16
	figure.machine = plates.maquina
	figure.queue_redraw()
	amulet.visible = key=="suportes"


class Example extends Control:
	var which=0
	var machine
	func _draw():
		var ink=Page.INK
		var red=Page.RUBRIC
		var light=Color("c28263")
		if which==13:
			draw_texture(machine,Vector2(5,33))
			for i in [-1,0,1]:
				draw_texture(preload("res://sprites/icons/elements/fire-element-icon.png"),Vector2(64+i*13,28),Color("b26b71"))
		elif which==16:
			for i in 3:
				var p=Vector2(31+26*i,62)
				draw_rect(Rect2(p,Vector2(21,21)),red if i==1 else ink,false)
				draw_line(p+Vector2(2,19),p+Vector2(19,19),light)
				if i==1:
					for t in [3,7,11,15,19]:draw_line(p+Vector2(2,t),p+Vector2(t,2),light)
			draw_line(Vector2(67,50),Vector2(67,59),red)
			draw_polyline(PackedVector2Array([Vector2(63,55),Vector2(67,59),Vector2(71,55)]),red)
