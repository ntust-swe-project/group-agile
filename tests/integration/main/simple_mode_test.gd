# Story 011: the whole main scene played step by step without its panel. Where the
# orders of StationOps meet the auto-repair modules of story 005, and what the
# player can decide on each of the first three days.
extends GdUnitTestSuite

const STEP := 0.1
const SEEDS: Array[int] = [1, 2, 3]
# Main's children in tree order, so the steps run in the order of real frames.
const TICKED: Array[String] = ["Colonists", "TaskBoard", "CrisisDirector", "AutoRepair", "StationOps"]

var _main: Node
var _ops: StationOps
var _modules: Node
var _director: Node
var _board: Node
var _cycle: DayCycle


func _start(run_seed: int) -> void:
	_main = auto_free((load("res://src/main.tscn") as PackedScene).instantiate())
	_ops = _main.get_node("StationOps")
	_modules = _main.get_node("AutoRepair")
	_director = _main.get_node("CrisisDirector")
	_board = _main.get_node("TaskBoard")
	_cycle = _main.get_node("DayCycle")
	_director.run_seed = run_seed
	_ops.rng.seed = run_seed
	for path in TICKED:
		_main.get_node(path).auto_tick = false
	add_child(_main)
	_cycle.set_process(false)
	await get_tree().process_frame


# Leaves the tree at once, so its systems no longer hear the signals of the next run.
func _stop() -> void:
	_main.free()


func after_test() -> void:
	if is_instance_valid(_main) and _main.is_inside_tree():
		_main.get_parent().remove_child(_main)


func _step() -> void:
	_cycle.advance(STEP)
	for path in TICKED:
		_main.get_node(path).tick(STEP)


# Steps until [param done] is true; false when that takes over [param seconds].
func _step_until(done: Callable, seconds: float = 60.0) -> bool:
	for i in int(seconds / STEP):
		if done.call():
			return true
		_step()
	return done.call()


func _build(room_id: StringName) -> void:
	_modules.build_points.add(_modules.module_cost)
	assert_bool(_modules.build(room_id)).is_true()


# A crisis outside the daily schedule, fired the way CrisisDirector fires its own.
func _break_room(id: int, room_id: StringName, kind: StringName = CrisisKind.MALFUNCTION) -> void:
	_director._fire(Crisis.new(id, kind, room_id, 1, 0.0), _director._clock)


func _exhaust_everyone() -> void:
	for colonist: Colonist in _main.get_node("Colonists").colonists:
		colonist.fatigue = colonist.fatigue_max


# --- modules and orders ---

func test_module_repair_restores_what_the_room_does() -> void:
	# Arrange: nobody is free to help
	await _start(1)
	_director._pending.clear()
	_build(&"engine")
	_exhaust_everyone()
	_break_room(1, &"engine")
	_ops.tick(STEP)
	var ava: Colonist = _main.get_node("Colonists").colonists[0]
	assert_float(ava.move_scale).is_less(1.0)

	# Act
	var repaired := _step_until(func() -> bool: return not _ops.is_down(&"engine"), _modules.repair_seconds + 1.0)
	_ops.tick(STEP)

	# Assert
	assert_bool(repaired).is_true()
	assert_float(ava.move_scale).is_equal(1.0)
	assert_int(_ops.module_repairs).is_equal(1)
	assert_dict(_ops.repairs).is_empty()


func test_module_in_a_sealed_room_goes_on_repairing_without_damage() -> void:
	# Arrange
	await _start(1)
	_director._pending.clear()
	_build(&"lab")
	_break_room(1, &"lab")
	assert_bool(_ops.order_seal(&"lab")).is_true()
	var before: float = _main.get_node("StationIntegrity").current

	# Act
	var repaired := _step_until(func() -> bool: return not _ops.is_down(&"lab"), _modules.repair_seconds + 1.0)

	# Assert: no colonist went in, nothing was lost, and the seal still runs
	assert_bool(repaired).is_true()
	assert_int(_ops.module_repairs).is_equal(1)
	assert_float(_main.get_node("StationIntegrity").current).is_equal(before)
	assert_bool(_ops.is_sealed(&"lab")).is_true()


func test_sealed_breach_in_a_module_room_waits_until_the_seal_opens() -> void:
	# Arrange
	await _start(1)
	_director._pending.clear()
	_build(&"lab")
	_break_room(1, &"lab", CrisisKind.BREACH)
	_ops.order_seal(&"lab")

	# Act / Assert: a module does not repair breaches, and nobody may enter
	_step_until(func() -> bool: return not _ops.is_sealed(&"lab"))
	assert_bool(_ops.is_down(&"lab")).is_true()
	assert_int(_board.tasks.size()).is_equal(1)
	# Act / Assert: then a colonist does it
	assert_bool(_step_until(func() -> bool: return not _ops.is_down(&"lab"))).is_true()


