## Draws the machine slots of every room and the machines in them (issue #52),
## on the floor behind the colonists.
##
## Display only. Reads [FullColony] and what the player is doing in [FullColonyPanel]
## (placing a machine, or one selected). A machine is a picture from
## `assets/art/machines/`, or a plain box while the file is missing. State is
## always written on the plate above the machine; colour and movement only
## repeat it. Nothing here moves faster than once a second.
class_name FullMachineLayer
extends Control

const ART_PATH := "res://assets/art/machines/%s.webp"
const MACHINE_SHADER := preload("res://src/full_mode/ui/machine.gdshader")
## Slots relative to the room centre.
const SLOTS: Array[Rect2] = [Rect2(-230, -78, 150, 190), Rect2(-70, -78, 150, 190)]
const PLATE_HEIGHT := 24.0
const ART_SIZE := 130.0
## Floor line relative to the room centre; the machine stands on it.
const FLOOR_Y := 107.0
const PLATE_COLOR := Color(0.03, 0.045, 0.075, 0.88)
const PLATE_FONT_SIZE := 15
const EMPTY_COLOR := Color(1.0, 1.0, 1.0, 0.2)
const BOX_COLOR := Color(0.42, 0.48, 0.58)
const LAMP_ON := Color(0.55, 1.0, 0.72)
const LAMP_OFF := Color(0.3, 0.3, 0.34)
## One slow swell of a legal slot and one bob of a running machine, in seconds.
const GLOW_SECONDS := 1.8
const BOB_SECONDS := 1.4
const BOB_PIXELS := 2.0

## Room graph, set by the station view.
var map: FullStationMap
## The Colony node to read; set by the station view.
var colony: FullColony

# Machine id -> its picture.
var _sprites: Dictionary = {}
var _clock: float = 0.0
static var _art: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	# The glow of the slots keeps going while paused, because the player can
	# build then; running machines stand still with the rest of the station.
	_clock += delta / maxf(Engine.time_scale, 0.01)
	if map == null or colony == null:
		return
	_update_sprites()
	queue_redraw()


## Picture of machine [param type], or null when there is none yet.
static func art_of(type: StringName) -> Texture2D:
	if not _art.has(type):
		var path := ART_PATH % type
		_art[type] = load(path) if ResourceLoader.exists(path) else null
	return _art[type]


## Screen rectangle of [param slot] in [param room_id].
static func slot_rect(p_map: FullStationMap, room_id: StringName, slot: int) -> Rect2:
	var pos: Array = p_map.get_room(room_id)["pos"]
	return Rect2(Vector2(pos[0], pos[1]) + SLOTS[slot].position, SLOTS[slot].size)


## Slot under [param point] as {room_id, slot}, or {} when there is none.
static func slot_at(p_map: FullStationMap, point: Vector2) -> Dictionary:
	for room_id in p_map.room_ids:
		for slot in SLOTS.size():
			if slot_rect(p_map, room_id, slot).has_point(point):
				return {"room_id": room_id, "slot": slot}
	return {}


## What a built machine is doing, as {text, color}: the reason it stopped, or
## that it works. The text is English; [method FullColonyReport.state_text]
## translates it.
static func status_of(machine: FullMachine) -> Dictionary:
	match machine.reason:
		"":
			return {"text": "RUNNING" if machine.state == FullMachine.State.RUNNING else "WORKING", "color": FullUiKit.GOOD_COLOR}
		"NEEDS CREW":
			return {"text": "NEEDS CREW", "color": FullUiKit.TEXT_COLOR}
		"OFF", "STOCK FULL", "WASTE LOW":
			return {"text": machine.reason, "color": FullUiKit.DIM_COLOR}
	return {"text": machine.reason, "color": FullUiKit.WARN_COLOR}


# --- pictures ---------------------------------------------------------------

func _update_sprites() -> void:
	var alive := {}
	for machine in colony.machines:
		alive[machine.id] = true
		if not _sprites.has(machine.id):
			_sprites[machine.id] = _create_sprite(machine)
		_place_sprite(_sprites[machine.id], machine)
	for id: int in _sprites.keys():
		if not alive.has(id):
			_sprites[id].queue_free()
			_sprites.erase(id)


