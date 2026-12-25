# Prototype for issue #52: real mouse and key events reach StationOps through
# the running main scene.
extends GdUnitTestSuite

var _main: Node
var _ops: FullStationOps


func before_test() -> void:
	_main = auto_free((load("res://src/full_mode/main.tscn") as PackedScene).instantiate())
	add_child(_main)
	_ops = _main.get_node("StationOps")
	await get_tree().process_frame
	await get_tree().process_frame


func after_test() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0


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


func test_leaving_the_scene_restores_speed_and_pause() -> void:
	_panel()._set_speed(4.0)
	_main.free()
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_bool(get_tree().paused).is_false()


# --- after the run ---

func test_space_and_speed_keys_do_nothing_once_the_run_is_over() -> void:
	# Arrange: the player had paused when the run ended
	await _close_intro()
	_press(KEY_SPACE)
	assert_bool(get_tree().paused).is_true()
	# Act
	Events.game_ended.emit(false, FullDayCycle.REASON_INTEGRITY)
	# Assert
	assert_bool(get_tree().paused).is_false()
	_press(KEY_SPACE)
	assert_bool(get_tree().paused).is_false()
	_press(KEY_3)
	assert_float(Engine.time_scale).is_equal(1.0)


# --- every input is answered ---

func test_refused_order_makes_a_sound_and_says_why() -> void:
	# Arrange
	await _close_intro()
	_click(Vector2(960, 530), MOUSE_BUTTON_RIGHT)
	assert_bool(_ops.is_sealed(&"lab")).is_true()
	var whys := []
	_ops.refused.connect(func(why: String) -> void: whys.append(why))
	# Act
	_click(Vector2(1540, 290), MOUSE_BUTTON_RIGHT)
	# Assert
	assert_bool(_ops.is_sealed(&"engine")).is_false()
	assert_array(whys).has_size(1)
	assert_str(whys[0]).contains("ready in")
	assert_that(_panel()._sound.last).is_equal(&"refused")


func test_repair_by_an_arm_makes_the_fixed_sound_too() -> void:
	await _close_intro()
	Events.crisis_resolved.emit(12345)
	assert_that(_panel()._sound.last).is_equal(&"fixed")
