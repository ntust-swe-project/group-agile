# Story 014: the rules of Colony mode, played in its real scene step by step with
# the shipped numbers and without scheduled crises, so every change on screen comes
# from what the test did.
extends GdUnitTestSuite

const STEP := 0.1
const RUN_SEED := 5
# Main's children in tree order, so the steps run in the order of real frames.
const TICKED: Array[String] = ["Colonists", "TaskBoard", "CrisisDirector", "StationOps", "Colony"]

var _main: Node
var _colony: Colony
var _board: Node
var _director: Node
var _crew: Node
var _integrity: Node
var _cycle: DayCycle


func before_test() -> void:
	_main = (load("res://src/colony.tscn") as PackedScene).instantiate()
	_colony = _main.get_node("Colony")
	_board = _main.get_node("TaskBoard")
	_director = _main.get_node("CrisisDirector")
	_crew = _main.get_node("Colonists")
	_integrity = _main.get_node("StationIntegrity")
	_cycle = _main.get_node("DayCycle")
	_director.run_seed = RUN_SEED
	for path in TICKED:
		_main.get_node(path).auto_tick = false
	add_child(_main)
	_cycle.set_process(false)
	await get_tree().process_frame
	_director._pending.clear()


func after_test() -> void:
	_main.free()


# Time passes without new days, so no crisis is scheduled behind the test's back.
func _run(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		for path in TICKED:
			_main.get_node(path).tick(STEP)


func _run_until(done: Callable, seconds: float) -> bool:
	for i in roundi(seconds / STEP):
		if done.call():
			return true
		_run(STEP)
	return done.call()


# A finished machine without the wait for its crew.
func _built(type: StringName, room_id: StringName, slot: int = 0) -> Machine:
	var machine := _colony._add_machine(type, room_id, slot)
	machine.state = Machine.State.WAITING
	_colony.refresh()
	return machine


func _set_stocks(food: float, parts: float, waste: float) -> void:
	_colony.stocks = {&"food": food, &"parts": parts, &"waste": waste}
	_colony.refresh()


func _break_room(room_id: StringName, kind: StringName) -> void:
	_director.add_crisis(kind, room_id)
	_director.tick(STEP)
	_colony.refresh()


# Nobody works, so only machines change the stocks.
func _send_crew_to_bed() -> void:
	for colonist: Colonist in _crew.colonists:
		colonist.fatigue = colonist.fatigue_max
		colonist.rest_now(0.0)


# --- start and meals ---------------------------------------------------------

func test_begin_gives_the_stocks_and_machine_of_the_data_file() -> void:
	# Assert
	for stock in Colony.STOCKS:
		assert_float(_colony.stocks[stock]).is_equal(float(_colony.config["start"]["stocks"][String(stock)]))
	assert_int(_colony.machines.size()).is_equal(1)
	assert_that(_colony.machines[0].type).is_equal(&"grow_bed")
	assert_bool(_colony.machines[0].is_built()).is_true()


func test_meal_turns_food_into_waste() -> void:
	# Arrange
	_colony.set_on(_colony.machines[0], false)
	var food: float = _colony.stocks[&"food"]
	var waste: float = _colony.stocks[&"waste"]
	var meals: Dictionary = _colony.config["meals"]

	# Act — until just after the first meal
	_run(meals["first"] + STEP)

	# Assert
	assert_float(_colony.stocks[&"food"]).is_equal(food - meals["food"])
	assert_float(_colony.stocks[&"waste"]).is_equal(waste + meals["waste"])


func test_missed_meal_makes_the_colonist_work_slower_until_the_next() -> void:
	# Arrange
	_colony.set_on(_colony.machines[0], false)
	_set_stocks(0.0, 0.0, 0.0)

	# Act
	_run(_colony.config["meals"]["first"] + STEP)
	var hungry_speed := _colony.work_scale(0)
	_colony.stocks[&"food"] = 10.0
	_run(_cycle.day_length)

	# Assert
	assert_float(hungry_speed).is_equal(float(_colony.config["meals"]["hungry_work"]))
	assert_float(_colony.work_scale(0)).is_equal(1.0)


# --- the chain ---------------------------------------------------------------

func test_recycler_turns_waste_into_parts_with_crew_work() -> void:
	# Arrange
	_set_stocks(20.0, 0.0, 6.0)
	var recycler := _built(&"recycler", &"lab")
	var given: Dictionary = _colony.output_of(&"recycler", &"lab")

	# Act
	var is_done := _run_until(func() -> bool: return _colony.stocks[&"parts"] > 0.0, 60.0)

	# Assert
	assert_bool(is_done).is_true()
	assert_float(_colony.stocks[&"parts"]).is_equal(given["parts"])
	assert_bool(recycler.is_built()).is_true()


func test_home_room_gives_the_bonus() -> void:
	# Act
	var in_storage := _colony.output_of(&"recycler", &"storage")
	var in_lab := _colony.output_of(&"recycler", &"lab")

	# Assert
	assert_float(in_storage["parts"]).is_greater(in_lab["parts"])
	assert_float(_colony.power_in(&"burner", &"engine")).is_greater(_colony.power_in(&"burner", &"lab"))


func test_machine_that_nobody_empties_waits_for_the_crew() -> void:
	# Arrange
	_set_stocks(20.0, 0.0, 6.0)
	var recycler := _built(&"recycler", &"lab")
	_send_crew_to_bed()

	# Act
	_run(_colony.definition(&"recycler")["cycle_seconds"] + 1.0)

	# Assert
	assert_float(_colony.stocks[&"parts"]).is_equal(0.0)
	assert_int(recycler.stop).is_equal(Machine.Stop.NEEDS_CREW)


func test_burner_turns_waste_into_power() -> void:
	# Arrange
	_set_stocks(20.0, 0.0, 10.0)
	var before := _colony.power_supply
	_built(&"burner", &"lab")

	# Act
	_run(STEP)

	# Assert
	assert_float(_colony.power_supply).is_equal(before + _colony.power_in(&"burner", &"lab"))
	assert_float(_colony.stocks[&"waste"]).is_less(10.0)


func test_burner_leaves_the_last_waste_to_the_recyclers() -> void:
	# Arrange
	var kept: float = _colony.definition(&"burner")["keep"]["waste"]
	_set_stocks(20.0, 0.0, kept)
	var burner := _built(&"burner", &"lab")

	# Act
	_run(1.0)

	# Assert
	assert_float(_colony.stocks[&"waste"]).is_equal(kept)
	assert_int(burner.stop).is_equal(Machine.Stop.NO_WASTE)


func test_full_store_stops_the_machine() -> void:
	# Arrange
	_set_stocks(20.0, _colony.config["caps"]["parts"], 9.0)

	# Act
	var recycler := _built(&"recycler", &"lab")

	# Assert
	assert_int(recycler.stop).is_equal(Machine.Stop.STOCK_FULL)


# --- building ------------------------------------------------------------------

func test_place_pays_the_cost_and_the_crew_builds_it() -> void:
	# Arrange
	var parts: float = _colony.stocks[&"parts"]

	# Act
	var was_placed := _colony.place(&"recycler", &"storage", 0)
	var parts_after: float = _colony.stocks[&"parts"]
	var machine := _colony.machine_at(&"storage", 0)
	var was_blueprint := not machine.is_built()
	var is_built := _run_until(func() -> bool: return machine.is_built(), 60.0)

	# Assert
	assert_bool(was_placed).is_true()
	assert_float(parts_after).is_equal(parts - _colony.definition(&"recycler")["cost"])
	assert_bool(was_blueprint).is_true()
	assert_bool(is_built).is_true()
	assert_int(_colony.built_count).is_equal(1)


func test_place_refuses_what_the_rules_forbid_and_says_why() -> void:
	# Arrange
	_set_stocks(5.0, 30.0, 0.0)

	# Act
	var taken := _colony.placement_error(&"recycler", &"garden", 0)
	var wrong_room := _colony.placement_error(&"solar", &"storage", 0)
	var no_slot := _colony.placement_error(&"recycler", &"lab", int(_colony.config["slots_per_room"]))
	_set_stocks(5.0, 0.0, 0.0)
	var too_poor := _colony.placement_error(&"recycler", &"lab", 0)
	var was_placed := _colony.place(&"recycler", &"lab", 0)

	# Assert
	for error: String in [taken, wrong_room, no_slot, too_poor]:
		assert_str(error).is_not_empty()
	assert_bool(was_placed).is_false()
	assert_object(_colony.machine_at(&"lab", 0)).is_null()


func test_remove_blueprint_gives_everything_back() -> void:
	# Arrange
	var parts: float = _colony.stocks[&"parts"]
	_colony.place(&"recycler", &"lab", 0)

	# Act
	_colony.remove(_colony.machine_at(&"lab", 0))

	# Assert
	assert_float(_colony.stocks[&"parts"]).is_equal(parts)
	assert_object(_colony.machine_at(&"lab", 0)).is_null()
	assert_array(_board.tasks).is_empty()


func test_remove_built_machine_gives_a_share_back() -> void:
	# Arrange
	_set_stocks(5.0, 0.0, 0.0)
	var machine := _built(&"recycler", &"lab")

	# Act
	_colony.remove(machine)

	# Assert
	assert_float(_colony.stocks[&"parts"]).is_equal(floorf(_colony.definition(&"recycler")["cost"] * _colony.config["refund"]))


# --- power -----------------------------------------------------------------------

func test_short_power_goes_by_the_priority_list() -> void:
	# Arrange — the core feeds three machines of 2; a fourth finds nothing left
	_set_stocks(5.0, 0.0, 30.0)
	var recyclers := [_built(&"recycler", &"lab", 0), _built(&"recycler", &"lab", 1), _built(&"recycler", &"dorm", 0)]
	var bed := _colony.machines[0]
	var bed_first := bed.powered

	# Act — recycling above growing
	while _board.priority_order.find(JobKind.RECYCLE) > _board.priority_order.find(JobKind.GROW):
		_board.move_kind_up(JobKind.RECYCLE)

	# Assert
	assert_bool(bed_first).is_true()
	assert_bool(bed.powered).is_false()
	assert_int(bed.stop).is_equal(Machine.Stop.NO_POWER)
	for recycler: Machine in recyclers:
		assert_bool(recycler.powered).is_true()


func test_switched_off_machine_frees_its_power_at_once() -> void:
	# Arrange
	var bed := _colony.machines[0]
	var before := _colony.power_demand

	# Act
	_colony.set_on(bed, false)

	# Assert
	assert_float(_colony.power_demand).is_equal(before + _colony.definition(&"grow_bed")["power"])
	assert_int(bed.stop).is_equal(Machine.Stop.OFF)


func test_crisis_in_the_engine_room_cuts_the_core_power() -> void:
	# Act
	_break_room(&"engine", CrisisKind.MALFUNCTION)

	# Assert
	assert_bool(_colony.is_core_down()).is_true()
	assert_float(_colony.power_supply).is_equal(float(_colony.config["core"]["power_when_down"]))


# --- crises and service arms --------------------------------------------------------

func test_crisis_stops_the_machines_of_its_room_until_repaired() -> void:
	# Arrange
	var bed := _colony.machines[0]
	_break_room(&"garden", CrisisKind.MALFUNCTION)
	var stop_during := bed.stop

	# Act
	var is_repaired := _run_until(func() -> bool: return _director.active_crises.is_empty(), 90.0)
	_run(STEP)

	# Assert
	assert_int(stop_during).is_equal(Machine.Stop.ROOM_DOWN)
	assert_bool(is_repaired).is_true()
	assert_int(bed.stop).is_not_equal(Machine.Stop.ROOM_DOWN)


func test_machine_in_a_broken_room_uses_no_power_and_makes_no_progress() -> void:
	# Arrange
	var bed := _colony.machines[0]
	_run(1.0)
	_send_crew_to_bed()
	_break_room(&"garden", CrisisKind.MALFUNCTION)
	var progress := bed.progress

	# Act
	_run(3.0)

	# Assert
	assert_float(progress).is_greater(0.0)
	assert_float(bed.progress).is_equal(progress)
	assert_float(_colony.power_demand).is_equal(0.0)


func test_arm_repairs_a_fault_in_its_room_while_the_crew_sleeps() -> void:
	# Arrange
	_built(&"arm", &"garden", 1)
	_send_crew_to_bed()
	_break_room(&"garden", CrisisKind.MALFUNCTION)

	# Act
	var is_repaired := _run_until(func() -> bool: return _director.active_crises.is_empty(), 20.0)

	# Assert
	assert_bool(is_repaired).is_true()
	assert_int(_main.get_node("StationOps").module_repairs).is_equal(1)


func test_arm_leaves_a_breach_to_the_crew() -> void:
	# Arrange
	var arm := _built(&"arm", &"garden", 1)
	_send_crew_to_bed()
	_break_room(&"garden", CrisisKind.BREACH)

	# Act
	_run(20.0)

	# Assert
	assert_int(_director.active_crises.size()).is_equal(1)
	assert_int(arm.stop).is_equal(Machine.Stop.ROOM_DOWN)


func test_arm_empties_the_machine_beside_it() -> void:
	# Arrange
	_set_stocks(5.0, 0.0, 6.0)
	_built(&"recycler", &"storage", 0)
	_built(&"arm", &"storage", 1)
	_send_crew_to_bed()

	# Act
	_run(_colony.definition(&"recycler")["cycle_seconds"] + _colony.config["job_seconds"]["recycle"] + 1.0)

	# Assert
	assert_float(_colony.stocks[&"parts"]).is_equal(_colony.output_of(&"recycler", &"storage")["parts"])


func test_crew_leaves_the_work_of_an_arm_alone() -> void:
	# Arrange
	_built(&"arm", &"garden", 1)
	_break_room(&"garden", CrisisKind.MALFUNCTION)

	# Act
	_board.tick(STEP)

	# Assert
	assert_bool(_board.tasks[0].is_claimed()).is_false()


func test_new_crisis_calls_a_worker_off_routine_work() -> void:
	# Arrange — all three are busy building
	_set_stocks(20.0, 30.0, 0.0)
	_colony.place(&"solar", &"bridge", 0)
	_colony.place(&"solar", &"bridge", 1)
	_colony.place(&"solar", &"dorm", 0)
	_run(5.0)

	# Act
	_break_room(&"lab", CrisisKind.BREACH)
	_board.tick(STEP)

	# Assert
	var breach: WorkTask = _board.tasks.filter(func(task: WorkTask) -> bool: return task.kind == CrisisKind.BREACH)[0]
	assert_bool(breach.is_claimed()).is_true()


func test_worn_out_colonist_finishes_the_dorm_before_sleeping() -> void:
	# Arrange — alone, and too tired to finish by the normal rule
	_send_crew_to_bed()
	var last: Colonist = _crew.colonists[0]
	last.state = Colonist.State.IDLE
	last.fatigue = last.fatigue_max - last.rise_per_sec
	_break_room(_colony.map.dorm_id, CrisisKind.BREACH)

	# Act
	var is_repaired := _run_until(func() -> bool: return _director.active_crises.is_empty(), 30.0)
	_run(5.0)

	# Assert
	assert_bool(is_repaired).is_true()
	assert_int(last.state).is_equal(Colonist.State.RESTING)
	assert_float(last.fatigue).is_less(last.fatigue_max)


func test_worn_out_colonist_repairs_both_crises_of_the_dorm_before_sleeping() -> void:
	# Arrange — the others cannot sleep, and nobody else can repair
	_send_crew_to_bed()
	var last: Colonist = _crew.colonists[0]
	last.state = Colonist.State.IDLE
	last.fatigue = last.fatigue_max - last.rise_per_sec
	var collapses: Array[int] = [0]
	var count := func() -> void: collapses[0] += 1
	Events.colonists_collapsed.connect(count)
	_break_room(_colony.map.dorm_id, CrisisKind.BREACH)
	_break_room(_colony.map.dorm_id, CrisisKind.MALFUNCTION)

	# Act
	var is_repaired := _run_until(func() -> bool: return _director.active_crises.is_empty(), 40.0)
	_run(5.0)
	Events.colonists_collapsed.disconnect(count)

	# Assert
	assert_bool(is_repaired).is_true()
	assert_int(collapses[0]).is_equal(0)
	assert_int(last.state).is_equal(Colonist.State.RESTING)
	assert_float(last.fatigue).is_less(last.fatigue_max)


func test_crisis_in_a_sealed_room_only_calls_the_worker_already_inside() -> void:
	# Arrange — two build in the lab, one on the bridge
	_set_stocks(20.0, 30.0, 0.0)
	_colony.place(&"recycler", &"lab", 0)
	_colony.place(&"recycler", &"lab", 1)
	_colony.place(&"solar", &"bridge", 0)
	var is_everyone_in_place := _run_until(func() -> bool:
		return _board.tasks.size() == 3 and _board.tasks.all(func(task: WorkTask) -> bool: return task.in_place), 10.0)
	var ops: StationOps = _main.get_node("StationOps")

	# Act — the bridge is sealed when it breaks, and so is the empty garden
	ops._sealed = {&"bridge": 20.0, &"garden": 20.0}
	_break_room(&"bridge", CrisisKind.BREACH)
	_break_room(&"garden", CrisisKind.BREACH)
	_board.tick(STEP)

	# Assert
	var claimed_by := {}
	for task: WorkTask in _board.tasks:
		if task.kind == CrisisKind.BREACH:
			claimed_by[task.room_id] = task.claimed_by
	assert_bool(is_everyone_in_place).is_true()
	assert_int(claimed_by[&"garden"]).is_equal(-1)
	assert_int(claimed_by[&"bridge"]).is_greater_equal(0)
	assert_that(_crew.colonists[claimed_by[&"bridge"]].mover.room_id).is_equal(&"bridge")


func test_tired_crew_keeps_its_strength_for_crises() -> void:
	# Arrange
	for colonist: Colonist in _crew.colonists:
		colonist.fatigue = _colony.config["crew"]["routine_max_fatigue"]
	var build := WorkTask.new(1, JobKind.BUILD, &"lab")
	var breach := WorkTask.new(2, CrisisKind.BREACH, &"lab")

	# Act
	var takes_build := _colony.may_claim(0, build)
	var takes_breach := _colony.may_claim(0, breach)

	# Assert
	assert_bool(takes_build).is_false()
	assert_bool(takes_breach).is_true()


# --- the price of growth -------------------------------------------------------------

func test_more_machines_cause_more_faults() -> void:
	# Arrange — two faults a day for sure
	var needed := int(_colony.config["wear"]["machines_per_fault"]) * 2
	var few := 0
	_director._pending.clear()
	_colony._wear_out()
	few = _director._pending.size()
	for i in needed - _colony.machines.size():
		_built(&"solar", _colony.map.room_ids[i % 6], i)

	# Act
	_director._pending.clear()
	_colony._wear_out()

	# Assert
	assert_int(few).is_less_equal(1)
	assert_int(_director._pending.size()).is_equal(2)


func test_too_much_waste_causes_a_fault() -> void:
	# Arrange
	_colony.set_on(_colony.machines[0], false)
	_set_stocks(20.0, 0.0, _colony.config["waste"]["filthy_above"] + 1.0)

	# Act
	for i in roundi(_colony.config["waste"]["fault_every"] / STEP) + 1:
		_colony.tick(STEP)

	# Assert
	assert_int(_director._pending.size()).is_equal(1)


func test_little_waste_causes_no_fault() -> void:
	# Arrange
	_colony.set_on(_colony.machines[0], false)
	_set_stocks(20.0, 0.0, 0.0)

	# Act
	for i in roundi(_colony.config["waste"]["fault_every"] / STEP) + 1:
		_colony.tick(STEP)

	# Assert
	assert_array(_director._pending).is_empty()


# --- hull patches and supply -----------------------------------------------------------

func test_spare_parts_become_hull() -> void:
	# Arrange
	var rule: Dictionary = _colony.config["patch"]
	_integrity.apply_damage(20.0)
	_set_stocks(20.0, rule["keep_parts"] + rule["parts"], 0.0)

	# Act
	var is_patched := _run_until(func() -> bool: return _colony.hull_patched > 0.0, 60.0)

	# Assert
	assert_bool(is_patched).is_true()
	assert_float(_integrity.current).is_equal(80.0 + rule["hull"])
	assert_float(_colony.stocks[&"parts"]).is_equal(float(rule["keep_parts"]))


func test_patches_never_touch_the_parts_for_the_next_machine() -> void:
	# Arrange
	var rule: Dictionary = _colony.config["patch"]
	_integrity.apply_damage(20.0)
	_set_stocks(20.0, rule["keep_parts"] + rule["parts"] - 1.0, 0.0)

	# Act
	_run(5.0)

	# Assert
	assert_array(_board.tasks.filter(func(task: WorkTask) -> bool: return task.kind == JobKind.PATCH)).is_empty()


func test_supply_drop_brings_parts() -> void:
	# Arrange
	_set_stocks(5.0, 0.0, 0.0)
	var offered: Array[StringName] = [&"plating"]

	# Act
	_main.get_node("StationOps").upgrade_offered.emit(offered)

	# Assert
	assert_float(_colony.stocks[&"parts"]).is_equal(float(_colony.config["supply"]["parts"]))


# --- goals and figures -------------------------------------------------------------------

func test_goal_moves_on_when_the_machine_is_built() -> void:
	# Arrange
	var first: Dictionary = _colony.current_goal()

	# Act
	_colony.place(StringName(first["types"][0]), &"storage", 0)
	var while_blueprint: Dictionary = _colony.current_goal()
	_colony.machine_at(&"storage", 0).state = Machine.State.WAITING
	var after: Dictionary = _colony.current_goal()

	# Assert
	assert_str(while_blueprint["text"]).is_equal(first["text"])
	assert_str(after["text"]).is_not_equal(first["text"])


func test_change_per_day_leaves_out_what_the_player_spent() -> void:
	# Arrange
	_set_stocks(5.0, 12.0, 0.0)

	# Act
	_colony.place(&"recycler", &"lab", 0)

	# Assert
	assert_float(_colony.net_per_day(&"parts")).is_equal(0.0)


func test_same_seed_wears_out_the_same_machines_at_the_same_time() -> void:
	# Arrange — enough machines for one certain fault
	for i in int(_colony.config["wear"]["machines_per_fault"]):
		_built(&"solar", _colony.map.room_ids[i % 6], i)
	var runs: Array = []

	# Act
	for i in 2:
		_director._pending.clear()
		_colony.rng.seed = RUN_SEED
		_colony._wear_out()
		runs.append(_director._pending.map(func(entry: Array) -> Array: return [entry[0], entry[1].room_id]))

	# Assert
	assert_array(runs[0]).is_not_empty()
	assert_array(runs[1]).is_equal(runs[0])
