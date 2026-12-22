## Player controls of [StationOps] (prototype for issue #52): colonist cards,
## station orders, forecast, game speed, the upgrade choice and the intro.
##
## Shows state and passes requests on; every rule is in [StationOps]. Runs while
## the tree is paused, because it owns the pauses: the intro, an upgrade choice
## and the pause button.
## Input: left click a room = priority room, right click = seal it, Space =
## pause, 1 / 2 / 3 = speed, Q / E = orders, M = mute.
extends CanvasLayer

const ROOM_SIZE: Vector2 = preload("res://src/ui/station_view.gd").ROOM_SIZE
const PORTRAITS: Array[Texture2D] = [
	preload("res://assets/art/portraits/ava.webp"),
	preload("res://assets/art/portraits/ben.webp"),
	preload("res://assets/art/portraits/cleo.webp"),
]
const TITLE_ART := preload("res://assets/art/portraits/crew.webp")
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
const PANEL_COLOR := Color(0.07, 0.09, 0.14, 0.92)
const LINE_COLOR := Color(0.38, 0.46, 0.58)
const BUTTON_COLORS := {
	"normal": Color(0.17, 0.23, 0.33),
	"hover": Color(0.24, 0.33, 0.46),
	"pressed": Color(0.34, 0.46, 0.62),
	"disabled": Color(0.1, 0.12, 0.17),
}
const DIM_COLOR := Color(0.72, 0.78, 0.86)
const CARD_SIZE := Vector2(212, 330)
const CARDS_POSITION := Vector2(20, 712)
const FORECAST_POSITION := Vector2(700, 890)
const ORDERS_POSITION := Vector2(1500, 712)
const SPEED_POSITION := Vector2(1650, 16)
const INTRO_TEXT := """Three colonists. Thirty days. You never give anyone a direct order.

LEFT CLICK a room to make it the priority: free colonists go there first.
RIGHT CLICK a room to seal it: no damage for a while, but nobody new goes in.
A damaged room stops working. Lose the Engine and everyone walks slower.
Tired colonists go to bed. Do not let the Dorm break when they need it.
Every 2 days you choose one upgrade.

Space: pause    1 2 3: speed    Q: overtime    E: take a break    M: mute"""

## The StationOps node; set by it.
var ops: StationOps

var _cards: Array[Dictionary] = []
var _order_buttons: Dictionary = {}
var _speed_buttons: Array[Button] = []
var _pause_button: Button
var _forecast: Label
var _specialty_toggle: CheckButton
var _overlay: Control
var _speed: float = 1.0
var _paused_by_player: bool = false
var _map: StationMap
var _player: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_map = StationMap.new()
	_map.setup(StationMap.load_data())
	_player = AudioStreamPlayer.new()
	_player.volume_db = VOLUME_DB
	_player.max_polyphony = 4
	add_child(_player)
	_build_orders()
	_build_forecast()
	_build_speed()
	ops.upgrade_offered.connect(_show_upgrades)
	ops.ordered.connect(func(_order: StringName) -> void: _play(&"order"))
	ops.repaired.connect(func(_index: int, _room_id: StringName) -> void: _play(&"fixed"))
	Events.crisis_started.connect(func(_id: int, _kind: StringName, _room_id: StringName) -> void: _play(&"crisis"))
	Events.game_ended.connect(_on_game_ended)
	_show_intro.call_deferred()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false


func _process(_delta: float) -> void:
	if ops.colonists == null:
		return
	if _cards.is_empty():
		_build_cards()
		if _overlay != null:
			move_child(_overlay, -1)
	for i in _cards.size():
		_refresh_card(i)
	_refresh_orders()
	_refresh_forecast()


func _unhandled_input(event: InputEvent) -> void:
	if _overlay != null:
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
				_player.volume_db = VOLUME_DB if _player.volume_db < VOLUME_DB else -80.0


func _play(sound: StringName) -> void:
	_player.stream = SOUNDS[sound]
	_player.play()


func _room_at(point: Vector2) -> StringName:
	for id in _map.room_ids:
		var pos: Array = _map.get_room(id)["pos"]
		if Rect2(Vector2(pos[0], pos[1]) - ROOM_SIZE / 2.0, ROOM_SIZE).has_point(point):
			return id
	return &""


# --- colonist cards ---------------------------------------------------------

