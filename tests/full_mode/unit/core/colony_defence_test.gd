# Meteor defence inside the colony: who settles the fight, what it books, and
# that a run can neither get stuck nor move on during one.
extends GdUnitTestSuite

const HARNESS := preload("res://tests/full_mode/unit/core/colony_harness.gd")

var _h: HARNESS
var _colony: FullColony
var _log: Array[String] = []
var _started: Array[Dictionary] = []


func before_test() -> void:
	_log = []
	_started = []
	Events.game_ended.connect(_record_end)
	_h = HARNESS.new(self)
	_colony = _h.colony
	_colony.wave_started.connect(func(wave: Dictionary) -> void:
		_log.append("started")
		_started.append(wave))
	_colony.wave_ended.connect(func(_wave: Dictionary) -> void: _log.append("ended"))
	_colony.defence_ended.connect(func(_result: Dictionary) -> void: _log.append("settled"))


func after_test() -> void:
	Events.game_ended.disconnect(_record_end)


func _record_end(won: bool, reason: StringName) -> void:
	_log.append("won" if won else String(reason))


func _accept(_defence: FullMeteorDefence, _wave: Dictionary) -> void:
	_colony.accept_defence()


# Up to the moment the rocks of `day` arrive.
func _start_wave(day: int = 9) -> void:
	Events.day_started.emit(day)
	_h.run_colony(20.1)


func _result(changes: Dictionary = {}) -> Dictionary:
	var result := FullMeteorDefence.new()
	result.phase = FullMeteorDefence.Phase.OVER
	result.config = FullMeteorDefence.load_config()
	return result.result().merged(changes, true)


# Ends the open fight as if it had gone like `changes`.
func _settle(changes: Dictionary) -> void:
	_colony.defence.phase = FullMeteorDefence.Phase.OVER
	_colony.settle_defence(_result(changes))


# --- the wave list ---

func test_wave_list_has_rocks_and_storms_on_the_agreed_days() -> void:
	var rocks: Array[int] = []
	var storms: Array[int] = []
	var kinds: Dictionary = FullMeteorDefence.load_config()["rocks"]
	for wave: Dictionary in _colony.config["waves"]["list"]:
		if wave["type"] != "debris":
			storms.append(int(wave["day"]))
		if wave["type"] == "storm":
			assert_bool(wave.has("rocks")).is_false()
			continue
		rocks.append(int(wave["day"]))
		assert_float(wave["seconds"]).is_between(18.0, 28.0)
		assert_int(int(wave["rocks"]["big"])).is_greater(0)
		assert_bool(wave["rocks"].has("fast")).is_equal(wave["day"] >= 14)
		assert_bool(wave["rocks"].has("capsule")).is_equal(wave["day"] >= 9)
		for kind: String in wave["rocks"]:
			assert_bool(kinds.has(kind)).is_true()
	assert_array(rocks).is_equal([3, 6, 9, 14, 17, 22, 25, 30])
	assert_array(storms).is_equal([10, 18, 26, 30])


# What the data says about a wave must reach the fight itself.
func test_pace_toughness_and_peak_of_the_data_reach_the_fight() -> void:
	# Arrange
	var entry: Dictionary = _colony.config["waves"]["list"].filter(func(wave: Dictionary) -> bool: return wave["day"] == 22.0)[0]
	_colony.defence_requested.connect(_accept)
	# Act
	_start_wave(22)
	# Assert
	var fight := _colony.defence
	for key: String in ["pace", "tough", "peak"]:
		assert_float(fight.wave.get(key, -1.0)).override_failure_message(key).is_equal(entry[key])
	fight.step(fight.config["countdown"] + 4.0)
	var big := fight.rocks.filter(func(rock: FullMeteorDefence.Rock) -> bool: return rock.kind == FullMeteorDefence.BIG)
	assert_array(big).is_not_empty()
	var rule: Dictionary = fight.config["rocks"]["big"]
	assert_int(big[0].hits).is_equal(int(rule["hits"] + entry["tough"]))
	assert_float(big[0].velocity.length()).is_greater_equal(rule["speed"][0] * entry["pace"] - 0.01)


func test_only_the_first_wave_gives_extra_energy_for_practice() -> void:
	_colony.defence_requested.connect(_accept)
	for day: int in [3, 6]:
		_start_wave(day)
		var fight := _colony.defence
		var plain := FullMeteorDefence.new()
		plain.configure(fight.config, {"rocks": {}}, 1, fight.spare_power, 0)
		assert_float(fight.recharge - plain.recharge).is_equal_approx(1.5 if day == 3 else 0.0, 0.001)
		_settle({})


# --- without a view ---

