## A thin bar with optional threshold ticks (issue #52): stocks, fatigue, mood.
##
## Display only. A tick marks a value where something changes, so the player can
## see how far away it is.
class_name FullUiMeter
extends Control

const BACK_COLOR := Color(0.02, 0.03, 0.05)
const TICK_COLOR := Color(1.0, 1.0, 1.0, 0.85)

## Filled share, 0 to 1.
var ratio: float = 0.0:
	set(value):
		if not is_equal_approx(ratio, value):
			ratio = value
			queue_redraw()
## Fill colour.
var fill: Color = FullUiKit.DIM_COLOR:
	set(value):
		if fill != value:
			fill = value
			queue_redraw()
## Shares at which a tick is drawn.
var ticks: Array[float] = []


## Adds a meter to [param parent] in [param rect].
static func add_to(parent: Node, rect: Rect2, color: Color = FullUiKit.DIM_COLOR) -> FullUiMeter:
	var made := FullUiMeter.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.fill = color
	parent.add_child(made)
	made.position = rect.position
	made.size = rect.size
	return made


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK_COLOR)
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * clampf(ratio, 0.0, 1.0), size.y)), fill)
	for tick in ticks:
		var x := roundf(size.x * tick)
		draw_line(Vector2(x, -2.0), Vector2(x, size.y + 2.0), TICK_COLOR, 2.0)
	draw_rect(Rect2(Vector2.ZERO, size), FullUiKit.LINE_COLOR, false, 1.0)
