## Player controls of [FullStationOps] (issue #52): station orders, game speed, the
## intro, and the choices that stop the game: upgrades and newcomers.
##
## Shows state and passes requests on; every rule is in [FullStationOps] and
## [FullColony]. Runs while the tree is paused, because it owns the pauses.
## Input: left click a room = priority room, right click = seal it, Space =
## pause, 1 / 2 / 3 = speed, Q / E = orders, M = mute. [FullColonyPanel] gets every
## click first and keeps the ones on machines and slots.
class_name FullOpsPanel
extends CanvasLayer

const ROOM_SIZE: Vector2 = preload("res://src/full_mode/ui/station_view.gd").ROOM_SIZE
const TITLE_ART := preload("res://assets/art/portraits/crew.webp")
const SPEEDS: Array[float] = [1.0, 2.0, 4.0]
## Above [FullColonyPanel], so an overlay covers everything but the result screen.
const LAYER := 2
const ORDERS_POSITION := Vector2(1500, 712)
const ORDERS_SIZE := Vector2(400, 336)
const SPEED_POSITION := Vector2(1650, 16)
## Under the forecast, right of the hull. On a layer above the result screen, so
## the language can be changed at any moment.
const LANGUAGE_RECT := Rect2(1824, 134, 76, 32)
const LANGUAGE_LAYER := 11
const CARD_SIZE := Vector2(340, 440)
const INTRO_TEXT := """Survive 30 days: when the hull reaches 0, the station is lost.
You build the machines and set the priorities; your crew decide for themselves and follow your list.
When rocks come, you aim the gun of the station yourself.
Space stops the clock, and you can build while it is stopped."""

## The StationOps node; set by it.
var ops: FullStationOps

var _order_buttons: Dictionary = {}
var _speed_buttons: Array[Button] = []
var _pause_button: Button
var _specialty_toggle: Button
var _language_button: Button
var _overlay: Control
# Shows the open overlay again, in another language.
var _overlay_source: Callable
var _speed: float = 1.0
var _map: FullStationMap
var _sound: FullUiSound
var _colony_connected: bool = false
var _ended: bool = false
# Choices that arrived while another one was open, as callables that show them.
var _waiting_overlays: Array[Callable] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = LAYER
	_map = FullStationMap.new()
	_map.setup(FullStationMap.load_data())
	_sound = FullUiSound.new()
	add_child(_sound)
	_build_orders()
	_build_speed()
	_build_language()
	ops.upgrade_offered.connect(_show_upgrades)
	ops.ordered.connect(func(_order: StringName) -> void: _sound.start(&"order"))
	ops.refused.connect(func(_why: String) -> void: _sound.start(&"refused"))
	# Not ops.repaired: a service arm repairs too.
	Events.crisis_resolved.connect(func(_id: int) -> void: _sound.start(&"fixed"))
	Events.crisis_started.connect(func(_id: int, _kind: StringName, _room_id: StringName) -> void: _sound.start(&"crisis"))
	Events.game_ended.connect(_on_game_ended)
	_show_intro.call_deferred()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false


func _process(_delta: float) -> void:
	if ops.colonists == null:
		return
	if not _colony_connected and ops.colony != null:
		_colony_connected = true
		ops.colony.newcomer_offered.connect(_show_newcomers)
		ops.colony.defence_ended.connect(func(_result: Dictionary) -> void: _show_waiting())
	_refresh_orders()


func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready():
		return
	_language_button.text = Language.other_name()
	# No node can be added while this goes round the tree.
	_reopen_overlay.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	# After the run the keys belong to the result screen: a pause would freeze it.
	if _overlay != null or _ended:
		return
	if event is InputEventMouseButton and event.pressed:
		var room_id := _room_at(event.position)
		if room_id == &"":
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			_sound.start(&"click")
			ops.toggle_focus(room_id)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			ops.order_seal(room_id)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				_sound.start(&"click")
				_toggle_pause()
			KEY_1, KEY_2, KEY_3:
				_sound.start(&"click")
				_set_speed(SPEEDS[event.keycode - KEY_1])
			KEY_Q:
				ops.order_overtime()
			KEY_E:
				ops.order_break()
			KEY_M:
				FullUiSound.toggle_mute()


