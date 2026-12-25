## Player controls of [StationOps] (story 011): colonist cards, station orders,
## the crisis forecast, game speed, sound, the upgrade choice and the intro.
##
## Shows state and passes requests on; every rule is in [StationOps]. Runs while
## the tree is paused, because it owns three pauses: the intro, an upgrade choice
## and the pause button. When something else has paused the tree (a menu), the
## keys and room clicks here do nothing.
## Input: left click a room = priority room, right click = seal it, Space =
## pause, 1 / 2 / 3 = speed, Q / E = orders, M = sound.
extends CanvasLayer

const ROOM_SIZE: Vector2 = preload("res://src/ui/station_view.gd").ROOM_SIZE
const CRISIS_LABELS: Dictionary = preload("res://src/ui/crisis_markers.gd").LABELS
const PORTRAITS: Array[Texture2D] = [
	preload("res://assets/art/portraits/ava.webp"),
	preload("res://assets/art/portraits/ben.webp"),
	preload("res://assets/art/portraits/cleo.webp"),
]
const SPEEDS: Array[float] = [1.0, 2.0, 4.0]
const SOUNDS := {
	&"crisis": preload("res://assets/audio/crisis.wav"),
	&"fixed": preload("res://assets/audio/fixed.wav"),
	&"order": preload("res://assets/audio/order.wav"),
	&"upgrade": preload("res://assets/audio/upgrade.wav"),
	&"win": preload("res://assets/audio/win.wav"),
	&"lose": preload("res://assets/audio/lose.wav"),
}
const VOLUME_DB := -12.0
## Muting works on the whole Master bus, so it also outlives "Play again".
const MASTER_BUS := 0
## Above the panels of the other systems, so an overlay covers them; the result
## screen (layer 10) stays on top.
const LAYER := 2
## Colonist status is at least 24 px (story 007); order details may be smaller.
const FONT_SIZE := 24
const SMALL_FONT_SIZE := 20
const PANEL_COLOR := Color(0.07, 0.09, 0.14)
const LINE_COLOR := Color(0.38, 0.46, 0.58)
const DIM_COLOR := Color(0.78, 0.82, 0.88)
const BUTTON_COLORS := {
	"normal": Color(0.17, 0.23, 0.33),
	"hover": Color(0.24, 0.33, 0.46),
	"pressed": Color(0.34, 0.46, 0.62),
	"disabled": Color(0.1, 0.12, 0.17),
}
# Everything sits under the hull (it ends at y 675) or right of the module panel.
const CARDS_POSITION := Vector2(20, 690)
const CARD_SIZE := Vector2(660, 118)
const CARD_GAP := 8.0
const PORTRAIT_SIZE := Vector2(96, 98)
const FORECAST_POSITION := Vector2(696, 896)
const FORECAST_SIZE := Vector2(330, 164)
const ORDERS_POSITION := Vector2(1490, 690)
const ORDERS_SIZE := Vector2(410, 370)
## Between the module panel and the Menu button.
const SPEED_POSITION := Vector2(1512, 16)
const UPGRADES_SIZE := Vector2(1080, 300)
## Key and mouse presses do nothing for this long (real time) after the upgrade
## choice opens: it comes without warning, and a choice cannot be undone.
const INPUT_HOLD_MSEC := 600
const INTRO_SIZE := Vector2(1240, 630)
const INTRO_TEXT := """Keep the station alive until the last day. You never give a colonist a direct order.

Left click a room: free colonists go there first, and wait there for trouble.
Right click a room: seal it. No damage for a while, but no new workers.
The Seal button seals the priority room. Whoever is already inside keeps working.
A damaged room stops working. The text under its name says what you lose.
Tired colonists go to bed. Do not let the Dorm be damaged when they need it.
Every day you earn build points for AUTO modules, which repair faults by themselves.
Every %d days you choose one of %d upgrades.

Space: pause (orders still work)     1 2 3: speed     M: sound
Q: overtime     E: take a break"""