func test_priority_room_with_a_module_still_draws_a_colonist_and_frees_it_when_the_module_is_first() -> void:
	# Arrange: from the bridge the garden is further away than the breach in the lab
	await _start(1)
	_director._pending.clear()
	_build(&"garden")
	_ops.toggle_focus(&"garden")
	_break_room(1, &"lab", CrisisKind.BREACH)
	_break_room(2, &"garden")
	_board.tick(0.0)
	assert_that(_board.task_of(0).room_id).is_equal(&"garden")

	# Act: the module finishes at once
	_modules.tick(_modules.repair_seconds)
	assert_object(_board.task_of(0)).is_null()

	# Assert: exactly one repair, the room stays the priority room, Ava is free again
	assert_bool(_ops.is_down(&"garden")).is_false()
	assert_int(_ops.module_repairs).is_equal(1)
	assert_that(_ops.focus_room).is_equal(&"garden")
	assert_int(_main.get_node("Colonists").colonists[0].state).is_equal(Colonist.State.IDLE)


# --- days 1 to 3 ---

# Integrity at the end of day [param day] when the player does [param decide] every step.
func _integrity_after_day(day: int, run_seed: int, decide: Callable) -> float:
	await _start(run_seed)
	while _cycle.current_day <= day:
		_step()
		decide.call()
	var left: float = _main.get_node("StationIntegrity").current
	_stop()
	return left


func _do_nothing() -> void:
	pass


# Seals a room as soon as somebody is at work in it.
func _seal_around_the_repair() -> void:
	for task: WorkTask in _board.tasks:
		if task.in_place:
			_ops.order_seal(task.room_id)


# The priority room is where the forecast sees the next crisis.
func _follow_the_forecast() -> void:
	if not _ops.forecast().is_empty():
		_ops.focus_room = _ops.forecast()["room_id"]


func _work_by_specialty() -> void:
	_ops.by_specialty = true


func test_day_one_decisions_are_ready_when_the_first_crisis_hits_and_change_the_outcome() -> void:
	for run_seed in SEEDS:
		# Arrange
		await _start(run_seed)
		assert_bool(_step_until(func() -> bool: return not _director.active_crises.is_empty())).is_true()
		# Assert: still day 1, and every choice of that day is open
		assert_int(_cycle.current_day).is_equal(1)
		assert_bool(_ops.can_order(StationOps.OVERTIME)).is_true()
		assert_bool(_ops.can_order(StationOps.SEAL)).is_true()
		_stop()
		# Assert: each of these decisions saves hull on its own
		var idle: float = await _integrity_after_day(1, run_seed, _do_nothing)
		for decide: Callable in [_seal_around_the_repair, _follow_the_forecast]:
			assert_float(await _integrity_after_day(1, run_seed, decide)).override_failure_message(
				"seed %d: %s changes nothing" % [run_seed, decide.get_method()]).is_greater(idle)


func test_work_by_specialty_changes_who_repairs_and_the_outcome_of_the_first_three_days() -> void:
	# Better or worse: a specialist repairs faster, but may have further to walk.
	for run_seed in SEEDS:
		# Act
		var off: float = await _integrity_after_day(3, run_seed, _do_nothing)
		var on: float = await _integrity_after_day(3, run_seed, _work_by_specialty)
		# Assert
		assert_float(on).override_failure_message("seed %d: the toggle changes nothing" % run_seed).is_not_equal(off)


func test_day_two_brings_a_module_for_one_of_six_rooms() -> void:
	for run_seed in SEEDS:
		# Arrange
		await _start(run_seed)
		assert_bool(_modules.can_build(&"engine")).is_false()
		# Act
		assert_bool(_step_until(func() -> bool: return _cycle.current_day == 2, 70.0)).is_true()
		# Assert: any room, but only one of them
		for room_id: StringName in _modules.map.room_ids:
			assert_bool(_modules.can_build(room_id)).is_true()
		_modules.build(&"engine")
		assert_bool(_modules.can_build(&"dorm")).is_false()
		_stop()


func test_day_three_opens_with_three_different_upgrades_and_another_module() -> void:
	for run_seed in SEEDS:
		# Arrange
		await _start(run_seed)
		# Act
		assert_bool(_step_until(func() -> bool: return _cycle.current_day == 3, 130.0)).is_true()
		# Assert
		assert_int(_ops.offer.size()).is_equal(3)
		assert_that(_ops.offer[0]).is_not_equal(_ops.offer[1])
		assert_that(_ops.offer[0]).is_not_equal(_ops.offer[2])
		assert_that(_ops.offer[1]).is_not_equal(_ops.offer[2])
		assert_int(_modules.build_points.points).is_equal(2)
		var stat: String = _ops.config["upgrades"][String(_ops.offer[0])]["stat"]
		var before := _ops._stat(stat)
		_ops.choose_upgrade(_ops.offer[0])
		assert_float(_ops._stat(stat)).is_not_equal(before)
		_stop()


# --- result ---

func test_result_screen_shows_grade_and_who_repaired() -> void:
	# Arrange
	await _start(1)
	_ops.repairs = {0: 3, 2: 4}
	_ops.module_repairs = 5
	# Act
	Events.game_ended.emit(true, DayCycle.REASON_SURVIVED)
	# Assert
	var body: String = _main.get_node("ResultScreen").get_node("%BodyLabel").text
	assert_str(body).contains("Grade: S  (100 / 100)")
	assert_str(body).contains("Repairs: 7 by colonists, 5 by modules")
