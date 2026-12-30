extends Control
const Page := preload("res://scripts/ui/grimoire_layout.gd")
const Catalog := preload("res://scripts/ui/grimoire_catalog.gd")
const READING_FONT: Font = preload("res://text/fonts/leitura.tres")
const LEFT := 214
const RIGHT := 426
const INK := RuneNotebookPage.INK
const WINE := RuneNotebookPage.RUBRIC
const RED := Color("9e4539")
const SAND := Color("c28263")
# Stable IDs from Registro.shop_open. A group of five pedestals is one unlock.
const SHOP := {
	1: "Pedestal neutro",
	2: "Pedestais elementais",
	3: "Máquina de raridade",
	4: "Bancada de expansão",
	5: "Bancada de modificadores",
	6: "Altar de relíquias",
	7: "Cristais de selamento",
	8: "Fornalha de overclock",
}
var shop_entries: Dictionary = {}
var menu
var _index:=-1
var _spread:=0
var _hover:=-1

func _jewel(x:int,y:int,radius:int,color:Color):
	for j in range(-radius,radius+1):
		var half:=radius-absi(j)
		draw_rect(Rect2(x-half,y+j,2*half+1,1),color)

func _word(value:String,x:int,y:int,px:int,color:Color,centered:=true)->int:
	var font:Font=Page.TITLE_FONT if px>=17 else READING_FONT
	var width:=roundi(font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x)
	if centered:x-=roundi(width*0.5)
	draw_string(font,Vector2(x,y+5),value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)
	return width

func _ready():
	size=Vector2(640,360)
	mouse_filter=MOUSE_FILTER_IGNORE
	texture_filter=TEXTURE_FILTER_NEAREST

func present(index:int, number:int, hover:int=-1) -> void:
	_index=index
	_spread=number
	if _spread==1:
		# Earned upgrades count immediately, even before visiting the shop.
		for id in SHOP:
			shop_entries[SHOP[id]]=menu.record.shop_open(id)
	_hover=hover
	queue_redraw()

func line_at(x:int,y:int,hw:int):
	for side in [-1,1]:
		draw_line(Vector2(x+7*side,y),Vector2(x+hw*side,y),SAND)
		_jewel(x+hw*side,y,1,RED)
	_jewel(x,y,2,WINE)

func entry(label:String,x:int,y:int,id:int):
	_word(label,x,y,15,RED if _hover==id else INK)

func _draw():
	if _index<0:return
	if _spread==1:
		progress()
		return
	_word("Pausa",LEFT,49,22,WINE)
	line_at(LEFT,65,74)
	if menu.confirm!="":
		var lines:PackedStringArray = menu.question().split("\n")
		for row in lines.size():
			_word(lines[row],LEFT,104+18*row-9*(lines.size()-1),15,INK)
		entry("Confirmar",LEFT,menu.entry_y(0),0)
		entry("Cancelar",LEFT,menu.entry_y(1),1)
	else:
		for i in menu.items.size():
			entry(menu.items[i],LEFT,menu.entry_y(i),i)
	_word("Som",RIGHT,49,22,WINE)
	line_at(RIGHT,65,74)
	for i in 3:
		var y:=86+43*i
		var v:float=menu.levels()[i]
		_word(["Geral","Efeitos","Música"][i],355,y,14,INK,false)
		var value:="%d%%" % roundi(100*v)
		_word(value,485,y,14,WINE)
		draw_rect(Rect2(355,y+17,142,2),SAND)
		draw_rect(Rect2(355,y+17,roundi(142*v),2),WINE)
		for tick in 5:_jewel(355+roundi(35.5*tick),y+18,1,RED)
		var x:=355+roundi(v*142)
		_jewel(x,y+18,6 if _hover==10+i else 5,WINE)
		_jewel(x,y+18,2,Color("ffd897"))
	turn_hint(1)

func _unlock(label: String, x: int, y: int, access: bool) -> void:
	_jewel(x,y,5,WINE if access else SAND)
	_jewel(x,y,3,RED if access else Color("ffcca5"))
	if access: _jewel(x,y,1,Color("fff1bc"))
	_word(label,x+14,y,14,INK if access else Color("99614e"),false)

func progress():
	_word("Grimórios",LEFT,49,20,WINE)
	_word("Loja",RIGHT,49,20,WINE)
	line_at(LEFT,65,73)
	line_at(RIGHT,65,73)
	var count:=0
	var y:=80
	for i in Catalog.NAMES.size():
		var access:bool=menu.available(i)
		if access:count+=1
		_unlock(Catalog.NAMES[i],150,y,access)
		if i<3:
			_word("Tutorial " + menu.status(i).to_lower(),164,y+14,13,WINE,false)
			y+=33
		else:
			y+=18
	_word("%d de %d" % [count,Catalog.NAMES.size()],LEFT,255,14,WINE)
	count=0
	y=80
	for label in shop_entries:
		if shop_entries[label]:count+=1
		_unlock(label,351,y,shop_entries[label])
		y+=19
	_word("%d de %d" % [count,shop_entries.size()],RIGHT,255,14,WINE)
	turn_hint(-1)

func turn_hint(direction:int):
	var p := Vector2(RIGHT,228)
	for side in [-1,1]:
		draw_line(p+Vector2(14*side,8),p+Vector2(43*side,8),SAND)
		_jewel(RIGHT+43*side,236,1,RED)
	draw_polyline(PackedVector2Array([
		p + Vector2(-3, 0), p + Vector2(3, 0), p + Vector2(6, 3),
		p + Vector2(6, 14), p + Vector2(3, 17), p + Vector2(-3, 17),
		p + Vector2(-6, 14), p + Vector2(-6, 3), p + Vector2(-3, 0)
	]), WINE)
	for sign_x in [-1, 1]:
		draw_line(p + Vector2(sign_x * 6, 7), p + Vector2(sign_x * 2, 7), WINE)
	draw_rect(Rect2(p + Vector2(-1, 2), Vector2(3, 6)), SAND)
	draw_rect(Rect2(p + Vector2(-1, 5 if direction>0 else 2), Vector2(3, 3)), WINE)
	var tip := p + Vector2(0, 13 if direction>0 else 11)
	draw_polyline(PackedVector2Array([tip + Vector2(-2, -2*direction), tip, tip + Vector2(2, -2*direction)]), WINE)
