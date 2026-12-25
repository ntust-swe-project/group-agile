# Meteor defence: the fight in the running main scene, driven by real mouse and key
# events. It opens when a wave is due, everything behind it stands still and gets no
# input, and Continue gives the station back.
extends GdUnitTestSuite

const FRAME := 1.0 / 60.0
const SKY := Vector2(700, 250)

var _main: Node
var _ops: FullStationOps
var _colony: FullColony
var _view: FullDefenceView


func before_test() -> void:
	FullDefenceView.auto_wanted = false
	_main = auto_free((load("res://src/full_mode/main.tscn") as PackedScene).instantiate())
	_main.get_node("CrisisDirector").run_seed = 7
	add_child(_main)
	_ops = _main.get_node("StationOps")
	_colony = _main.get_node("Colony")
	_view = _colony.get_node(FullDefenceView.NODE_NAME)
	await _frames(2)
	_ops.get_child(0)._close_overlay()
	await _frames(2)


func after_test() -> void:
	FullDefenceView.auto_wanted = false
	Language.use(Language.SOURCE)
	get_tree().paused = false
	Engine.time_scale = 1.0


# --- opening and closing --------------------------------------------------------

func test_a_wave_opens_the_fight_and_the_station_stands_still() -> void:
	# Act
	await _start_fight()
	# Assert
	assert_int(_view.state).is_equal(FullDefenceView.State.FIGHT)
	var clock := _colony.elapsed()
	var day: float = _main.get_node("DayCycle")._elapsed
	await _frames(5)
	assert_float(_colony.elapsed()).is_equal(clock)
	assert_float(_main.get_node("DayCycle")._elapsed).is_equal(day)
	assert_str(_view.hud()._names[0].text).is_equal(_colony.room_name(_colony.defence.room_of(0)))


func test_space_enter_and_a_click_all_continue_and_the_station_runs_again() -> void:
	for way: String in ["space", "enter", "click"]:
		await _start_fight()
		var crises: int = _crises_ahead()
		_play_to_card()
		assert_str(_view.card().shown_text()).contains("Rocks destroyed 0 of ").contains("Breaches ")
		var breaches: int = _colony.defence.breaches().size()
		assert_int(breaches).is_greater(0)
		await _frames(2)
		# Act
		match way:
			"space":
				_press(KEY_SPACE)
			"enter":
				_press(KEY_ENTER)
			"click":
				_click(_view.card().continue_button().get_global_rect().get_center())
		# Assert
		assert_object(_colony.defence).override_failure_message("%s does not continue" % way).is_null()
		assert_int(_crises_ahead()).is_equal(crises + breaches)
		var clock := _colony.elapsed()
		_run(FullDefenceView.CLOSING_SECONDS + 0.1)
		assert_int(_view.state).is_equal(FullDefenceView.State.CLOSED)
		assert_bool(_view._root.visible).is_false()
		await _frames(3)
		assert_float(_colony.elapsed()).is_greater(clock)
		assert_bool(get_tree().paused).is_false()


func test_the_end_of_the_run_closes_the_fight() -> void:
	await _start_fight()
	Events.game_ended.emit(false, FullDayCycle.REASON_CONTACT)
	_run(FullDefenceView.CLOSING_SECONDS + 0.1)
	assert_int(_view.state).is_equal(FullDefenceView.State.CLOSED)
	assert_object(_colony.defence).is_null()


func test_a_hit_that_ends_the_run_shows_the_result_screen_and_not_the_fight() -> void:
	await _start_fight()
	var hull: Node = _main.get_node("StationIntegrity")
	hull.apply_damage(hull.current - 0.5)
	_play_to_card()
	assert_int(_colony.defence.result()["hull_lost"]).is_greater(0)
	_press(KEY_SPACE)
	_run(FullDefenceView.CLOSING_SECONDS + 0.1)
	assert_bool(_main.get_node("ResultScreen").visible).is_true()
	assert_int(_view.state).is_equal(FullDefenceView.State.CLOSED)
	assert_object(_colony.defence).is_null()


# --- shooting --------------------------------------------------------------------

