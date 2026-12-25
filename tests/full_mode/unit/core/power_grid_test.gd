# Issue #52: the one priority list decides who keeps power.
extends GdUnitTestSuite

const DEFS := {
	"bed": {"power": -2.0, "job": "grow"},
	"dish": {"power": -1.0, "job": "uplink"},
	"arm": {"power": -1.0, "arm_speed": 1.0},
	"lounge": {"power": -1.0, "mood": 15.0},
	"burner": {"power": 4.0},
}
const GROW_FIRST: Array[StringName] = [&"grow", &"uplink"]
const UPLINK_FIRST: Array[StringName] = [&"uplink", &"grow"]

var _next_id := 1


func before_test() -> void:
	_next_id = 1


func _machine(type: StringName, room_id: StringName = &"lab") -> FullMachine:
	var machine := FullMachine.new()
	machine.id = _next_id
	_next_id += 1
	machine.type = type
	machine.room_id = room_id
	return machine


func test_enough_power_serves_everyone_and_reports_the_demand() -> void:
	var all: Array[FullMachine] = [_machine(&"bed"), _machine(&"dish")]
	assert_float(FullPowerGrid.allocate(all, 3.0, GROW_FIRST, DEFS)).is_equal(3.0)
	assert_bool(all[0].powered and all[1].powered).is_true()


func test_shortage_sheds_the_kind_lowest_in_the_list() -> void:
	# Arrange
	var bed := _machine(&"bed")
	var dish := _machine(&"dish")
	var all: Array[FullMachine] = [dish, bed]
	# Act
	var demand := FullPowerGrid.allocate(all, 2.0, GROW_FIRST, DEFS)
	# Assert
	assert_float(demand).is_equal(3.0)
	assert_bool(bed.powered).is_true()
	assert_bool(dish.powered).is_false()


func test_reordering_the_list_changes_who_is_shed() -> void:
	var bed := _machine(&"bed")
	var dish := _machine(&"dish")
	var all: Array[FullMachine] = [dish, bed]
	FullPowerGrid.allocate(all, 2.0, UPLINK_FIRST, DEFS)
	assert_bool(bed.powered).is_false()
	assert_bool(dish.powered).is_true()


func test_arm_ranks_right_after_the_machine_in_its_room() -> void:
	# Arrange: the arm of the grow bed comes before the antenna in another room
	var bed := _machine(&"bed", &"garden")
	var dish := _machine(&"dish", &"bridge")
	var arm := _machine(&"arm", &"garden")
	var all: Array[FullMachine] = [dish, arm, bed]
	# Act / Assert
	FullPowerGrid.allocate(all, 3.0, GROW_FIRST, DEFS)
	assert_array([bed.powered, arm.powered, dish.powered]).is_equal([true, true, false])
	FullPowerGrid.allocate(all, 3.0, UPLINK_FIRST, DEFS)
	assert_array([bed.powered, arm.powered, dish.powered]).is_equal([true, false, true])


func test_arm_keeps_its_rank_while_its_machine_waits_for_crew() -> void:
	var bed := _machine(&"bed", &"garden")
	bed.wants_power = false
	var dish := _machine(&"dish", &"bridge")
	var arm := _machine(&"arm", &"garden")
	var all: Array[FullMachine] = [dish, arm, bed]
	assert_float(FullPowerGrid.allocate(all, 1.0, GROW_FIRST, DEFS)).is_equal(2.0)
	assert_array([bed.powered, arm.powered, dish.powered]).is_equal([false, true, false])


func test_lounge_is_last_even_behind_an_arm_without_a_machine() -> void:
	var lounge := _machine(&"lounge", &"dorm")
	var arm := _machine(&"arm", &"lab")
	var all: Array[FullMachine] = [lounge, arm]
	FullPowerGrid.allocate(all, 1.0, GROW_FIRST, DEFS)
	assert_array([arm.powered, lounge.powered]).is_equal([true, false])


func test_blueprints_get_nothing_and_generators_are_left_alone() -> void:
	var blueprint := _machine(&"bed")
	blueprint.state = FullMachine.State.BLUEPRINT
	var burner := _machine(&"burner")
	burner.powered = true
	var all: Array[FullMachine] = [blueprint, burner]
	assert_float(FullPowerGrid.allocate(all, 9.0, GROW_FIRST, DEFS)).is_equal(0.0)
	assert_bool(blueprint.powered).is_false()
	assert_bool(burner.powered).is_true()
