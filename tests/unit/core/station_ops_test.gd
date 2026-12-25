# Story 011 (production/epics/orbit-shift/story-011-simple-mode.md): player
# orders, priority room, room effects, specialties, upgrades and their texts.
# Driven with explicit deltas and the shipped data file, without any randomness
# that is not seeded.
extends GdUnitTestSuite

const COLONISTS_SCRIPT := preload("res://src/core/colonists.gd")
const BOARD_SCRIPT := preload("res://src/core/task_board.gd")
const DIRECTOR_SCRIPT := preload("res://src/core/crisis_director.gd")

var _ops: StationOps
var _colonists: Node
var _board: Node
var _director: Node


func before_test() -> void:
	_colonists = auto_free(COLONISTS_SCRIPT.new())
	_colonists.auto_tick = false
	add_child(_colonists)
	_board = auto_free(BOARD_SCRIPT.new())
	_board.auto_tick = false
	add_child(_board)
	_director = auto_free(DIRECTOR_SCRIPT.new())
	_director.auto_tick = false
	_director.run_seed = 1
	add_child(_director)
	_ops = auto_free(StationOps.new())
	_ops.auto_tick = false
	_ops.rng.seed = 1
	_ops.colonists = _colonists
	_ops.crisis_director = _director
	_ops.task_board = _board
	add_child(_ops)
	_board.colonists = _colonists
	_board.ops = _ops


func _break_room(id: int, room_id: StringName, kind: StringName = CrisisKind.BREACH) -> void:
	_director.active_crises[id] = Crisis.new(id, kind, room_id, 1, 0.0)
	Events.crisis_started.emit(id, kind, room_id)


func _resolve(id: int) -> void:
	_director.active_crises.erase(id)
	Events.crisis_resolved.emit(id)


# Steps like the running game: colonists, board, station.
func _run(seconds: float) -> void:
	for i in roundi(seconds / 0.1):
		_colonists.tick(0.1)
		_board.tick(0.1)
		_ops.tick(0.1)


func _room_of(index: int) -> StringName:
	return _board.task_of(index).room_id


func test_priority_room_beats_the_kind_order() -> void:
	# Arrange
	_break_room(1, &"lab", CrisisKind.BREACH)
	_break_room(2, &"garden", CrisisKind.MALFUNCTION)
	_ops.toggle_focus(&"garden")

	# Act
	_board.tick(0.0)

	# Assert
	assert_that(_room_of(0)).is_equal(&"garden")


func test_toggling_the_priority_room_twice_clears_it() -> void:
	_ops.toggle_focus(&"lab")
	_ops.toggle_focus(&"lab")
	assert_that(_ops.focus_room).is_equal(&"")


func test_by_specialty_sends_the_systems_tech_to_the_fault_first() -> void:
	# Arrange
	_break_room(1, &"lab", CrisisKind.BREACH)
	_break_room(2, &"garden", CrisisKind.BREACH)
	_break_room(3, &"engine", CrisisKind.MALFUNCTION)
	_ops.by_specialty = true

	# Act
	_board.tick(0.0)

	# Assert
	assert_that(_board.task_of(1).kind).is_equal(CrisisKind.MALFUNCTION)


func test_by_specialty_picks_the_specialist_for_a_single_task_and_without_it_the_first_in_line() -> void:
	# Arrange: everyone is free in the bridge
	_break_room(1, &"lab", CrisisKind.MALFUNCTION)
	# Act / Assert: off, the first colonist takes it
	_board.tick(0.0)
	assert_int(_board.tasks[0].claimed_by).is_equal(0)

	# Arrange: the same with the toggle on
	_resolve(1)
	_ops.by_specialty = true
	_break_room(2, &"lab", CrisisKind.MALFUNCTION)
	# Act / Assert: Ben, who is good at faults
	_board.tick(0.0)
	assert_int(_board.tasks[0].claimed_by).is_equal(1)
	assert_that(_colonists.colonists[0].state).is_equal(Colonist.State.IDLE)


func test_by_specialty_somebody_else_repairs_when_the_specialist_is_not_free() -> void:
	# Arrange
	_ops.by_specialty = true
	_colonists.colonists[1].fatigue = _colonists.colonists[1].fatigue_max
	_break_room(1, &"lab", CrisisKind.MALFUNCTION)
	# Act
	_board.tick(0.0)
	# Assert
	assert_int(_board.tasks[0].claimed_by).is_equal(0)


