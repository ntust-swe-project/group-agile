## Player's window on [FullColony] (issue #52): stock tiles, cause strip, crew,
## build palette and inspector, forecast and wave announcements.
##
## Created by Colony, as StationOps creates its panel. Shows state and passes
## requests on; every rule is in [FullColony]. Runs while the tree is paused, because
## building while paused is part of the game.
## Input: click a machine in the palette, then a glowing slot, to build. Right
## click or Esc stops. Click a machine in a room to inspect it. Clicks that mean
## one of these are consumed here and never reach [FullOpsPanel] (priority room and
## seal). This node is later in the tree, so it gets them first.
class_name FullColonyPanel
extends CanvasLayer

## Fixed, so the machine layer can find the panel under Colony.
const NODE_NAME := ^"ColonyPanel"
const TILES_POSITION := Vector2(392, 16)
const FORECAST_RECT := Rect2(1650, 62, 250, 66)
const STRIP_RECT := Rect2(20, 680, 1880, 28)
const CREW_RECT := Rect2(20, 712, 540, 336)
const BUILD_RECT := Rect2(900, 712, 580, 336)
## In the hull above the rooms, so it covers no room name.
const BANNER_RECT := Rect2(560, 145, 800, 28)
const HINT_OFFSET := Vector2(24, 20)
const HINT_WIDTH := 380.0
const HINT_FONT_SIZE := 17
const NOTICE_SECONDS := 2.5
const BANNER_SECONDS := 6.0
const PAUSED_TEXT := "PAUSED.  You can still build, switch machines and change priorities"

## The Colony node; set by it before this node enters the tree.
var colony: FullColony
## Machine type the player is about to place, or empty.
var placing: StringName = &""
## Machine shown in the inspector, or null.
var selected: FullMachine

var _map: FullStationMap
var _sound: FullUiSound
var _tiles: FullResourceBar
var _strip: FullCauseStrip
var _crew: FullCrewPanel
var _build: FullBuildPanel
var _crisis_line: Label
var _wave_line: Label
var _hint: PanelContainer
var _hint_text: Label
var _notice: String = ""
var _notice_left: float = 0.0
var _banner: PanelContainer
var _banner_text: Label
var _banner_left: float = 0.0
# Writes the banner text, so it follows a change of language.
var _banner_source: Callable
var _banner_color: Color
var _ops_connected: bool = false


func _init() -> void:
	name = String(NODE_NAME)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	FullUiKit.style_tooltips()
	_map = FullStationMap.new()
	_map.setup(FullStationMap.load_data())
	_sound = FullUiSound.new()
	add_child(_sound)
	_tiles = FullResourceBar.new()
	_strip = FullCauseStrip.new()
	_crew = FullCrewPanel.new()
	_build = FullBuildPanel.new()
	_add(_tiles, Rect2(TILES_POSITION, Vector2.ZERO))
	_add(_strip, STRIP_RECT)
	_add(_crew, CREW_RECT)
	_add(_build, BUILD_RECT)
	_build.type_picked.connect(_on_type_picked)
	_build.closed.connect(func() -> void: select(null))
	_build_forecast()
	_build_banner()
	_build_hint()
	colony.wave_started.connect(_on_wave_started)
	colony.wave_ended.connect(_on_wave_ended)
	Events.game_ended.connect(_on_game_ended)


func _process(delta: float) -> void:
	if colony.stocks.is_empty():
		return
	# A machine can disappear while its inspector is open.
	if selected != null and not colony.machines.has(selected):
		select(null)
	if not _ops_connected and colony.ops != null:
		_ops_connected = true
		colony.ops.refused.connect(_show_notice)
	colony.saving_for = placing
	_build.placing = placing
	_build.selected = selected
	_strip.instruction = _instruction()
	# Real seconds: a message must be readable at 4x speed too.
	var seconds := delta / maxf(Engine.time_scale, 0.01)
	_notice_left = maxf(0.0, _notice_left - seconds)
	_banner_left = maxf(0.0, _banner_left - seconds)
	_refresh_banner()
	_refresh_forecast()
	_refresh_hint()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_notice_left = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not visible or colony.stocks.is_empty():
		return
	var handled := false
	if event is InputEventMouseButton and event.pressed:
		handled = _on_click(event.position, event.button_index)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		handled = placing != &"" or selected != null
		if handled:
			_sound.start(&"click")
		_stop_placing()
		select(null)
	if handled:
		get_viewport().set_input_as_handled()


## Shows [param machine] in the inspector; null brings the palette back.
func select(machine: FullMachine) -> void:
	selected = machine
	if machine != null:
		placing = &""


## The build palette, for tests.
func build_panel() -> FullBuildPanel:
	return _build


## The crew rows, for tests.
func crew_panel() -> FullCrewPanel:
	return _crew