func _room_at(point: Vector2) -> StringName:
	for id in _map.room_ids:
		var pos: Array = _map.get_room(id)["pos"]
		if Rect2(Vector2(pos[0], pos[1]) - ROOM_SIZE / 2.0, ROOM_SIZE).has_point(point):
			return id
	return &""


# --- orders -----------------------------------------------------------------

func _build_orders() -> void:
	var panel := FullUiKit.panel(self, ORDERS_POSITION, ORDERS_SIZE)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(FullUiKit.label("Station orders", 20))
	box.add_child(FullUiKit.label("Left click a room: its work is first and faster", 16, FullUiKit.DIM_COLOR))
	for order in FullStationOps.ORDERS:
		var button := FullUiKit.button("", 18)
		button.custom_minimum_size = Vector2(0, 58)
		box.add_child(button)
		_order_buttons[order] = button
	_order_buttons[FullStationOps.OVERTIME].pressed.connect(ops.order_overtime)
	_order_buttons[FullStationOps.BREAK].pressed.connect(ops.order_break)
	_order_buttons[FullStationOps.OVERTIME].tooltip_text = "All work is faster, but everyone tires twice as fast and the mood drops."
	_order_buttons[FullStationOps.BREAK].tooltip_text = "Everyone at 30% fatigue or more goes to bed now, and their mood rises."
	_order_buttons[FullStationOps.SEAL].pressed.connect(_seal_focus)
	_order_buttons[FullStationOps.SEAL].tooltip_text = "No hull damage there for a while. Its machines stop and nobody new goes in,\nso seal a room when somebody is already on the way to fix it.\nRight click any room, or press this to seal the priority room."
	_specialty_toggle = FullUiKit.button("", 18)
	_specialty_toggle.toggle_mode = true
	_specialty_toggle.custom_minimum_size = Vector2(0, 40)
	_specialty_toggle.tooltip_text = "On: everybody looks for their own kind of work first.\nA breach or a fault that nobody takes still calls them away."
	_specialty_toggle.toggled.connect(func(on: bool) -> void: ops.by_specialty = on)
	box.add_child(_specialty_toggle)


func _seal_focus() -> void:
	if ops.focus_room != &"":
		ops.order_seal(ops.focus_room)


func _refresh_orders() -> void:
	_specialty_toggle.text = tr("Work by specialty: %s") % (tr("ON") if ops.by_specialty else tr("OFF"))
	var state := {
		FullStationOps.OVERTIME: tr("[Q] Overtime"),
		FullStationOps.BREAK: tr("[E] Take a break"),
		FullStationOps.SEAL: tr("[Right click] Seal room"),
	}
	for order: StringName in _order_buttons:
		var button: Button = _order_buttons[order]
		var left := ops.cooldown_left(order)
		var note := tr("ready")
		if order == FullStationOps.OVERTIME and ops.overtime_left() > 0.0:
			note = tr("ON, %d s left") % ceili(ops.overtime_left())
		elif left > 0.0:
			note = tr("stopped: Storage is down") if ops.is_down(&"storage") else tr("%d s") % ceili(left)
		elif not ops.can_order(order):
			note = tr("not now")
		elif order == FullStationOps.SEAL and ops.focus_room == &"":
			note = tr("pick a room")
		button.text = "%s\n%s" % [state[order], note]
		button.disabled = not ops.can_order(order) or (order == FullStationOps.SEAL and ops.focus_room == &"")


# --- speed ------------------------------------------------------------------

