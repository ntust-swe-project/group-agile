## Read-only side-view cross-section of the station (story 002, 007, 008): two
## floors of rooms cut away so the inside shows, same-floor doorways, stairs
## between floors, and every colonist as a sprite with a fatigue bar and a
## status symbol, plus one text row per colonist (status, room, fatigue).
##
## Room positions come from the data file; ids and connections are not touched.
## A hop between floors is drawn along [FullStationPath] waypoints (view only).
##
## Layers, back to front: space and hull, rooms, [FullMachineLayer], room notes
## (seal, priority, what is lost), colonists with their labels and the floating
## texts. With a Colony it also shows what happens to people: running to a
## crisis, carrying parts, eating, breaking down, cheering. Runs while the game
## is paused, because machines can be placed then; the colonists stand still.
extends Control

## Size of a room cutaway; a room's `pos` is its centre.
const ROOM_SIZE := Vector2(500, 230)
## Room names and colonist status text (story 007: at least 24 px).
const FONT_SIZE := 24
const INITIAL_FONT_SIZE := 16
const SYMBOL_FONT_SIZE := 20
## Name sits this far from the room's top-left corner, above the machine plates.
const ROOM_NAME_OFFSET := Vector2(20, 28)
## Chinese characters are taller than capitals; this much lower they stay clear of
## the crisis outline.
const TALL_NAME_SHIFT := Vector2(0, 3)
## Colonist text rows sit at the bottom of the screen, last row this far up.
const STATUS_BOTTOM_MARGIN := 24.0
const STATUS_LINE_HEIGHT := 32.0
## Floor slab at the bottom of every room.
const FLOOR_THICKNESS := 8.0
## Doorway between two rooms on one floor.
const DOOR_HEIGHT := 136.0
const DOORWAY_COLOR := Color(0.1, 0.12, 0.17)
const DOORWAY_EDGE_COLOR := Color(0.38, 0.42, 0.48)
## Feet of a colonist stand on the floor, relative to the room centre.
const FEET_OFFSET_Y := ROOM_SIZE.y / 2.0 - FLOOR_THICKNESS
## Colonists in one room are spread along the floor: the first this far left of
## the centre, the others at this distance. Five fit.
const FIRST_COLONIST_X := -190.0
const COLONIST_SPACING := 92.0
## Stairs: x right of the upper room's centre, and half their horizontal run.
const STAIRS_OFFSET_X := 180.0
const STAIRS_HALF_RUN := 50.0
const STAIRS_STEPS := 6
const HULL_MARGIN := 30.0
## Outline width of the status symbol and room names, so white stays readable.
const SYMBOL_OUTLINE_SIZE := 6
## Fatigue bar over the colonist. Neutral grey/white on purpose: the crisis
## colours (orange, blue) belong to the room markers.
const BAR_SIZE := Vector2(32, 6)
const BAR_GAP := 8.0
## Room the initial and the symbol take around the bar.
const LABEL_HALF_WIDTH := 34.0
const LABEL_HALF_HEIGHT := 12.0
const BAR_BACK_COLOR := Color(0.15, 0.15, 0.15)
const BAR_FILL_COLOR := Color(0.9, 0.9, 0.9)
const BAR_BORDER_COLOR := Color.BLACK
const FLOOR_COLOR := Color(0.62, 0.62, 0.62)
const STAIRS_COLOR := Color(0.7, 0.74, 0.8)
const STAIRS_OUTLINE_COLOR := Color.BLACK
const STAIRS_WIDTH := 5.0
## Opening through the slab at the top of the stairs; it runs this far into the
## lower room so the room outline is visibly cut too.
const STAIRWELL_WIDTH := 48.0
const STAIRWELL_OVERLAP := 6.0
const STAIRWELL_COLOR := Color(0.06, 0.06, 0.08)
const ROOM_DARKEN := 0.55
## Room backgrounds by room id; a room without one keeps the plain fill.
const ROOM_ART := {
	&"dorm": preload("res://assets/art/rooms/full_mode/dorm.webp"),
	&"bridge": preload("res://assets/art/rooms/full_mode/bridge.webp"),
	&"engine": preload("res://assets/art/rooms/full_mode/engine.webp"),
	&"storage": preload("res://assets/art/rooms/full_mode/storage.webp"),
	&"lab": preload("res://assets/art/rooms/full_mode/lab.webp"),
	&"garden": preload("res://assets/art/rooms/full_mode/garden.webp"),
}
## Dims the art so colonists and crisis markers stay the brightest things.
const ROOM_ART_TINT := Color(0.8, 0.8, 0.84)
## Priority room: white corner brackets just outside the walls, clear of the
## crisis outlines, and a text tag (no colour meaning).
const FOCUS_INSET := -4.0
const FOCUS_ARM := 44.0
const FOCUS_WIDTH := 5.0
const NOTE_FONT_SIZE := 16
## What is lost while a room is down, right of the machine slots.
const NOTE_RECT := Rect2(86, -72, 146, 24)
const NOTE_LINE_HEIGHT := 20.0
const NOTE_BACK_COLOR := Color(0.0, 0.0, 0.0, 0.7)
const SEAL_COLOR := Color(0.05, 0.07, 0.1, 0.72)
const SEAL_STRIPE_COLOR := Color(0.75, 0.8, 0.88, 0.35)
const SEAL_STRIPE_STEP := 50.0
## Short texts ("FIXED", "+2 food") float up for this many seconds.
const POPUP_SECONDS := 2.0
const POPUP_RISE := 30.0
const POPUP_FONT_SIZE := 22
## Texts that start closer together than this are stacked instead.
const POPUP_LINE := 26.0
## Relative to the room centre, for news about the room and not one machine.
const POPUP_ROOM_OFFSET := Vector2(165, 10)
## How long a colonist shows what just happened to them.
const EAT_SECONDS := 2.5
const CHEER_SECONDS := 2.0
## A solar storm slowly dims the station and lights the horizon.
const STORM_FADE_SECONDS := 2.0
const STORM_DIM := Color(0.03, 0.01, 0.06, 0.42)

