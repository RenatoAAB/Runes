extends RichTextLabel
## The text stays legible under a single ink stroke at the height of the letters.
enum State { PENDING, CURRENT, DONE, SKIPPED }

const BODY := preload("res://text/fonts/body.tres")
const KeywordInk := preload("res://scripts/ui/keyword_ink.gd")
const INK := Color("#432c39")
const MUTED := Color("#5d4248")
const RED_INK := Color("#792f37")
const STATE_NAMES := ["Pendente", "Em andamento", "Concluído", "Dispensado"]

var state: State = State.PENDING
var wording := ""
var _written := 0.0
var _stroke: Tween
var _marks := Control.new()

func _ready() -> void:
	KeywordInk.setup(self, true)
	autowrap_mode = TextServer.AUTOWRAP_OFF
	custom_minimum_size.y = 16
	var margin := StyleBoxEmpty.new()
	margin.content_margin_left = 12
	add_theme_stylebox_override("normal", margin)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_ink)
	add_child(_marks)
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_marks.queue_redraw)
	set_state(state, false)

func set_state(value: State, animate := false) -> void:
	var previous := state
	state = value
	accessibility_name = "%s. %s" % [wording, STATE_NAMES[value]]
	add_theme_font_override("normal_font", BODY)
	add_theme_color_override("default_color", INK if value == State.CURRENT else MUTED)
	text = KeywordInk.format_text(wording) if value == State.CURRENT else wording
	if _stroke:
		_stroke.kill()
	if value == State.DONE and animate and previous != State.DONE and is_inside_tree():
		get_node("/root/SoundManager").play_detail(&"objective_ink")
		_set_written(0)
		_stroke = create_tween()
		_stroke.tween_method(_set_written, 0.0, 1.0, 0.19).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		_set_written(1.0 if value == State.DONE else 0.0)

func _set_written(amount: float) -> void:
	_written = amount
	_marks.queue_redraw()

func _draw_ink() -> void:
	var mid := floorf(size.y * 0.5)
	match state:
		State.PENDING:
			_marks.draw_rect(Rect2(2, mid - 2, 5, 5), MUTED, false, 1)
		State.CURRENT:
			_marks.draw_rect(Rect2(1, mid - 3, 7, 7), RED_INK, false, 1)
		State.DONE:
			_marks.draw_line(Vector2(0, mid), Vector2(3, mid+3), RED_INK, 1.5)
			_marks.draw_line(Vector2(3, mid+3), Vector2(8, mid-4), RED_INK, 1.5)
			var width := get_line_width(0)
			var end := 11 + minf(width + 4, size.x - 11) * _written
			_marks.draw_line(Vector2(11, mid+1), Vector2(end, mid), RED_INK, 1.25)
		State.SKIPPED:
			_marks.draw_line(Vector2(1, mid), Vector2(7, mid), MUTED, 1)