func _build_cards() -> void:
	for i in ops.colonists.colonists.size():
		var card := _panel(CARDS_POSITION + Vector2(i * (CARD_SIZE.x + 10.0), 0), CARD_SIZE)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		card.add_child(box)
		if i < PORTRAITS.size():
			var portrait := TextureRect.new()
			portrait.texture = PORTRAITS[i]
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			portrait.custom_minimum_size = Vector2(0, 150)
			box.add_child(portrait)
		var person := ops.profile(i)
		box.add_child(_label(ops.colonists.colonists[i].display_name, 24))
		box.add_child(_label(person.get("title", ""), 17, DIM_COLOR))
		box.add_child(_label(person.get("perk", ""), 16, DIM_COLOR))
		var status := _label("", 20)
		box.add_child(status)
		var fatigue := ProgressBar.new()
		fatigue.show_percentage = false
		fatigue.custom_minimum_size = Vector2(0, 12)
		box.add_child(fatigue)
		var detail := _label("", 16, DIM_COLOR)
		box.add_child(detail)
		_cards.append({"status": status, "fatigue": fatigue, "detail": detail})


func _refresh_card(index: int) -> void:
	var colonist: Colonist = ops.colonists.colonists[index]
	var card := _cards[index]
	var status := ColonistStatus.of(colonist)
	card["status"].text = "%s  %s" % [ColonistStatus.symbol(status), ColonistStatus.label(status)]
	if status == ColonistStatus.Kind.WORKING and ops.work_ratio(index) >= 0.0:
		card["status"].text += "  %d%%" % roundi(100.0 * ops.work_ratio(index))
	card["fatigue"].value = 100.0 * ColonistStatus.fatigue_ratio(colonist)
	card["detail"].text = "Fatigue %d%%   Fixed %d" % [
		roundi(100.0 * ColonistStatus.fatigue_ratio(colonist)), ops.repairs.get(index, 0)]


# --- orders and forecast ----------------------------------------------------

func _build_orders() -> void:
	var panel := _panel(ORDERS_POSITION, Vector2(400, 330))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(_label("Station orders", 24))
	for order in StationOps.ORDERS:
		var button := _button("", 20)
		button.custom_minimum_size = Vector2(0, 58)
		box.add_child(button)
		_order_buttons[order] = button
	_order_buttons[StationOps.OVERTIME].pressed.connect(ops.order_overtime)
	_order_buttons[StationOps.BREAK].pressed.connect(ops.order_break)
	_order_buttons[StationOps.OVERTIME].tooltip_text = "Repairs are faster, but everyone tires twice as fast."
	_order_buttons[StationOps.BREAK].tooltip_text = "Everyone at 30% fatigue or more goes to bed now."
	_order_buttons[StationOps.SEAL].pressed.connect(_seal_focus)
	_order_buttons[StationOps.SEAL].tooltip_text = "Right click any room, or press this to seal the priority room."
	_specialty_toggle = CheckButton.new()
	_specialty_toggle.text = "Work by specialty"
	_specialty_toggle.focus_mode = Control.FOCUS_NONE
	_specialty_toggle.add_theme_font_size_override("font_size", 20)
	_specialty_toggle.tooltip_text = "On: the engineer looks for breaches first, the tech for faults."
	_specialty_toggle.toggled.connect(func(on: bool) -> void: ops.by_specialty = on)
	box.add_child(_specialty_toggle)


func _seal_focus() -> void:
	if ops.focus_room != &"":
		ops.order_seal(ops.focus_room)


func _refresh_orders() -> void:
	var state := {
		StationOps.OVERTIME: "[Q] Overtime",
		StationOps.BREAK: "[E] Take a break",
		StationOps.SEAL: "[Right click] Seal room",
	}
	for order: StringName in _order_buttons:
		var button: Button = _order_buttons[order]
		var left := ops.cooldown_left(order)
		var note := "ready"
		if order == StationOps.OVERTIME and ops.overtime_left() > 0.0:
			note = "ON, %d s left" % ceili(ops.overtime_left())
		elif left > 0.0:
			note = "stopped: Storage is down" if ops.is_down(&"storage") else "%d s" % ceili(left)
		elif not ops.can_order(order):
			note = "not now"
		elif order == StationOps.SEAL and ops.focus_room == &"":
			note = "pick a room"
		button.text = "%s\n%s" % [state[order], note]
		button.disabled = not ops.can_order(order) or (order == StationOps.SEAL and ops.focus_room == &"")