func test_the_gun_follows_the_mouse_and_fires_while_the_button_is_held() -> void:
	await _start_fight()
	_run(2.1)
	# Act
	_move(SKY)
	_run(FRAME)
	assert_vector(_colony.defence.aim_at).is_equal(SKY)
	_button(SKY, MOUSE_BUTTON_LEFT, true)
	_run(FRAME)
	# Assert: the first bolt leaves in the frame of the click, then six a second.
	assert_int(_shots()).is_equal(1)
	_run(1.0)
	assert_int(_shots()).is_between(6, 8)
	# The mouse goes on moving with the button down.
	_move(Vector2(1300, 300))
	_run(FRAME)
	assert_vector(_colony.defence.aim_at).is_equal(Vector2(1300, 300))
	_button(Vector2(1300, 300), MOUSE_BUTTON_LEFT, false)
	var fired := _shots()
	_run(1.0)
	assert_int(_shots()).is_equal(fired)


func test_a_click_shorter_than_a_frame_still_fires_once() -> void:
	await _start_fight()
	_run(2.1)
	_click(SKY)
	_run(FRAME)
	assert_int(_shots()).is_equal(1)
	# So does one that comes before the gun is ready again.
	_click(SKY)
	_run(1.0)
	assert_int(_shots()).is_equal(2)


func test_a_click_in_the_countdown_fires_nothing_later() -> void:
	await _start_fight()
	_run(0.3)
	_click(SKY)
	_run(2.5)
	assert_int(_shots()).is_equal(0)
	assert_float(_colony.defence.energy).is_equal(_colony.defence.energy_max)


# Nothing may lie over a place a player aims at.
func test_a_press_on_every_lead_mark_and_anywhere_in_the_sky_fires() -> void:
	await _start_fight(22)
	_colony.defence.config["gun"]["shots_per_second"] = 1000.0
	_run(2.1)
	await _frames(1)
	_view.set_process(false)
	for x in range(20, 1920, 60):
		for y in range(20, int(_colony.defence.hull_y) + 100, 60):
			_view._owes_shot = false
			_button(Vector2(x, y), MOUSE_BUTTON_LEFT, true)
			assert_bool(_view._owes_shot).override_failure_message("nothing fires at %d, %d" % [x, y]).is_true()
	_view._drop_trigger()
	# A ring where no bolt arrives in time would be a lie.
	var late := _colony.defence._new_rock(FullMeteorDefence.FAST, RandomNumberGenerator.new())
	late.section = 0
	late.at = Vector2(127, 616)
	late.velocity = Vector2(0, 800)
	_colony.defence.rocks.append(late)
	assert_object(_view.stage().nearest_rock(late.at, 60.0)).is_null()
	late.at.y = 200.0
	assert_object(_view.stage().nearest_rock(late.at, 60.0)).is_same(late)
	late.alive = false
	var tried := 0
	while not _colony.defence.is_over():
		_view._advance(0.1)
		for rock in _colony.defence.rocks.duplicate():
			var stage := _view.stage()
			if _colony.defence.is_over() or stage.nearest_rock(rock.at, 400.0) != rock:
				continue
			var lead := _colony.defence.lead_point(rock)
			var fired := _shots()
			_colony.defence.energy = 10.0
			await _frames(1)
			_view.set_process(false)
			_button(lead, MOUSE_BUTTON_LEFT, true)
			_run(FRAME)
			_button(lead, MOUSE_BUTTON_LEFT, false)
			# The picture may be holding its breath over a big rock that broke.
			_run(FullDefenceView.HIT_STOP_SECONDS + 2.0 * FRAME)
			assert_int(_shots()).override_failure_message("no shot at %s for a %s" % [lead, rock.kind]).is_greater(fired)
			tried += 1
	assert_int(tried).is_greater(60)