## The stock tiles, for tests.
func resource_bar() -> FullResourceBar:
	return _tiles


# --- building ---------------------------------------------------------------

# True when the click was meant for a slot or a machine. While placing, every
# click counts, so a missed slot never changes the priority room or seals.
func _on_click(at: Vector2, button: MouseButton) -> bool:
	if button != MOUSE_BUTTON_LEFT and button != MOUSE_BUTTON_RIGHT:
		return false
	var spot := FullMachineLayer.slot_at(_map, at)
	if placing != &"":
		if button == MOUSE_BUTTON_RIGHT:
			_sound.start(&"click")
			_stop_placing()
		elif spot.is_empty():
			_sound.start(&"refused")
			_show_notice(tr("Click one of the glowing slots. Right click stops building."))
		else:
			_place_in(spot["room_id"], spot["slot"])
		return true
	if button != MOUSE_BUTTON_LEFT:
		return false
	var machine: FullMachine = null if spot.is_empty() else colony.machine_at(spot["room_id"], spot["slot"])
	if machine == null:
		select(null)
		return false
	select(null if machine == selected else machine)
	_sound.start(&"order")
	return true


func _place_in(room_id: StringName, slot: int) -> void:
	var problem := colony.can_place(placing, room_id, slot)
	if problem != "" or not colony.place(placing, room_id, slot):
		_sound.start(&"refused")
		_show_notice(problem)
		return
	_sound.start(&"order")
	placing = &""


func _stop_placing() -> void:
	placing = &""
	_notice_left = 0.0


func _on_type_picked(type: StringName) -> void:
	placing = &"" if placing == type else type
	selected = null
	_notice_left = 0.0


# Next step while placing; "" otherwise.
func _instruction() -> String:
	if placing == &"":
		return ""
	var type_name := tr(colony.definition(placing)["name"])
	var cost := FullBuildPanel.cost_of(colony, placing)
	if colony.stocks[&"parts"] < cost:
		return tr("%s needs %d parts, you have %d. Right click or Esc stops.") % [type_name, cost, int(colony.stocks[&"parts"])]
	return tr("Click a glowing slot for the %s. Right click or Esc stops.") % type_name


func _show_notice(text: String) -> void:
	_notice = text
	_notice_left = NOTICE_SECONDS


# --- hint at the mouse ------------------------------------------------------

func _build_hint() -> void:
	_hint = FullUiKit.panel(self, Vector2.ZERO, Vector2.ZERO, 10.0)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_text = FullUiKit.label("", HINT_FONT_SIZE)
	_hint_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_child(_hint_text)
	_hint.visible = false


# While placing: what the machine would do in the slot under the mouse, or why
# it cannot stand there. Otherwise: what the machine under the mouse is doing.
func _refresh_hint() -> void:
	var mouse := get_viewport().get_mouse_position()
	var spot := FullMachineLayer.slot_at(_map, mouse)
	var text := ""
	var color := FullUiKit.TEXT_COLOR
	if _notice_left > 0.0:
		text = _notice
		color = FullUiKit.WARN_COLOR
	elif not spot.is_empty() and not _is_covered():
		var machine := colony.machine_at(spot["room_id"], spot["slot"])
		if placing != &"":
			var problem := colony.can_place(placing, spot["room_id"], spot["slot"])
			text = colony.preview(placing, spot["room_id"]) if problem == "" else problem
			color = FullUiKit.TEXT_COLOR if problem == "" else FullUiKit.WARN_COLOR
		elif machine != null and machine != selected:
			text = _machine_hint(machine)
	_hint.visible = text != ""
	if text == "":
		return
	FullUiKit.write(_hint_text, text, color)
	# As narrow as the text allows, so it covers little of the station.
	var width := ThemeDB.fallback_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, HINT_FONT_SIZE).x
	_hint_text.custom_minimum_size.x = minf(ceilf(width) + 4.0, HINT_WIDTH)
	_hint.reset_size()
	var screen := get_viewport().get_visible_rect().size
	var at := mouse + HINT_OFFSET
	if at.x + _hint.size.x > screen.x - 8.0:
		at.x = mouse.x - HINT_OFFSET.x - _hint.size.x
	at.y = minf(at.y, screen.y - _hint.size.y - 8.0)
	_hint.position = at


# An overlay of another panel (upgrade, newcomer) lies over the station.
func _is_covered() -> bool:
	var over := get_viewport().gui_get_hovered_control()
	return over != null and over.mouse_filter == Control.MOUSE_FILTER_STOP


func _machine_hint(machine: FullMachine) -> String:
	var title := tr(colony.definition(machine.type)["name"])
	if not machine.is_built():
		return tr("%s: being built, %d%%\nClick for details") % [title, roundi(100.0 * colony.progress_ratio(machine))]
	return tr("%s: %s\nClick for details and switches") % [title, FullColonyReport.state_text(FullMachineLayer.status_of(machine)["text"])]