func _create_sprite(machine: FullMachine) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = art_of(machine.type)
	sprite.centered = false
	# Behind this layer's own drawing, so plates and outlines stay on top.
	sprite.show_behind_parent = true
	if sprite.texture != null:
		var art_size := sprite.texture.get_size()
		sprite.offset = Vector2(-art_size.x / 2.0, -art_size.y)
		sprite.scale = Vector2.ONE * (ART_SIZE / art_size.y)
	var look := ShaderMaterial.new()
	look.shader = MACHINE_SHADER
	sprite.material = look
	add_child(sprite)
	return sprite


func _place_sprite(sprite: Sprite2D, machine: FullMachine) -> void:
	var rect := slot_rect(map, machine.room_id, machine.slot)
	var feet := Vector2(rect.get_center().x, rect.position.y - SLOTS[machine.slot].position.y + FLOOR_Y)
	if machine.state == FullMachine.State.RUNNING and machine.powered and not get_tree().paused:
		# Each machine keeps its own beat, so a full station does not pulse as one.
		feet.y -= BOB_PIXELS * (0.5 + 0.5 * sin(TAU * (_clock / BOB_SECONDS + machine.id * 0.37)))
	sprite.position = feet
	var look: ShaderMaterial = sprite.material
	look.set_shader_parameter("blueprint", 0.0 if machine.is_built() else 1.0)
	look.set_shader_parameter("grey", 0.85 if machine.is_built() and is_dark(machine) else 0.0)


## True when the machine should look switched off.
static func is_dark(machine: FullMachine) -> bool:
	return machine.reason in ["NO POWER", "OFF", "ROOM DOWN", "STORM"]


# --- slots and plates -------------------------------------------------------

func _draw() -> void:
	if map == null or colony == null:
		return
	var panel: FullColonyPanel = colony.get_node_or_null(FullColonyPanel.NODE_NAME)
	var placing := panel.placing if panel != null else &""
	var selected := panel.selected if panel != null else null
	var pointed := slot_at(map, get_viewport().get_mouse_position())
	for room_id in map.room_ids:
		for slot in SLOTS.size():
			var rect := slot_rect(map, room_id, slot)
			var is_pointed: bool = not pointed.is_empty() and pointed["room_id"] == room_id and pointed["slot"] == slot
			var machine := colony.machine_at(room_id, slot)
			if machine != null:
				_draw_machine(rect, machine)
				if machine == selected:
					draw_rect(rect.grow(2.0), FullUiKit.ACCENT_COLOR, false, 3.0)
				elif is_pointed and placing == &"":
					draw_rect(rect.grow(1.0), Color(FullUiKit.ACCENT_COLOR, 0.6), false, 2.0)
			elif placing == &"":
				_draw_empty(rect, is_pointed)
			elif can_stand_in(colony, placing, room_id):
				_draw_target(rect, placing, room_id, slot, is_pointed)


## True when [param type] may ever stand in [param room_id], whatever it costs.
static func can_stand_in(p_colony: FullColony, type: StringName, room_id: StringName) -> bool:
	var rooms: Array = p_colony.config["machines"][String(type)].get("rooms", [])
	return rooms.is_empty() or rooms.has(String(room_id))


## True when the machine of data entry [param def] does better in its home room;
## some can only stand there and gain nothing.
static func has_bonus(def: Dictionary) -> bool:
	return def.has("home_out") or def.has("home_power")


func _draw_machine(rect: Rect2, machine: FullMachine) -> void:
	var def: Dictionary = colony.config["machines"][String(machine.type)]
	if art_of(machine.type) == null:
		_draw_box(rect, machine)
	var plate := Rect2(rect.position, Vector2(rect.size.x, PLATE_HEIGHT))
	draw_rect(plate, PLATE_COLOR)
	if machine.state == FullMachine.State.BLUEPRINT:
		_draw_dashes(Rect2(rect.position + Vector2(4, PLATE_HEIGHT + 30), Vector2(rect.size.x - 8, rect.size.y - PLATE_HEIGHT - 36)), FullUiKit.ACCENT_COLOR)
		var done := colony.progress_ratio(machine)
		_plate_text(plate, tr("BUILD %d%%") % roundi(100.0 * done), FullUiKit.ACCENT_COLOR, false)
		_plate_bar(plate, done, FullUiKit.ACCENT_COLOR)
		return
	if machine.reason == "":
		_plate_text(plate, tr(def["name"]), FullUiKit.TEXT_COLOR, true)
	else:
		var status := status_of(machine)
		_plate_text(plate, FullColonyReport.state_text(status["text"]), status["color"], true)
	if machine.state == FullMachine.State.RUNNING:
		_plate_bar(plate, colony.progress_ratio(machine), FullUiKit.GOOD_COLOR if machine.powered else FullUiKit.DIM_COLOR)
	elif machine.reason == "NEEDS CREW":
		draw_rect(plate, FullUiKit.TEXT_COLOR, false, 2.0)
	# Steady lamp: filled = on, hollow = dark.
	var lamp := Vector2(plate.end.x - 11.0, plate.get_center().y - 1.0)
	if is_dark(machine):
		draw_circle(lamp, 4.5, LAMP_OFF)
		draw_arc(lamp, 4.5, 0.0, TAU, 16, FullUiKit.DIM_COLOR, 1.0)
	else:
		draw_circle(lamp, 4.5, LAMP_ON)


