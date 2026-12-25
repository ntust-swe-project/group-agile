# Meteor defence in the real main scene with every node ticking by itself: a
# fight on screen stops all clocks, pause and the end of the run are safe, and a
# new run started in the middle of one begins with everything running.
extends GdUnitTestSuite

const MAIN_SCENE := "res://src/full_mode/main.tscn"
const SYSTEMS: Array[String] = ["DayCycle", "Colonists", "TaskBoard", "CrisisDirector", "StationOps", "Colony"]

var _main: Node
var _colony: FullColony


func before_test() -> void:
	await _start_run()


func after_test() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0


func _start_run() -> void:
	_main = auto_free(load(MAIN_SCENE).instantiate())
	_main.get_node("CrisisDirector").run_seed = 7
	add_child(_main)
	await _frames(2)
	_colony = _main.get_node("Colony")
	# This test is the view.
	for connection: Dictionary in _colony.defence_requested.get_connections():
		_colony.defence_requested.disconnect(connection["callable"])
	_colony.defence_requested.connect(func(_defence: FullMeteorDefence, _wave: Dictionary) -> void: _colony.accept_defence())
	# The intro holds the game.
	get_tree().paused = false


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _bring_wave() -> void:
	Events.day_started.emit(9)
	_colony._due_waves[0][0] = _colony.elapsed()
	await _frames(2)
	assert_bool(_colony.is_defending()).is_true()


# Everything that would show that time has passed.
func _clocks() -> Array:
	var cycle: FullDayCycle = _main.get_node("DayCycle")
	return [cycle.current_day, cycle._elapsed, _colony.elapsed(), _main.get_node("CrisisDirector")._clock,
		_colony.stocks.duplicate(), _main.get_node("StationIntegrity").current,
		_main.get_node("Colonists").colonists.map(func(colonist: FullColonist) -> float: return colonist.fatigue),
		_main.get_node("TaskBoard").tasks.size()]


func _ticking() -> Array:
	return SYSTEMS.map(func(system: String) -> bool: return _main.get_node(system).is_processing())


func test_every_clock_stands_still_during_a_fight_and_runs_on_after_it() -> void:
	# Arrange
	Engine.time_scale = 4.0
	await _bring_wave()
	var before := _clocks()
	# Act
	await _frames(30)
	# Assert
	assert_array(_clocks()).is_equal(before)
	assert_array(_ticking()).not_contains([true])
	# Act: pause and go on during the fight, as with the pause key
	get_tree().paused = true
	await _frames(3)
	get_tree().paused = false
	await _frames(3)
	assert_array(_clocks()).is_equal(before)
	_colony.settle_defence()
	await _frames(10)
	# Assert
	assert_array(_ticking()).not_contains([false])
	assert_float(_colony.elapsed()).is_greater(before[2])
	assert_float(_main.get_node("DayCycle")._elapsed).is_greater(before[1])
	assert_float(Engine.time_scale).is_equal(4.0)


func test_play_again_during_a_fight_starts_a_run_that_ticks() -> void:
	# Arrange
	await _bring_wave()
	# Act: what reload_current_scene does
	remove_child(_main)
	_main.queue_free()
	await _start_run()
	await _frames(10)
	# Assert
	assert_bool(_colony.is_defending()).is_false()
	assert_object(_colony.defence).is_null()
	assert_array(_ticking()).not_contains([false])
	assert_float(_colony.elapsed()).is_greater(0.0)
	assert_int(_main.get_node("DayCycle").current_day).is_equal(1)


func test_run_that_ends_during_a_fight_shows_the_result() -> void:
	# Arrange
	await _bring_wave()
	var ended: Array[Dictionary] = []
	_colony.defence_ended.connect(func(result: Dictionary) -> void: ended.append(result))
	# Act
	_main.get_node("DayCycle").lose(FullDayCycle.REASON_CONTACT)
	await _frames(3)
	# Assert
	assert_array(ended).is_equal([{}])
	assert_object(_colony.defence).is_null()
	assert_bool(_main.get_node("ResultScreen").visible).is_true()