# --- forecast and waves -----------------------------------------------------

func _build_forecast() -> void:
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", FullUiKit.style(FullUiKit.PANEL_COLOR, FullUiKit.LINE_COLOR, 2, 8, 0.0))
	frame.tooltip_text = "Top: the next crisis, seen a few seconds ahead.\nBottom: the next announced wave.\nNeeds a working Bridge and contact with Earth.\n\nAgainst debris you aim the gun yourself. Power to spare\ncharges it faster, and every blast costs parts."
	_add(frame, FORECAST_RECT)
	_crisis_line = FullUiKit.label_at(frame, Rect2(10, 5, 232, 28), 17)
	_wave_line = FullUiKit.label_at(frame, Rect2(10, 33, 232, 28), 17)


func _refresh_forecast() -> void:
	if not colony.forecast_ok():
		FullUiKit.write(_crisis_line, "FORECAST OFFLINE", FullUiKit.WARN_COLOR)
		FullUiKit.write(_wave_line, "Bridge is damaged" if colony.ops != null and not colony.ops.can_forecast() else "Contact is too low", FullUiKit.WARN_COLOR)
		return
	var next: Dictionary = colony.ops.forecast() if colony.ops != null else {}
	if next.is_empty():
		FullUiKit.write(_crisis_line, "No crisis in sight", FullUiKit.DIM_COLOR)
	else:
		FullUiKit.write(_crisis_line, tr("%s in %d s: %s") % [
			tr(FullCrisisMarkers.LABELS[next["kind"]]), ceili(next["seconds"]), colony.room_name(next["room_id"])], FullUiKit.WARN_COLOR)
	var wave := colony.next_wave()
	if wave.is_empty():
		FullUiKit.write(_wave_line, "No wave announced", FullUiKit.DIM_COLOR)
		return
	var where := String(wave["floor"]).to_lower()
	if wave["type"] == &"both":
		# The longest name of all does not fit next to the word "floor".
		where = where.trim_suffix(" floor")
	if where != "":
		where = tr(": %s") % tr(where)
	FullUiKit.write(_wave_line, tr("Day %d %s%s") % [wave["day"], _short_wave(wave["type"]), where], FullUiKit.WARN_COLOR)


# The strip under the station has the full name; this box is narrow.
func _short_wave(type: StringName) -> String:
	return {&"debris": tr("debris"), &"storm": tr("solar storm"), &"both": tr("debris+storm")}.get(type, String(type))


func _build_banner() -> void:
	_banner = FullUiKit.panel(self, BANNER_RECT.position, BANNER_RECT.size, 1.0)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_text = FullUiKit.label("", 18)
	_banner_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(_banner_text)
	_banner.visible = false


## Shows what [param source] returns over the station for a few seconds.
func announce(source: Callable, color: Color = FullUiKit.WARN_COLOR) -> void:
	_banner_source = source
	_banner_color = color
	_banner_left = BANNER_SECONDS


# News first; without any, a stopped clock says so where the player looks.
func _refresh_banner() -> void:
	var has_news := _banner_left > 0.0
	_banner.visible = has_news or (colony.ops != null and colony.ops.paused_by_player)
	if not _banner.visible:
		return
	FullUiKit.write(_banner_text, _banner_source.call() if has_news else tr(PAUSED_TEXT), _banner_color if has_news else FullUiKit.ACCENT_COLOR)
	_banner.reset_size()


func _on_wave_started(wave: Dictionary) -> void:
	# A fight that let nothing through is over in the same moment.
	if wave["type"] == &"debris" and int(wave["breaches"]) == 0:
		return
	announce(_wave_text.bind(wave))
	_sound.start(&"crisis")


func _wave_text(wave: Dictionary) -> String:
	var lines: Array[String] = []
	if int(wave["breaches"]) > 0:
		var words := tr("%d breach on the %s") if int(wave["breaches"]) == 1 else tr("%d breaches on the %s")
		lines.append(words % [wave["breaches"], tr(String(wave["floor"]).to_lower())])
	if wave["type"] != &"debris":
		lines.append(tr("no solar power for %d s") % int(colony.config["waves"]["storm_seconds"]))
	return tr("%s: %s") % [tr(wave["name"]).to_upper(), tr(", ").join(lines)]


func _on_wave_ended(wave: Dictionary) -> void:
	announce(func() -> String: return tr("%s is over. The station holds.") % tr(wave["name"]), FullUiKit.GOOD_COLOR)
	_sound.start(&"upgrade")


func _on_game_ended(_won: bool, _reason: StringName) -> void:
	visible = false


func _add(child: Control, rect: Rect2) -> void:
	if "colony" in child:
		child.set("colony", colony)
	add_child(child)
	child.position = rect.position
	child.size = rect.size