func test_right_click_is_a_blast_that_costs_parts_and_says_when_it_cannot() -> void:
	await _start_fight()
	_run(2.1)
	var parts := _colony.defence.parts
	# Act
	_click(SKY, MOUSE_BUTTON_RIGHT)
	# Assert
	assert_int(_colony.defence.parts).is_equal(parts - _colony.defence.blast_cost)
	_click(SKY, MOUSE_BUTTON_RIGHT)
	_run(FRAME)
	assert_int(_colony.defence.parts).is_equal(parts - _colony.defence.blast_cost)
	assert_str(_view.hud().help_text()).is_equal("Blast is still charging")
	_run(2.1)
	_colony.defence.parts = 1
	_click(SKY, MOUSE_BUTTON_RIGHT)
	_run(FRAME)
	assert_str(_view.hud().help_text()).is_equal("Blast needs 3 parts, you have 1")
	assert_int(_colony.defence.parts).is_equal(1)


func test_auto_fire_by_key_and_by_button_stays_for_the_next_fight() -> void:
	await _start_fight()
	_run(2.1)
	_press(KEY_F)
	assert_bool(_colony.defence.auto_fire).is_true()
	_run(FRAME)
	assert_str(_view.hud().auto_button().text).is_equal("[F] Auto-fire: ON")
	# The click on the button does not fire the gun.
	await _frames(1)
	_click(_view.hud().auto_button().get_global_rect().get_center())
	assert_bool(_colony.defence.auto_fire).is_false()
	_run(0.5)
	assert_int(_shots()).is_equal(0)
	_press(KEY_F)
	_play_to_card()
	assert_int(_shots()).is_greater(0)
	assert_str(_view.card().shown_text()).contains("Auto-fire")
	_press(KEY_SPACE)
	await _start_fight()
	assert_bool(_colony.defence.auto_fire).is_true()


func test_help_is_there_in_the_first_fight_only() -> void:
	await _start_fight()
	_run(2.1)
	assert_str(_view.hud().help_text()).starts_with("Left click")
	# The other line is there exactly while a big rock is.
	var seen := {true: 0, false: 0}
	while not _colony.defence.is_over():
		_view._advance(FRAME)
		var big := _colony.defence.rocks.any(func(rock: FullMeteorDefence.Rock) -> bool: return rock.kind == FullMeteorDefence.BIG and rock.at.y > 0.0)
		assert_bool(_view.hud().big_help_text().contains("three hits")).is_equal(big and not _colony.defence.is_over())
		seen[big] += 1
	assert_int(seen[true]).is_greater(60)
	assert_int(seen[false]).is_greater(60)
	_play_to_card()
	_press(KEY_SPACE)
	await _start_fight()
	_run(2.1)
	assert_str(_view.hud().help_text()).is_empty()
	assert_str(_view.hud().big_help_text()).is_empty()


func test_the_first_tough_wave_says_so_once() -> void:
	for expected: bool in [true, false]:
		await _start_fight(9)
		_run(4.0)
		assert_bool(_view.hud().big_help_text().contains("four hits")).is_equal(expected)
		_play_to_card()
		_press(KEY_SPACE)


func test_an_empty_gun_explains_itself_the_first_time() -> void:
	await _start_fight()
	_run(2.1)
	_button(SKY, MOUSE_BUTTON_LEFT, true)
	_run(4.0)
	assert_str(_view.hud().help_text()).starts_with("Out of energy")
	assert_str(_view.hud()._energy_text.text).starts_with("EMPTY")
	_run(4.0)
	assert_str(_view.hud().help_text()).not_contains("Out of energy")


func test_the_card_says_what_became_of_the_capsule_and_the_parts() -> void:
	await _start_fight(9)
	_colony.defence.food_room = 20
	_run(2.1)
	_click(SKY, MOUSE_BUTTON_RIGHT)
	_play_to_card()
	var text := _view.card().shown_text()
	assert_str(text).contains("Supplies caught, food +3").contains("Parts (0 found, 3 for blasts) -3").contains("a second")
	assert_str(text).contains("Build more power")


# --- time -------------------------------------------------------------------------

