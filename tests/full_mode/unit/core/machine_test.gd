# Issue #52: what one machine does, and placing, removing and switching it.
# Uses the shipped colony.json. Nobody works here unless a test says so.
extends GdUnitTestSuite

const HARNESS := preload("res://tests/full_mode/unit/core/colony_harness.gd")

var _h: HARNESS
var _colony: FullColony


func before_test() -> void:
	_h = HARNESS.new(self)
	_colony = _h.colony
	# The first grow bed and antenna would only blur the numbers.
	for machine in _colony.machines.duplicate():
		_colony.remove_machine(machine.id)
	_colony.stocks[&"parts"] = 20.0


# --- cycle ---

func test_cycle_takes_its_inputs_once_at_the_start() -> void:
	# Arrange
	var recycler := _h.built(&"recycler", &"lab")
	recycler.mode = FullMachine.Mode.ON
	_colony.stocks[&"waste"] = 7.0
	# Act
	_h.run_colony(2.0)
	# Assert
	assert_int(recycler.state).is_equal(FullMachine.State.RUNNING)
	assert_float(_colony.stocks[&"waste"]).is_equal(4.0)


func test_power_loss_pauses_the_cycle_without_losing_progress() -> void:
	# Arrange
	var recycler := _h.built(&"recycler", &"lab")
	recycler.mode = FullMachine.Mode.ON
	_h.run_colony(2.0)
	var progress := recycler.progress
	# Act: engine down leaves 3, and a grow bed ranks higher
	_h.built(&"grow_bed", &"lab", 1)
	_h.break_room(FullCrisisKind.MALFUNCTION, &"engine")
	_h.run_colony(1.0)
	# Assert
	assert_float(_colony.power_supply).is_equal(_colony.config["core"]["power_when_down"])
	assert_str(recycler.reason).is_equal("NO POWER")
	assert_int(recycler.state).is_equal(FullMachine.State.RUNNING)
	assert_float(recycler.progress).is_equal(progress)


func test_ready_makes_exactly_one_job_and_uses_no_power() -> void:
	# Arrange
	var recycler := _h.built(&"recycler", &"lab")
	recycler.mode = FullMachine.Mode.ON
	# Act: far longer than one cycle
	_h.run_colony(20.0)
	# Assert
	assert_int(recycler.state).is_equal(FullMachine.State.READY)
	assert_array(_h.jobs_of(FullJobKind.RECYCLE)).has_size(1)
	assert_int(_h.jobs_of(FullJobKind.RECYCLE)[0].machine_id).is_equal(recycler.id)
	assert_str(recycler.reason).is_equal("NEEDS CREW")
	assert_float(_colony.power_demand).is_equal(0.0)


func test_finished_job_gives_the_output_and_the_home_bonus() -> void:
	for case: Array in [[&"lab", 1.0], [&"storage", 2.0]]:
		# Arrange
		var recycler := _h.built(&"recycler", case[0])
		recycler.mode = FullMachine.Mode.ON
		_colony.stocks[&"waste"] = 3.0
		_h.run_colony(5.0)
		var before: float = _colony.stocks[&"parts"]
		# Act
		_h.board.apply_work(recycler.task_id, 1000.0)
		# Assert
		assert_float(_colony.stocks[&"parts"] - before).is_equal(case[1])
		assert_int(recycler.state).is_equal(FullMachine.State.WAITING)
		recycler.mode = FullMachine.Mode.OFF


func test_two_recyclers_never_share_the_same_waste() -> void:
	# Arrange: waste for one cycle only
	var first := _h.built(&"recycler", &"lab", 0)
	var second := _h.built(&"recycler", &"lab", 1)
	first.mode = FullMachine.Mode.ON
	second.mode = FullMachine.Mode.ON
	_colony.stocks[&"waste"] = 4.0
	# Act
	_h.run_colony(0.1)
	# Assert
	assert_int(first.state).is_equal(FullMachine.State.RUNNING)
	assert_int(second.state).is_equal(FullMachine.State.WAITING)
	assert_float(_colony.stocks[&"waste"]).is_equal(1.0)


func test_auto_stops_at_the_limit_and_on_ignores_it() -> void:
	# Arrange
	var recycler := _h.built(&"recycler", &"lab")
	_colony.stocks[&"parts"] = float(recycler.limit)
	# Act / Assert
	_h.run_colony(1.0)
	assert_int(recycler.state).is_equal(FullMachine.State.WAITING)
	assert_str(recycler.reason).is_equal("STOCK FULL")
	_colony.set_limit(recycler.id, recycler.limit + 2)
	_h.run_colony(1.0)
	assert_int(recycler.state).is_equal(FullMachine.State.RUNNING)


