# Story 011: real mouse and key events reach StationOps through the running main
# scene, also in a pause; sound can be muted; nothing on the screen overlaps.
extends GdUnitTestSuite

var _main: Node
var _ops: StationOps


func before_test() -> void:
	_main = auto_free((load("res://src/main.tscn") as PackedScene).instantiate())
	add_child(_main)
	_ops = _main.get_node("StationOps")
	await get_tree().process_frame
	await get_tree().process_frame


func after_test() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	AudioServer.set_bus_mute(0, false)
	Language.use(Language.SOURCE)


func _panel() -> Node:
	return _ops.get_child(0)


# The overlay leaves the tree at the end of the frame; until then it takes clicks.
func _close_intro() -> void:
	_panel()._close_overlay()
	await get_tree().process_frame


func _click(at: Vector2, button: MouseButton) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = button
		event.pressed = down
		get_tree().root.push_input(event, true)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	get_tree().root.push_input(event, true)


# Press and release, as a real key; a focused button acts on the release.
func _key(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = down
		get_tree().root.push_input(event, true)


# The upgrade choice and the result screen ignore presses when they have just opened.
func _wait_for_input_hold() -> void:
	await get_tree().create_timer(0.7, true, false, true).timeout


func test_intro_pauses_the_game_and_ignores_room_clicks() -> void:
	assert_bool(get_tree().paused).is_true()
	_click(Vector2(1540, 290), MOUSE_BUTTON_LEFT)
	assert_that(_ops.focus_room).is_equal(&"")


func test_left_click_sets_priority_and_right_click_seals() -> void:
	await _close_intro()
	_click(Vector2(1540, 290), MOUSE_BUTTON_LEFT)
	_click(Vector2(960, 530), MOUSE_BUTTON_RIGHT)
	assert_that(_ops.focus_room).is_equal(&"engine")
	assert_bool(_ops.is_sealed(&"lab")).is_true()


func test_space_pauses_and_resumes_and_number_keys_change_speed() -> void:
	await _close_intro()
	assert_bool(get_tree().paused).is_false()
	_press(KEY_SPACE)
	assert_bool(get_tree().paused).is_true()
	_press(KEY_SPACE)
	assert_bool(get_tree().paused).is_false()
	_press(KEY_2)
	assert_float(Engine.time_scale).is_equal(2.0)


func test_upgrade_choice_pauses_until_a_button_is_pressed() -> void:
	# Arrange
	await _close_intro()
	_ops._on_day_ended(int(_ops.config["upgrade_every_days"]))
	assert_bool(get_tree().paused).is_true()

	# Act
	var buttons: Array[Node] = _panel()._overlay.find_children("*", "Button", true, false)
	(buttons[0] as Button).pressed.emit()

	# Assert
	assert_int(_ops.upgrades.size()).is_equal(1)
	assert_bool(get_tree().paused).is_false()


# --- pause ---

func _module_button(room_id: StringName) -> Button:
	return _main.get_node("AutoRepair").get_child(1)._buttons[room_id]


func test_orders_priority_and_modules_work_in_a_pause() -> void:
	# Arrange
	await _close_intro()
	var auto_repair := _main.get_node("AutoRepair")
	auto_repair.build_points.add(auto_repair.module_cost)
	_press(KEY_SPACE)
	assert_bool(get_tree().paused).is_true()
	await get_tree().process_frame
	await get_tree().process_frame

	# Act
	_click(_module_button(&"garden").get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	_click(Vector2(1540, 290), MOUSE_BUTTON_LEFT)
	_click(Vector2(960, 530), MOUSE_BUTTON_RIGHT)
	_press(KEY_Q)
	var down: Button = _main.get_node("TaskBoard").get_child(0)._priority_rows.get_child(0).get_child(2)
	_click(down.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)

	# Assert
	assert_bool(auto_repair.modules.has(&"garden")).is_true()
	assert_that(_ops.focus_room).is_equal(&"engine")
	assert_bool(_ops.is_sealed(&"lab")).is_true()
	assert_float(_ops.overtime_left()).is_greater(0.0)
	assert_that(_main.get_node("TaskBoard").priority_order[0]).is_equal(CrisisKind.MALFUNCTION)
	assert_bool(get_tree().paused).is_true()


func test_space_after_building_a_module_pauses_instead_of_building_again() -> void:
	# Arrange
	await _close_intro()
	var auto_repair := _main.get_node("AutoRepair")
	auto_repair.build_points.add(auto_repair.module_cost)
	await get_tree().process_frame

	# Act
	_click(_module_button(&"garden").get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	_press(KEY_SPACE)

	# Assert
	assert_bool(get_tree().paused).is_true()


func test_upgrade_choice_covers_the_module_buttons_and_the_point_is_kept() -> void:
	# Arrange: the same day_ended gives a build point and an upgrade offer
	await _close_intro()
	var auto_repair := _main.get_node("AutoRepair")
	Events.day_ended.emit(int(_ops.config["upgrade_every_days"]))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(auto_repair.build_points.points).is_equal(auto_repair.points_per_day)

	# Act / Assert: not while choosing
	_click(_module_button(&"garden").get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	assert_bool(auto_repair.modules.is_empty()).is_true()

	# Act / Assert: after the choice
	await _wait_for_input_hold()
	var buttons: Array[Node] = _panel()._overlay.find_children("*", "Button", true, false)
	_click((buttons[2] as Button).get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	assert_int(_ops.upgrades.size()).is_equal(1)
	await get_tree().process_frame
	_click(_module_button(&"garden").get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	assert_bool(auto_repair.modules.has(&"garden")).is_true()


func test_keys_do_nothing_while_something_else_has_paused_the_game() -> void:
	await _close_intro()
	get_tree().paused = true
	_press(KEY_SPACE)
	_press(KEY_Q)
	assert_bool(get_tree().paused).is_true()
	assert_float(_ops.overtime_left()).is_equal(0.0)


func test_keys_do_not_pause_the_result_screen() -> void:
	# Arrange
	await _close_intro()
	_panel()._set_speed(4.0)
	# Act
	Events.game_ended.emit(false, DayCycle.REASON_INTEGRITY)
	_press(KEY_SPACE)
	# Assert
	assert_bool(get_tree().paused).is_false()
	assert_float(Engine.time_scale).is_equal(1.0)


# --- sound ---

func test_sound_plays_and_can_be_muted_by_key_and_by_button() -> void:
	# Arrange: a crisis makes a sound
	await _close_intro()
	var player: AudioStreamPlayer = _panel()._players[&"crisis"]
	Events.crisis_started.emit(1, CrisisKind.BREACH, &"lab")
	assert_bool(player.playing).is_true()
	assert_bool(AudioServer.is_bus_mute(0)).is_false()

	# Act / Assert: the key mutes the bus every sound goes through
	_press(KEY_M)
	for sound: StringName in _panel()._players:
		assert_str(_panel()._players[sound].bus).is_equal(AudioServer.get_bus_name(0))
	assert_bool(AudioServer.is_bus_mute(0)).is_true()
	assert_str(_panel()._sound_button.text).contains("OFF")

	# Act / Assert: the button brings it back
	_click(_panel()._sound_button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	assert_bool(AudioServer.is_bus_mute(0)).is_false()
	assert_str(_panel()._sound_button.text).contains("ON")


func test_an_order_does_not_cut_off_the_crisis_alarm() -> void:
	# Arrange
	await _close_intro()
	Events.crisis_started.emit(1, CrisisKind.BREACH, &"lab")
	var alarm: AudioStreamPlayer = _panel()._players[&"crisis"]
	# Act
	_press(KEY_Q)
	# Assert: both play
	assert_bool(alarm.playing).is_true()
	assert_object(alarm.stream).is_same(_panel().SOUNDS[&"crisis"])
	assert_bool(_panel()._players[&"order"].playing).is_true()


func test_every_sound_file_has_a_length() -> void:
	for sound: StringName in _panel().SOUNDS:
		assert_float((_panel().SOUNDS[sound] as AudioStream).get_length()).is_greater(0.0)


# --- seal button ---

func test_seal_button_says_what_it_needs_and_seals_the_priority_room() -> void:
	# Arrange
	await _close_intro()
	await get_tree().process_frame
	var button: Button = _panel()._order_buttons[StationOps.SEAL]
	# Assert: greyed out, and it says why
	assert_bool(button.disabled).is_true()
	assert_str(button.text).contains("pick a room")
	assert_str(button.text).not_contains("ready")
	# Act
	_ops.toggle_focus(&"lab")
	await get_tree().process_frame
	assert_str(button.text).contains("ready")
	_click(button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	# Assert
	assert_bool(_ops.is_sealed(&"lab")).is_true()


# --- broken data file ---

func test_broken_data_file_brings_back_the_colonist_status_text() -> void:
	# Arrange
	await get_tree().process_frame
	assert_bool(_main.get_node("TaskBoard").get_child(0)._colonist_column.visible).is_false()
	_main.free()
	_main = auto_free((load("res://src/main.tscn") as PackedScene).instantiate())
	_ops = _main.get_node("StationOps")
	_ops.config_path = "res://assets/data/game_config.json"
	# Act
	await assert_error(func() -> void: add_child(_main)) \
		.is_push_error("StationOps: res://assets/data/game_config.json: 'forecast_seconds' must be a number greater than 0")
	await get_tree().process_frame
	await get_tree().process_frame
	# Assert: no panel, so the view and the Colonists column show the status themselves
	assert_int(_ops.get_child_count()).is_equal(0)
	assert_object(_main.get_node("Station").get_child(0).ops).is_null()
	assert_bool(_main.get_node("TaskBoard").get_child(0)._colonist_column.visible).is_true()
	assert_bool(get_tree().paused).is_false()
	# Assert: and the result screen gives no grade it cannot know
	Events.game_ended.emit(true, DayCycle.REASON_SURVIVED)
	assert_str(_main.get_node("ResultScreen").get_node("%BodyLabel").text).not_contains("Grade")


# --- layout ---

func test_panels_overlap_neither_each_other_nor_the_station(locale: String, _test_parameters := [["en"], ["zh_TW"]]) -> void:
	Language.use(locale)
	# Arrange: the widest texts, every module built, a crisis in sight
	await _close_intro()
	var auto_repair := _main.get_node("AutoRepair")
	var director := _main.get_node("CrisisDirector")
	for room_id: StringName in auto_repair.map.room_ids:
		auto_repair.build_points.add(auto_repair.module_cost)
		auto_repair.build(room_id)
	_ops.order_overtime()
	_ops.toggle_focus(&"storage")
	director._pending = [[director._clock + 11.0, Crisis.new(99, CrisisKind.MALFUNCTION, &"garden", 1, 0.0)]]
	# In the storage room, so the orders say what holds them up.
	_ops.order_seal(&"lab")
	for i in 9:
		director._fire(Crisis.new(200 + i, CrisisKind.MALFUNCTION, &"storage", 1, 0.0), director._clock)
	await get_tree().process_frame
	await get_tree().process_frame

	# Act
	var hull: Rect2 = _main.get_node("Station").get_child(0)._backdrop.hull_rect
	var rects := {"station": hull, "day and integrity": (_main.get_node("Hud/StatusLabel") as Control).get_global_rect()}
	rects["modules"] = (auto_repair.get_child(1).get_child(0) as Control).get_global_rect()
	var columns: Node = _main.get_node("TaskBoard").get_child(0).get_node("Columns")
	rects["priorities"] = Rect2(columns.get_child(0).global_position, columns.get_child(0).get_combined_minimum_size())
	rects["tasks"] = Rect2(columns.get_child(1).global_position, columns.get_child(1).get_combined_minimum_size())
	rects["menu button"] = (_main.get_node("PauseMenu").get_node("%MenuButton") as Control).get_global_rect()
	rects["language button"] = (_main.get_node("PauseMenu").get_node("%LanguageButton") as Control).get_global_rect()
	for child in _panel().get_children():
		if child is Control:
			rects["ops %d" % child.get_index()] = (child as Control).get_global_rect()

	# Assert: 3 cards, orders, forecast, speed and the seven from the other systems
	assert_int(rects.size()).is_equal(13)
	var names := rects.keys()
	for i in names.size():
		assert_bool(Rect2(0, 0, 1920, 1080).encloses(rects[names[i]])).override_failure_message(
			"%s leaves the screen: %s" % [names[i], rects[names[i]]]).is_true()
		for j in range(i + 1, names.size()):
			assert_bool((rects[names[i]] as Rect2).intersects(rects[names[j]])).override_failure_message(
				"%s %s overlaps %s %s" % [names[i], rects[names[i]], names[j], rects[names[j]]]).is_false()


func test_effect_text_of_every_room_ends_left_of_the_auto_plate(locale: String, _test_parameters := [["en"], ["zh_TW"]]) -> void:
	Language.use(locale)
	# Arrange
	var view: Control = _main.get_node("Station").get_child(0)
	var markers: GDScript = load("res://src/ui/auto_repair_markers.gd")
	var font := ThemeDB.fallback_font
	var plate: float = font.get_string_size(tr(markers.LABEL_TEXT), HORIZONTAL_ALIGNMENT_LEFT, -1, markers.LABEL_FONT_SIZE).x + markers.LABEL_PADDING * 2.0
	var free_width: float = view.ROOM_SIZE.x / 2.0 - plate / 2.0 - view.ROOM_NAME_OFFSET.x
	for room_id: StringName in view.map.room_ids:
		# Act
		var text := _ops.effect_text(room_id)
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, view.FONT_SIZE).x
		# Assert
		assert_float(width).override_failure_message("'%s' is %d px, room for %d" % [text, width, free_width]).is_less(free_width)


func test_priority_and_sealed_rooms_are_named_in_text() -> void:
	# Arrange
	await _close_intro()
	await get_tree().process_frame
	await get_tree().process_frame
	var view: Control = _main.get_node("Station").get_child(0)
	assert_str(view.room_tags(&"lab")).is_empty()
	# Act
	_ops.toggle_focus(&"lab")
	_ops.order_seal(&"lab")
	# Assert
	assert_str(view.room_tags(&"lab")).is_equal("PRIORITY  SEALED %d s" % int(_ops.config["orders"]["seal"]["duration"]))
	assert_str(view.room_tags(&"dorm")).is_empty()


func test_leaving_the_scene_restores_speed_and_pause() -> void:
	_panel()._set_speed(4.0)
	_main.free()
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_bool(get_tree().paused).is_false()


func test_intro_and_upgrade_choice_can_be_answered_with_the_keyboard() -> void:
	_key(KEY_ENTER)
	await get_tree().process_frame
	assert_bool(get_tree().paused).is_false()
	_ops.offer = [&"tools", &"boots"]
	_ops.upgrade_offered.emit(_ops.offer)
	await _wait_for_input_hold()
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	await get_tree().process_frame
	assert_dict(_ops.upgrades).is_equal({&"boots": 1})
	assert_bool(get_tree().paused).is_false()


func test_closing_the_menu_keeps_the_intro_and_its_keyboard() -> void:
	_key(KEY_ESCAPE)
	assert_bool(_main.get_node("PauseMenu").is_open()).is_true()
	_key(KEY_ESCAPE)
	assert_bool(get_tree().paused).is_true()
	_key(KEY_ENTER)
	await get_tree().process_frame
	assert_bool(get_tree().paused).is_false()


func test_closing_the_menu_keeps_the_players_own_pause() -> void:
	await _close_intro()
	_key(KEY_SPACE)
	_key(KEY_ESCAPE)
	_key(KEY_3)
	assert_float(Engine.time_scale).is_equal(1.0)
	_key(KEY_ESCAPE)
	assert_bool(get_tree().paused).is_true()
	_key(KEY_SPACE)
	assert_bool(get_tree().paused).is_false()


func test_space_pauses_after_the_menu_button_was_clicked() -> void:
	await _close_intro()
	var button: Button = _main.get_node("PauseMenu").get_node("%MenuButton")
	_click(button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	assert_bool(_main.get_node("PauseMenu").is_open()).is_true()
	_key(KEY_ESCAPE)
	assert_bool(get_tree().paused).is_false()
	_key(KEY_SPACE)
	assert_bool(get_tree().paused).is_true()
	assert_bool(_main.get_node("PauseMenu").is_open()).is_false()


func test_key_pressed_as_the_run_ends_does_not_skip_the_result() -> void:
	await _close_intro()
	var opened: Array[String] = []
	SceneFlow.changer = func(path: String) -> Error:
		opened.append(path)
		return OK
	Events.game_ended.emit(false, DayCycle.REASON_INTEGRITY)
	_key(KEY_SPACE)
	assert_array(opened).is_empty()
	await _wait_for_input_hold()
	_key(KEY_ENTER)
	SceneFlow.changer = Callable()
	assert_array(opened).has_size(1)


func test_click_as_the_run_ends_does_not_skip_the_result_and_the_next_click_works() -> void:
	# Arrange
	await _close_intro()
	var opened: Array[String] = []
	SceneFlow.changer = func(path: String) -> Error:
		opened.append(path)
		return OK
	Events.game_ended.emit(false, DayCycle.REASON_INTEGRITY)
	await get_tree().process_frame
	await get_tree().process_frame
	var button: Button = _main.get_node("ResultScreen").get_node("%ToMenuButton")
	var at := button.get_global_rect().get_center()
	# Act / Assert
	_click(at, MOUSE_BUTTON_LEFT)
	assert_array(opened).is_empty()
	await _wait_for_input_hold()
	_click(at, MOUSE_BUTTON_LEFT)
	SceneFlow.changer = Callable()
	assert_array(opened).has_size(1)


func test_input_as_the_upgrade_choice_opens_does_not_choose() -> void:
	# Arrange
	await _close_intro()
	_ops._on_day_ended(int(_ops.config["upgrade_every_days"]))
	await get_tree().process_frame
	await get_tree().process_frame
	var buttons: Array[Node] = _panel()._overlay.find_children("*", "Button", true, false)
	var at := (buttons[1] as Button).get_global_rect().get_center()
	# Act / Assert: meant as "pause" and "priority room"
	_key(KEY_SPACE)
	_click(at, MOUSE_BUTTON_LEFT)
	assert_dict(_ops.upgrades).is_empty()
	assert_bool(get_tree().paused).is_true()
	# Act / Assert: the first real click counts
	await _wait_for_input_hold()
	_click(at, MOUSE_BUTTON_LEFT)
	assert_int(_ops.upgrades.size()).is_equal(1)
