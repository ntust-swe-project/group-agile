## Build palette, or the inspector of the selected machine (issue #52).
##
## The palette shows what a machine costs, what it gives (white) and its price in
## trouble (orange) before the player commits. The inspector says in plain words
## what the machine is doing, why it stopped and what helps, next to its
## switches. Passes requests on; the rules are in [FullColony].
class_name FullBuildPanel
extends Panel

const SIZE := Vector2(580, 336)
const BUTTON_SIZE := Vector2(280, 74)
const GAP := Vector2(4, 8)
const MARGIN := 8.0
const COLUMNS := 2
const MODE_STEP := 88.0
## What each [member FullMachine.reason] means and what the player can do.
const REASON_HELP := {
	"NO POWER": "Not enough power. Build a generator, or move this machine's job up in the priority list.",
	"NO WASTE": "Nothing to use up. Meals, harvests and repairs leave waste behind.",
	"WASTE LOW": "AUTO saves the last waste for the recyclers. Lower the limit to burn it anyway.",
	"ROOM DOWN": "A breach, a fault or a seal stops every machine in this room.",
	"OFF": "You switched it off. It uses no power.",
	"STOCK FULL": "AUTO waits: there is enough for now. Raise the limit to make more.",
	"STORM": "No sunlight until the solar storm is over.",
	"NEEDS CREW": "Finished. It waits for somebody to do the job: ",
}
const STOCK_NAMES := {"food": "food", "parts": "parts", "waste": "waste", "signal": "contact"}

## The player picked a machine type to place, or the active one again to stop.
signal type_picked(type: StringName)
## The player closed the inspector.
signal closed

## The Colony node to read.
var colony: FullColony
## Machine type being placed, or empty; set by [FullColonyPanel].
var placing: StringName = &""
## Machine shown in the inspector, or null for the palette; set by [FullColonyPanel].
var selected: FullMachine

var _palette: Control
var _inspector: Control
var _buttons: Dictionary = {}
var _goal_types: Array[StringName] = []
var _art: TextureRect
var _title: Label
var _place: Label
var _state: Label
var _progress: FullUiMeter
var _help: Label
var _facts: Label
var _modes: Dictionary = {}
var _limit_box: Control
var _limit: Label
var _remove: Button
var _shown_type: StringName = &""


func _ready() -> void:
	add_theme_stylebox_override("panel", FullUiKit.style(FullUiKit.PANEL_COLOR, FullUiKit.LINE_COLOR, 2, 8, 0.0))
	_palette = _page()
	for type: String in colony.config["palette"]:
		_buttons[StringName(type)] = _build_button(StringName(type), _buttons.size())
	_inspector = _page()
	_build_inspector()


func _process(_delta: float) -> void:
	if colony.stocks.is_empty():
		return
	_palette.visible = selected == null
	_inspector.visible = selected != null
	if selected == null:
		_refresh_palette()
	else:
		_refresh_inspector()


# The tooltips are put together once, so they need a new text themselves.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		for type: StringName in _buttons:
			_buttons[type]["button"].tooltip_text = _tooltip(colony.definition(type))


## Palette button of [param type]; tests click its centre.
func button_of(type: StringName) -> Button:
	return _buttons[type]["button"]


## What [param type] costs in parts.
static func cost_of(colony_node: FullColony, type: StringName) -> int:
	return int(colony_node.config["machines"][String(type)].get("cost", 0))


func _page() -> Control:
	var page := Control.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size = SIZE
	add_child(page)
	return page


# --- palette ----------------------------------------------------------------

func _build_button(type: StringName, index: int) -> Dictionary:
	var def := colony.definition(type)
	var button := FullUiKit.button("", 16)
	button.toggle_mode = true
	button.position = Vector2(MARGIN, MARGIN) + Vector2(index % COLUMNS, index / COLUMNS) * (BUTTON_SIZE + GAP)
	button.size = BUTTON_SIZE
	button.tooltip_text = _tooltip(def)
	button.pressed.connect(func() -> void: type_picked.emit(type))
	_palette.add_child(button)
	var art := TextureRect.new()
	art.texture = FullMachineLayer.art_of(type)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(art)
	art.position = Vector2(4, 12)
	art.size = Vector2(50, 50)
	var name_label := FullUiKit.label_at(button, Rect2(58, 4, 126, 24), 18)
	name_label.text = def["name"]
	FullUiIcon.add_to(button, Rect2(186, 8, 17, 17), &"parts")
	var cost := FullUiKit.label_at(button, Rect2(206, 4, 20, 24), 18)
	FullUiIcon.add_to(button, Rect2(228, 8, 17, 17), &"power")
	var power := FullUiKit.label_at(button, Rect2(246, 4, 32, 24), 18)
	var amount := roundi(def.get("power", 0))
	power.text = "%+d" % amount if amount != 0 else "0"
	var good := FullUiKit.label_at(button, Rect2(58, 27, 220, 21), 15)
	good.text = def.get("good", "")
	var bad := FullUiKit.label_at(button, Rect2(58, 47, 221, 21), 15, FullUiKit.WARN_COLOR)
	bad.text = def.get("bad", "")
	button.draw.connect(func() -> void:
		if type in _goal_types:
			button.draw_rect(Rect2(Vector2.ONE, button.size - Vector2(2, 2)), FullUiKit.ACCENT_COLOR, false, 3.0))
	return {"button": button, "cost": cost, "art": art}