## The same for Colony mode (story 014).
const INTRO_TEXT_COLONY := """Keep the station alive until the last day. You never give a colonist a direct order.

The crew eats food and leaves waste. A Recycler turns waste into parts. Parts build machines.
Machines need power, and the crew to do their jobs. A Service arm does the jobs in its room.
Build: click a machine in the list, then a slot in a room. Click a machine to switch it off.
The priority list decides which work comes first, and which machines get power first.
More machines and more waste mean more faults. A damaged room stops its machines.

Left click a room: priority room. Right click a room: seal it for a while.
Every %d days a supply drop brings parts and one of %d upgrades.

Space: pause (you can still build)     1 2 3: speed     M: sound
Q: overtime     E: take a break"""

## The StationOps node; set by it.
var ops: StationOps

var _cards: Array[Dictionary] = []
var _order_buttons: Dictionary = {}
var _speed_buttons: Array[Button] = []
var _pause_button: Button
var _sound_button: Button
var _specialty_button: Button
var _focus_label: Label
var _forecast: Label
var _overlay: Control
# Label or Button of the open overlay -> Callable that gives its text, so a change
# of language rewrites it in place and the selected button stays selected.
var _overlay_texts: Dictionary = {}
var _paused_by_player: bool = false
var _ended: bool = false
var _choice_opened_msec: int = -INPUT_HOLD_MSEC
var _map: StationMap
# Sound id -> its own player, so one sound never cuts off another.
var _players: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = LAYER
	_map = StationMap.new()
	_map.setup(StationMap.load_data())
	for sound: StringName in SOUNDS:
		var player := AudioStreamPlayer.new()
		player.stream = SOUNDS[sound]
		player.volume_db = VOLUME_DB
		player.max_polyphony = 4
		add_child(player)
		_players[sound] = player
	_build_orders()
	_build_forecast()
	_build_speed()
	ops.upgrade_offered.connect(_show_upgrades)
	ops.ordered.connect(func(_order: StringName) -> void: _play(&"order"))
	Events.crisis_started.connect(func(_id: int, _kind: StringName, _room_id: StringName) -> void: _play(&"crisis"))
	# Not only colonists: a module repairs too.
	Events.crisis_resolved.connect(func(_id: int) -> void: _play(&"fixed"))
	Events.game_ended.connect(_on_game_ended)
	_show_intro.call_deferred()


func _notification(what: int) -> void:
	# Everything else here is written again every frame.
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_sound_button()
		_refresh_overlay()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false


func _process(_delta: float) -> void:
	if ops.colonists == null:
		return
	if _cards.is_empty():
		_build_cards()
		if _overlay != null:
			# The intro opened before the cards existed; it must stay above them.
			move_child(_overlay, -1)
	for i in _cards.size():
		_refresh_card(i)
	_refresh_orders()
	_refresh_forecast()


func _input(event: InputEvent) -> void:
	# Presses only: a swallowed mouse release would leave the old button holding the mouse.
	if _overlay != null and event.is_pressed() and Time.get_ticks_msec() - _choice_opened_msec < INPUT_HOLD_MSEC:
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	# After the run a pause would freeze the result screen.
	if _overlay != null or _ended or (get_tree().paused and not _paused_by_player):
		return
	if event is InputEventMouseButton and event.pressed:
		var room_id := _room_at(event.position)
		if room_id == &"":
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			ops.toggle_focus(room_id)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			ops.order_seal(room_id)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				_toggle_pause()
			KEY_1, KEY_2, KEY_3:
				_set_speed(SPEEDS[event.keycode - KEY_1])
			KEY_Q:
				ops.order_overtime()
			KEY_E:
				ops.order_break()
			KEY_M:
				_toggle_sound()


func _room_at(point: Vector2) -> StringName:
	for id in _map.room_ids:
		var pos: Array = _map.get_room(id)["pos"]
		if Rect2(Vector2(pos[0], pos[1]) - ROOM_SIZE / 2.0, ROOM_SIZE).has_point(point):
			return id
	return &""


