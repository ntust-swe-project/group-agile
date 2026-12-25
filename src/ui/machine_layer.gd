## Draws the machine slots of every room and the machines in them (story 014), on
## the floor behind the colonists.
##
## Display only. What a machine does is written on the plate above it; the picture
## only repeats it. While the player holds a machine ([member placing]) the slots
## that take it are framed.
class_name MachineLayer
extends Control

const ROOM_SIZE := Vector2(500, 230)
const ART := {
	&"recycler": preload("res://assets/art/machines/recycler.webp"),
	&"grow_bed": preload("res://assets/art/machines/grow_bed.webp"),
	&"burner": preload("res://assets/art/machines/burner.webp"),
	&"solar": preload("res://assets/art/machines/solar.webp"),
	&"arm": preload("res://assets/art/machines/arm.webp"),
}
const MACHINE_SHADER := preload("res://src/ui/machine.gdshader")
## Slots relative to the room centre: left of the stairs, under the room name.
const SLOTS: Array[Rect2] = [Rect2(-240, -24, 132, 131), Rect2(-102, -24, 132, 131)]
const PLATE_HEIGHT := 26.0
const ART_SIZE := 102.0
const FONT_SIZE := 16
const PLATE_COLOR := Color(0.03, 0.045, 0.075, 0.9)
const EMPTY_COLOR := Color(1.0, 1.0, 1.0, 0.22)
## A stock change floats up from its machine for this long.
const FLOAT_SECONDS := 1.6
const FLOAT_RISE := 16.0
## Changes at one place within this time share a line instead of covering each other.
const FLOAT_JOIN_SECONDS := 0.8
const FLOAT_FONT_SIZE := 22
const STOCK_NAMES := {&"food": "food", &"parts": "parts", &"waste": "waste"}
const STOP_TEXT := {
	Machine.Stop.OFF: "Off",
	Machine.Stop.ROOM_DOWN: "Room down",
	Machine.Stop.NO_POWER: "No power",
	Machine.Stop.NO_WASTE: "Needs waste",
	Machine.Stop.STOCK_FULL: "Store full",
	Machine.Stop.NEEDS_CREW: "Needs crew",
}

## The Colony node to read; set by the station view.
var colony: Colony
## Machine type the player holds, or empty; set by [ColonyPanel].
var placing: StringName = &""
## Machine open in the build panel, or null; set by [ColonyPanel].
var selected: Machine

# Machine id -> its picture.
var _sprites: Dictionary = {}
# {at, text, age} of every floating stock change.
var _floats: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(&"machine_layer")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	colony.stock_moved.connect(_on_stock_moved)


func _process(delta: float) -> void:
	for entry in _floats:
		entry["age"] += delta / maxf(Engine.time_scale, 0.01)
	_floats = _floats.filter(func(entry: Dictionary) -> bool: return entry["age"] < FLOAT_SECONDS)
	_update_sprites()
	queue_redraw()


## Screen rectangle of [param slot] in [param room_id].
static func slot_rect(map: StationMap, room_id: StringName, slot: int) -> Rect2:
	var pos: Array = map.get_room(room_id)["pos"]
	return Rect2(Vector2(pos[0], pos[1]) + SLOTS[slot].position, SLOTS[slot].size)


## Slot under [param point] as {room_id, slot}, or {} when there is none.
static func slot_at(map: StationMap, point: Vector2) -> Dictionary:
	for room_id in map.room_ids:
		for slot in SLOTS.size():
			if slot_rect(map, room_id, slot).has_point(point):
				return {"room_id": room_id, "slot": slot}
	return {}


## What [param machine] is doing, in two or three words. [param progress] is
## [method Colony.progress_of] it.
static func status_text(machine: Machine, progress: float) -> String:
	if not machine.is_built():
		return "Being built" if progress > 0.0 else "To be built"
	return STOP_TEXT.get(machine.stop, "Working")


# --- pictures ---------------------------------------------------------------

func _update_sprites() -> void:
	var alive := {}
	for machine in colony.machines:
		alive[machine.id] = true
		if not _sprites.has(machine.id):
			_sprites[machine.id] = _create_sprite(machine)
		var look: ShaderMaterial = _sprites[machine.id].material
		var is_dark: bool = machine.stop in [Machine.Stop.OFF, Machine.Stop.ROOM_DOWN, Machine.Stop.NO_POWER]
		look.set_shader_parameter("blueprint", 0.0 if machine.is_built() else 1.0)
		look.set_shader_parameter("grey", 0.85 if is_dark else 0.0)
	for id: int in _sprites.keys():
		if not alive.has(id):
			_sprites[id].queue_free()
			_sprites.erase(id)


