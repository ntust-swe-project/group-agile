## Display-only overlay that marks every active crisis on its room (story 004,
## side-view art by story 008).
##
## Added as a child by the CrisisDirector node; it only reads
## `director.active_crises` and `director.station.map` and never changes game
## state. Follows the PO ruling for proposal #24:
## - kind is shown as text (BREACH / FAULT) and as outline style (solid thick vs
##   dashed), so the two stay distinguishable in grayscale;
## - colour is only a secondary cue (colour-blind-safe Okabe-Ito orange / blue);
## - nothing flashes or animates;
## - the label is 24 px and keeps clear of the top-left HUD area (x < 400, y < 140).
## Side view layout: the outline hugs the inside of the room's cutaway. The label plates stand side by side in the room's top-right corner,
## on the line of the room name, so they cover neither the machines nor the
## colonists (issue #52). Several crises of one kind share a plate: "BREACH x3".
class_name FullCrisisMarkers
extends Control

const ROOM_SIZE: Vector2 = preload("res://src/full_mode/ui/station_view.gd").ROOM_SIZE
const LABEL_FONT_SIZE := 24
## Label text per crisis kind. Text is the primary cue.
const LABELS := {
	FullCrisisKind.BREACH: "BREACH",
	FullCrisisKind.MALFUNCTION: "FAULT",
}
## Secondary colour cue (Okabe-Ito): breach orange, malfunction blue.
const COLORS := {
	FullCrisisKind.BREACH: Color("#E69F00"),
	FullCrisisKind.MALFUNCTION: Color("#0072B2"),
}
## Breach: one solid thick outline.
const BREACH_OUTLINE_WIDTH := 8.0
## Malfunction: thinner dashed outline.
const MALFUNCTION_OUTLINE_WIDTH := 5.0
const DASH_LENGTH := 12.0
## The outline sits this far inside the room edge (centre line of the stroke).
const OUTLINE_INSET := 6.0
## Plates start this far from the room's top and right edges, clear of the outline ring.
const PLATE_MARGIN := Vector2(18.0, 11.0)
## Labels are capitals and digits only, so the plate needs no room below the line.
const PLATE_HEIGHT := 26.0
const PLATE_BASELINE := 22.0
const LABEL_PADDING := 6.0
const LABEL_SPACING := 4.0
const PLATE_COLOR := Color(0.0, 0.0, 0.0, 0.85)

## The CrisisDirector to read; set by the director.
var director: Node


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if director == null or director.active_crises.is_empty():
		return
	# Station builds its map in its own _ready and is injected later: read lazily.
	var station: Node = director.station
	if station == null or not "map" in station or station.map == null:
		return
	var map: FullStationMap = station.map
	# Room id -> kind -> how many.
	var counts := {}
	for crisis: FullCrisis in director.active_crises.values():
		if map.has_room(crisis.room_id):
			var of_room: Dictionary = counts.get_or_add(crisis.room_id, {})
			of_room[crisis.kind] = of_room.get(crisis.kind, 0) + 1
	for room_id: StringName in counts:
		_draw_room_markers(_room_center(map, room_id), counts[room_id])


# One plate per kind, breach rightmost. A room with both kinds has the dashes of
# the fault on top of the ring of the breach, so the name stays readable.
func _draw_room_markers(center: Vector2, kinds: Dictionary) -> void:
	var right := center.x + ROOM_SIZE.x / 2.0 - PLATE_MARGIN.x
	for kind: StringName in LABELS:
		if not kinds.has(kind):
			continue
		_draw_outline(center, kind)
		var text := tr(LABELS[kind])
		if kinds[kind] > 1:
			text += " x%d" % kinds[kind]
		right = _draw_label(Vector2(right, center.y - ROOM_SIZE.y / 2.0 + PLATE_MARGIN.y), text, COLORS[kind]) - LABEL_SPACING


func _draw_outline(center: Vector2, kind: StringName) -> void:
	var rect := Rect2(center - ROOM_SIZE / 2.0, ROOM_SIZE).grow(-OUTLINE_INSET)
	if kind == FullCrisisKind.MALFUNCTION:
		_draw_dashed_rect(rect, COLORS[kind], MALFUNCTION_OUTLINE_WIDTH)
	else:
		draw_rect(rect, COLORS[kind], false, BREACH_OUTLINE_WIDTH)


# Draws a plate that ends at [param top_right]; returns the x of its left edge.
func _draw_label(top_right: Vector2, text: String, color: Color) -> float:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT_SIZE).x + LABEL_PADDING * 2.0
	var plate := Rect2(top_right - Vector2(width, 0), Vector2(width, PLATE_HEIGHT))
	draw_rect(plate, PLATE_COLOR)
	draw_rect(plate, color, false, 2.0)
	draw_string(font, plate.position + Vector2(LABEL_PADDING, PLATE_BASELINE), text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT_SIZE, Color.WHITE)
	return plate.position.x


func _draw_dashed_rect(rect: Rect2, color: Color, width: float) -> void:
	var top_left := rect.position
	var top_right := Vector2(rect.end.x, rect.position.y)
	var bottom_right := rect.end
	var bottom_left := Vector2(rect.position.x, rect.end.y)
	draw_dashed_line(top_left, top_right, color, width, DASH_LENGTH)
	draw_dashed_line(top_right, bottom_right, color, width, DASH_LENGTH)
	draw_dashed_line(bottom_right, bottom_left, color, width, DASH_LENGTH)
	draw_dashed_line(bottom_left, top_left, color, width, DASH_LENGTH)


func _room_center(map: FullStationMap, room_id: StringName) -> Vector2:
	var pos: Array = map.get_room(room_id)["pos"]
	return Vector2(pos[0], pos[1])