func test_by_specialty_a_lone_specialist_still_serves_the_priority_room_first() -> void:
	# Arrange: only Ben is free; his own kind of task is not in the priority room
	for index in [0, 2]:
		_colonists.colonists[index].fatigue = _colonists.colonists[index].fatigue_max
	_ops.by_specialty = true
	_ops.toggle_focus(&"garden")
	_break_room(1, &"lab", CrisisKind.MALFUNCTION)
	_break_room(2, &"garden", CrisisKind.BREACH)
	# Act
	_board.tick(0.0)
	# Assert
	assert_that(_room_of(1)).is_equal(&"garden")


# --- waiting in the priority room ---

func test_free_colonists_wait_in_the_priority_room_and_leave_it_for_a_task() -> void:
	# Arrange
	_ops.toggle_focus(&"garden")
	# Act
	_run(10.0)
	# Assert: all of them, without being at work
	for colonist: Colonist in _colonists.colonists:
		assert_that(colonist.mover.room_id).is_equal(&"garden")
		assert_that(colonist.state).is_equal(Colonist.State.IDLE)
	# Act: trouble elsewhere
	_break_room(1, &"lab")
	_board.tick(0.0)
	# Assert
	assert_that(_room_of(0)).is_equal(&"lab")


func test_waiting_in_the_priority_room_starts_the_repair_sooner() -> void:
	# Arrange
	_ops.toggle_focus(&"garden")
	_run(10.0)
	_break_room(1, &"garden")
	# Act
	_run(1.0)
	# Assert: from the bridge they would still be walking
	assert_float(_board.tasks[0].progress).is_greater(0.0)


func test_nobody_waits_in_a_sealed_priority_room() -> void:
	# Arrange: on the last hop to the lab
	_ops.toggle_focus(&"lab")
	_run(0.5)
	assert_that(_colonists.colonists[0].mover.next_room()).is_equal(&"lab")
	# Act
	_ops.order_seal(&"lab")
	_run(5.0)
	# Assert
	for colonist: Colonist in _colonists.colonists:
		assert_that(colonist.mover.room_id).is_equal(&"bridge")
		assert_bool(colonist.mover.is_moving()).is_false()


func test_colonists_do_not_move_without_a_priority_room() -> void:
	_run(5.0)
	for colonist: Colonist in _colonists.colonists:
		assert_that(colonist.mover.room_id).is_equal(&"bridge")


func test_specialist_repairs_own_kind_faster() -> void:
	assert_float(_ops.repair_speed(0, CrisisKind.BREACH)).is_greater(_ops.repair_speed(0, CrisisKind.MALFUNCTION))
	assert_float(_ops.repair_speed(1, CrisisKind.MALFUNCTION)).is_greater(_ops.repair_speed(1, CrisisKind.BREACH))


func test_sealed_room_takes_no_damage_and_no_new_worker_until_it_opens() -> void:
	# Arrange
	_break_room(1, &"lab")

	# Act
	assert_bool(_ops.order_seal(&"lab")).is_true()
	_board.tick(0.0)

	# Assert
	assert_float(_ops.damage_scale(&"lab")).is_equal(0.0)
	assert_float(_ops.damage_scale(&"garden")).is_equal(1.0)
	assert_object(_board.task_of(0)).is_null()

	# Act: the seal runs out
	_ops.tick(_ops.config["orders"]["seal"]["duration"] + 0.1)
	_board.tick(0.0)

	# Assert
	assert_float(_ops.damage_scale(&"lab")).is_equal(1.0)
	assert_object(_board.task_of(0)).is_not_null()


func test_seal_shuts_out_a_colonist_who_is_still_on_the_way() -> void:
	# Arrange: Ava is on her last hop to the lab
	_break_room(1, &"lab")
	_run(0.5)
	var ava: Colonist = _colonists.colonists[0]
	assert_int(_board.tasks[0].claimed_by).is_equal(0)
	assert_that(ava.mover.next_room()).is_equal(&"lab")

	# Act
	_ops.order_seal(&"lab")
	_run(10.0)

	# Assert: the seal still holds, nobody is inside and the task waits
	assert_bool(_ops.is_sealed(&"lab")).is_true()
	assert_bool(_board.tasks[0].is_claimed()).is_false()
	assert_that(ava.mover.room_id).is_equal(&"bridge")
	assert_that(ava.state).is_equal(Colonist.State.IDLE)

	# Act: the seal runs out
	_run(_ops.seal_left(&"lab") + 10.0)

	# Assert
	assert_array(_board.tasks).is_empty()


