# Story 014: hull patches give integrity back, and only within limits.
extends GdUnitTestSuite

const INTEGRITY_SCRIPT := preload("res://src/core/station_integrity.gd")
const MAX := 100.0

var _integrity: Node


func before_test() -> void:
	_integrity = auto_free(INTEGRITY_SCRIPT.new())
	_integrity.configure(MAX)


func test_repair_adds_hull_and_announces_it() -> void:
	# Arrange
	_integrity.apply_damage(30.0)
	var heard: Array = []
	var listen := func(current: float, _max: float) -> void: heard.append(current)
	Events.integrity_changed.connect(listen)

	# Act
	_integrity.repair(10.0)
	Events.integrity_changed.disconnect(listen)

	# Assert
	assert_float(_integrity.current).is_equal(80.0)
	assert_array(heard).contains_exactly([80.0])


func test_repair_stops_at_the_maximum() -> void:
	# Arrange
	_integrity.apply_damage(3.0)

	# Act
	_integrity.repair(10.0)

	# Assert
	assert_float(_integrity.current).is_equal(MAX)


func test_repair_after_the_station_is_lost_does_nothing() -> void:
	# Arrange
	_integrity.apply_damage(MAX)

	# Act
	_integrity.repair(10.0)

	# Assert
	assert_float(_integrity.current).is_equal(0.0)


func test_repair_negative_amount_does_nothing() -> void:
	# Act
	_integrity.repair(-5.0)

	# Assert
	assert_float(_integrity.current).is_equal(MAX)
