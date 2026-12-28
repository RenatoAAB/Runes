extends Control
## Native pixel engravings. The portrait uses the shared etched portrait material.
const Glossary := preload("res://scripts/ui/grimoire_glossary.gd")
const keys := Glossary.ENTRIES
var hits := []
var bg := Color("492716")
var red := Color("80314a")
var weak := Color("96502d99")
var font: Font = preload("res://text/fonts/body.tres")
var titlefont: Font = preload("res://text/fonts/title.tres")
var bold: Font = preload("res://text/fonts/bold.tres")
var textures := {}
var term := ""
var component: Dictionary = {}
var rows: Array = []
var marks: Array = []
var divider := -1
var sale := false

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(134, 184)

func lookup(point: Vector2) -> String:
	# Headless input and input before the next render use the same mark boxes.
	for i in marks.size():
		if Rect2(1 + i * 17, 166, 14, 14).has_point(point):
			return "mod" if marks[i] == "permanent" else Glossary.SYMBOLS[marks[i]]
	for hit in hits:
		if hit[1].has_point(point):
			return hit[0]
	return ""

func tex(t):
	if t == "charger": return load("res://sprites/slots/modifiers/bundles/CH-kit.png")
	if t in ["areia", "fenix"]: return load("res://sprites/runes/"+t+".png")
	if t in ["earth", "fire", "air", "spirit", "water"]: return load("res://sprites/icons/elements/"+t+"-element-icon.png")
	return load("res://sprites/ui/notebook/icons/"+t+".png")

func mark(k, x, y, w, h):
	if k != "": hits.append([k, Rect2(x, y, w, h)])

func icon(t, x, y, s, k = ""):
	if not t in textures: textures[t] = tex(t)
	draw_texture_rect(textures[t], Rect2(x, y, s, s), false)
	mark(k, x-1, y-1, s+2, s+2)

func line(x, y, u, v, c):
	draw_line(Vector2(x, y), Vector2(u, v), c, -1)

func rect(x, y, w, h, c):
	draw_rect(Rect2(x, y, w, h), c)

func jewel(x, y, s, c):
	for j in range(-s, s+1):
		var r = s-absi(j)
		rect(x-r, y+j, 2*r+1, 1, c)

func rule(y):
	line(2, y, 61, y, weak)
	line(73, y, 132, y, weak)
	jewel(67, y, 2, red)
	jewel(59, y, 1, red)
	jewel(75, y, 1, red)

func width(s, px = 14, f = font):
	return f.get_string_size(str(s), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

func word(s, x, y, px = 14, c = bg, f = font, key = "", center = false):
	var w = width(s, px, f)
	if center: x -= round(w*0.5)
	x = roundi(x)
	draw_string(f, Vector2(x, y+f.get_ascent(px)), str(s), HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)
	mark(key, x, y, w, px)
	return w

func title(s, y = 0, key = ""):
	var sz = 17
	while width(s, sz, titlefont) > 130: sz -= 1
	word(s, 67, y, sz, red, titlefont, key, true)

## Two arcs and mirrored, hatched sprigs around the portrait.
func etch(y):
	for r in [19, 21]:
		for side in [-1, 1]:
			for j in 17:
				var v = PI * (j - 8) / 25
				var end = Vector2(cos(v)*r, sin(v)*r)
				rect(67+round(end.x)*side, y+round(end.y), 1, 1, weak)
	for side in [-1, 1]:
		for i in 8:
			var x = 67 + side * (24 + i * 5)
			var u = y - roundi(sin(i * PI / 7) * 6)
			line(x, u, x+side*4, u+1, weak)
			line(x, 2*y-u, x+side*4, 2*y-u-1, weak)
			if i > 0 and i < 7:
				for m in [-1, 1]:
					var v = y+m*(y-u)
					var z = (4 if i%2 else 6)
					for a in z:
						rect(x+side*a, v+m*floori(a*.8), 1, 1, red)
						if a > 0 and a < z-1: rect(x+side*a, v+m*floori(a*.8)+m, 1, 1, weak)
		jewel(67+side*60, y, 2, red)
		jewel(67+side*35, y, 1, weak)

func _draw() -> void:
	hits.clear()
	if not term.is_empty():
		var entry: Array = keys[term]
		title(component.get("title", entry[0]), 2)
		etch(43)
		if component.get("icon"):
			draw_texture_rect(component.icon, Rect2(51, 27, 32, 32), false)
		else:
			icon(entry[1], 55, 31, 24)
		rule(68)
		if not component.is_empty(): return
		draw_multiline_string(font, Vector2(2, 75 + font.get_ascent(14)), entry[2],
			HORIZONTAL_ALIGNMENT_LEFT, 130, 14, -1, bg)
	elif not rows.is_empty():
		_history()
	elif sale:
		mark("runa", 35, 51, 64, 64)
	elif divider >= 0:
		rule(divider)
		for i in marks.size():
			var symbol: String = marks[i]
			icon(symbol, 2 + i * 17, 167, 12)

func _history() -> void:
	etch(37)
	rule(59)
	var relic: bool = rows[0].has("multiplier")
	var centers := [17, 53, 103] if relic else [17, 59, 108]
	var fields := ["level", "units", "multiplier"] if relic else ["level", "points", "charges"]
	var terms := ["nivel", "vezes", "mult"] if relic else ["nivel", "hist", "gasto"]
	var headings := ["Nível", "Vezes", "Fator"] if relic else ["Nível", "Pontos", "Cargas"]
	var widths := [31, 35, 59] if relic else [31, 47, 46]
	for j in 3:
		word(headings[j], centers[j], 66, 13, red, bold, terms[j], true)
	var y := 85
	for x in [34, 72 if relic else 84]:
		rect(x, 66, 1, y - 66 + 18 * rows.size() - 1, weak)
	for row in rows:
		for j in 3:
			var value := str(row[fields[j]])
			if fields[j] == "multiplier":
				value = "×" + NotebookContent.RuneEntries.number(row.multiplier)
				if width(value, 8) > widths[j] and is_finite(row.multiplier) and row.multiplier > 0:
					var exponent := floori(log(row.multiplier) / log(10.0))
					value = ("×%.2fe%d" % [row.multiplier / pow(10.0, exponent), exponent]).replace(".", ",")
			var px := 14
			while px > 8 and width(value, px) > widths[j]:
				px -= 1
			word(value, centers[j], y, px, bg, font, terms[j], true)
		y += 18
	line(2, y + 2, 132, y + 2, weak)