func _build_forecast() -> void:
	var panel := _panel(FORECAST_POSITION, Vector2(310, 152))
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.add_child(_label("Bridge forecast", 22))
	_forecast = _label("", 20, DIM_COLOR)
	box.add_child(_forecast)


func _refresh_forecast() -> void:
	if ops.is_down(&"bridge"):
		_forecast.text = "OFFLINE\nFix the Bridge"
		return
	var next := ops.forecast()
	if next.is_empty():
		_forecast.text = "All quiet for the\nnext %d seconds" % int(ops.config["forecast_seconds"])
		return
	var kind := "FAULT" if next["kind"] == CrisisKind.MALFUNCTION else "BREACH"
	_forecast.text = "%s in %d s\n%s" % [kind, ceili(next["seconds"]), _map.get_room(next["room_id"])["name"]]


# --- speed ------------------------------------------------------------------

func _build_speed() -> void:
	var row := HBoxContainer.new()
	row.position = SPEED_POSITION
	add_child(row)
	_pause_button = _button("Pause", 20)
	_pause_button.custom_minimum_size = Vector2(90, 40)
	_pause_button.pressed.connect(_toggle_pause)
	row.add_child(_pause_button)
	for speed in SPEEDS:
		var button := _button("%dx" % int(speed), 20)
		button.toggle_mode = true
		button.button_pressed = speed == 1.0
		button.pressed.connect(_set_speed.bind(speed))
		row.add_child(button)
		_speed_buttons.append(button)


func _set_speed(speed: float) -> void:
	_speed = speed
	Engine.time_scale = speed
	for i in SPEEDS.size():
		_speed_buttons[i].set_pressed_no_signal(SPEEDS[i] == speed)


func _toggle_pause() -> void:
	if _overlay != null:
		return
	_paused_by_player = not _paused_by_player
	_pause_button.text = "Resume" if _paused_by_player else "Pause"
	get_tree().paused = _paused_by_player


# --- overlays ---------------------------------------------------------------

func _show_intro() -> void:
	var box := _open_overlay(Vector2(1180, 860))
	var art := TextureRect.new()
	art.texture = TITLE_ART
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.custom_minimum_size = Vector2(0, 400)
	box.add_child(art)
	box.add_child(_label("ORBIT SHIFT", 52))
	box.add_child(_label(INTRO_TEXT, 21, DIM_COLOR))
	var start := _button("Start the shift", 28)
	start.pressed.connect(_close_overlay)
	box.add_child(start)


func _show_upgrades(ids: Array[StringName]) -> void:
	var box := _open_overlay(Vector2(1000, 380))
	_play(&"upgrade")
	box.add_child(_label("Supply drop: choose one", 36))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(row)
	for id in ids:
		var upgrade: Dictionary = ops.config["upgrades"][String(id)]
		var level: int = ops.upgrades.get(id, 0)
		var button := _button("%s\n\n%s\n\nLevel %d of %d" % [upgrade["name"], upgrade["text"], level + 1, upgrade["max_level"]], 24)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void:
			ops.choose_upgrade(id)
			_close_overlay())
		row.add_child(button)


func _open_overlay(size: Vector2) -> VBoxContainer:
	_close_overlay()
	get_tree().paused = true
	_overlay = ColorRect.new()
	_overlay.color = Color(0.0, 0.0, 0.02, 0.72)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	var screen := get_viewport().get_visible_rect().size
	var panel := _panel((screen - size) / 2.0, size, _overlay)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	return box


func _close_overlay() -> void:
	if _overlay == null:
		return
	_overlay.queue_free()
	_overlay = null
	get_tree().paused = _paused_by_player


func _on_game_ended(won: bool, _reason: StringName) -> void:
	_play(&"win" if won else &"lose")
	_close_overlay()
	_set_speed(1.0)
	visible = false


# --- small builders ---------------------------------------------------------

func _panel(at: Vector2, size: Vector2, parent: Node = self) -> PanelContainer:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.border_color = LINE_COLOR
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(12)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	panel.position = at
	panel.custom_minimum_size = size
	parent.add_child(panel)
	return panel


func _label(text: String, font_size: int, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


# No keyboard focus, so Space pauses instead of pressing the last button.
func _button(text: String, font_size: int) -> Button:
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
	return button
