# Issue #52: routine jobs on the task board next to crises. The rules of story
# 003 without a colony stay in task_board_test.gd.
extends GdUnitTestSuite

const HARNESS := preload("res://tests/full_mode/unit/core/colony_harness.gd")

var _h: HARNESS
var _board: Node


func before_test() -> void:
	_h = HARNESS.new(self)
	_board = _h.board


func _colonist(index: int) -> FullColonist:
	return _h.colonists.colonists[index]


func test_colony_puts_its_whole_priority_list_on_the_board() -> void:
	assert_array(_board.priority_order).contains_exactly_in_any_order(FullJobKind.ALL)


func test_task_takes_its_own_work_seconds_and_reports_who_did_it() -> void:
	# Arrange
	var done := []
	_board.job_finished.connect(func(kind: StringName, room_id: StringName, machine_id: int, worker: int) -> void:
		done.append([kind, room_id, machine_id, worker]))
	var id: int = _board.add_task(FullJobKind.UPLINK, &"bridge", -1, 3.0, 42)
	# Act / Assert
	assert_bool(_board.apply_work(id, 2.9)).is_false()
	assert_bool(_board.apply_work(id, 0.2)).is_true()
	assert_array(done).is_equal([[FullJobKind.UPLINK, &"bridge", 42, -1]])
	assert_object(_board.find_task(id)).is_null()


func test_routine_job_is_no_crisis_answer() -> void:
	# Arrange
	var completed := []
	var on_done := func(task_id: int, _crisis_id: int) -> void: completed.append(task_id)
	Events.task_completed.connect(on_done)
	# Act
	_board.apply_work(_board.add_task(FullJobKind.UPLINK, &"bridge"), 1000.0)
	Events.task_completed.disconnect(on_done)
	# Assert
	assert_array(completed).is_empty()


func test_cancelled_task_frees_its_colonist() -> void:
	var id: int = _board.add_task(FullJobKind.UPLINK, &"bridge")
	_board.tick(0.0)
	var worker: int = _board.find_task(id).claimed_by
	_board.cancel_task(id)
	assert_int(_colonist(worker).state).is_equal(FullColonist.State.IDLE)
	assert_object(_board.find_task(id)).is_null()


func test_build_progress_survives_a_rest_and_crisis_progress_does_not() -> void:
	# Arrange
	var build: FullWorkTask = _board.find_task(_board.add_task(FullJobKind.BUILD, &"bridge"))
	var breach: FullWorkTask = _board.find_task(_board.add_task(FullCrisisKind.BREACH, &"bridge"))
	build.claimed_by = 0
	breach.claimed_by = 1
	for index in 2:
		_colonist(index).assign_work(&"bridge")
	_h.run(1.0)
	assert_float(build.progress).is_greater(0.0)
	assert_float(breach.progress).is_greater(0.0)
	var kept := build.progress
	# Act
	_colonist(0).rest_now()
	_colonist(1).rest_now()
	_board._release_resting()
	# Assert
	assert_float(build.progress).is_equal(kept)
	assert_float(breach.progress).is_equal(0.0)
	assert_bool(build.is_claimed() or breach.is_claimed()).is_false()


func test_routine_jobs_are_refused_at_70_fatigue_and_crises_are_not() -> void:
	# Arrange
	_h.tire_everyone(70.0)
	var routine: FullWorkTask = _board.find_task(_board.add_task(FullJobKind.UPLINK, &"bridge"))
	var fault: FullWorkTask = _board.find_task(_board.add_task(FullCrisisKind.MALFUNCTION, &"bridge"))
	# Act
	_board.tick(0.0)
	# Assert
	assert_bool(routine.is_claimed()).is_false()
	assert_bool(fault.is_claimed()).is_true()


func test_salvage_is_only_for_the_well_rested() -> void:
	var salvage: FullWorkTask = _board.find_task(_board.add_task(FullJobKind.SALVAGE, &"storage"))
	_h.tire_everyone(35.0)
	assert_bool(_h.colony.may_claim(0, salvage)).is_false()
	_h.tire_everyone(34.0)
	assert_bool(_h.colony.may_claim(0, salvage)).is_true()


func test_colonist_with_nothing_to_do_rests_early() -> void:
	# Arrange
	var limit: float = _h.colony.config["crew"]["idle_rest_from"]
	_colonist(0).fatigue = limit - 1.0
	_colonist(1).fatigue = limit
	# Act
	_board.tick(0.0)
	# Assert
	assert_int(_colonist(0).state).is_equal(FullColonist.State.IDLE)
	assert_int(_colonist(1).state).is_equal(FullColonist.State.RESTING)


# --- crises call workers off routine jobs ---

# Gives colonist `index` a claimed task of that kind in its own room.
func _busy(index: int, kind: StringName) -> FullWorkTask:
	var task: FullWorkTask = _board.find_task(_board.add_task(kind, _colonist(index).mover.room_id, -1, 100.0))
	task.claimed_by = index
	_colonist(index).assign_work(task.room_id)
	return task


