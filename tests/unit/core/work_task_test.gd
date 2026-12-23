# Issue #49 (HW5 design review #7): WorkTask owns its claim, release and work
# rules, so TaskBoard no longer resets the fields by hand. Pure logic.
extends GdUnitTestSuite


func _task() -> WorkTask:
	return WorkTask.new(1, CrisisKind.BREACH, &"lab")


func test_release_resets_task_state() -> void:
	# Arrange: claimed and worked for one counted second
	var task := _task()
	task.claim(0)
	task.work(1.0, true)
	task.work(1.0, true)

	# Act
	task.release()

	# Assert: every field is back to the unclaimed state
	assert_bool(task.is_claimed()).is_false()
	assert_int(task.claimed_by).is_equal(-1)
	assert_float(task.progress).is_equal(0.0)
	assert_bool(task.in_place).is_false()


func test_claim_sets_claiming_colonist() -> void:
	# Arrange
	var task := _task()

	# Act
	task.claim(2)

	# Assert
	assert_bool(task.is_claimed()).is_true()
	assert_int(task.claimed_by).is_equal(2)


func test_work_counts_from_the_call_after_arrival() -> void:
	# Arrange
	var task := _task()
	task.claim(0)

	# Act: first call only records the arrival, the second one counts
	task.work(1.0, true)
	var after_arrival := task.progress
	task.work(1.0, true)

	# Assert
	assert_float(after_arrival).is_equal(0.0)
	assert_float(task.progress).is_equal(1.0)


func test_work_while_absent_keeps_progress_but_resets_in_place() -> void:
	# Arrange: one counted second
	var task := _task()
	task.claim(0)
	task.work(1.0, true)
	task.work(1.0, true)

	# Act: the colonist steps out, then comes back
	task.work(1.0, false)
	var in_place_while_away := task.in_place
	task.work(1.0, true)

	# Assert: progress kept, and the return tick does not count
	assert_bool(in_place_while_away).is_false()
	assert_float(task.progress).is_equal(1.0)
	assert_bool(task.in_place).is_true()