func test_wave_nobody_watches_is_settled_at_once_with_auto_fire() -> void:
	# Arrange
	var results: Array[Dictionary] = []
	_colony.defence_ended.connect(func(result: Dictionary) -> void: results.append(result))
	var hull := _h.integrity.current
	# Act
	_start_wave(22)
	# Assert
	assert_object(_colony.defence).is_null()
	assert_array(results).has_size(1)
	assert_bool(results[0]["used_auto"]).is_true()
	assert_float(_h.integrity.current).is_equal(hull - results[0]["hull_lost"])
	assert_int(_started[0]["breaches"]).is_equal(results[0]["breaches"].size())
	assert_int(results[0]["breaches"].size()).is_greater(1)
	# The breaches come one after the other, in the rooms of the forecast.
	_h.director.tick(0.1)
	assert_array(_h.jobs_of(FullCrisisKind.BREACH)).has_size(1)
	_h.director.tick(60.0)
	var rooms := _h.jobs_of(FullCrisisKind.BREACH).map(func(task: FullWorkTask) -> StringName: return task.room_id)
	assert_array(rooms).is_equal(results[0]["breaches"])
	for room_id: StringName in rooms:
		assert_bool(_started[0]["rooms"].has(room_id)).is_true()


func test_same_seed_settles_the_same_way() -> void:
	var results: Array[Dictionary] = []
	for i in 2:
		var h := HARNESS.new(self, 99)
		h.colony.defence_ended.connect(func(result: Dictionary) -> void: results.append(result))
		Events.day_started.emit(14)
		h.run_colony(20.1)
	assert_dict(results[0]).is_equal(results[1])


# --- with a view ---

func test_nothing_moves_until_the_view_settles_the_fight() -> void:
	# Arrange
	_colony.defence_requested.connect(_accept)
	_start_wave()
	var defence := _colony.defence
	assert_bool(_colony.is_defending()).is_true()
	assert_bool(defence.is_over()).is_false()
	assert_array(defence.wave["rooms"]).has_size(3)
	var clock := _colony.elapsed()
	var stocks := _colony.stocks.duplicate()
	# Act
	_h.run_colony(30.0)
	# Assert
	assert_float(_colony.elapsed()).is_equal(clock)
	assert_dict(_colony.stocks).is_equal(stocks)
	assert_array(_log).is_empty()
	# Act: a second answer changes nothing
	_settle({"breaches": [&"lab"]})
	_colony.settle_defence(_result({"hull_lost": 50}))
	# Assert
	assert_bool(_colony.is_defending()).is_false()
	assert_float(_h.integrity.current).is_equal(100.0)
	assert_array(_log).is_equal(["started", "settled"])
	_h.run_colony(1.0)
	assert_float(_colony.elapsed()).is_greater(clock)


func test_settling_books_hull_parts_food_and_breaches() -> void:
	# Arrange
	_colony.defence_requested.connect(_accept)
	_start_wave()
	_colony.stocks[&"parts"] = 10.0
	_colony.stocks[&"food"] = 4.0
	# Act
	_settle({"hull_lost": 4, "parts_spent": 6, "parts_gained": 5, "food_gained": 3, "breaches": [&"lab", &"garden", &"lab"]})
	# Assert
	assert_float(_h.integrity.current).is_equal(96.0)
	assert_float(_colony.stocks[&"parts"]).is_equal(9.0)
	assert_float(_colony.stocks[&"food"]).is_equal(7.0)
	_h.director.tick(0.1)
	assert_array(_h.jobs_of(FullCrisisKind.BREACH)).has_size(1)
	_h.director.tick(3.0)
	assert_array(_h.jobs_of(FullCrisisKind.BREACH)).has_size(2)
	_h.director.tick(3.0)
	assert_array(_h.jobs_of(FullCrisisKind.BREACH).map(func(task: FullWorkTask) -> StringName: return task.room_id)) \
		.is_equal([&"lab", &"garden", &"lab"])
	# The wave is over when the last breach is repaired, not before.
	_h.run_colony(0.2)
	assert_array(_log).not_contains(["ended"])
	for task: FullWorkTask in _h.jobs_of(FullCrisisKind.BREACH):
		_h.board.apply_work(task.id, 100.0)
	_h.run_colony(0.2)
	assert_array(_log).is_equal(["started", "settled", "ended"])


func test_perfect_fight_ends_the_wave_at_once() -> void:
	_colony.defence_requested.connect(_accept)
	_start_wave()
	_settle({})
	_h.run_colony(0.1)
	assert_array(_log).is_equal(["started", "settled", "ended"])
	assert_int(_started[0]["breaches"]).is_equal(0)


func test_view_that_gives_up_or_disappears_leaves_a_settled_fight() -> void:
	# Act: a view that asks to settle in the middle
	_colony.defence_requested.connect(_accept)
	_start_wave(3)
	_colony.defence.step(5.0)
	_colony.settle_defence(_colony.defence.result())
	assert_object(_colony.defence).is_null()
	assert_array(_log).contains(["settled"])
	_colony.defence_requested.disconnect(_accept)
	# Act: a view that is freed
	var views: Array[Node] = []
	_colony.defence_requested.connect(func(_defence: FullMeteorDefence, _wave: Dictionary) -> void:
		views.append(Node.new())
		add_child(views[-1])
		_colony.accept_defence(views[-1]))
	for day: int in [6, 9]:
		_start_wave(day)
		assert_bool(_colony.is_defending()).is_true()
		views[-1].free()
		await get_tree().process_frame
		assert_object(_colony.defence).is_null()
	assert_int(_log.count("settled")).is_equal(3)