func _room_name(room_id: StringName) -> String:
	return tr(_map.get_room(room_id)["name"])


# --- sound --------------------------------------------------------------------

func _play(sound: StringName) -> void:
	_players[sound].play()


func _toggle_sound() -> void:
	AudioServer.set_bus_mute(MASTER_BUS, not AudioServer.is_bus_mute(MASTER_BUS))
	_refresh_sound_button()


func _refresh_sound_button() -> void:
	_sound_button.text = tr("[M] Sound: %s") % (tr("OFF") if AudioServer.is_bus_mute(MASTER_BUS) else tr("ON"))


# --- colonist cards -------------------------------------------------------------

func _build_cards() -> void:
	for i in ops.colonists.colonists.size():
		var card := _panel(CARDS_POSITION + Vector2(0, i * (CARD_SIZE.y + CARD_GAP)), CARD_SIZE, self, 8.0)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)
		if i < PORTRAITS.size():
			var portrait := TextureRect.new()
			portrait.texture = PORTRAITS[i]
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			portrait.custom_minimum_size = PORTRAIT_SIZE
			row.add_child(portrait)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", -2)
		row.add_child(box)
		var title := _label("")
		box.add_child(title)
		var status := _label("")
		box.add_child(status)
		var last := HBoxContainer.new()
		last.add_theme_constant_override("separation", 14)
		box.add_child(last)
		var fatigue := _fatigue_bar()
		last.add_child(fatigue)
		var detail := _label("", FONT_SIZE, DIM_COLOR)
		last.add_child(detail)
		_cards.append({"title": title, "status": status, "fatigue": fatigue, "detail": detail})


# Neutral greys, as the bar over the colonist (EPIC 房間狀態標示).
func _fatigue_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(170, 14)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for part: String in ["background", "fill"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.15, 0.15, 0.15) if part == "background" else Color(0.9, 0.9, 0.9)
		bar.add_theme_stylebox_override(part, style)
	return bar


func _refresh_card(index: int) -> void:
	var colonist: Colonist = ops.colonists.colonists[index]
	var card := _cards[index]
	card["title"].text = tr("%s  %s: %s") % [
		colonist.display_name, tr(ops.profile(index).get("title", "")), ops.perk_text(index)]
	var status := ColonistStatus.of(colonist)
	var place := _room_name(colonist.mover.room_id)
	if colonist.mover.is_moving():
		place = "%s > %s" % [place, _room_name(colonist.mover.next_room())]
	var text := "%s  %s  %s" % [ColonistStatus.symbol(status), ColonistStatus.label(status), place]
	if status == ColonistStatus.Kind.WORKING and ops.work_ratio(index) >= 0.0:
		text += "  %d%%" % roundi(100.0 * ops.work_ratio(index))
	card["status"].text = text
	card["fatigue"].value = 100.0 * ColonistStatus.fatigue_ratio(colonist)
	card["detail"].text = tr("Fatigue %d/%d   Repairs %d") % [
		colonist.fatigue, colonist.fatigue_max, ops.repairs.get(index, 0)]


# --- orders and forecast ----------------------------------------------------------

func _build_orders() -> void:
	var panel := _panel(ORDERS_POSITION, ORDERS_SIZE)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	panel.add_child(box)
	_focus_label = _label("")
	box.add_child(_focus_label)
	for order in StationOps.ORDERS:
		var button := _button("", SMALL_FONT_SIZE)
		button.custom_minimum_size = Vector2(0, 68)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(button)
		_order_buttons[order] = button
	_order_buttons[StationOps.OVERTIME].pressed.connect(ops.order_overtime)
	_order_buttons[StationOps.BREAK].pressed.connect(ops.order_break)
	_order_buttons[StationOps.SEAL].pressed.connect(func() -> void: ops.order_seal(ops.focus_room))
	_specialty_button = _button("", SMALL_FONT_SIZE)
	_specialty_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_specialty_button.custom_minimum_size = Vector2(0, 40)
	_specialty_button.pressed.connect(func() -> void: ops.by_specialty = not ops.by_specialty)
	box.add_child(_specialty_button)


