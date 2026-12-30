extends Button
func _ready():
	flat = true
	focus_mode = FOCUS_NONE
	accessibility_name = "Pausa"
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	size=Vector2(36,36)
	for state in ["hover","normal","pressed","disabled","focus","hover_pressed"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
func _draw():
	var hot:bool = is_hovered() or get_parent().opened
	var y := 3 if hot else 0
	var wine := Color("802b47")
	var ink := Color("311f39")
	var gold := Color("ffce9c")
	for x in range(-10,11):
		var depth := 28+y-floori(abs(x)*0.45)
		draw_rect(Rect2(18+x,0,1,depth),ink)
		if abs(x)<10:
			draw_rect(Rect2(18+x,0,1,depth-2),wine if abs(x)<8 else Color("b74a56"))
			draw_rect(Rect2(18+x,depth-4,1,1),gold)
	for x in [13,20]:
		draw_rect(Rect2(x,7+y,4,11),ink)
		draw_rect(Rect2(x,6+y,3,10),gold)