func _build_speed() -> void:
	var row := HBoxContainer.new()
	row.position = SPEED_POSITION
	add_child(row)
	_pause_button = FullUiKit.button("Pause", 20)
	_pause_button.custom_minimum_size = Vector2(90, 40)
	_pause_button.pressed.connect(_toggle_pause)
	row.add_child(_pause_button)
	for speed in SPEEDS:
		var button := FullUiKit.button("%dx" % int(speed), 20)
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
	if _must_wait():
		return
	ops.paused_by_player = not ops.paused_by_player
	_pause_button.text = "Resume" if ops.paused_by_player else "Pause"
	get_tree().paused = ops.paused_by_player


# --- language ----------------------------------------------------------------

func _build_language() -> void:
	var top := CanvasLayer.new()
	top.layer = LANGUAGE_LAYER
	add_child(top)
	_language_button = FullUiKit.button(Language.other_name(), 16, 2.0)
	# Always the name of the other language, in that language.
	_language_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_language_button.position = LANGUAGE_RECT.position
	_language_button.size = LANGUAGE_RECT.size
	_language_button.pressed.connect(Language.toggle)
	_language_button.add_to_group(FullUiKit.HIDDEN_IN_FIGHT)
	top.add_child(_language_button)


# --- overlays ---------------------------------------------------------------

func _show_intro() -> void:
	_overlay_source = _show_intro
	var box := _open_overlay(Vector2(1100, 700))
	var art := TextureRect.new()
	art.texture = TITLE_ART
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.custom_minimum_size = Vector2(0, 380)
	box.add_child(art)
	box.add_child(FullUiKit.label("ORBIT SHIFT", 48))
	# A Windows checkout puts \r in the text: empty lines, and no translation found.
	box.add_child(FullUiKit.label(INTRO_TEXT.replace("\r", ""), 22, FullUiKit.DIM_COLOR))
	var start := FullUiKit.button("Start the shift", 26, 10.0)
	start.pressed.connect(_close_overlay)
	box.add_child(start)


func _show_upgrades(ids: Array[StringName]) -> void:
	if _must_wait():
		_waiting_overlays.append(_show_upgrades.bind(ids))
		return
	_overlay_source = _show_upgrades.bind(ids)
	var box := _open_overlay(Vector2(1000, 400))
	_sound.start(&"upgrade")
	box.add_child(FullUiKit.label("Supply drop: choose one", 34))
	if ops.colony != null:
		var gift: Dictionary = ops.colony.config["signal"]
		box.add_child(FullUiKit.label(tr("It also brought %d parts, and %d waste in packaging.") % [gift["supply_parts"], gift["supply_waste"]], 20, FullUiKit.DIM_COLOR))
	var row := _card_row(box)
	for id in ids:
		var upgrade: Dictionary = ops.config["upgrades"][String(id)]
		var level: int = ops.upgrades.get(id, 0)
		var button := _choice_card(upgrade["name"], upgrade["text"], tr("Level %d of %d") % [level + 1, upgrade["max_level"]])
		button.pressed.connect(func() -> void:
			ops.choose_upgrade(id)
			_close_overlay())
		row.add_child(button)


# Two people or some parts. The price is on screen before the choice: another
# mouth, and a bad mood for everyone while there are too few beds.
func _show_newcomers(people: Array[Dictionary]) -> void:
	if _must_wait():
		_waiting_overlays.append(_show_newcomers.bind(people))
		return
	var colony: FullColony = ops.colony
	_overlay_source = _show_newcomers.bind(people)
	var box := _open_overlay(Vector2(1100, 600))
	_sound.start(&"upgrade")
	box.add_child(FullUiKit.label(tr("%d people ask to join: who may stay?") % people.size(), 34))
	var has_bed: bool = colony.beds() > colony.crew.members.size()
	var crowded := roundi(colony.config["crew"]["mood"]["crowded"])
	box.add_child(FullUiKit.label("One more pair of hands, and one more mouth to feed every day.", 20, FullUiKit.DIM_COLOR))
	box.add_child(FullUiKit.label(
		tr("There is a free bed.") if has_bed else tr("No free bed: everyone's mood goes %d until you build a BUNK in the Dorm.") % crowded,
		20, FullUiKit.GOOD_COLOR if has_bed else FullUiKit.WARN_COLOR))
	var row := _card_row(box)
	for i in people.size():
		row.add_child(_person_card(people[i], i))
	var parts := _choice_card("Nobody", tr("+%d parts") % int(colony.config["newcomers"]["decline_parts"]), "They thank you and fly on")
	parts.custom_minimum_size.y = CARD_SIZE.y
	parts.pressed.connect(_answer_newcomers.bind(-1))
	row.add_child(parts)