func test_missing_waste_is_named_as_the_reason() -> void:
	var recycler := _h.built(&"recycler", &"lab")
	_colony.stocks[&"waste"] = 2.0
	_h.run_colony(0.1)
	assert_str(recycler.reason).is_equal("NO WASTE")


func test_crisis_stops_the_machines_of_its_room_only() -> void:
	# Arrange
	var here := _h.built(&"recycler", &"lab")
	var there := _h.built(&"recycler", &"garden")
	_colony.stocks[&"parts"] = 10.0
	_colony.stocks[&"waste"] = 12.0
	_h.break_room(FullCrisisKind.BREACH, &"lab")
	# Act
	_h.run_colony(1.0)
	# Assert
	assert_str(here.reason).is_equal("ROOM DOWN")
	assert_int(here.state).is_equal(FullMachine.State.WAITING)
	assert_int(there.state).is_equal(FullMachine.State.RUNNING)


func test_sealed_room_stops_its_machines() -> void:
	var recycler := _h.built(&"recycler", &"lab")
	_h.ops.order_seal(&"lab")
	_h.run_colony(1.0)
	assert_str(recycler.reason).is_equal("ROOM DOWN")


# --- generators ---

func test_burner_gives_power_while_it_burns_and_auto_saves_the_last_waste() -> void:
	# Arrange: limit 3, so it burns 5 and 4 and leaves 3
	var burner := _h.built(&"burner", &"engine")
	_colony.stocks[&"waste"] = 5.0
	# Act / Assert: its power and the bonus at home on top of the core
	_h.run_colony(1.0)
	var def := _colony.definition(&"burner")
	assert_float(_colony.power_supply).is_equal(_colony.config["core"]["power"] + def["power"] + def["home_power"])
	assert_float(_colony.stocks[&"waste"]).is_equal(4.0)
	# The crew leaves new waste after 15 s, so stop before the first meal
	_colony.stocks[&"waste"] = 3.0
	_h.run_colony(12.0)
	assert_float(_colony.power_supply).is_equal(_colony.config["core"]["power"])
	assert_str(burner.reason).is_equal("WASTE LOW")


# --- arm ---

func test_arm_does_the_jobs_of_its_room_and_the_crew_leaves_them_alone() -> void:
	# Arrange
	var recycler := _h.built(&"recycler", &"lab", 0)
	_h.built(&"arm", &"lab", 1)
	recycler.mode = FullMachine.Mode.ON
	_colony.stocks[&"waste"] = 3.0
	_h.run_colony(4.5)
	var job: FullWorkTask = _h.board.find_task(recycler.task_id)
	# Act / Assert: rested colonists may not take it
	assert_bool(_colony.may_claim(0, job)).is_false()
	var before: float = _colony.stocks[&"parts"]
	_h.run_colony(10.0)
	assert_float(_colony.stocks[&"parts"]).is_equal(before + 1.0)


func test_arm_repairs_a_fault_in_its_room_but_not_a_breach() -> void:
	# Arrange
	_h.built(&"arm", &"lab")
	_h.built(&"arm", &"garden")
	var fault := _h.break_room(FullCrisisKind.MALFUNCTION, &"lab")
	var breach := _h.break_room(FullCrisisKind.BREACH, &"garden")
	# Act
	_h.run_colony(10.0)
	# Assert
	assert_bool(_h.director.active_crises.has(fault)).is_false()
	assert_bool(_h.director.active_crises.has(breach)).is_true()


# --- placing and removing ---

func test_placing_pays_at_once_and_makes_a_build_job() -> void:
	assert_bool(_colony.place(&"recycler", &"storage", 0)).is_true()
	var machine := _colony.machine_at(&"storage", 0)
	assert_float(_colony.stocks[&"parts"]).is_equal(14.0)
	assert_int(machine.state).is_equal(FullMachine.State.BLUEPRINT)
	assert_int(_h.jobs_of(FullJobKind.BUILD)[0].id).is_equal(machine.task_id)
	assert_float(_h.jobs_of(FullJobKind.BUILD)[0].work_seconds).is_equal(12.0)


func test_every_refusal_gives_its_reason_and_changes_nothing() -> void:
	# Arrange
	_colony.place(&"recycler", &"storage", 0)
	_colony.stocks[&"parts"] = 5.0
	# Act / Assert
	assert_str(_colony.can_place(&"bunk", &"lab", 0)).is_equal("Only in Dorm")
	assert_str(_colony.can_place(&"recycler", &"storage", 0)).is_equal("Slot is taken")
	assert_str(_colony.can_place(&"recycler", &"storage", 1)).is_equal("Needs 6 parts")
	assert_str(_colony.can_place(&"recycler", &"storage", 2)).is_equal("No slot there")
	assert_str(_colony.can_place(&"teapot", &"storage", 1)).is_equal("Unknown machine")
	assert_bool(_colony.place(&"recycler", &"storage", 1)).is_false()
	assert_float(_colony.stocks[&"parts"]).is_equal(5.0)
	assert_array(_colony.machines).has_size(1)