func test_seal_lets_a_colonist_who_is_inside_finish() -> void:
	# Arrange
	_break_room(1, &"lab")
	_run(2.0)
	assert_that(_colonists.colonists[0].mover.room_id).is_equal(&"lab")
	# Act
	_ops.order_seal(&"lab")
	_run(6.0)
	# Assert
	assert_bool(_ops.is_sealed(&"lab")).is_true()
	assert_array(_board.tasks).is_empty()
	assert_int(_ops.repairs[0]).is_equal(1)


func test_colonist_waiting_in_a_sealed_room_repairs_what_breaks_there() -> void:
	# Arrange: everybody waits in the lab, then it is sealed in advance
	_ops.toggle_focus(&"lab")
	_run(5.0)
	assert_that(_colonists.colonists[0].mover.room_id).is_equal(&"lab")
	_ops.order_seal(&"lab")
	# Act: two crises, so the same people also take a second task inside
	_break_room(1, &"lab")
	_break_room(2, &"lab", CrisisKind.MALFUNCTION)
	_run(12.0)
	# Assert
	assert_bool(_ops.is_sealed(&"lab")).is_true()
	assert_array(_board.tasks).is_empty()


func test_order_needs_its_cooldown_before_it_works_again() -> void:
	assert_bool(_ops.order_overtime()).is_true()
	assert_bool(_ops.order_overtime()).is_false()
	_ops.tick(_ops.config["orders"]["overtime"]["cooldown"] + 0.1)
	assert_bool(_ops.order_overtime()).is_true()


func test_orders_do_not_recharge_while_storage_is_down() -> void:
	# Arrange
	_ops.order_overtime()
	var before := _ops.cooldown_left(StationOps.OVERTIME)
	_break_room(1, &"storage")

	# Act
	_ops.tick(10.0)

	# Assert
	assert_float(_ops.cooldown_left(StationOps.OVERTIME)).is_equal(before)


func test_overtime_repairs_faster_and_tires_faster() -> void:
	# Arrange
	_ops.tick(0.1)
	var speed := _ops.repair_speed(2, CrisisKind.BREACH)
	var rise: float = _colonists.colonists[2].rise_scale

	# Act
	_ops.order_overtime()
	_ops.tick(0.1)

	# Assert
	assert_float(_ops.repair_speed(2, CrisisKind.BREACH)).is_greater(speed)
	assert_float(_colonists.colonists[2].rise_scale).is_greater(rise)


func test_break_sends_only_tired_colonists_to_rest() -> void:
	# Arrange
	_colonists.colonists[0].fatigue = 60.0

	# Act
	assert_bool(_ops.order_break()).is_true()

	# Assert
	assert_that(_colonists.colonists[0].state).is_equal(Colonist.State.RESTING)
	assert_that(_colonists.colonists[1].state).is_equal(Colonist.State.IDLE)


func test_break_is_refused_when_nobody_is_tired_or_the_dorm_is_down() -> void:
	assert_bool(_ops.order_break()).is_false()
	_colonists.colonists[0].fatigue = 60.0
	_break_room(1, &"dorm")
	assert_bool(_ops.order_break()).is_false()


func test_colonist_on_a_break_gives_up_when_the_dorm_breaks_on_the_way() -> void:
	# Arrange
	var ava: Colonist = _colonists.colonists[0]
	ava.fatigue = 60.0
	_ops.order_break()
	_break_room(1, &"dorm")

	# Act
	for i in 200:
		_colonists.tick(0.1)

	# Assert: free to repair the dorm, not collapsed in front of it
	assert_that(ava.state).is_equal(Colonist.State.IDLE)
	assert_bool(ava.is_collapsed()).is_false()


func test_broken_engine_slows_walking_until_fixed() -> void:
	_break_room(1, &"engine")
	_ops.tick(0.1)
	assert_float(_colonists.colonists[0].move_scale).is_less(1.0)
	_director.active_crises.clear()
	_ops.tick(0.1)
	assert_float(_colonists.colonists[0].move_scale).is_equal(1.0)


