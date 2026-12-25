# Issue #52: the colony inside the real main scene, wired by Main and driven with
# explicit ticks in scene order. Catches a missing INJECTIONS row or a system that
# only works with the test harness.
extends GdUnitTestSuite

const MAIN_SCENE := "res://src/full_mode/main.tscn"
const SEED := 4242
const STEP := 0.1
const SYSTEMS: Array[String] = ["Colonists", "TaskBoard", "CrisisDirector", "StationOps", "Colony"]

var _main: Node


func before_test() -> void:
	_main = auto_free(load(MAIN_SCENE).instantiate())
	_main.get_node("CrisisDirector").run_seed = SEED
	for system in SYSTEMS:
		_main.get_node(system).auto_tick = false
	add_child(_main)
	_main.get_node("DayCycle").set_process(false)
	# DayCycle starts the run deferred.
	await get_tree().process_frame


func _run(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		_main.get_node("DayCycle").advance(STEP)
		for system in SYSTEMS:
			_main.get_node(system).tick(STEP)


func test_scene_order_matches_the_tick_order() -> void:
	var last := _main.get_node("DayCycle").get_index()
	for system in SYSTEMS:
		var index := _main.get_node(system).get_index()
		assert_int(index).is_greater(last)
		last = index


func test_day_one_starts_the_colony_with_every_system_wired() -> void:
	# Assert
	var colony: FullColony = _main.get_node("Colony")
	for property in ["colonists", "task_board", "crisis_director", "day_cycle", "station_integrity", "ops"]:
		assert_object(colony.get(property)).override_failure_message("Colony.%s is not injected" % property).is_not_null()
	assert_object(_main.get_node("TaskBoard").colony).is_same(colony)
	assert_object(_main.get_node("StationOps").colony).is_same(colony)
	assert_array(_main.get_node("TaskBoard").priority_order).has_size(FullJobKind.ALL.size())
	assert_array(colony.machines).has_size(2)


func test_untouched_station_gets_filthy_in_two_days_but_still_stands() -> void:
	# Act
	_run(120.0)
	# Assert
	var colony: FullColony = _main.get_node("Colony")
	assert_bool(colony.is_filthy()).is_true()
	assert_float(_main.get_node("StationIntegrity").current).is_between(60.0, 99.0)
	assert_str(colony.headline()).starts_with("Filthy").ends_with("no Recycler")


func test_blueprint_is_built_by_the_crew_and_recycles() -> void:
	# Act
	var colony: FullColony = _main.get_node("Colony")
	assert_bool(colony.place(&"recycler", &"storage", 0)).is_true()
	_run(120.0)
	# Assert
	assert_bool(colony.machine_at(&"storage", 0).is_built()).is_true()
	assert_bool(colony.is_filthy()).is_false()