func test_space_pauses_the_fight_and_resumes_it() -> void:
	await _start_fight()
	_run(2.5)
	_button(SKY, MOUSE_BUTTON_LEFT, true)
	_run(FRAME)
	# Act
	_press(KEY_SPACE)
	# Assert
	assert_bool(get_tree().paused).is_true()
	var elapsed := _colony.defence.elapsed
	_run(1.0)
	_click(SKY, MOUSE_BUTTON_RIGHT)
	assert_float(_colony.defence.elapsed).is_equal(elapsed)
	assert_bool(_view.hud()._pause.visible).is_true()
	_press(KEY_SPACE)
	assert_bool(get_tree().paused).is_false()
	_run(0.5)
	assert_float(_colony.defence.elapsed).is_greater(elapsed)
	# The trigger is not stuck, although the release came during the pause.
	assert_int(_shots()).is_equal(1)


func test_the_trigger_is_released_when_the_window_loses_the_focus() -> void:
	# Arrange
	await _start_fight()
	_run(2.5)
	_button(SKY, MOUSE_BUTTON_LEFT, true)
	_run(FRAME)
	# Act: the release will go to another window
	_view.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_run(1.0)
	# Assert
	assert_int(_shots()).is_equal(1)


func test_the_fight_runs_in_real_time_at_four_times_speed() -> void:
	_press(KEY_3)
	assert_float(Engine.time_scale).is_equal(4.0)
	await _start_fight()
	_view.set_process(false)
	_run(2.1)
	var elapsed := _colony.defence.elapsed
	# Godot hands over delta times the speed.
	_view._process(4.0 * FRAME)
	assert_float(_colony.defence.elapsed - elapsed).is_equal_approx(FRAME, 0.002)
	# The speed keys do nothing now, and the speed is still there afterwards.
	_press(KEY_1)
	assert_float(Engine.time_scale).is_equal(4.0)


# --- nothing gets through ------------------------------------------------------------

func test_clicks_and_keys_never_reach_the_station_behind() -> void:
	await _start_fight()
	_run(2.1)
	for button: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_click(Vector2(1660, 330), button)
	for key: Key in [KEY_Q, KEY_E, KEY_2]:
		_press(key)
	assert_that(_ops.focus_room).is_equal(&"")
	assert_bool(_ops.is_sealed(&"engine")).is_false()
	assert_float(_ops.overtime_left()).is_equal(0.0)
	assert_float(Engine.time_scale).is_equal(1.0)


func test_no_choice_opens_over_the_fight_and_it_comes_afterwards() -> void:
	var ops_panel: FullOpsPanel = _ops.get_child(0)
	await _start_fight()
	# Act
	_ops.offer.assign([&"tools", &"boots"])
	_ops.upgrade_offered.emit(_ops.offer)
	await _frames(2)
	# Assert
	assert_object(ops_panel._overlay).is_null()
	assert_bool(get_tree().paused).is_false()
	_play_to_card()
	assert_object(ops_panel._overlay).is_null()
	_press(KEY_SPACE)
	await _frames(2)
	assert_object(ops_panel._overlay).is_not_null()
	assert_bool(get_tree().paused).is_true()


func test_the_language_button_is_out_of_the_way_but_works_in_a_pause_and_on_the_card() -> void:
	await _start_fight()
	_run(2.1)
	await _frames(1)
	var button: Button = _ops.get_child(0)._language_button
	# It lies in the sky: a shot there is a shot.
	assert_bool(button.visible).is_false()
	_click(button.get_global_rect().get_center())
	_run(FRAME)
	assert_int(_shots()).is_equal(1)
	assert_str(Language.current()).is_equal(Language.SOURCE)
	_press(KEY_SPACE)
	await _frames(1)
	assert_bool(button.visible).is_true()
	# Act
	_click(button.get_global_rect().get_center())
	await _frames(1)
	# Assert
	assert_str(Language.current()).is_equal("zh_TW")
	assert_str(_view.hud()._left_text.text).starts_with("剩餘隕石：")
	assert_str(_view.hud().auto_button().text).starts_with("[F] 自動射擊")
	assert_int(_shots()).is_equal(1)
	assert_int(_view.state).is_equal(FullDefenceView.State.FIGHT)
	_press(KEY_SPACE)
	_play_to_card()
	assert_str(_view.card().shown_text()).contains("擊碎隕石")
	await _frames(1)
	_click(button.get_global_rect().get_center())
	await _frames(2)
	assert_str(_view.card().shown_text()).contains("Rocks destroyed")
	assert_int(_view.state).is_equal(FullDefenceView.State.CARD)
	_press(KEY_SPACE)
	assert_bool(button.visible).is_true()