func test_break_sleeps_deeper_than_a_forced_rest() -> void:
	# Arrange: Ava takes a break, Ben is exhausted; both are in the dorm already
	var order: Dictionary = _ops.config["orders"]["break"]
	var ava: Colonist = _colonists.colonists[0]
	var ben: Colonist = _colonists.colonists[1]
	ava.fatigue = 60.0
	ava.mover.room_id = &"dorm"
	ben.fatigue = ben.fatigue_max
	ben.mover.room_id = &"dorm"
	ben.assign_work(&"lab")
	ben.clear_work()

	# Act
	_ops.order_break()
	for i in 200:
		_colonists.tick(0.1)

	# Assert: a break that ended at the normal threshold would be worth almost nothing
	assert_float(ava.fatigue).is_less(float(order["rest_to"]))
	assert_float(ben.fatigue).is_greater(float(order["rest_to"]))
	assert_float(ben.fatigue).is_less(ben.rest_threshold)


func test_broken_lab_and_garden_slow_repairs_and_tire_everyone() -> void:
	_break_room(1, &"lab")
	_break_room(2, &"garden")
	_ops.tick(0.1)
	assert_float(_ops.repair_speed(2, CrisisKind.BREACH)).is_less(1.0)
	assert_float(_colonists.colonists[0].rise_scale).is_greater(1.0)


func test_forecast_shows_the_next_crisis_only_while_the_bridge_works() -> void:
	# Arrange
	_director._pending = [[5.0, Crisis.new(9, CrisisKind.BREACH, &"lab", 1, 5.0)]]

	# Assert
	assert_that(_ops.forecast()["room_id"]).is_equal(&"lab")
	_break_room(1, &"bridge")
	assert_dict(_ops.forecast()).is_empty()


func test_forecast_hides_a_crisis_that_is_far_away() -> void:
	_director._pending = [[500.0, Crisis.new(9, CrisisKind.BREACH, &"lab", 1, 500.0)]]
	assert_dict(_ops.forecast()).is_empty()


func test_upgrade_is_offered_every_few_days_and_applies_once_chosen() -> void:
	# Arrange
	var every := int(_ops.config["upgrade_every_days"])

	# Act
	_ops._on_day_ended(every - 1)
	assert_array(_ops.offer).is_empty()
	_ops._on_day_ended(every)

	# Assert
	assert_array(_ops.offer).has_size(int(_ops.config["upgrade_choices"]))
	var id := _ops.offer[0]
	assert_bool(_ops.choose_upgrade(id)).is_true()
	assert_int(_ops.upgrades[id]).is_equal(1)
	assert_bool(_ops.choose_upgrade(id)).is_false()


func test_maxed_upgrades_are_not_offered() -> void:
	for id: String in _ops.config["upgrades"]:
		_ops.upgrades[StringName(id)] = int(_ops.config["upgrades"][id]["max_level"])
	_ops._on_day_ended(int(_ops.config["upgrade_every_days"]))
	assert_array(_ops.offer).is_empty()


func test_plating_lowers_damage() -> void:
	_ops.upgrades[&"plating"] = 2
	assert_float(_ops.damage_scale(&"lab")).is_less(1.0)
	assert_float(_ops.damage_scale(&"lab")).is_greater(0.0)


# --- texts follow the numbers ---

# The signed percentage in [param text], as a share: "Repairs +25%" -> 0.25.
func _percent_in(text: String) -> float:
	var regex := RegEx.create_from_string("([+-]\\d+)%")
	var found := regex.search_all(text)
	assert_int(found.size()).override_failure_message("no single percentage in '%s'" % text).is_equal(1)
	return int(found[0].get_string(1)) / 100.0


func test_every_upgrade_text_says_what_one_level_changes() -> void:
	for id: String in _ops.config["upgrades"]:
		# Arrange
		var stat: String = _ops.config["upgrades"][id]["stat"]
		_ops.upgrades.clear()
		var before := _ops._stat(stat)
		# Act
		_ops.upgrades[StringName(id)] = 1
		# Assert
		assert_float(_percent_in(_ops.upgrade_text(StringName(id)))).override_failure_message(
			"%s says '%s'" % [id, _ops.upgrade_text(StringName(id))]
		).is_equal_approx(_ops._stat(stat) / before - 1.0, 0.0051)


