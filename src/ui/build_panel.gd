## The build list, or the switches of the selected machine (story 014).
##
## Every row of the list shows what a machine costs, its power, what it gives and
## what it takes in return, before the player pays. Passes requests on through its
## signals; the rules are in [Colony].
class_name BuildPanel
extends Control

const SIZE := Vector2(446, 370)
const ROW_HEIGHT := 68.0
const ROW_GAP := 4.0
const MARGIN := 7.0
const NAME_FONT_SIZE := 20
const TEXT_FONT_SIZE := 16

## The player picked [param type] to place, or the active one again to stop.
signal type_picked(type: StringName)
## The player switched the selected machine on or off.
signal switched
## The player takes the selected machine down.
signal removed
## The player closed the switches.
signal closed

## The Colony node to read.
var colony: Colony
## Machine type being placed, or empty; set by [ColonyPanel].
var placing: StringName = &""
## Machine whose switches are shown, or null for the list; set by [ColonyPanel].
var selected: Machine

var _list: Panel
# Machine type -> its button and cost label.
var _rows: Dictionary = {}
var _switches: Panel
var _title: Label
var _state: Label
var _facts: Label
var _switch: Button
var _remove: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list = UiKit.panel(self, Rect2(Vector2.ZERO, SIZE))
	for type: String in colony.config["machines"]:
		_add_row(StringName(type))
	_build_switches()


func _process(_delta: float) -> void:
	if colony.stocks.is_empty():
		return
	_list.visible = selected == null
	_switches.visible = selected != null
	if selected != null:
		_refresh_switches()
		return
	var goal_types: Array = colony.current_goal()["types"]
	for type: StringName in _rows:
		var button: Button = _rows[type]["button"]
		button.set_pressed_no_signal(placing == type)
		var is_affordable: bool = colony.stocks[&"parts"] >= colony.definition(type)["cost"]
		UiKit.write(_rows[type]["cost"], tr("%d parts") % int(colony.definition(type)["cost"]),
				UiKit.TEXT_COLOR if is_affordable else UiKit.WARN_COLOR)
		_rows[type]["goal"].visible = goal_types.has(String(type))
		_rows[type]["power"].text = tr("%+d power") % int(colony.definition(type)["power"])
		_rows[type]["good"].text = _good_text(colony.definition(type))


## List button of [param type], for tests.
func button_of(type: StringName) -> Button:
	return _rows[type]["button"]


func _add_row(type: StringName) -> void:
	var def := colony.definition(type)
	var top := MARGIN + _rows.size() * (ROW_HEIGHT + ROW_GAP)
	var button := UiKit.button(_list, Rect2(MARGIN, top, SIZE.x - 2.0 * MARGIN, ROW_HEIGHT), TEXT_FONT_SIZE)
	button.toggle_mode = true
	button.pressed.connect(func() -> void: type_picked.emit(type))
	var art := TextureRect.new()
	art.texture = MachineLayer.ART.get(type)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(art)
	art.position = Vector2(6, 6)
	art.size = Vector2(56, 56)
	UiKit.label(button, Rect2(70, 2, 130, 26), NAME_FONT_SIZE).text = def["name"]
	var cost := UiKit.label(button, Rect2(204, 2, 90, 26), NAME_FONT_SIZE)
	var power := UiKit.label(button, Rect2(296, 2, 126, 26), NAME_FONT_SIZE)
	var good := UiKit.label(button, Rect2(70, 25, 352, 22), TEXT_FONT_SIZE)
	UiKit.label(button, Rect2(70, 44, 352, 22), TEXT_FONT_SIZE, UiKit.WARN_COLOR).text = def["bad"]
	# The current goal asks for this one: a bar on the left edge.
	var goal := ColorRect.new()
	goal.color = UiKit.ACCENT_COLOR
	goal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(goal)
	goal.size = Vector2(6, ROW_HEIGHT)
	_rows[type] = {"button": button, "cost": cost, "goal": goal, "power": power, "good": good}


# What it gives, and in brackets what its best room gives instead.
func _good_text(def: Dictionary) -> String:
	if def.get("home_good", "") == "":
		return tr(def["good"])
	return tr("%s (%s)") % [tr(def["good"]), tr(def["home_good"])]


func _build_switches() -> void:
	_switches = UiKit.panel(self, Rect2(Vector2.ZERO, SIZE))
	_title = UiKit.label(_switches, Rect2(16, 10, 414, 34), 24)
	_state = UiKit.label(_switches, Rect2(16, 46, 414, 30), NAME_FONT_SIZE)
	_facts = UiKit.label(_switches, Rect2(16, 82, 414, 100), 18, UiKit.DIM_COLOR)
	_facts.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_switch = UiKit.button(_switches, Rect2(16, 196, 414, 50), NAME_FONT_SIZE)
	_switch.pressed.connect(func() -> void: switched.emit())
	_remove = UiKit.button(_switches, Rect2(16, 254, 414, 50), NAME_FONT_SIZE)
	_remove.pressed.connect(func() -> void: removed.emit())
	var back := UiKit.button(_switches, Rect2(16, 312, 414, 46), NAME_FONT_SIZE)
	back.text = "Back to the build list"
	back.pressed.connect(func() -> void: closed.emit())


func _refresh_switches() -> void:
	var def := colony.definition(selected.type)
	_title.text = tr("%s: %s") % [tr(def["name"]), tr(colony.map.get_room(selected.room_id)["name"])]
	var is_fine := selected.is_built() and selected.stop == Machine.Stop.NONE
	UiKit.write(_state, tr(MachineLayer.status_text(selected, colony.progress_of(selected))), UiKit.GOOD_COLOR if is_fine else UiKit.WARN_COLOR)
	var lines := PackedStringArray([tr("%+d power") % int(colony.power_in(selected.type, selected.room_id)), tr(def["good"])])
	if colony.is_home(selected.type, selected.room_id):
		lines.append(tr("%s: %s") % [tr("Bonus here"), tr(def["home_good"])])
	lines.append(tr(def["bad"]))
	_facts.text = "\n".join(lines)
	_switch.visible = selected.is_built()
	_switch.text = tr("Switch off") if selected.is_on else tr("Switch on")
	_remove.text = tr("Take down: %d parts back") % colony.refund_of(selected)