func _plate_text(plate: Rect2, text: String, color: Color, has_lamp: bool) -> void:
	var font := ThemeDB.fallback_font
	var width := plate.size.x - (22.0 if has_lamp else 6.0)
	draw_string(font, plate.position + Vector2(5, 16), text, HORIZONTAL_ALIGNMENT_LEFT, width, PLATE_FONT_SIZE, color)


func _plate_bar(plate: Rect2, ratio: float, color: Color) -> void:
	var bar := Rect2(plate.position.x, plate.end.y - 4.0, plate.size.x, 4.0)
	draw_rect(bar, Color.BLACK)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(ratio, 0.0, 1.0), bar.size.y)), color)


# Stand-in while the picture of a machine is missing.
func _draw_box(rect: Rect2, machine: FullMachine) -> void:
	var box := Rect2(rect.position + Vector2(20, 90), Vector2(rect.size.x - 40, FLOOR_Y - SLOTS[0].position.y - 90))
	var color := BOX_COLOR.darkened(0.5 if is_dark(machine) else 0.0)
	color.a = 0.4 if machine.state == FullMachine.State.BLUEPRINT else 1.0
	draw_rect(box, color)
	draw_rect(box, FullUiKit.LINE_COLOR, false, 2.0)


# Outside build mode a free slot is only a hint on the floor.
func _draw_empty(rect: Rect2, is_pointed: bool) -> void:
	var color := Color(1, 1, 1, 0.45) if is_pointed else EMPTY_COLOR
	var pad := Rect2(rect.position.x + 15, rect.end.y - 62, rect.size.x - 30, 56)
	_draw_dashes(pad, color)
	_draw_plus(pad.get_center(), 9.0, color, 3.0)


func _draw_target(rect: Rect2, type: StringName, room_id: StringName, slot: int, is_pointed: bool) -> void:
	var is_free := colony.can_place(type, room_id, slot) == ""
	var color := FullUiKit.ACCENT_COLOR if is_free else FullUiKit.WARN_COLOR
	var swell := 0.5 + 0.5 * sin(TAU * _clock / GLOW_SECONDS)
	draw_rect(rect, Color(color, 0.32 if is_pointed else 0.1 + 0.1 * swell))
	draw_rect(rect, Color(color, 1.0 if is_pointed else 0.65 + 0.35 * swell), false, 4.0 if is_pointed else 3.0)
	var art := art_of(type)
	if is_pointed and art != null:
		draw_texture_rect(art, Rect2(rect.get_center().x - ART_SIZE / 2.0, rect.position.y - SLOTS[slot].position.y + FLOOR_Y - ART_SIZE, ART_SIZE, ART_SIZE), false, Color(1, 1, 1, 0.65))
	else:
		_draw_plus(rect.get_center() + Vector2(0, 20), 16.0, color, 5.0)
	if colony.is_home(type, room_id) and has_bonus(colony.definition(type)):
		var tag := Rect2(rect.position, Vector2(rect.size.x, PLATE_HEIGHT))
		draw_rect(tag, color)
		draw_string(ThemeDB.fallback_font, tag.position + Vector2(0, 18), tr("HOME: BONUS"), HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 16, Color.BLACK)


func _draw_plus(at: Vector2, arm: float, color: Color, width: float) -> void:
	draw_line(at - Vector2(arm, 0), at + Vector2(arm, 0), color, width)
	draw_line(at - Vector2(0, arm), at + Vector2(0, arm), color, width)


func _draw_dashes(rect: Rect2, color: Color) -> void:
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in 4:
		draw_dashed_line(corners[i], corners[(i + 1) % 4], color, 2.0, 7.0)