func _refresh_orders() -> void:
	_focus_label.text = tr("Priority room: %s") % (tr("none") if ops.focus_room == &"" else _room_name(ops.focus_room))
	_specialty_button.text = tr("Work by specialty: %s") % (tr("ON") if ops.by_specialty else tr("OFF"))
	var keys := {StationOps.OVERTIME: "[Q]", StationOps.BREAK: "[E]", StationOps.SEAL: tr("[Right click]")}
	for order: StringName in _order_buttons:
		var button: Button = _order_buttons[order]
		button.text = tr("%s %s: %s\n%s") % [
			keys[order], tr(ops.config["orders"][String(order)]["name"]), _order_state(order), ops.order_text(order)]
		button.disabled = not ops.can_order(order) or (order == StationOps.SEAL and ops.focus_room == &"")


# "ready", or what the player is waiting for.
func _order_state(order: StringName) -> String:
	if order == StationOps.OVERTIME and ops.overtime_left() > 0.0:
		return tr("ON, %d s left") % ceili(ops.overtime_left())
	if ops.cooldown_left(order) > 0.0:
		return tr("Storage is down") if ops.is_down(&"storage") else tr("in %d s") % ceili(ops.cooldown_left(order))
	if not ops.can_order(order):
		return tr("Dorm is down") if ops.is_down(&"dorm") else tr("nobody is tired")
	if order == StationOps.SEAL and ops.focus_room == &"":
		return tr("pick a room")
	return tr("ready")


func _build_forecast() -> void:
	var panel := _panel(FORECAST_POSITION, FORECAST_SIZE)
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.add_child(_label("Bridge forecast"))
	_forecast = _label("", FONT_SIZE, DIM_COLOR)
	box.add_child(_forecast)


func _refresh_forecast() -> void:
	if ops.is_down(&"bridge"):
		_forecast.text = "OFFLINE\nRepair the Bridge"
		return
	var next := ops.forecast()
	if not next.is_empty():
		_forecast.text = tr("%s in %d s: %s\n%s") % [
			tr(CRISIS_LABELS[next["kind"]]), ceili(next["seconds"]), _room_name(next["room_id"]),
			ops.effect_text(next["room_id"])]
	elif ops.crisis_director.next_crisis().is_empty():
		_forecast.text = "Nothing more today"
	else:
		_forecast.text = tr("Quiet for the next %d s") % int(ops.config["forecast_seconds"])


# --- speed ------------------------------------------------------------------------

func _build_speed() -> void:
	var box := VBoxContainer.new()
	box.position = SPEED_POSITION
	add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	_pause_button = _button("Pause")
	_pause_button.custom_minimum_size = Vector2(112, 0)
	_pause_button.pressed.connect(_toggle_pause)
	row.add_child(_pause_button)
	for speed in SPEEDS:
		var button := _button("%dx" % int(speed))
		button.toggle_mode = true
		button.button_pressed = speed == 1.0
		button.pressed.connect(_set_speed.bind(speed))
		row.add_child(button)
		_speed_buttons.append(button)
	_sound_button = _button("")
	_sound_button.pressed.connect(_toggle_sound)
	box.add_child(_sound_button)
	_refresh_sound_button()


func _set_speed(speed: float) -> void:
	Engine.time_scale = speed
	for i in SPEEDS.size():
		_speed_buttons[i].set_pressed_no_signal(SPEEDS[i] == speed)


func _toggle_pause() -> void:
	_paused_by_player = not _paused_by_player
	_pause_button.text = "Resume" if _paused_by_player else "Pause"
	get_tree().paused = _paused_by_player


# --- overlays ---------------------------------------------------------------------

