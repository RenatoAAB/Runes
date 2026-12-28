extends Node2D

## Backdrop of the loop opening. The whole rendered screen falls into the anomaly
## and uncovers a page of phrases wrapped around a turning column. It only reads
## the anomaly clock, so timing, core, runes and screen pass stay as authored.
const PHRASES := preload("res://scripts/ui/juice/loop_phrases.gd")
const FONT := preload("res://text/fonts/pixel_operator.res")
const SHADER := preload("res://scripts/ui/shaders/loop_veil.gdshader")
const FONT_SIZE := 16
const ROWS := 12
## Radians per second, and the turn between one jump and the next.
const SPIN := 0.55
const TURN_PER_JUMP := 2.399
## Keeps the silhouette of the column exactly on the screen edges.
const EDGE := 0.982
## The opening pass inverts the screen: these become plum and two greys on white.
const INKS := [Color("#d1ddd0"), Color("#9a93a0"), Color("#5c534b")]

## Continues across battles so consecutive jumps show other phrases.
static var jumps := 0

var anomaly: Node2D
var _start_angle := 0.0
var _page := SubViewport.new()
var _ink := Node2D.new()
var _glass := ShaderMaterial.new()
var _logical := Vector2.ZERO

static func open_behind(target: Node2D) -> Node2D:
	var veil: Node2D = (load("res://scripts/ui/juice/loop_veil.gd") as GDScript).new()
	veil.name = "LoopVeil"
	veil.anomaly = target
	target.get_parent().add_child(veil)
	return veil

func _ready() -> void:
	_start_angle = fposmod(jumps*TURN_PER_JUMP,TAU)
	jumps += 1
	# Above the whole bench, with the anomaly still on top.
	anomaly.z_index = 4002
	z_index = 4001
	var capture := BackBufferCopy.new()
	capture.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	capture.z_as_relative = false
	capture.z_index = 4000
	add_child(capture)
	_logical = get_viewport_rect().size
	_page.size = Vector2i(ceili(_logical.x*0.5/EDGE*TAU),ceili(_logical.y))
	_page.disable_3d = true
	_page.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_page)
	var paper := ColorRect.new()
	paper.color = Color.BLACK
	paper.size = _page.size
	_page.add_child(paper)
	_ink.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ink.draw.connect(_write_page)
	_page.add_child(_ink)
	_glass.shader = SHADER
	_glass.set_shader_parameter("page",_page.get_texture())
	_glass.set_shader_parameter("page_size",Vector2(_page.size))
	_glass.set_shader_parameter("logical",_logical)
	material = _glass
	# Follow the anomaly after it advances, including when a battle is cancelled.
	process_priority = 1
	anomaly.tree_exiting.connect(queue_free)
	_follow()

func _process(_delta: float) -> void:
	_follow()

func _follow() -> void:
	if not is_instance_valid(anomaly) or anomaly.is_queued_for_deletion():
		visible = false
		return
	# Without the inverting pass there is no white: cut back on the same frame.
	visible = anomaly.visible and anomaly.core_visible()
	global_position = Vector2.ZERO
	_glass.set_shader_parameter("hole",anomaly.global_position)
	_glass.set_shader_parameter("pull",pull_at(anomaly.visual_phase()))
	_glass.set_shader_parameter("spin",_start_angle+anomaly.age*SPIN)

## The screen gives a little during the impact, then falls together with the runes.
static func pull_at(phase: float) -> float:
	return 0.10*smoothstep(0.0,0.17,phase)+0.90*pow(smoothstep(0.10,0.80,phase),1.25)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,_logical),Color.WHITE)

func _write_page() -> void:
	var total := PHRASES.LINES.size()
	var columns := ceili(float(total)/ROWS)
	var span := _page.size.x/float(maxi(columns,1))
	var row_step := (_page.size.y-24.0)/ROWS
	# A stride without common factors spreads each theme around the column.
	var stride := 17
	while _common_factor(stride,total) > 1:
		stride += 2
	for i in total:
		var text := PHRASES.resolved(PHRASES.LINES[(i*stride)%total],anomaly.sources.size())
		var width := FONT.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,FONT_SIZE).x
		var row := i%ROWS
		var column := i/ROWS
		var slack := maxi(1,int(span-width-24.0))
		var place := Vector2(column*span+float((row*211+column*97)%slack),24.0+row*row_step+column%2*7)
		_ink.draw_string(FONT,place.round(),text,HORIZONTAL_ALIGNMENT_LEFT,-1,FONT_SIZE,INKS[(i*5+i/7)%INKS.size()])

static func _common_factor(a: int, b: int) -> int:
	while b != 0:
		var rest := a%b
		a = b
		b = rest
	return a
