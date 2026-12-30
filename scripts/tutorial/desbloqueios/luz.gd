extends Node
## Draw through the target's original alpha. Keep the artwork and its input untouched.
const SHINE := """
shader_type canvas_item;
render_mode unshaded;
uniform float progress;
uniform vec2 origin;
uniform vec2 extent;
varying vec2 point;
void vertex(){point=VERTEX;}
void fragment(){
	vec2 pixel=floor(point-origin);
	float length_px=extent.y+.32*extent.x;
	float w=clamp(length_px*.20,5.,28.);
	float d=abs(pixel.y+pixel.x*.32-mix(-w,length_px+w,progress));
	float glint=(1.-smoothstep(0.,w,d))*.47+(1.-smoothstep(.0,3.,d))*.39;
	COLOR=vec4(mix(vec3(.20,.92,.80),vec3(.92,1.,.98),glint),COLOR.a*glint);
}
"""
const TARGETS := {
	"neutro":["Panels/neutral"],
	"elementos":["Panels/fire","Panels/air","Panels/water","Panels/earth","Panels/soul"],
	"maquina":["ShopSpiral"], "sorte":["ShopSpiral"], "fonte":["FountainWater"],
	"altar":["RelicAltar"], "selo":["RelicCrystalLeft","RelicCrystalRight"], "fornalha":["Furnace"]
}
const KITS := {
 "expansao":"PurchasableSlotsPieces/SlotPiece",
 "modificador":"PurchasableSlotsModifiers/SlotModifier",
 "danificada":"PurchasableSlotsPieces/Extra",
 "anomalo":"PurchasableSlotsModifiers/Extra"
}
var shader := Shader.new()
var marks: Array[CanvasItem] = []
var clock := 0.0

func _init() -> void:
	shader.code = SHINE
	set_process(false)

func clear() -> void:
	for mark in marks:
		if is_instance_valid(mark):
			mark.hide()
			mark.queue_free()
	marks.clear()
	set_process(false)

func aim(board: MainController, key: String) -> void:
	clear()
	clock = 0.0
	var shop = board.shop_ui
	for path in TARGETS.get(key,[]):
		_mark(shop.get_node_or_null("FountainArt/"+path))
	if KITS.has(key):
		var slot := shop.get_node(KITS[key]) as SlotUI
		# A refresh may queue an older kit with the same name for deletion.
		_mark(slot._modifier_icon if is_instance_valid(slot._modifier_icon) else slot._modifier_overlay)
	if key=="suportes":
		for slot in board.relic_slots_container.get_children():
			if slot is Control and slot.visible:
				var rim := ReferenceRect.new()
				rim.editor_only = false
				rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
				rim.border_color = Color("8ff8e2")
				rim.size = slot.size
				slot.add_child(rim)
				marks.append(rim)
	set_process(not marks.is_empty())
	_process(0.0)

func _mark(target: Node) -> void:
	if not target is Sprite2D and not target is AnimatedSprite2D: return
	var copy := Sprite2D.new()
	copy.name = "LessonLight"
	copy.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	copy.centered = target.centered
	copy.offset = target.offset
	if target is AnimatedSprite2D:
		copy.texture = target.sprite_frames.get_frame_texture(target.animation,target.frame)
	else:
		if not target.texture:
			copy.free()
			return
		copy.texture = target.texture
		copy.hframes = target.hframes
		copy.vframes = target.vframes
		copy.frame = target.frame
		copy.region_enabled = target.region_enabled
		copy.region_rect = target.region_rect
	var ink := ShaderMaterial.new()
	ink.shader = shader
	ink.set_shader_parameter("origin",copy.get_rect().position)
	ink.set_shader_parameter("extent",copy.get_rect().size)
	copy.material = ink
	target.add_child(copy)
	marks.append(copy)

func _process(delta: float) -> void:
	clock = fmod(clock + delta, 2.0)
	var u := clock / 0.85
	for mark in marks:
		if not is_instance_valid(mark): continue
		mark.visible = u <= 1.0
		if not mark.visible: continue
		if mark is ReferenceRect:
			mark.modulate.a = sin(PI*u)
			continue
		var target = mark.get_parent()
		if target is AnimatedSprite2D:
			mark.texture = target.sprite_frames.get_frame_texture(target.animation,target.frame)
		elif target is Sprite2D:
			mark.frame = target.frame
		mark.material.set_shader_parameter("progress",u)