func _show_intro() -> void:
	# Called deferred: the scene may be gone again, or the run over.
	if not is_inside_tree() or _ended:
		return
	var box := _open_overlay(INTRO_SIZE)
	box.add_child(_label("ORBIT SHIFT", 48))
	# A Windows checkout may put \r in the text, which shows as empty lines.
	var source := INTRO_TEXT if ops.colony == null else INTRO_TEXT_COLONY
	var intro := _label("", FONT_SIZE, DIM_COLOR)
	_overlay_texts[intro] = func() -> String: return tr(source.replace("\r", "")) % [
		ops.config["upgrade_every_days"], ops.config["upgrade_choices"]]
	box.add_child(intro)
	var start := _button("Start the shift", 28)
	start.pressed.connect(_close_overlay)
	box.add_child(start)
	_refresh_overlay()
	_take_keyboard([start])


func _show_upgrades(ids: Array[StringName]) -> void:
	var box := _open_overlay(UPGRADES_SIZE)
	_choice_opened_msec = Time.get_ticks_msec()
	_play(&"upgrade")
	box.add_child(_label("Supply drop: choose one upgrade", 36))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(row)
	var choices: Array[Button] = []
	for id in ids:
		var upgrade: Dictionary = ops.config["upgrades"][String(id)]
		var button := _button("")
		_overlay_texts[button] = func() -> String: return "%s\n\n%s\n\n%s" % [
			tr(upgrade["name"]), ops.upgrade_text(id),
			tr("Level %d of %d") % [ops.upgrades.get(id, 0) + 1, upgrade["max_level"]]]
		button.custom_minimum_size.x = (UPGRADES_SIZE.x - 80.0) / ids.size()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(func() -> void:
			ops.choose_upgrade(id)
			_close_overlay())
		row.add_child(button)
		choices.append(button)
	_refresh_overlay()
	_take_keyboard(choices)


func _refresh_overlay() -> void:
	for control: Control in _overlay_texts:
		control.text = _overlay_texts[control].call()


# Lets the arrow keys and Enter answer an overlay; the first button starts selected.
func _take_keyboard(buttons: Array[Button]) -> void:
	for button in buttons:
		button.focus_mode = Control.FOCUS_ALL
	if not buttons.is_empty():
		buttons[0].grab_focus()


func _open_overlay(size: Vector2) -> VBoxContainer:
	_close_overlay()
	get_tree().paused = true
	_overlay = ColorRect.new()
	_overlay.color = Color(0.0, 0.0, 0.02, 0.72)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	var screen := get_viewport().get_visible_rect().size
	var panel := _panel((screen - size) / 2.0, size, _overlay, 20.0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	return box


func _close_overlay() -> void:
	if _overlay == null:
		return
	_overlay_texts.clear()
	_overlay.queue_free()
	_overlay = null
	get_tree().paused = _paused_by_player


func _on_game_ended(won: bool, _reason: StringName) -> void:
	_play(&"win" if won else &"lose")
	_ended = true
	_paused_by_player = false
	_close_overlay()
	_set_speed(1.0)
	visible = false


# --- small builders -----------------------------------------------------------------

func _panel(at: Vector2, size: Vector2, parent: Node = self, margin: float = 12.0) -> PanelContainer:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.border_color = LINE_COLOR
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(margin)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	panel.position = at
	panel.custom_minimum_size = size
	parent.add_child(panel)
	return panel


func _label(text: String, font_size: int = FONT_SIZE, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


# No keyboard focus, so Space pauses instead of pressing the last button.
func _button(text: String, font_size: int = FONT_SIZE) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", font_size)
	for state: String in BUTTON_COLORS:
		var style := StyleBoxFlat.new()
		style.bg_color = BUTTON_COLORS[state]
		style.border_color = LINE_COLOR
		style.set_border_width_all(1)
		style.set_corner_radius_all(6)
		style.set_content_margin_all(6)
		button.add_theme_stylebox_override(state, style)
	var frame := StyleBoxFlat.new()
	frame.draw_center = false
	frame.border_color = Color.WHITE
	frame.set_border_width_all(4)
	frame.set_corner_radius_all(6)
	button.add_theme_stylebox_override("focus", frame)
	return button