# Frames the machines that the goal line under the station asks for.
func _refresh_goal() -> void:
	var types: Array[StringName] = []
	types.assign(colony.current_goal().get("built", []))
	if types != _goal_types:
		_goal_types = types
		for type: StringName in _buttons:
			_buttons[type]["button"].queue_redraw()


func _refresh_palette() -> void:
	_refresh_goal()
	for type: StringName in _buttons:
		var entry: Dictionary = _buttons[type]
		var cost := cost_of(colony, type)
		var affordable: bool = colony.stocks[&"parts"] >= cost
		FullUiKit.write(entry["cost"], str(cost), FullUiKit.TEXT_COLOR if affordable else FullUiKit.WARN_COLOR)
		entry["art"].modulate = Color.WHITE if affordable else Color(0.5, 0.52, 0.58)
		entry["button"].set_pressed_no_signal(placing == type)


func _tooltip(def: Dictionary) -> String:
	var lines: Array[String] = [tr("%s: %d parts, power %+d") % [tr(def["name"]), def.get("cost", 0), def.get("power", 0)]]
	lines.append(_recipe(def, false))
	if FullMachineLayer.has_bonus(def):
		lines.append(tr("Works better in its home room: %s") % colony.room_name(StringName(def["home"])))
	if def.has("rooms"):
		lines.append(tr("Only in: %s") % tr(", ").join(def["rooms"].map(func(id: String) -> String: return colony.room_name(StringName(id)))))
	return "\n".join(lines.filter(func(line: String) -> bool: return line != ""))


# "3 waste -> 2 parts, every 4 s + 10 s crew work", or "" without a recipe.
func _recipe(def: Dictionary, at_home: bool) -> String:
	var gives: Dictionary = def.get("out", {}).duplicate()
	if at_home:
		for stock: String in def.get("home_out", {}):
			gives[stock] = gives.get(stock, 0) + def["home_out"][stock]
	var takes := _amounts(def.get("in", {}))
	if gives.is_empty() and takes == "":
		return tr(def.get("good", ""))
	var text := tr("%s -> %s") % [takes, _amounts(gives)] if takes != "" and not gives.is_empty() else takes + _amounts(gives)
	if gives.is_empty():
		text = tr("Burns %s") % takes
	text += tr(", every %d s") % int(def["cycle_seconds"])
	if def.has("job"):
		text += tr(" + %d s of crew work") % int(colony.config["jobs"][def["job"]]["seconds"])
	return text


func _amounts(stocks: Dictionary) -> String:
	var parts: Array[String] = []
	for stock: String in stocks:
		parts.append("%d %s" % [stocks[stock], tr(STOCK_NAMES.get(stock, stock))])
	return " + ".join(parts)


# --- inspector --------------------------------------------------------------

func _build_inspector() -> void:
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", FullUiKit.style(FullUiKit.INSET_COLOR, FullUiKit.INSET_COLOR, 0, 6, 0.0))
	frame.position = Vector2(12, 12)
	frame.size = Vector2(150, 150)
	_inspector.add_child(frame)
	_art = TextureRect.new()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(_art)
	_art.position = Vector2(8, 8)
	_art.size = Vector2(134, 134)
	_title = FullUiKit.label_at(_inspector, Rect2(176, 8, 340, 34), 26)
	_place = FullUiKit.label_at(_inspector, Rect2(176, 40, 340, 24), 16, FullUiKit.DIM_COLOR)
	_state = FullUiKit.label_at(_inspector, Rect2(176, 66, 390, 28), 20)
	_progress = FullUiMeter.add_to(_inspector, Rect2(176, 96, 390, 9), FullUiKit.ACCENT_COLOR)
	_help = FullUiKit.label_at(_inspector, Rect2(176, 110, 392, 52), 16)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_facts = FullUiKit.label_at(_inspector, Rect2(14, 168, 552, 50), 16, FullUiKit.DIM_COLOR)
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var back := FullUiKit.button("X", 18, 2.0)
	back.position = Vector2(532, 10)
	back.size = Vector2(36, 32)
	back.tooltip_text = "Back to the build list (Esc)"
	back.pressed.connect(func() -> void: closed.emit())
	_inspector.add_child(back)
	_build_modes()
	_build_limit()
	_remove = FullUiKit.button("", 18)
	_remove.position = Vector2(12, 280)
	_remove.size = Vector2(272, 44)
	_remove.pressed.connect(func() -> void:
		colony.remove_machine(selected.id)
		closed.emit())
	_inspector.add_child(_remove)
	var done := FullUiKit.button("Back to the build list", 18)
	done.position = Vector2(296, 280)
	done.size = Vector2(272, 44)
	done.pressed.connect(func() -> void: closed.emit())
	_inspector.add_child(done)


