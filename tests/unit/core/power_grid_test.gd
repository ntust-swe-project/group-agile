# Story 014: who gets power when there is not enough for everyone.
extends GdUnitTestSuite

const DEFS := {
	"bed": {"power": -2.0, "job": "grow"},
	"press": {"power": -2.0, "job": "recycle"},
	"drill": {"power": -4.0, "job": "recycle"},
	"arm": {"power": -2.0},
	"cell": {"power": 2.0},
}
const GROW_FIRST: Array[StringName] = [JobKind.GROW, JobKind.RECYCLE]
const RECYCLE_FIRST: Array[StringName] = [JobKind.RECYCLE, JobKind.GROW]

var _machines: Array[Machine]


func before_test() -> void:
	_machines = []


func _add(type: StringName, room_id: StringName = &"lab", wants_power: bool = true) -> Machine:
	var machine := Machine.new()
	machine.id = _machines.size() + 1
	machine.type = type
	machine.room_id = room_id
	machine.wants_power = wants_power
	_machines.append(machine)
	return machine


func _powered() -> Array:
	return _machines.filter(func(machine: Machine) -> bool: return machine.powered).map(
		func(machine: Machine) -> StringName: return machine.type)


func test_allocate_enough_supply_powers_everyone() -> void:
	# Arrange
	_add(&"bed")
	_add(&"press")

	# Act
	var demand := PowerGrid.allocate(_machines, 4.0, GROW_FIRST, DEFS)

	# Assert
	assert_float(demand).is_equal(4.0)
	assert_array(_powered()).contains_exactly([&"bed", &"press"])


func test_allocate_short_supply_follows_the_priority_list() -> void:
	# Arrange
	_add(&"press")
	_add(&"bed")

	# Act
	PowerGrid.allocate(_machines, 2.0, GROW_FIRST, DEFS)
	var with_grow_first := _powered()
	PowerGrid.allocate(_machines, 2.0, RECYCLE_FIRST, DEFS)
	var with_recycle_first := _powered()

	# Assert
	assert_array(with_grow_first).contains_exactly([&"bed"])
	assert_array(with_recycle_first).contains_exactly([&"press"])


func test_allocate_short_supply_still_reports_the_whole_demand() -> void:
	# Arrange
	_add(&"bed")
	_add(&"drill")

	# Act
	var demand := PowerGrid.allocate(_machines, 2.0, GROW_FIRST, DEFS)

	# Assert
	assert_float(demand).is_equal(6.0)


func test_allocate_machine_too_big_lets_a_smaller_one_run() -> void:
	# Arrange
	_add(&"drill")
	_add(&"bed")

	# Act
	PowerGrid.allocate(_machines, 3.0, RECYCLE_FIRST, DEFS)

	# Assert
	assert_array(_powered()).contains_exactly([&"bed"])


func test_allocate_equal_rank_serves_the_older_machine() -> void:
	# Arrange
	var older := _add(&"bed")
	var newer := _add(&"bed")

	# Act
	PowerGrid.allocate(_machines, 2.0, GROW_FIRST, DEFS)

	# Assert
	assert_bool(older.powered).is_true()
	assert_bool(newer.powered).is_false()


func test_allocate_waiting_machine_uses_nothing() -> void:
	# Arrange
	var waiting := _add(&"bed", &"lab", false)

	# Act
	var demand := PowerGrid.allocate(_machines, 10.0, GROW_FIRST, DEFS)

	# Assert
	assert_float(demand).is_equal(0.0)
	assert_bool(waiting.powered).is_false()


func test_allocate_leaves_generators_alone() -> void:
	# Arrange
	var cell := _add(&"cell")
	cell.powered = true

	# Act
	PowerGrid.allocate(_machines, 0.0, GROW_FIRST, DEFS)

	# Assert
	assert_bool(cell.powered).is_true()


func test_rank_arm_comes_right_after_the_best_machine_of_its_room() -> void:
	# Arrange
	var arm := _add(&"arm", &"garden")
	var bed := _add(&"bed", &"garden")
	var press := _add(&"press", &"lab")

	# Act
	var ranks := [bed, arm, press].map(func(machine: Machine) -> float:
		return PowerGrid.rank(machine, _machines, GROW_FIRST, DEFS))

	# Assert
	assert_float(ranks[0]).is_less(ranks[1])
	assert_float(ranks[1]).is_less(ranks[2])


func test_rank_arm_without_a_machine_comes_last() -> void:
	# Arrange
	var arm := _add(&"arm", &"garden")
	var press := _add(&"press", &"lab")

	# Act
	var is_last := PowerGrid.rank(arm, _machines, GROW_FIRST, DEFS) > PowerGrid.rank(press, _machines, GROW_FIRST, DEFS)

	# Assert
	assert_bool(is_last).is_true()
