## Small code-drawn symbol of a stock (issue #52): power, food, parts, waste, signal.
##
## Display only; no image files, so nothing to credit.
class_name FullUiIcon
extends Control

const COLORS := {
	&"power": Color(1.0, 0.86, 0.36),
	&"food": Color(0.58, 0.88, 0.48),
	&"parts": Color(0.76, 0.84, 0.95),
	&"waste": Color(0.84, 0.66, 0.46),
	&"signal": Color(0.5, 0.82, 1.0),
}

## Which symbol to draw, a key of [constant COLORS].
var kind: StringName = &"power"


## Adds the symbol of [param p_kind] to [param parent] in [param rect].
static func add_to(parent: Node, rect: Rect2, p_kind: StringName) -> FullUiIcon:
	var made := FullUiIcon.new()
	made.kind = p_kind
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(made)
	made.position = rect.position
	made.size = rect.size
	return made


func _draw() -> void:
	var color: Color = COLORS.get(kind, Color.WHITE)
	var unit := size.x / 24.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * unit)
	match kind:
		&"power":
			draw_colored_polygon(PackedVector2Array([Vector2(14, 1), Vector2(5, 14), Vector2(11, 14), Vector2(9, 23), Vector2(19, 9), Vector2(12.5, 9)]), color)
		&"food":
			draw_colored_polygon(PackedVector2Array([Vector2(12, 21), Vector2(4, 15), Vector2(3, 5), Vector2(11, 9)]), color)
			draw_colored_polygon(PackedVector2Array([Vector2(12, 21), Vector2(20, 13), Vector2(21, 2), Vector2(13, 8)]), color.darkened(0.15))
			draw_line(Vector2(12, 8), Vector2(12, 23), color, 2.0)
		&"parts":
			for i in 8:
				var way := Vector2.from_angle(i * TAU / 8.0)
				draw_line(Vector2(12, 12) + way * 6.0, Vector2(12, 12) + way * 11.0, color, 4.0)
			draw_arc(Vector2(12, 12), 6.0, 0.0, TAU, 24, color, 4.0)
		&"waste":
			draw_rect(Rect2(3, 5, 18, 3), color)
			draw_rect(Rect2(9, 2, 6, 3), color)
			draw_colored_polygon(PackedVector2Array([Vector2(5, 10), Vector2(19, 10), Vector2(17, 23), Vector2(7, 23)]), color)
		&"signal":
			draw_circle(Vector2(5, 19), 3.0, color)
			for radius: float in [8.0, 13.0, 18.0]:
				draw_arc(Vector2(5, 19), radius, -PI / 2.0, 0.0, 16, color, 2.6)