## Room graph to draw; set by Station.
var map: FullStationMap:
	set(value):
		map = value
		_update_backdrop()
## The Colonists node to read; set by Station once injected.
var colonists: Node
## The StationOps node (priority room, seals, room effects); set by Station.
var ops: FullStationOps
## The Colony node (machines, stocks, crew); set by Station. Optional.
var colony: Node:
	set(value):
		if colony != value:
			colony = value
			_connect_colony()

# Static background, drawn behind this node.
var _backdrop: FullStationBackdrop
# Colonists are drawn on this child, one z level up, so the crisis markers
# (story 004, drawn later in the tree) never cover a colonist's status.
var _colonist_layer: Control
# Last horizontal facing per colonist index, kept while standing still.
var _facing: Dictionary = {}
# One sprite per colonist, same order; children of the colonist layer.
var _sprites: Array[AnimatedSprite2D] = []
# Floating texts: {"at": Vector2, "age": float, "text": String, "color": Color}.
var _popups: Array[Dictionary] = []
var _machine_layer: FullMachineLayer
# Room notes, between the machines and the colonists.
var _note_layer: Control
# Room id -> screen rectangle of its note, for the rooms that have one.
var _note_boxes: Dictionary = {}
# Colonist index -> {"clip": StringName, "left": float}: eating or cheering.
var _moments: Dictionary = {}
# 0 = clear, 1 = full storm.
var _storm: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_backdrop = FullStationBackdrop.new()
	_backdrop.show_behind_parent = true
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)
	_update_backdrop()
	_machine_layer = FullMachineLayer.new()
	add_child(_machine_layer)
	_note_layer = Control.new()
	_note_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_note_layer.draw.connect(_draw_notes)
	add_child(_note_layer)
	_colonist_layer = Control.new()
	_colonist_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_colonist_layer.z_index = 1
	_colonist_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_colonist_layer.draw.connect(_draw_colonists)
	add_child(_colonist_layer)