func _build_modes() -> void:
	var names := {FullMachine.Mode.AUTO: "AUTO", FullMachine.Mode.ON: "ON", FullMachine.Mode.OFF: "OFF"}
	for mode: int in names:
		var button := FullUiKit.button(names[mode], 18)
		button.toggle_mode = true
		button.size = Vector2(82, 42)
		button.pressed.connect(func() -> void: colony.set_mode(selected.id, mode as FullMachine.Mode))
		_inspector.add_child(button)
		_modes[mode] = button


func _build_limit() -> void:
	_limit_box = Control.new()
	_limit_box.position = Vector2(296, 226)
	_limit_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspector.add_child(_limit_box)
	for direction: int in [-1, 1]:
		var button := FullUiKit.button("-" if direction < 0 else "+", 22, 0.0)
		button.position = Vector2(0 if direction < 0 else 232, 0)
		button.size = Vector2(40, 42)
		button.pressed.connect(_step_limit.bind(direction))
		_limit_box.add_child(button)
	_limit = FullUiKit.label_at(_limit_box, Rect2(42, 0, 188, 42), 16, FullUiKit.TEXT_COLOR, HORIZONTAL_ALIGNMENT_CENTER)


func _step_limit(direction: int) -> void:
	var auto: Dictionary = _def()["auto"]
	colony.set_limit(selected.id, clampi(selected.limit + direction * int(auto["step"]), int(auto["min"]), int(auto["max"])))


func _refresh_inspector() -> void:
	var def := _def()
	if _shown_type != selected.type:
		_shown_type = selected.type
		_art.texture = FullMachineLayer.art_of(selected.type)
	FullUiKit.write(_title, def["name"])
	var bonus := ""
	if FullMachineLayer.has_bonus(def):
		bonus = tr(", home bonus") if selected.is_home else tr(", no bonus (home: %s)") % colony.room_name(StringName(def["home"]))
	FullUiKit.write(_place, colony.room_name(selected.room_id) + bonus, FullUiKit.GOOD_COLOR if bonus != "" and selected.is_home else FullUiKit.DIM_COLOR)
	_refresh_state(def)
	var power := roundi(def.get("power", 0) + (def.get("home_power", 0) if selected.is_home else 0))
	var power_text := tr("Uses no power") if power == 0 else (tr("Gives %d power") % power if power > 0 else tr("Uses %d power") % -power)
	FullUiKit.write(_facts, "%s\n%s" % [_recipe(def, selected.is_home), power_text], FullUiKit.DIM_COLOR)
	_refresh_switches(def)


func _refresh_state(def: Dictionary) -> void:
	_progress.visible = selected.state in [FullMachine.State.BLUEPRINT, FullMachine.State.RUNNING]
	_progress.ratio = colony.progress_ratio(selected)
	if selected.state == FullMachine.State.BLUEPRINT:
		FullUiKit.write(_state, tr("Being built: %d%%") % roundi(100.0 * _progress.ratio), FullUiKit.ACCENT_COLOR)
		FullUiKit.write(_help, "A free colonist will build it. Move BUILD up in the priority list to get it sooner.")
		return
	var line := FullMachineLayer.status_of(selected)
	FullUiKit.write(_state, FullColonyReport.state_text(line["text"]), line["color"])
	var help := tr(REASON_HELP.get(selected.reason, "Working normally."))
	if selected.reason == "NEEDS CREW":
		help += tr("%s.") % FullPriorityPanel.kind_name(colony.task_board, StringName(def.get("job", "")))
	FullUiKit.write(_help, help)


func _refresh_switches(def: Dictionary) -> void:
	var is_built := selected.is_built()
	var has_auto: bool = def.has("auto")
	var x := 12.0
	for mode: int in _modes:
		var button: Button = _modes[mode]
		button.visible = is_built and (has_auto or mode != FullMachine.Mode.AUTO)
		if button.visible:
			button.position = Vector2(x, 226)
			x += MODE_STEP
		# Machines without an AUTO rule start in AUTO, which means ON for them.
		var is_active := selected.mode == mode or (not has_auto and mode == FullMachine.Mode.ON and selected.mode == FullMachine.Mode.AUTO)
		button.set_pressed_no_signal(is_active)
	_limit_box.visible = is_built and has_auto and selected.mode == FullMachine.Mode.AUTO
	if _limit_box.visible:
		var auto: Dictionary = def["auto"]
		var rule := tr("stops at %d %s") if auto["run"] == "below" else tr("runs above %d %s")
		FullUiKit.write(_limit, rule % [selected.limit, tr(STOCK_NAMES[auto["stock"]])])
	# The store may be too full to take everything back; say so before the click.
	var back := colony.refund_of(selected)
	var cost := cost_of(colony, selected.type)
	if is_built:
		_remove.text = tr("Remove: %d parts back") % back
	elif back < cost:
		_remove.text = tr("Cancel: %d of %d parts, store full") % [back, cost]
	else:
		_remove.text = tr("Cancel: all %d parts back") % cost


func _def() -> Dictionary:
	return colony.definition(selected.type)
