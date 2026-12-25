# Prototype for issue #52: player orders, priority room, room effects, upgrades.
# Driven with explicit deltas and the shipped data file, without any randomness
# that is not seeded.
extends GdUnitTestSuite

const COLONISTS_SCRIPT := preload("res://src/full_mode/core/colonists.gd")
const BOARD_SCRIPT := preload("res://src/full_mode/core/task_board.gd")
const DIRECTOR_SCRIPT := preload("res://src/full_mode/core/crisis_director.gd")

var _ops: FullStationOps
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
	_ops = auto_free(FullStationOps.new())
	_ops.auto_tick = false
	_ops.rng.seed = 1
	_ops.colonists = _colonists
	_ops.crisis_director = _director
	_ops.task_board = _board
	add_child(_ops)
	_board.colonists = _colonists
	_board.ops = _ops


func _break_room(id: int, room_id: StringName, kind: StringName = FullCrisisKind.BREACH) -> void:
	_director.active_crises[id] = FullCrisis.new(id, kind, room_id, 1, 0.0)
	Events.crisis_started.emit(id, kind, room_id)


func _room_of(index: int) -> StringName:
	return _board.task_of(index).room_id


func test_priority_room_beats_the_kind_order() -> void:
	# Arrange
	_break_room(1, &"lab", FullCrisisKind.BREACH)
	_break_room(2, &"garden", FullCrisisKind.MALFUNCTION)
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
	_break_room(1, &"lab", FullCrisisKind.BREACH)
	_break_room(2, &"garden", FullCrisisKind.BREACH)
	_break_room(3, &"engine", FullCrisisKind.MALFUNCTION)
	_ops.by_specialty = true

	# Act
	_board.tick(0.0)

	# Assert
	assert_that(_board.task_of(1).kind).is_equal(FullCrisisKind.MALFUNCTION)


func test_specialist_repairs_own_kind_faster() -> void:
	assert_float(_ops.repair_speed(0, FullCrisisKind.BREACH)).is_greater(_ops.repair_speed(0, FullCrisisKind.MALFUNCTION))
	assert_float(_ops.repair_speed(1, FullCrisisKind.MALFUNCTION)).is_greater(_ops.repair_speed(1, FullCrisisKind.BREACH))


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


func test_order_needs_its_cooldown_before_it_works_again() -> void:
	assert_bool(_ops.order_overtime()).is_true()
	assert_bool(_ops.order_overtime()).is_false()
	_ops.tick(_ops.config["orders"]["overtime"]["cooldown"] + 0.1)
	assert_bool(_ops.order_overtime()).is_true()


func test_orders_do_not_recharge_while_storage_is_down() -> void:
	# Arrange
	_ops.order_overtime()
	var before := _ops.cooldown_left(FullStationOps.OVERTIME)
	_break_room(1, &"storage")

	# Act
	_ops.tick(10.0)

	# Assert
	assert_float(_ops.cooldown_left(FullStationOps.OVERTIME)).is_equal(before)


func test_overtime_repairs_faster_and_tires_faster() -> void:
	# Arrange
	_ops.tick(0.1)
	var speed := _ops.repair_speed(2, FullCrisisKind.BREACH)
	var rise: float = _colonists.colonists[2].rise_scale

	# Act
	_ops.order_overtime()
	_ops.tick(0.1)

	# Assert
	assert_float(_ops.repair_speed(2, FullCrisisKind.BREACH)).is_greater(speed)
	assert_float(_colonists.colonists[2].rise_scale).is_greater(rise)


func test_break_sends_only_tired_colonists_to_rest() -> void:
	# Arrange
	_colonists.colonists[0].fatigue = 60.0

	# Act
	assert_bool(_ops.order_break()).is_true()

	# Assert
	assert_that(_colonists.colonists[0].state).is_equal(FullColonist.State.RESTING)
	assert_that(_colonists.colonists[1].state).is_equal(FullColonist.State.IDLE)