func test_cancelled_blueprint_refunds_everything_and_drops_its_job() -> void:
	_colony.place(&"recycler", &"storage", 0)
	_colony.remove_machine(_colony.machine_at(&"storage", 0).id)
	assert_float(_colony.stocks[&"parts"]).is_equal(20.0)
	assert_array(_h.jobs_of(FullJobKind.BUILD)).is_empty()
	assert_object(_colony.machine_at(&"storage", 0)).is_null()


func test_built_machine_refunds_half_rounded_down() -> void:
	var antenna := _h.built(&"antenna", &"lab")
	_colony.remove_machine(antenna.id)
	assert_float(_colony.stocks[&"parts"]).is_equal(22.0)


func test_mode_and_limit_stay_inside_what_the_machine_knows() -> void:
	# Arrange
	var arm := _h.built(&"arm", &"lab", 0)
	var bed := _h.built(&"grow_bed", &"lab", 1)
	# Act
	_colony.set_mode(arm.id, FullMachine.Mode.AUTO)
	_colony.set_limit(bed.id, 999)
	# Assert
	assert_int(arm.mode).is_equal(FullMachine.Mode.ON)
	assert_int(bed.limit).is_equal(20)
	_colony.set_mode(bed.id, FullMachine.Mode.OFF)
	_h.run_colony(0.1)
	assert_str(bed.reason).is_equal("OFF")


func test_preview_names_the_result_the_home_bonus_and_the_power() -> void:
	var home := _colony.preview(&"recycler", &"storage")
	assert_str(home).contains("HOME").contains("3 waste -> 2 parts").contains("0 -> 2 of 6")
	var away := _colony.preview(&"recycler", &"lab")
	assert_str(away).contains("3 waste -> 1 part\n").contains("Better in Storage: +1 part")


# --- between ticks (the game may be paused) ---

func test_switching_off_shows_at_once_without_a_tick() -> void:
	# Arrange
	var bed := _h.built(&"grow_bed", &"garden")
	_h.built(&"antenna", &"bridge")
	_h.run_colony(0.1)
	assert_float(_colony.power_demand).is_equal(3.0)
	# Act
	_colony.set_mode(bed.id, FullMachine.Mode.OFF)
	# Assert
	assert_str(bed.reason).is_equal("OFF")
	assert_bool(bed.powered).is_false()
	assert_float(_colony.power_demand).is_equal(1.0)


func test_switching_on_shows_the_power_but_burns_nothing_without_a_tick() -> void:
	# Arrange
	var burner := _h.built(&"burner", &"engine")
	_colony.set_mode(burner.id, FullMachine.Mode.OFF)
	_h.run_colony(0.1)
	assert_float(_colony.power_supply).is_equal(6.0)
	var waste: float = _colony.stocks[&"waste"]
	# Act
	_colony.set_mode(burner.id, FullMachine.Mode.ON)
	# Assert
	assert_float(_colony.power_supply).is_greater(6.0)
	assert_str(burner.reason).is_empty()
	assert_float(_colony.stocks[&"waste"]).is_equal(waste)


func test_reordering_the_list_moves_the_power_at_once() -> void:
	# Arrange: 3 power for a grow bed (2) and a recycler (2)
	var bed := _h.built(&"grow_bed", &"garden")
	var recycler := _h.built(&"recycler", &"storage")
	recycler.mode = FullMachine.Mode.ON
	_h.break_room(FullCrisisKind.MALFUNCTION, &"engine")
	_h.run_colony(0.1)
	assert_str(recycler.reason).is_equal("NO POWER")
	# Act
	_h.board.move_kind_up(FullJobKind.RECYCLE)
	_h.board.move_kind_up(FullJobKind.RECYCLE)
	# Assert
	assert_bool(recycler.powered).is_true()
	assert_str(bed.reason).is_equal("NO POWER")


func test_cancelling_says_how_many_parts_really_come_back() -> void:
	# Arrange: 28 of 30 parts, and a blueprint worth 8
	var texts := []
	_colony.feedback.connect(func(_room: StringName, _slot: int, text: String, _good: bool) -> void: texts.append(text))
	_colony.stocks[&"parts"] = 20.0
	_colony.place(&"arm", &"lab", 0)
	_colony.stocks[&"parts"] = 28.0
	var arm := _colony.machine_at(&"lab", 0)
	assert_int(_colony.refund_of(arm)).is_equal(2)
	# Act
	_colony.remove_machine(arm.id)
	# Assert
	assert_float(_colony.stocks[&"parts"]).is_equal(30.0)
	assert_array(texts).is_equal(["-8 parts", "+2 parts"])