func test_unclaimed_breach_takes_the_nearest_routine_worker() -> void:
	# Arrange: 1 stands in the garden, next to the engine; the others are farther
	_colonist(0).mover.room_id = &"storage"
	_colonist(1).mover.room_id = &"garden"
	_colonist(2).mover.room_id = &"dorm"
	var left := _busy(1, FullJobKind.GROW)
	left.progress = 5.0
	_busy(0, FullJobKind.RECYCLE)
	_busy(2, FullJobKind.RECYCLE)
	var breach: FullWorkTask = _board.find_task(_board.add_task(FullCrisisKind.BREACH, &"engine"))
	# Act
	_board.tick(0.0)
	# Assert
	assert_int(breach.claimed_by).is_equal(1)
	assert_bool(left.is_claimed()).is_false()
	assert_float(left.progress).is_equal(5.0)


func test_crisis_workers_are_never_called_off() -> void:
	# Arrange
	var held: Array[FullWorkTask] = []
	for index in 3:
		held.append(_busy(index, FullCrisisKind.MALFUNCTION))
	var breach: FullWorkTask = _board.find_task(_board.add_task(FullCrisisKind.BREACH, &"engine"))
	# Act
	_board.tick(0.0)
	# Assert
	assert_bool(breach.is_claimed()).is_false()
	for index in 3:
		assert_int(held[index].claimed_by).is_equal(index)


func test_crisis_never_takes_a_worker_from_a_higher_ranked_job() -> void:
	# Arrange: the player put uplink above faults
	var order: Array[StringName] = [FullCrisisKind.BREACH, FullJobKind.UPLINK, FullCrisisKind.MALFUNCTION, FullJobKind.GROW]
	_board.set_priority(order)
	for index in 3:
		_busy(index, FullJobKind.UPLINK)
	var fault: FullWorkTask = _board.find_task(_board.add_task(FullCrisisKind.MALFUNCTION, &"engine"))
	# Act / Assert
	_board.tick(0.0)
	assert_bool(fault.is_claimed()).is_false()
	_board.move_kind_up(FullCrisisKind.MALFUNCTION)
	_board.tick(0.0)
	assert_bool(fault.is_claimed()).is_true()


func test_sealed_room_calls_nobody() -> void:
	for index in 3:
		_busy(index, FullJobKind.GROW)
	_h.ops.order_seal(&"engine")
	var breach: FullWorkTask = _board.find_task(_board.add_task(FullCrisisKind.BREACH, &"engine"))
	_board.tick(0.0)
	assert_bool(breach.is_claimed()).is_false()


func test_breach_beats_grow_inside_the_priority_room() -> void:
	# Arrange
	var grow: FullWorkTask = _board.find_task(_board.add_task(FullJobKind.GROW, &"garden"))
	var breach: FullWorkTask = _board.find_task(_board.add_task(FullCrisisKind.BREACH, &"garden"))
	var elsewhere: FullWorkTask = _board.find_task(_board.add_task(FullCrisisKind.BREACH, &"bridge"))
	_h.ops.focus_room = &"garden"
	# Act
	_board.tick(0.0)
	# Assert: in this order, first come first served
	assert_array([breach.claimed_by, grow.claimed_by, elsewhere.claimed_by]).is_equal([0, 1, 2])


func test_exhausted_crew_still_repairs_the_dorm() -> void:
	# Arrange
	_h.tire_everyone(100.0)
	var id := _h.break_room(FullCrisisKind.BREACH, &"dorm")
	# Act: walk 1 hop, sleep from 100 to 60 at 6 x 0.35 per second (19 s), repair
	_h.run(60.0)
	# Assert
	assert_bool(_h.director.active_crises.has(id)).is_false()
	assert_bool(_h.cycle.is_running()).is_true()


# --- salvage only fills spare time ---

func test_salvage_worker_leaves_for_a_higher_job_and_keeps_the_progress() -> void:
	# Arrange
	_h.tire_everyone(75.0)
	_colonist(2).fatigue = 20.0
	var salvage := _busy(2, FullJobKind.SALVAGE)
	salvage.progress = 7.0
	_board.tick(0.0)
	assert_int(salvage.claimed_by).is_equal(2)
	var uplink: FullWorkTask = _board.find_task(_board.add_task(FullJobKind.UPLINK, &"bridge"))
	# Act
	_board.tick(0.0)
	# Assert
	assert_int(uplink.claimed_by).is_equal(2)
	assert_bool(salvage.is_claimed()).is_false()
	assert_float(salvage.progress).is_equal(7.0)


func test_salvage_goes_on_when_the_player_ranks_it_higher() -> void:
	# Arrange
	_h.tire_everyone(75.0)
	_colonist(2).fatigue = 20.0
	var order: Array[StringName] = [FullJobKind.SALVAGE, FullJobKind.UPLINK]
	_board.set_priority(order)
	var salvage := _busy(2, FullJobKind.SALVAGE)
	_board.add_task(FullJobKind.UPLINK, &"bridge")
	# Act
	_board.tick(0.0)
	# Assert
	assert_int(salvage.claimed_by).is_equal(2)


func test_other_routine_work_is_not_dropped_for_a_higher_job() -> void:
	_h.tire_everyone(75.0)
	_colonist(2).fatigue = 20.0
	var patch := _busy(2, FullJobKind.PATCH)
	_board.add_task(FullJobKind.GROW, &"garden")
	_board.tick(0.0)
	assert_int(patch.claimed_by).is_equal(2)