func test_break_is_refused_when_nobody_is_tired_or_the_dorm_is_down() -> void:
	assert_bool(_ops.order_break()).is_false()
	_colonists.colonists[0].fatigue = 60.0
	_break_room(1, &"dorm")
	assert_bool(_ops.order_break()).is_false()


func test_colonist_on_a_break_gives_up_when_the_dorm_breaks_on_the_way() -> void:
	# Arrange
	var ava: FullColonist = _colonists.colonists[0]
	ava.fatigue = 60.0
	_ops.order_break()
	_break_room(1, &"dorm")

	# Act
	for i in 200:
		_colonists.tick(0.1)

	# Assert: free to repair the dorm, not collapsed in front of it
	assert_that(ava.state).is_equal(FullColonist.State.IDLE)
	assert_bool(ava.is_collapsed()).is_false()


func test_broken_engine_slows_walking_until_fixed() -> void:
	_break_room(1, &"engine")
	_ops.tick(0.1)
	assert_float(_colonists.colonists[0].move_scale).is_less(1.0)
	_director.active_crises.clear()
	_ops.tick(0.1)
	assert_float(_colonists.colonists[0].move_scale).is_equal(1.0)


func test_forecast_shows_the_next_crisis_only_while_the_bridge_works() -> void:
	# Arrange
	_director._pending = [[5.0, FullCrisis.new(9, FullCrisisKind.BREACH, &"lab", 1, 5.0)]]

	# Assert
	assert_that(_ops.forecast()["room_id"]).is_equal(&"lab")
	_break_room(1, &"bridge")
	assert_dict(_ops.forecast()).is_empty()


func test_forecast_hides_a_crisis_that_is_far_away() -> void:
	_director._pending = [[500.0, FullCrisis.new(9, FullCrisisKind.BREACH, &"lab", 1, 500.0)]]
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


# No colony, no waves, no gun: the drops stay what they were before the meteor fights.
func test_gun_upgrades_are_not_offered_without_a_colony() -> void:
	for i in 30:
		_ops._on_day_ended(int(_ops.config["upgrade_every_days"]))
		assert_array(_ops.offer).has_size(int(_ops.config["upgrade_choices"])).not_contains([&"twin", &"charger"])


func test_a_card_may_have_a_second_effect() -> void:
	# Act
	_ops.upgrades[&"shutters"] = 2
	# Assert: longer seals, and less damage everywhere
	var also: Dictionary = _ops.config["upgrades"]["shutters"]["also"]
	assert_str(also["stat"]).is_equal("damage")
	assert_float(_ops.damage_scale(&"bridge")).is_equal_approx(1.0 + 2.0 * also["per_level"], 0.001)


func test_plating_lowers_damage() -> void:
	_ops.upgrades[&"plating"] = 2
	assert_float(_ops.damage_scale(&"lab")).is_less(1.0)
	assert_float(_ops.damage_scale(&"lab")).is_greater(0.0)


func test_any_win_scores_higher_than_any_loss() -> void:
	assert_int(FullStationOps.score(true, 30, 30, 0.0)).is_greater(FullStationOps.score(false, 29, 30, 1.0))
	assert_int(FullStationOps.score(true, 30, 30, 1.0)).is_equal(100)
	assert_int(FullStationOps.score(false, 0, 30, 1.0)).is_equal(0)


func test_grade_letters_follow_the_table() -> void:
	assert_str(_ops.grade(100)).is_equal("S")
	assert_str(_ops.grade(60)).is_equal("A")
	assert_str(_ops.grade(0)).is_equal("D")


func test_every_room_effect_names_a_real_room() -> void:
	var map := FullStationMap.new()
	map.setup(FullStationMap.load_data())
	for room_id: String in _ops.config["room_effects"]:
		assert_bool(map.has_room(StringName(room_id))).is_true()