func _process(delta: float) -> void:
	_machine_layer.map = map
	_machine_layer.colony = colony
	if not get_tree().paused:
		_pass_moments(delta)
	_update_sprites()
	if ops != null and not ops.repaired.is_connected(_on_repaired):
		ops.repaired.connect(_on_repaired)
	# Real seconds, so the texts can be read at 4x speed and while paused.
	var seconds := delta / maxf(Engine.time_scale, 0.01)
	for popup in _popups:
		popup["age"] += seconds
	_popups = _popups.filter(func(popup: Dictionary) -> bool: return popup["age"] < POPUP_SECONDS)
	var target := 1.0 if colony != null and colony.storm_left > 0.0 else 0.0
	_storm = move_toward(_storm, target, seconds / STORM_FADE_SECONDS)
	_backdrop.storm = _storm
	queue_redraw()
	_note_layer.queue_redraw()
	_colonist_layer.queue_redraw()


# Floating texts are finished sentences of two seconds: not worth translating again.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_popups.clear()


func _draw() -> void:
	if map == null:
		return
	var font := ThemeDB.fallback_font
	# Doorways under the rooms; stairs over them, so the slab opening and steps show.
	for pair: Array in map.connections:
		if _same_floor(pair[0], pair[1]):
			_draw_doorway(pair[0], pair[1])
	for id in map.room_ids:
		_draw_room(font, id)
	for pair: Array in map.connections:
		if not _same_floor(pair[0], pair[1]):
			_draw_stairs(pair[0], pair[1])
	if _storm > 0.0:
		draw_rect(_backdrop.hull_rect, Color(STORM_DIM, STORM_DIM.a * _storm))
	if colonists == null or ops != null:  # The cards of StationOps replace the rows.
		return
	# Text rows stay on this base layer; only the colonists go above the crisis markers.
	for i in colonists.colonists.size():
		draw_string(font, Vector2(20, _status_row_y(i)), _status_line(colonists.colonists[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)


func _draw_room(font: Font, id: StringName) -> void:
	var room := map.get_room(id)
	var rect := Rect2(_center(id) - ROOM_SIZE / 2.0, ROOM_SIZE)
	var base := Color(room["color"])
	draw_rect(rect, base.darkened(ROOM_DARKEN))
	if ROOM_ART.has(id):
		draw_texture_rect(ROOM_ART[id], rect, false, ROOM_ART_TINT)
	draw_rect(Rect2(rect.position.x, rect.end.y - FLOOR_THICKNESS, rect.size.x, FLOOR_THICKNESS), FLOOR_COLOR)
	draw_rect(rect, base, false, 3.0)
	var name_pos := rect.position + _name_offset(room["name"])
	draw_string_outline(font, name_pos, tr(room["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, SYMBOL_OUTLINE_SIZE, Color.BLACK)
	draw_string(font, name_pos, tr(room["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)


func _name_offset(source: String) -> Vector2:
	return ROOM_NAME_OFFSET + (TALL_NAME_SHIFT if tr(source) != source else Vector2.ZERO)


func _draw_notes() -> void:
	_note_boxes.clear()
	if map == null or ops == null:
		return
	for id in map.room_ids:
		_draw_room_state(id)


# The shutter of a sealed room, the priority brackets, and right of the slots
# what the station loses while the room is down.
func _draw_room_state(id: StringName) -> void:
	var rect := Rect2(_center(id) - ROOM_SIZE / 2.0, ROOM_SIZE)
	var notes: Array[String] = []
	if ops.is_sealed(id):
		_note_layer.draw_rect(rect, SEAL_COLOR)
		var x := rect.position.x
		while x < rect.end.x:
			var run := minf(rect.size.y, rect.end.x - x)
			_note_layer.draw_line(Vector2(x, rect.position.y), Vector2(x + run, rect.position.y + run), SEAL_STRIPE_COLOR, 6.0)
			x += SEAL_STRIPE_STEP
		notes.append(tr("SEALED %d s") % ceili(ops.seal_left(id)))
	if ops.focus_room == id:
		_draw_brackets(rect.grow(-FOCUS_INSET))
		var name_width := ThemeDB.fallback_font.get_string_size(tr(map.get_room(id)["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		FullUiKit.outlined(_note_layer, rect.position + _name_offset(map.get_room(id)["name"]) + Vector2(name_width + 10.0, 0), tr("PRIORITY"), NOTE_FONT_SIZE)
	if ops.is_down(id):
		notes.append(ops.effect_text(id))
	if notes.is_empty():
		return
	var font := ThemeDB.fallback_font
	var text := "\n".join(notes)
	var box := Rect2(_center(id) + NOTE_RECT.position, NOTE_RECT.size)
	box.size.y = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 10.0, NOTE_FONT_SIZE).y + 4.0
	_note_boxes[id] = box
	_note_layer.draw_rect(box, NOTE_BACK_COLOR)
	_note_layer.draw_multiline_string(font, box.position + Vector2(5, 17), text, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 10.0, NOTE_FONT_SIZE, -1, Color.WHITE)


func _draw_brackets(rect: Rect2) -> void:
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var at := rect.position + rect.size * corner
		var inward := Vector2.ONE - corner * 2.0
		_note_layer.draw_line(at, at + Vector2(inward.x * FOCUS_ARM, 0), Color.WHITE, FOCUS_WIDTH)
		_note_layer.draw_line(at, at + Vector2(0, inward.y * FOCUS_ARM), Color.WHITE, FOCUS_WIDTH)


# --- what just happened -------------------------------------------------------

## Floats [param text] up from [param at]. A text that would cover a fresh one
## starts below it.
func popup(at: Vector2, text: String, color: Color = Color.WHITE) -> void:
	for other in _popups:
		var now: Vector2 = other["at"] - Vector2(0, POPUP_RISE * other["age"] / POPUP_SECONDS)
		if absf(now.x - at.x) < 90.0 and absf(now.y - at.y) < POPUP_LINE:
			at.y = now.y + POPUP_LINE
	_popups.append({"at": at, "age": 0.0, "text": text, "color": color})


func _connect_colony() -> void:
	if colony == null:
		return
	colony.feedback.connect(_on_feedback)
	colony.meal_eaten.connect(_on_meal_eaten)
	colony.crew_joined.connect(_on_crew_joined)
	colony.wave_ended.connect(_on_wave_ended)


func _on_repaired(index: int, _room_id: StringName) -> void:
	popup(_above(index), tr("FIXED"))


func _on_feedback(room_id: StringName, slot: int, text: String, good: bool) -> void:
	var at := _center(room_id) + POPUP_ROOM_OFFSET
	if slot >= 0:
		at = FullMachineLayer.slot_rect(map, room_id, slot).get_center()
	popup(at, text, FullUiKit.GOOD_COLOR if good else Color.WHITE)


func _on_meal_eaten(index: int, fed: bool) -> void:
	if not fed:
		popup(_above(index), tr("NO FOOD"), FullUiKit.WARN_COLOR)
		return
	var rules: Dictionary = colony.config["crew"]
	var food: float = rules["meal_food"] * colony.crew.trait_of(index).get("eat", 1.0)
	popup(_above(index), "%s  %s" % [
		FullColonyReport.amount_text(-food, &"food"), FullColonyReport.amount_text(rules["meal_waste"], &"waste")])
	_moments[index] = {"clip": &"eat", "left": EAT_SECONDS}


func _on_crew_joined(index: int) -> void:
	popup(_above(index), tr("%s joins!") % colonists.colonists[index].display_name, FullUiKit.GOOD_COLOR)
	_everyone_cheers()


# Nobody can die, so "nobody lost" means nobody is down when the wave is over.
func _on_wave_ended(_wave: Dictionary) -> void:
	if colonists.colonists.all(func(colonist: FullColonist) -> bool: return not colonist.is_down()):
		_everyone_cheers()


func _everyone_cheers() -> void:
	for i in colonists.colonists.size():
		_moments[i] = {"clip": &"cheer", "left": CHEER_SECONDS}


func _pass_moments(delta: float) -> void:
	for index: int in _moments.keys():
		_moments[index]["left"] -= delta
		if _moments[index]["left"] <= 0.0:
			_moments.erase(index)


# Clip to play instead of the plain one for the status; "" for none.
func _clip_of(index: int, colonist: FullColonist) -> StringName:
	if colony == null or index >= colony.crew.members.size():
		return &""
	if colonist.mover.is_moving():
		var task: FullWorkTask = colony.task_board.task_of(index)
		if task == null or colonist.state != FullColonist.State.WORKING:
			return &""
		if FullJobKind.is_crisis(task.kind):
			return &"run"
		return &"carry" if task.kind in [FullJobKind.BUILD, FullJobKind.SALVAGE] else &""
	if colony.crew.members[index].breakdown_left > 0.0:
		return &"stress"
	# Nobody wakes up to eat or cheer.
	if _moments.has(index) and FullColonistStatus.of(colonist) != FullColonistStatus.Kind.RESTING:
		return _moments[index]["clip"]
	return &""


# Where a text about one person starts: low enough to rise in front of the person
# without covering their name and fatigue bar or the machine plates.
func _above(index: int) -> Vector2:
	return _feet_position(index, colonists.colonists[index]) - Vector2(0, 95)


func _same_floor(a: StringName, b: StringName) -> bool:
	return absf(_center(a).y - _center(b).y) < FullStationPath.SAME_FLOOR_EPSILON


# Doorway through the wall between two rooms on one floor.
func _draw_doorway(a: StringName, b: StringName) -> void:
	var ca := _center(a)
	var cb := _center(b)
	var left := ca if ca.x < cb.x else cb
	var floor_y := left.y + ROOM_SIZE.y / 2.0 - FLOOR_THICKNESS
	var rect := Rect2(left.x + ROOM_SIZE.x / 2.0, floor_y - DOOR_HEIGHT, absf(ca.x - cb.x) - ROOM_SIZE.x, DOOR_HEIGHT + FLOOR_THICKNESS)
	draw_rect(rect, DOORWAY_COLOR)
	draw_line(rect.position, Vector2(rect.end.x, rect.position.y), DOORWAY_EDGE_COLOR, 3.0)
	draw_rect(Rect2(rect.position.x, floor_y, rect.size.x, FLOOR_THICKNESS), FLOOR_COLOR)


# Stairwell between floors: an opening cut through the slab (and both room
# outlines), then steps from the upper floor down to the lower one. The steps
# are a light line over a dark one, so they read on any room fill.
func _draw_stairs(a: StringName, b: StringName) -> void:
	var ca := _center(a)
	var cb := _center(b)
	var upper := ca if ca.y < cb.y else cb
	var lower := cb if ca.y < cb.y else ca
	var sx := FullStationPath.stairs_x(ca, cb, STAIRS_OFFSET_X)
	var top := Vector2(sx - STAIRS_HALF_RUN, upper.y + FEET_OFFSET_Y)
	var bottom := Vector2(sx + STAIRS_HALF_RUN, lower.y + FEET_OFFSET_Y)
	var hole_top := top.y
	var hole_bottom := lower.y - ROOM_SIZE.y / 2.0 + STAIRWELL_OVERLAP
	var hole := Rect2(top.x - STAIRWELL_WIDTH / 2.0, hole_top, STAIRWELL_WIDTH, hole_bottom - hole_top)
	draw_rect(hole, STAIRWELL_COLOR)
	draw_line(hole.position, Vector2(hole.position.x, hole.end.y), FLOOR_COLOR, 2.0)
	draw_line(Vector2(hole.end.x, hole.position.y), hole.end, FLOOR_COLOR, 2.0)
	var steps := PackedVector2Array([top])
	for k in range(1, STAIRS_STEPS + 1):
		var corner := top.lerp(bottom, float(k) / STAIRS_STEPS)
		steps.append(Vector2(steps[steps.size() - 1].x, corner.y))
		steps.append(corner)
	draw_polyline(steps, STAIRS_OUTLINE_COLOR, STAIRS_WIDTH + 4.0)
	draw_polyline(steps, STAIRS_COLOR, STAIRS_WIDTH)


func _draw_colonists() -> void:
	if map == null or colonists == null:
		return
	var font := ThemeDB.fallback_font
	for i in colonists.colonists.size():
		_draw_colonist(_colonist_layer, font, i, colonists.colonists[i])
	for entry in _popups:
		var share: float = entry["age"] / POPUP_SECONDS
		var width := font.get_string_size(entry["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, POPUP_FONT_SIZE).x
		var at: Vector2 = entry["at"] - Vector2(width / 2.0, POPUP_RISE * share)
		# Full strength for the first half, then a fade.
		FullUiKit.outlined(_colonist_layer, at, entry["text"], POPUP_FONT_SIZE, Color(entry["color"], minf(1.0, 2.0 - 2.0 * share)))


# Adds missing sprites, then moves and animates every one.
func _update_sprites() -> void:
	if map == null or colonists == null:
		return
	for i in colonists.colonists.size():
		if i == _sprites.size():
			var person := ops.profile(i) if ops != null else {}
			var sprite := FullColonistFigure.create(FullCrewLook.sprite_index(i, person))
			sprite.material = FullCrewLook.material(person)
			sprite.process_mode = Node.PROCESS_MODE_PAUSABLE
			# Behind the layer's own drawing, so bars and symbols stay on top.
			sprite.show_behind_parent = true
			_colonist_layer.add_child(sprite)
			_sprites.append(sprite)
		var colonist: FullColonist = colonists.colonists[i]
		var feet := _feet_position(i, colonist)
		FullColonistFigure.update(_sprites[i], feet, FullColonistStatus.of(colonist), _facing.get(i, 1.0), _clip_of(i, colonist))


# Where the colonist's feet are now; also remembers which way they last walked.
func _feet_position(index: int, colonist: FullColonist) -> Vector2:
	var mover := colonist.mover
	var slot := Vector2(FIRST_COLONIST_X + index * COLONIST_SPACING, FEET_OFFSET_Y)
	var feet := _center(mover.room_id) + slot
	if mover.is_moving():
		var to_center := _center(mover.next_room())
		var points := FullStationPath.waypoints(feet, to_center + slot, FullStationPath.stairs_x(_center(mover.room_id), to_center, STAIRS_OFFSET_X), STAIRS_HALF_RUN)
		var progress := mover.hop_progress()
		feet = FullStationPath.position_at(points, progress)
		var facing := FullStationPath.facing_at(points, progress)
		if facing != 0.0:
			_facing[index] = facing
	return feet


# Fatigue bar, initial and status symbol above one colonist.
func _draw_colonist(canvas: CanvasItem, font: Font, index: int, colonist: FullColonist) -> void:
	var mover := colonist.mover
	if mover.is_moving() and not _same_floor(mover.room_id, mover.next_room()):
		# On the stairs the label would cross the crisis plates of the lower room.
		return
	var feet := _feet_position(index, colonist)
	var status := FullColonistStatus.of(colonist)
	# Somebody who eats or breaks down is on their feet, whatever the status says.
	var height := FullColonistFigure.height(status) if _clip_of(index, colonist) == &"" else FullColonistFigure.STANDING_HEIGHT
	# Fatigue bar above the figure; initial on its left, status symbol on its right.
	var bar_top_left := feet + Vector2(-BAR_SIZE.x / 2.0, -height - BAR_GAP - BAR_SIZE.y)
	var note: Rect2 = _note_boxes.get(mover.room_id, Rect2())
	if note.grow(LABEL_HALF_WIDTH).has_point(bar_top_left + BAR_SIZE / 2.0):
		# In front of the face rather than over what the room has lost.
		bar_top_left.y = note.end.y + LABEL_HALF_HEIGHT
	_draw_fatigue_bar(canvas, bar_top_left, FullColonistStatus.fatigue_ratio(colonist))
	var mid_y := bar_top_left.y + BAR_SIZE.y / 2.0
	var initial_pos := Vector2(bar_top_left.x - 16.0, mid_y + 6.0)
	var initial := colonist.display_name.left(1)
	canvas.draw_string_outline(font, initial_pos, initial, HORIZONTAL_ALIGNMENT_LEFT, -1, INITIAL_FONT_SIZE, 4, Color.BLACK)
	canvas.draw_string(font, initial_pos, initial, HORIZONTAL_ALIGNMENT_LEFT, -1, INITIAL_FONT_SIZE, Color.WHITE)
	# Black outline under the white symbol: readable on every room colour.
	var symbol_pos := Vector2(bar_top_left.x + BAR_SIZE.x + 6.0, mid_y + 7.0)
	var symbol := FullColonistStatus.symbol(status)
	canvas.draw_string_outline(font, symbol_pos, symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, SYMBOL_FONT_SIZE, SYMBOL_OUTLINE_SIZE, Color.BLACK)
	canvas.draw_string(font, symbol_pos, symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, SYMBOL_FONT_SIZE, Color.WHITE)


# One bottom-left text row: name, status, room (or "from > to"), fatigue.
func _status_line(colonist: FullColonist) -> String:
	var mover := colonist.mover
	var place := tr(map.get_room(mover.room_id)["name"])
	if mover.is_moving():
		place = "%s > %s" % [place, tr(map.get_room(mover.next_room())["name"])]
	return "%s  %s  %s  %d/%d" % [
		colonist.display_name, FullColonistStatus.label(FullColonistStatus.of(colonist)), place,
		colonist.fatigue, colonist.fatigue_max,
	]


# Fatigue bar: dark slot with a light fill, [param ratio] (0-1) of the width.
func _draw_fatigue_bar(canvas: CanvasItem, top_left: Vector2, ratio: float) -> void:
	canvas.draw_rect(Rect2(top_left, BAR_SIZE).grow(1.0), BAR_BORDER_COLOR)
	canvas.draw_rect(Rect2(top_left, BAR_SIZE), BAR_BACK_COLOR)
	canvas.draw_rect(Rect2(top_left, Vector2(BAR_SIZE.x * ratio, BAR_SIZE.y)), BAR_FILL_COLOR)


# Baseline y of colonist [param index]'s text row, stacked up from the screen bottom.
func _status_row_y(index: int) -> float:
	var rows: int = colonists.colonists.size()
	return get_viewport_rect().size.y - STATUS_BOTTOM_MARGIN - (rows - 1 - index) * STATUS_LINE_HEIGHT


# Hull outline around all rooms; called when the map arrives.
func _update_backdrop() -> void:
	if _backdrop == null or map == null:
		return
	var bounds := Rect2(_center(map.room_ids[0]) - ROOM_SIZE / 2.0, ROOM_SIZE)
	for id in map.room_ids:
		bounds = bounds.merge(Rect2(_center(id) - ROOM_SIZE / 2.0, ROOM_SIZE))
	_backdrop.hull_rect = bounds.grow(HULL_MARGIN)
	_backdrop.queue_redraw()


func _center(room_id: StringName) -> Vector2:
	var pos: Array = map.get_room(room_id)["pos"]
	return Vector2(pos[0], pos[1])