# A big button with a name, what it gives (green) and a remark.
func _choice_card(title: String, gain: String, remark: String) -> Button:
	var card := FullUiKit.button("", 20)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)
	for line: Array in [[title, 26, FullUiKit.TEXT_COLOR], [gain, 22, FullUiKit.GOOD_COLOR], [remark, 18, FullUiKit.DIM_COLOR]]:
		var label := FullUiKit.label(line[0], line[1], line[2])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(label)
	return card


func _person_card(person: Dictionary, choice: int) -> Button:
	var card := FullUiKit.button("", 20)
	card.custom_minimum_size = CARD_SIZE
	card.pressed.connect(_answer_newcomers.bind(choice))
	var width := CARD_SIZE.x - 32.0
	FullCrewLook.add_portrait(card, Rect2(10, 10, CARD_SIZE.x - 20.0, 220), 0, person)
	var trait_data: Dictionary = person.get("trait", {})
	for line: Array in [
		[person["name"], 28, 236, 36, FullUiKit.TEXT_COLOR],
		[person["title"], 19, 272, 26, FullUiKit.DIM_COLOR],
		[FullCrewPanel.perk_text(ops.colony, person), 20, 304, 28, FullUiKit.GOOD_COLOR],
		[trait_data.get("name", ""), 20, 340, 28, FullUiKit.TEXT_COLOR],
	]:
		FullUiKit.label_at(card, Rect2(16, line[2], width, line[3]), line[1], line[4]).text = line[0]
	var text := FullUiKit.label_at(card, Rect2(16, 368, width, 60), 18, FullUiKit.DIM_COLOR)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text.text = trait_data.get("text", "")
	return card


func _answer_newcomers(choice: int) -> void:
	ops.colony.choose_newcomer(choice)
	_close_overlay()


func _card_row(box: VBoxContainer) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(row)
	return row


func _open_overlay(size: Vector2) -> VBoxContainer:
	_close_overlay()
	get_tree().paused = true
	_overlay = ColorRect.new()
	_overlay.color = Color(0.0, 0.0, 0.02, 0.72)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	var screen := get_viewport().get_visible_rect().size
	var panel := FullUiKit.panel(_overlay, (screen - size) / 2.0, size, 20.0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	return box


# The freed overlay takes clicks until the frame ends, so a second choice only
# opens on the next one.
func _close_overlay() -> void:
	if _overlay == null:
		return
	_overlay.queue_free()
	_overlay = null
	get_tree().paused = ops.paused_by_player
	_show_waiting()


# A choice waits for the one on screen, and for the end of a meteor fight.
func _must_wait() -> bool:
	return _overlay != null or (ops.colony != null and ops.colony.is_defending())


func _show_waiting() -> void:
	if _waiting_overlays.is_empty() or _must_wait():
		return
	get_tree().paused = true
	(_waiting_overlays.pop_front() as Callable).call_deferred()


# The same choice in the language of now.
func _reopen_overlay() -> void:
	if _overlay == null:
		return
	_overlay.queue_free()
	_overlay = null
	_overlay_source.call()
	_sound.stop(&"upgrade")  # It is not a new offer.


func _on_game_ended(won: bool, _reason: StringName) -> void:
	_sound.start(&"win" if won else &"lose")
	_ended = true
	_waiting_overlays.clear()
	_close_overlay()
	ops.paused_by_player = false
	get_tree().paused = false
	_set_speed(1.0)
	visible = false