func test_an_impatient_second_space_does_not_pause_the_station() -> void:
	await _start_fight()
	_play_to_card()
	_press(KEY_SPACE)
	_press(KEY_SPACE)
	assert_bool(get_tree().paused).is_false()
	_run(FullDefenceView.CLOSING_SECONDS + 0.1)
	# Now it is the pause key again.
	_press(KEY_SPACE)
	assert_bool(get_tree().paused).is_true()


# The button was down when the wave came, and goes up over the fight.
func test_the_pause_button_does_nothing_during_a_fight() -> void:
	var ops_panel: FullOpsPanel = _ops.get_child(0)
	await _start_fight()
	ops_panel._pause_button.pressed.emit()
	assert_bool(get_tree().paused).is_false()
	assert_bool(_ops.paused_by_player).is_false()


func test_two_texts_at_one_place_go_under_each_other() -> void:
	var effects := _view.stage().effects
	effects.clear()
	for i in 3:
		effects.say(Vector2(800, 400), "+1", Color.WHITE)
	effects.say(Vector2(1300, 400), "+1", Color.WHITE)
	assert_array(effects._texts.map(func(text: Dictionary) -> float: return text["at"].y)).is_equal([400.0, 434.0, 468.0, 400.0])


func test_no_english_is_left_in_a_chinese_fight() -> void:
	Language.use("zh_TW")
	await _start_fight()
	_run(1.0)
	_assert_no_english()
	_run(1.5)
	_assert_no_english()
	_play_to_card()
	_assert_no_english()


# --- the picture ------------------------------------------------------------------------

func test_the_shake_never_leaves_its_limit_and_ends_quickly() -> void:
	var effects := _view.stage().effects
	var furthest := 0.0
	for i in 60:
		effects.shake(1.0)
		effects.step(FRAME)
		furthest = maxf(furthest, effects.shake_offset().length())
	assert_float(furthest).is_between(3.0, FullDefenceEffects.REDUCED + 0.01)
	for i in 30:
		effects.step(FRAME)
	assert_vector(effects.shake_offset()).is_equal(Vector2.ZERO)


# --- helpers ----------------------------------------------------------------------------

# Through the clock of the colony, like a real wave.
func _start_fight(day: int = 3) -> void:
	_run(FullDefenceView.CLOSING_SECONDS + 0.1)
	for wave: Dictionary in _colony._waves:
		if wave["day"] == day:
			_colony._due_waves.append([_colony.elapsed(), wave])
	for i in 10:
		await get_tree().process_frame
		if _colony.defence != null:
			break
	assert_object(_colony.defence).is_not_null()


func _run(seconds: float) -> void:
	for i in roundi(seconds / FRAME):
		if _view.state != FullDefenceView.State.CLOSED:
			_view._advance(FRAME)


func _play_to_card() -> void:
	for i in 60 * 60:
		if _view.state == FullDefenceView.State.CARD:
			break
		_view._advance(FRAME)
	assert_int(_view.state).is_equal(FullDefenceView.State.CARD)
	_run(1.5)


func _shots() -> int:
	return _colony.defence.result()["shots"]


func _crises_ahead() -> int:
	var director: Node = _main.get_node("CrisisDirector")
	return director.active_crises.size() + director._pending.size()


func _assert_no_english() -> void:
	var pattern := RegEx.create_from_string("[A-Za-z]{2,}")
	for kind: String in ["Label", "Button"]:
		for control: Control in _view.find_children("*", kind, true, false):
			if control.is_visible_in_tree():
				var text: String = control.atr(control.get("text"))
				assert_object(pattern.search(text)).override_failure_message("English on the screen: " + text).is_null()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _move(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	get_tree().root.push_input(event, true)


func _button(at: Vector2, button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = button
	event.pressed = down
	get_tree().root.push_input(event, true)


func _click(at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	_button(at, button, true)
	_button(at, button, false)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	get_tree().root.push_input(event, true)