func _create_sprite(machine: Machine) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = ART.get(machine.type)
	# Behind this layer's own drawing, so plates and frames stay on top.
	sprite.show_behind_parent = true
	var rect := slot_rect(colony.map, machine.room_id, machine.slot)
	sprite.position = Vector2(rect.get_center().x, rect.end.y - ART_SIZE / 2.0)
	if sprite.texture != null:
		sprite.scale = Vector2.ONE * (ART_SIZE / sprite.texture.get_size().y)
	sprite.material = ShaderMaterial.new()
	sprite.material.shader = MACHINE_SHADER
	add_child(sprite)
	return sprite


# --- slots, plates and floating texts -----------------------------------------

func _draw() -> void:
	if colony.stocks.is_empty():
		return
	for room_id in colony.map.room_ids:
		for slot in mini(SLOTS.size(), int(colony.config["slots_per_room"])):
			var rect := slot_rect(colony.map, room_id, slot)
			var machine := colony.machine_at(room_id, slot)
			if machine != null:
				_draw_plate(rect, machine)
				if machine == selected:
					draw_rect(rect.grow(1.0), UiKit.ACCENT_COLOR, false, 3.0)
			elif placing == &"":
				_draw_corners(rect, EMPTY_COLOR)
			elif colony.allows_room(placing, room_id):
				_draw_target(rect, room_id)
	for entry in _floats:
		var at: Vector2 = entry["at"] - Vector2(0, FLOAT_RISE * entry["age"] / FLOAT_SECONDS)
		_draw_text(at, entry["text"], FLOAT_FONT_SIZE)


# Name while it works, otherwise what is wrong; the bar is the cycle or the job.
func _draw_plate(rect: Rect2, machine: Machine) -> void:
	var plate := Rect2(rect.position, Vector2(rect.size.x, PLATE_HEIGHT))
	draw_rect(plate, PLATE_COLOR)
	var is_working := machine.is_built() and machine.stop == Machine.Stop.NONE
	var progress := colony.progress_of(machine)
	var text: String = colony.definition(machine.type)["name"] if is_working else status_text(machine, progress)
	var color := UiKit.WARN_COLOR
	if is_working:
		color = UiKit.TEXT_COLOR
	elif not machine.is_built():
		color = UiKit.ACCENT_COLOR
	var font := ThemeDB.fallback_font
	draw_string(font, plate.position + Vector2(6, 18), tr(text), HORIZONTAL_ALIGNMENT_LEFT, plate.size.x - 10, FONT_SIZE, color)
	draw_rect(Rect2(plate.position.x, plate.end.y - 4, plate.size.x * progress, 4), color)


func _draw_target(rect: Rect2, room_id: StringName) -> void:
	draw_rect(rect, Color(UiKit.ACCENT_COLOR, 0.16))
	draw_rect(rect, UiKit.ACCENT_COLOR, false, 3.0)
	var text := tr("Bonus here") if colony.is_home(placing, room_id) else tr("Build here")
	_draw_text(rect.position + Vector2(8, rect.size.y / 2.0), text, FONT_SIZE)


# An empty slot: four corners, quiet enough to leave the room readable.
func _draw_corners(rect: Rect2, color: Color) -> void:
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var at := rect.position + rect.size * corner
		var inward := (Vector2.ONE - corner * 2.0) * 18.0
		draw_line(at, at + Vector2(inward.x, 0), color, 2.0)
		draw_line(at, at + Vector2(0, inward.y), color, 2.0)


func _draw_text(at: Vector2, text: String, font_size: int) -> void:
	var font := ThemeDB.fallback_font
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color.BLACK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)


func _on_stock_moved(room_id: StringName, slot: int, amounts: Dictionary) -> void:
	var parts := PackedStringArray()
	for stock: StringName in amounts:
		parts.append("%+d %s" % [roundi(amounts[stock]), tr(STOCK_NAMES[stock])])
	var pos: Array = colony.map.get_room(room_id)["pos"]
	var at := Vector2(pos[0] + 60.0, pos[1] - 40.0)
	if slot >= 0:
		at = slot_rect(colony.map, room_id, slot).position + Vector2(4, -6)
	var text := "  ".join(parts)
	for entry in _floats:
		if entry["at"] == at and entry["age"] < FLOAT_JOIN_SECONDS:
			entry["text"] += "  " + text
			return
	_floats.append({"at": at, "text": text, "age": 0.0})
