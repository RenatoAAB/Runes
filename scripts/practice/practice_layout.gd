extends Control
## Fit the authored pixel canvas without changing the game's window settings.
func _ready() -> void:
	get_parent().resized.connect(_fit)
	_fit()

func _fit() -> void:
	var space: Vector2 = get_parent().size
	var factor := minf(space.x / size.x, space.y / size.y)
	scale = Vector2.ONE * factor
	position = ((space - size * factor) * 0.5).round()