func test_a_view_can_be_used_for_every_wave() -> void:
	var view: Node = auto_free(Node.new())
	add_child(view)
	_colony.defence_requested.connect(func(_defence: FullMeteorDefence, _wave: Dictionary) -> void: _colony.accept_defence(view))
	for day: int in [3, 6, 9]:
		_start_wave(day)
		_settle({})
	assert_int(_log.count("settled")).is_equal(3)
	assert_array(view.tree_exiting.get_connections()).is_empty()


# --- what the gun gets from the station ---

func test_gun_gets_spare_power_parts_and_upgrades() -> void:
	# Arrange
	_colony.defence_requested.connect(_accept)
	_h.ops.upgrades[&"twin"] = 1
	_h.ops.upgrades[&"charger"] = 1
	_h.built(&"solar", &"engine")
	_colony.stocks[&"parts"] = 13.0
	# Act
	_start_wave()
	# Assert
	var defence := _colony.defence
	assert_float(defence.spare_power).is_equal(_colony.power_supply - _colony.power_demand)
	assert_float(defence.spare_power).is_greater(0.0)
	assert_int(defence.parts).is_equal(int(_colony.stocks[&"parts"]))
	assert_int(defence.parts_room).is_equal(30)
	assert_int(defence.food_room).is_equal(20 - ceili(_colony.stocks[&"food"]))
	assert_int(defence.bolts_per_shot).is_equal(2)
	var rule: Dictionary = defence.config["gun"]
	assert_float(defence.recharge).is_equal_approx((rule["recharge"] + rule["recharge_per_spare"] * defence.spare_power) * 1.4, 0.001)


func test_storm_of_the_last_day_starts_after_the_fight() -> void:
	_colony.defence_requested.connect(_accept)
	_start_wave(30)
	assert_float(_colony.storm_left).is_equal(0.0)
	_settle({})
	assert_float(_colony.storm_left).is_equal(30.0)
	_h.run_colony(29.0)
	assert_array(_log).not_contains(["ended"])
	_h.run_colony(1.5)
	assert_array(_log).contains(["ended"])


func test_storm_alone_asks_for_no_fight() -> void:
	_colony.defence_requested.connect(func(_defence: FullMeteorDefence, _wave: Dictionary) -> void: _log.append("fight"))
	_start_wave(10)
	assert_array(_log).is_equal(["started"])


# --- the run ends ---

func test_run_that_ends_during_a_fight_drops_it() -> void:
	_colony.defence_requested.connect(_accept)
	_start_wave()
	# Act
	_h.cycle.lose(FullDayCycle.REASON_CONTACT)
	# Assert
	assert_object(_colony.defence).is_null()
	assert_array(_log).contains_exactly_in_any_order(["settled", "contact_lost"])
	_colony.settle_defence(_result({"hull_lost": 5}))
	assert_float(_h.integrity.current).is_equal(100.0)


func test_a_hull_lost_to_rocks_is_named_as_the_cause() -> void:
	# Arrange: an older crisis that would otherwise get the blame
	_colony.defence_requested.connect(_accept)
	_h.director.add_crisis(FullCrisisKind.BREACH, &"lab", 0.0)
	_h.director.tick(0.1)
	_h.integrity.apply_damage(_h.integrity.current - 5.0)
	_start_wave()
	assert_str(_colony.headline()).not_contains("debris field")
	# Act
	_settle({"hull_lost": 4})
	# Assert: the station survived, so its own problems count
	assert_str(_colony.headline()).not_contains("debris field")
	_start_wave()
	_settle({"hull_lost": 4})
	assert_array(_log).contains(["integrity_depleted"])
	assert_str(_colony.headline()).is_equal("Hull at 0 <- small rocks of the debris field")
	# The result screen adds up both fights, and tells what helps against rocks.
	_colony._built_types = {&"recycler": true, &"arm": true}
	assert_str("\n".join(FullColonyReport.lessons(_colony, false))).contains("Hull lost to small rocks: 8").contains("when rocks come")


func test_the_day_before_the_first_two_rock_waves_says_how_to_prepare() -> void:
	var words := "Rocks tomorrow"
	for row: Array in [[1, false], [2, true], [3, false], [5, true], [8, false]]:
		_h.cycle.current_day = row[0]
		for wave: Dictionary in _colony._waves:
			wave["started"] = wave["day"] <= row[0]
		var told := _colony.report(9).filter(func(line: Dictionary) -> bool: return line["text"].contains(words))
		assert_bool(not told.is_empty()).override_failure_message("day %d" % row[0]).is_equal(row[1])


func test_rocks_can_end_the_run_and_then_nothing_else_happens() -> void:
	_colony.defence_requested.connect(_accept)
	_h.integrity.apply_damage(97.0)
	_start_wave()
	# Act
	_settle({"hull_lost": 3, "breaches": [&"lab"]})
	# Assert
	assert_array(_log).contains(["integrity_depleted", "settled"])
	assert_array(_log).not_contains(["started"])
	assert_array(_h.jobs_of(FullCrisisKind.BREACH)).is_empty()
	assert_object(_colony.defence).is_null()