func test_every_room_says_what_is_lost_and_the_percentage_is_right() -> void:
	var map := StationMap.new()
	map.setup(StationMap.load_data())
	var id := 0
	for room_id in map.room_ids:
		# Arrange
		id += 1
		var stat: String = _ops.config["room_effects"][String(room_id)]["stat"]
		_director.active_crises.clear()
		var before := _ops._stat(stat)
		# Act
		_director.active_crises[id] = Crisis.new(id, CrisisKind.BREACH, room_id, 1, 0.0)
		# Assert
		var text := _ops.effect_text(room_id)
		assert_str(text).is_not_empty()
		if text.contains("%"):
			assert_float(_percent_in(text)).is_equal_approx(_ops._stat(stat) / before - 1.0, 0.0051)


func test_no_text_keeps_an_unfilled_placeholder() -> void:
	var texts: Array[String] = []
	for id: String in _ops.config["upgrades"]:
		texts.append(_ops.upgrade_text(StringName(id)))
	for order in StationOps.ORDERS:
		texts.append(_ops.order_text(order))
	for i in _colonists.colonists.size():
		texts.append(_ops.perk_text(i))
	for text in texts:
		assert_str(text).is_not_empty()
		assert_str(text).not_contains("{")


func test_shutters_make_the_seal_and_its_text_longer() -> void:
	# Arrange
	var seconds: float = _ops.config["orders"]["seal"]["duration"]
	assert_str(_ops.order_text(StationOps.SEAL)).contains("%d s" % roundi(seconds))
	# Act
	_ops.upgrades[&"shutters"] = 1
	_ops.order_seal(&"lab")
	# Assert
	assert_float(_ops.seal_left(&"lab")).is_greater(seconds)
	assert_str(_ops.order_text(StationOps.SEAL)).contains("%d s" % roundi(_ops.seal_left(&"lab")))


# --- indirect control ---

func test_no_order_names_a_colonist() -> void:
	for method: Dictionary in (_ops.get_script() as Script).get_script_method_list():
		if not String(method["name"]).begins_with("order_") and method["name"] != "toggle_focus":
			continue
		for arg: Dictionary in method["args"]:
			assert_str(arg["name"]).is_not_equal("index")
			assert_str(arg["name"]).not_contains("colonist")


# --- data file ---

func test_shipped_config_is_valid() -> void:
	assert_str(StationOps.validate(_ops.config)).is_empty()


func test_validate_names_what_is_wrong() -> void:
	var broken: Dictionary = _ops.config.duplicate(true)
	broken["orders"]["seal"].erase("cooldown")
	assert_str(StationOps.validate(broken)).contains("cooldown")
	broken = _ops.config.duplicate(true)
	broken["upgrades"]["tools"]["stat"] = "luck"
	assert_str(StationOps.validate(broken)).contains("tools")
	assert_str(StationOps.validate(null)).is_not_empty()


func test_broken_file_reports_an_error_and_leaves_the_game_playable() -> void:
	# Act: a JSON file that is not a config, so load_config returns {}
	await assert_error(func() -> void: StationOps.load_config("res://assets/data/game_config.json")) \
		.is_push_error("StationOps: res://assets/data/game_config.json: 'forecast_seconds' must be a number greater than 0")
	_ops.config = {}
	_break_room(1, &"lab")
	_ops.tick(1.0)
	_board.tick(0.0)
	# Assert: neutral multipliers, no orders, work goes on
	assert_float(_ops.repair_speed(0, CrisisKind.BREACH)).is_equal(1.0)
	assert_float(_ops.damage_scale(&"lab")).is_equal(1.0)
	assert_bool(_ops.order_overtime()).is_false()
	assert_dict(_ops.forecast()).is_empty()
	assert_object(_board.task_of(0)).is_not_null()


func test_any_win_scores_higher_than_any_loss() -> void:
	assert_int(StationOps.score(true, 30, 30, 0.0)).is_greater(StationOps.score(false, 29, 30, 1.0))
	assert_int(StationOps.score(true, 30, 30, 1.0)).is_equal(100)
	assert_int(StationOps.score(false, 0, 30, 1.0)).is_equal(0)


func test_grade_letters_follow_the_table() -> void:
	assert_str(_ops.grade(100)).is_equal("S")
	assert_str(_ops.grade(60)).is_equal("A")
	assert_str(_ops.grade(0)).is_equal("D")


func test_every_room_effect_names_a_real_room() -> void:
	var map := StationMap.new()
	map.setup(StationMap.load_data())
	for room_id: String in _ops.config["room_effects"]:
		assert_bool(map.has_room(StringName(room_id))).is_true()
