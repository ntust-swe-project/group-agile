## The controls of [Colony] (story 014): stock tiles, the current goal, the build
## list, and clicks on machine slots.
##
## Shows state and passes requests on; every rule is in [Colony]. Works in a pause.
## Input: pick a machine in the list, then left click a slot; right click or Esc
## stops placing. Left click a machine for its switches. Clicks that mean neither go
## on to [StationOps]' panel (priority room, seal), which stands earlier in the tree.
class_name ColonyPanel
extends CanvasLayer

const BAR_POSITION := Vector2(440, 10)
const GOAL_RECT := Rect2(440, 98, 1060, 40)
const GOAL_FONT_SIZE := 22
const BUILD_POSITION := Vector2(1036, 690)
## A refused placement stays readable this long.
const ERROR_SECONDS := 2.5

## The Colony node; set by it.
var colony: Colony
## Machine type the player is placing, or empty.
var placing: StringName = &""
## Machine whose switches are open, or null.
var selected: Machine

var _bar: ResourceBar
var _goal: Label
var _build: BuildPanel
var _error: String = ""
var _error_left: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bar = ResourceBar.new()
	_bar.colony = colony
	_bar.position = BAR_POSITION
	add_child(_bar)
	_goal = UiKit.label(self, GOAL_RECT, GOAL_FONT_SIZE)
	_build = BuildPanel.new()
	_build.colony = colony
	_build.position = BUILD_POSITION
	add_child(_build)
	_build.type_picked.connect(func(type: StringName) -> void: placing = &"" if placing == type else type)
	_build.switched.connect(func() -> void: colony.set_on(selected, not selected.is_on))
	_build.removed.connect(func() -> void:
		colony.remove(selected)
		selected = null)
	_build.closed.connect(func() -> void: selected = null)
	Events.game_ended.connect(func(_won: bool, _reason: StringName) -> void: visible = false)


func _process(delta: float) -> void:
	if colony.stocks.is_empty():
		return
	_error_left -= delta / maxf(Engine.time_scale, 0.01)
	_build.placing = placing
	_build.selected = selected
	for layer: MachineLayer in get_tree().get_nodes_in_group(&"machine_layer"):
		layer.placing = placing
		layer.selected = selected
	if _error_left > 0.0:
		UiKit.write(_goal, _error, UiKit.WARN_COLOR)
	elif placing != &"":
		UiKit.write(_goal, tr("Click a framed slot to build: %s. Right click: stop") % tr(colony.definition(placing)["name"]),
				UiKit.ACCENT_COLOR)
	else:
		UiKit.write(_goal, tr("Goal: %s") % tr(colony.current_goal()["text"]))


func _unhandled_input(event: InputEvent) -> void:
	if not visible or colony.stocks.is_empty():
		return
	var is_right_click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT
	if is_right_click or event.is_action_pressed(&"ui_cancel"):
		if placing == &"" and selected == null:
			return
		# With only the switches open, a right click still seals the room under it.
		var is_for_the_room: bool = is_right_click and placing == &""
		placing = &""
		selected = null
		if not is_for_the_room:
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if click(event.position):
			get_viewport().set_input_as_handled()


## Left click at [param point]: places the held machine, or opens the machine there.
## False when the click means nothing here.
func click(point: Vector2) -> bool:
	var target := MachineLayer.slot_at(colony.map, point)
	if placing != &"":
		if target.is_empty():
			return true
		_error = colony.placement_error(placing, target["room_id"], target["slot"])
		if _error != "":
			_error_left = ERROR_SECONDS
		elif colony.place(placing, target["room_id"], target["slot"]):
			placing = &""
		return true
	var machine := colony.machine_at(target["room_id"], target["slot"]) if not target.is_empty() else null
	if machine == null:
		return false
	selected = machine
	return true
