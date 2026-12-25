# Meteor defence: one fight as pure simulation. Rocks, bolts, energy, the blast,
# combos, auto-fire and the result, with the shipped numbers.
extends GdUnitTestSuite

const LEFT := &"dorm"
const MIDDLE := &"bridge"
const RIGHT := &"engine"
const FRAME := 1.0 / 60.0

var _config: Dictionary


func before_test() -> void:
	_config = FullMeteorDefence.load_config()


# A fight past its countdown, with `rocks` still to come.
func _fight(rocks: Dictionary = {}, run_seed: int = 1, spare: float = 0.0, parts: int = 10, upgrades: Dictionary = {}) -> FullMeteorDefence:
	var defence := FullMeteorDefence.new()
	var wave := {"rocks": rocks, "seconds": 20, "rooms": [LEFT, MIDDLE, RIGHT]}
	defence.configure(_config, wave, run_seed, spare, parts, upgrades)
	# Something harmless far away keeps an empty fight going.
	_add(defence, FullMeteorDefence.GOLD, Vector2(100, 60), Vector2(1, 0), -1)
	defence.step(_config["countdown"])
	defence.take_events()
	return defence


func _add(defence: FullMeteorDefence, kind: StringName, at: Vector2, velocity: Vector2, section: int) -> FullMeteorDefence.Rock:
	var dice := RandomNumberGenerator.new()
	var rock := defence._new_rock(kind, dice)
	rock.at = at
	rock.velocity = velocity
	rock.section = section
	rock.target = Vector2(at.x, defence.hull_y) if section >= 0 else Vector2(1960, at.y)
	defence._enter(rock)
	return rock


func _shoot_at(defence: FullMeteorDefence, at: Vector2) -> void:
	defence.aim(at)
	defence.set_firing(true)
	defence.step(FRAME)
	defence.set_firing(false)


func _of(events: Array[Dictionary], type: StringName) -> Array:
	return events.filter(func(event: Dictionary) -> bool: return event["type"] == type)


func _wave_list() -> Array:
	return FullColony.load_config()["waves"]["list"].filter(func(wave: Dictionary) -> bool: return wave.has("rocks"))


# --- the same fight again ---

# Somebody who sweeps across the sky, taps and uses the blast.
func _played(run_seed: int, frame: float) -> Array:
	var defence := FullMeteorDefence.new()
	var wave: Dictionary = _wave_list()[-1].duplicate()
	wave["rooms"] = [LEFT, MIDDLE, RIGHT]
	defence.configure(_config, wave, run_seed, 4.0, 12)
	var time := 0.0
	var log: Array[Dictionary] = []
	while not defence.is_over():
		# Input changes every half second, at the same moments at any frame rate.
		var beat := roundi(time * 60.0) / 30
		defence.aim(Vector2(960.0 + 800.0 * sin(beat), 300))
		defence.set_firing(beat % 3 != 0)
		if roundi(time * 60.0) % 360 == 0:
			defence.blast(Vector2(600 + 40 * beat % 700, 400))
		defence.step(frame)
		time += frame
		log.append_array(defence.take_events())
	return [log, defence.result()]


func test_same_seed_and_inputs_give_the_same_fight() -> void:
	var first := _played(11, FRAME)
	assert_array(first).is_equal(_played(11, FRAME))
	assert_int(first[0].size()).is_greater(40)
	assert_array(_played(12, FRAME)[0]).is_not_equal(first[0])


func test_ten_or_sixty_frames_a_second_give_the_same_fight() -> void:
	assert_array(_played(11, 0.1)).is_equal(_played(11, FRAME))


func test_view_can_draw_between_two_steps() -> void:
	var defence := _fight()
	defence.step(0.005)
	assert_float(defence.lag).is_equal_approx(0.005, 0.0001)
	defence.step(0.005)
	assert_float(defence.lag).is_equal_approx(0.01 - 1.0 / 120.0, 0.0001)


# --- bolts ---

func test_no_bolt_tunnels_through_a_fast_rock_at_ten_frames_a_second() -> void:
	# Arrange: bolts that move three rocks far in one substep, at the smallest rock
	_config["gun"]["bolt_speed"] = 24000.0
	for i in 40:
		var defence := _fight()
		var at := Vector2(200 + 40 * i, 60 + 11 * i)
		var rock := _add(defence, FullMeteorDefence.FAST, at, Vector2(30 - i, 560), 1)
		# Act
		defence.aim(defence.lead_point(rock))
		defence.set_firing(true)
		defence.step(0.1)
		# Assert
		assert_bool(rock.alive).override_failure_message("missed the rock from %s" % at).is_false()


func test_a_bolt_flies_and_needs_a_lead() -> void:
	var defence := _fight()
	var aimed := _add(defence, FullMeteorDefence.FAST, Vector2(300, 100), Vector2(500, 0), 1)
	_shoot_at(defence, aimed.at)
	defence.step(1.0)
	assert_bool(aimed.alive).is_true()
	aimed.at = Vector2(300, 100)
	_shoot_at(defence, defence.lead_point(aimed))
	defence.step(0.2)
	assert_bool(aimed.alive).is_true()  # Still on its way.
	defence.step(0.8)
	assert_bool(aimed.alive).is_false()


func test_barrel_never_points_into_the_hull() -> void:
	var defence := _fight()
	for at: Vector2 in [Vector2(0, 1080), Vector2(960, 1080), Vector2(1920, 1080), Vector2(1920, 801)]:
		defence.aim(at)
		assert_float(defence.direction().y).is_less(0.0)
	defence.aim(Vector2(0, 1080))
	assert_float(defence.direction().x).is_less(-0.9)
	defence.aim(Vector2(1920, 1080))
	assert_float(defence.direction().x).is_greater(0.9)


# --- energy and spare power ---

func test_trigger_fires_six_times_a_second_until_the_energy_is_gone() -> void:
	# Arrange
	_config["gun"]["recharge"] = 0.0
	var defence := _fight()
	defence.aim(Vector2(960, 0))
	defence.set_firing(true)
	# Act / Assert
	defence.step(0.99)
	assert_array(_of(defence.take_events(), &"shot")).has_size(6)
	assert_float(defence.energy).is_equal(defence.energy_max - 6.0)
	defence.step(4.0)
	var events := defence.take_events()
	assert_array(_of(events, &"shot")).has_size(int(defence.energy_max) - 6)
	assert_int(_of(events, &"empty").size()).is_between(3, 8)


func test_spare_power_sets_the_recharge() -> void:
	var rule: Dictionary = _config["gun"]
	for row: Array in [
		[-3.0, rule["recharge_deficit"]], [0.0, rule["recharge"]],
		[6.0, rule["recharge"] + 6.0 * rule["recharge_per_spare"]],
		[99.0, rule["recharge"] + rule["spare_max"] * rule["recharge_per_spare"]],
	]:
		var defence := _fight({}, 1, row[0])
		assert_float(defence.recharge).is_equal_approx(row[1], 0.001)
		defence.energy = 0.0
		defence.step(2.0)
		assert_float(defence.energy).is_equal_approx(minf(2.0 * row[1], defence.energy_max), 0.05)


func test_upgrades_double_the_bolts_and_speed_up_the_recharge() -> void:
	var defence := _fight({}, 1, 0.0, 10, {"bolts": 2, "recharge": 1.4})
	assert_float(defence.recharge).is_equal_approx(_config["gun"]["recharge"] * 1.4, 0.001)
	var big := _add(defence, FullMeteorDefence.BIG, Vector2(960, 300), Vector2.ZERO, 1)
	_shoot_at(defence, big.at)
	assert_array(defence.bolts).has_size(2)
	assert_float(defence.energy).is_equal_approx(defence.energy_max - 1.0, 0.05)
	defence.step(0.6)
	# Two hits, but one pull of the trigger.
	assert_int(big.hits_left).is_equal(1)
	assert_int(defence.combo).is_equal(1)


# --- rocks ---

func test_leaks_cost_what_the_rock_is_in_the_room_under_it() -> void:
	# Arrange
	var defence := _fight()
	_add(defence, FullMeteorDefence.BIG, Vector2(1500, 780), Vector2(0, 200), 2)
	_add(defence, FullMeteorDefence.BIG, Vector2(200, 700), Vector2(0, 200), 0)
	_add(defence, FullMeteorDefence.SMALL, Vector2(900, 780), Vector2(0, 200), 1)
	_add(defence, FullMeteorDefence.FAST, Vector2(900, 780), Vector2(0, 200), 1)
	# Act
	defence.step(1.5)
	# Assert: gold is still up there and never lands
	var leaks := _of(defence.take_events(), &"leak")
	assert_array(leaks).has_size(4)
	assert_int(leaks.filter(func(leak: Dictionary) -> bool: return leak["breach"]).size()).is_equal(2)
	assert_array(defence.result()["breaches"]).is_equal([RIGHT, LEFT])
	assert_int(defence.result()["hull_lost"]).is_equal(2)


func test_big_rock_takes_three_hits_gives_a_part_and_breaks_in_two() -> void:
	# Arrange
	var defence := _fight({"big": 1})
	while defence.rocks.size() < 2:
		defence.step(FRAME)
	var big: FullMeteorDefence.Rock = defence.rocks[1]
	big.at = Vector2(960, 300)
	big.velocity = Vector2(0, 10)
	# Act
	defence.aim(big.at)
	defence.set_firing(true)
	defence.step(0.4)  # Three bolts; a fourth would hit a piece.
	defence.set_firing(false)
	defence.step(0.6)
	# Assert
	var events := defence.take_events()
	assert_array(_of(events, &"hit").map(func(event: Dictionary) -> int: return event["hits_left"])).is_equal([2, 1])
	assert_array(_of(events, &"burst")).has_size(1)
	assert_int(defence.parts).is_equal(11)
	var pieces := defence.rocks.filter(func(rock: FullMeteorDefence.Rock) -> bool: return rock.is_piece)
	assert_array(pieces).has_size(2)
	assert_float(signf(pieces[0].velocity.x)).is_not_equal(signf(pieces[1].velocity.x))
	assert_int(defence.result()["big_stopped"]).is_equal(1)
	assert_int(defence.rocks_left()).is_equal(2)


func test_gold_drifts_across_and_harms_nobody() -> void:
	var defence := _fight({"gold": 2})
	defence.rocks[0].alive = false
	while not defence.is_over():
		defence.step(0.1)
	var result := defence.result()
	assert_int(result["gold_total"]).is_equal(2)
	assert_int(result["hull_lost"]).is_equal(0)
	assert_array(result["breaches"]).is_empty()
	assert_str(result["judgement"]).is_equal("Perfect")


func test_capsule_lands_with_food_as_far_as_there_is_room() -> void:
	for room: int in [20, 2, 0]:
		var defence := _fight()
		defence.food_room = room
		_add(defence, FullMeteorDefence.CAPSULE, Vector2(900, 800), Vector2(0, 170), 1)
		defence.step(0.5)
		assert_int(_of(defence.take_events(), &"landed")[0]["food"]).is_equal(mini(room, 3))
		assert_int(defence.result()["capsule_landed"]).is_equal(1)
		assert_int(defence.result()["food_gained"]).is_equal(mini(room, 3))
		assert_int(defence.result()["hull_lost"]).is_equal(0)


func test_capsule_shot_down_brings_nothing_and_costs_nothing() -> void:
	var defence := _fight()
	var capsule := _add(defence, FullMeteorDefence.CAPSULE, Vector2(960, 400), Vector2(0, 10), 1)
	_shoot_at(defence, capsule.at)
	defence.step(0.5)
	assert_array(_of(defence.take_events(), &"capsule_lost")).has_size(1)
	var result := defence.result()
	assert_int(result["food_gained"] + result["parts_gained"] + result["hull_lost"] + result["rocks_destroyed"]).is_equal(0)


# --- blast ---

func test_blast_costs_parts_and_reaches_everything_in_its_radius() -> void:
	# Arrange
	var defence := _fight({}, 1, 0.0, 7)
	var big := _add(defence, FullMeteorDefence.BIG, Vector2(500, 400), Vector2(0, 10), 0)
	var small := _add(defence, FullMeteorDefence.SMALL, Vector2(620, 400), Vector2(0, 10), 0)
	var far := _add(defence, FullMeteorDefence.SMALL, Vector2(900, 400), Vector2(0, 10), 1)
	# Act
	assert_bool(defence.blast(Vector2(500, 420))).is_true()
	# Assert: ground to dust, so no pieces; the big one gave a part
	assert_array([big.alive, small.alive, far.alive]).is_equal([false, false, true])
	assert_int(defence.parts).is_equal(7 - 3 + 1)
	assert_int(defence.rocks_left()).is_equal(1)
	assert_int(_of(defence.take_events(), &"blast")[0]["rocks"]).is_equal(2)
	assert_int(defence.result()["parts_spent"]).is_equal(3)


func test_blast_is_refused_while_charging_and_without_parts() -> void:
	var defence := _fight({}, 1, 0.0, 5)
	assert_that(defence.blast_problem()).is_equal(&"")
	assert_bool(defence.blast(Vector2(500, 400))).is_true()
	assert_bool(defence.blast(Vector2(500, 400))).is_false()
	defence.parts = 3
	defence.step(1.9)
	assert_that(defence.blast_problem()).is_equal(FullMeteorDefence.REFUSED_WAIT)
	defence.step(0.2)
	defence.parts = 2
	assert_bool(defence.blast(Vector2(500, 400))).is_false()
	assert_array(_of(defence.take_events(), &"refused").map(func(event: Dictionary) -> StringName: return event["reason"])) \
		.is_equal([FullMeteorDefence.REFUSED_WAIT, FullMeteorDefence.REFUSED_PARTS])
	assert_int(defence.parts).is_equal(2)
	assert_int(defence.result()["parts_spent"]).is_equal(3)


func test_nothing_can_be_fired_during_the_countdown() -> void:
	var defence := FullMeteorDefence.new()
	defence.configure(_config, {"rocks": {"big": 1}, "seconds": 20, "rooms": [LEFT, MIDDLE, RIGHT]}, 1, 0.0, 10)
	defence.set_firing(true)
	defence.step(_config["countdown"] - 0.1)
	assert_bool(defence.blast(Vector2(500, 400))).is_false()
	assert_array(defence.take_events()).is_empty()
	defence.step(0.2)
	assert_array(_of(defence.take_events(), &"go")).has_size(1)


# --- combo and the limits of the loot ---

func test_ten_hits_in_a_row_give_a_part_and_a_wasted_bolt_ends_the_row() -> void:
	# Arrange
	_config["rocks"]["big"]["hits"] = 100
	_config["gun"]["energy"] = 99
	var defence := _fight()
	var big := _add(defence, FullMeteorDefence.BIG, Vector2(960, 300), Vector2.ZERO, 1)
	# Act
	defence.aim(big.at)
	defence.set_firing(true)
	while defence.combo < 10:
		defence.step(FRAME)
	# Assert
	assert_int(defence.parts).is_equal(11)
	assert_int(_of(defence.take_events(), &"combo")[0]["count"]).is_equal(10)
	defence.aim(Vector2(300, 300))
	defence.step(1.5)
	assert_int(defence.combo).is_equal(0)
	assert_int(defence.best_combo).is_greater_equal(10)
	assert_array(_of(defence.take_events(), &"combo_lost")).has_size(1)


func test_bolts_on_the_way_when_the_rock_breaks_do_not_end_the_row() -> void:
	var defence := _fight()
	var small := _add(defence, FullMeteorDefence.SMALL, Vector2(960, 60), Vector2.ZERO, 1)
	defence.aim(small.at)
	defence.set_firing(true)
	defence.step(0.4)
	defence.set_firing(false)
	defence.step(1.5)
	assert_bool(small.alive).is_false()
	assert_int(defence.result()["shots"]).is_equal(3)
	assert_int(defence.combo).is_equal(1)
	# A moment later it is a wasted bolt like any other.
	_shoot_at(defence, small.at)
	defence.step(1.0)
	assert_int(defence.combo).is_equal(0)


func test_loot_stops_at_the_limit_of_the_wave_and_of_the_stock() -> void:
	for row: Array in [[10, 30, int(_config["parts_max"])], [28, 30, 2], [30, 30, 0]]:
		var defence := _fight({}, 1, 0.0, row[0])
		defence.parts_room = row[1]
		for i in 5:
			defence._damage(_add(defence, FullMeteorDefence.GOLD, Vector2(500, 100), Vector2(1, 0), -1), 2, Vector2.ZERO, false)
		assert_int(defence.result()["parts_gained"]).is_equal(row[2])
		assert_int(defence.parts).is_equal(row[0] + row[2])


# --- auto-fire ---

func test_auto_fire_stops_about_45_percent_of_the_big_rocks_in_every_wave() -> void:
	for wave: Dictionary in _wave_list():
		wave["rooms"] = [LEFT, MIDDLE, RIGHT]
		var big := 0
		var stopped := 0
		for i in 60:
			var defence := FullMeteorDefence.new()
			defence.configure(_config, wave, i, 2.0, 10)
			defence.finish()
			var result := defence.result()
			big += result["big_total"]
			stopped += result["big_stopped"]
			assert_int(result["best_combo"]).is_equal(0)
			assert_int(result["parts_spent"]).is_equal(0)
			assert_int(result["big_total"]).is_equal(result["big_stopped"] + result["breaches"].size())
			assert_bool(result["used_auto"]).is_true()
		assert_float(float(stopped) / big).override_failure_message("day %d: %d of %d" % [wave["day"], stopped, big]).is_between(0.33, 0.57)


func test_the_gun_aims_itself_only_while_auto_fire_is_on() -> void:
	var defence := _fight()
	defence.auto_fire = true
	defence.aim(Vector2(5, 5))
	assert_vector(defence.aim_at).is_not_equal(Vector2(5, 5))
	defence.auto_fire = false
	defence.aim(Vector2(5, 5))
	assert_vector(defence.aim_at).is_equal(Vector2(5, 5))


# --- the shape of a wave ---

func test_every_wave_opens_calmly_peaks_with_two_big_rocks_and_ends_in_time() -> void:
	for wave: Dictionary in _wave_list():
		wave["rooms"] = [LEFT, MIDDLE, RIGHT]
		for i in 20:
			var defence := FullMeteorDefence.new()
			defence.configure(_config, wave, i, 0.0, 10)
			var arrivals: Array = []
			while not defence.is_over():
				defence.step(1.0 / 120.0)
				for event in _of(defence.take_events(), &"incoming"):
					if event["kind"] == FullMeteorDefence.BIG:
						arrivals.append([snappedf(defence.elapsed, 0.01), event["section"]])
			assert_float(arrivals[0][0]).is_less(3.0)
			if arrivals.size() > 2:
				var pairs := range(1, arrivals.size()).filter(func(k: int) -> bool:
					return arrivals[k][0] == arrivals[k - 1][0] and arrivals[k][1] != arrivals[k - 1][1])
				assert_array(pairs).override_failure_message("day %d seed %d: %s" % [wave["day"], i, arrivals]).is_not_empty()
			# The largest group is exactly as large as the data says, and it is not the first.
			var peak := mini(int(wave.get("peak", 2)), arrivals.size() - 1)
			var groups: Array[int] = []
			for k in arrivals.size():
				if k == 0 or arrivals[k][0] - arrivals[k - 1][0] > 1.0:
					groups.append(0)
				groups[-1] += 1
				# Never two on top of each other.
				assert_bool(k > 0 and arrivals[k] == arrivals[k - 1]).is_false()
			assert_int(groups[0]).is_equal(1)
			if peak > 0:
				assert_int(groups.max()).is_equal(peak)
			assert_float(defence.elapsed).is_between(18.0, 28.0)


func _planned(wave: Dictionary, run_seed: int) -> FullMeteorDefence:
	wave["rooms"] = [LEFT, MIDDLE, RIGHT]
	var defence := FullMeteorDefence.new()
	defence.configure(_config, wave, run_seed, 0.0, 10)
	return defence


func test_the_peak_is_announced_and_has_a_rest_before_it() -> void:
	for wave: Dictionary in _wave_list():
		for i in 20:
			var defence := _planned(wave, i)
			var told: Array = []
			var arrivals: Array = []
			while not defence.is_over():
				defence.step(1.0 / 120.0)
				for event in defence.take_events():
					if event["type"] == &"peak":
						told.append([defence.elapsed, event["count"]])
					elif event["type"] == &"incoming":
						arrivals.append([defence.elapsed, event["kind"]])
			assert_array(told).has_size(1)
			assert_int(told[0][1]).is_equal(int(wave.get("peak", 2)))
			var peak: float = told[0][0] + FullMeteorDefence.PEAK_WARNING
			var together := arrivals.filter(func(entry: Array) -> bool: return entry[1] == FullMeteorDefence.BIG and absf(entry[0] - peak) < 1.5)
			assert_int(together.size()).is_greater_equal(told[0][1])
			var early := arrivals.filter(func(entry: Array) -> bool:
				return entry[1] in [FullMeteorDefence.SMALL, FullMeteorDefence.FAST] and entry[0] > peak - 1.95 and entry[0] < peak - 0.05)
			assert_array(early).override_failure_message("day %d seed %d: %s before %s" % [wave["day"], i, early, peak]).is_empty()


func test_a_wave_without_a_peak_still_has_all_its_big_rocks() -> void:
	var defence := _planned({"rocks": {"big": 4}, "seconds": 20, "peak": 0}, 1)
	assert_int(defence.result()["big_total"]).is_equal(4)


func test_the_gun_never_hides_where_a_rock_lands_or_the_capsule() -> void:
	for wave: Dictionary in _wave_list():
		for i in 40:
			for entry: Array in _planned(wave, i)._plan:
				var rock: FullMeteorDefence.Rock = entry[1]
				if rock.kind == FullMeteorDefence.CAPSULE:
					assert_int(rock.section).is_not_equal(1)
				if rock.section == 1:
					assert_float(absf(rock.target.x - 960.0)).is_between(190.0, 260.0)
					# It comes from its own side of the barrel.
					assert_float((rock.at.x - 960.0) * signf(rock.target.x - 960.0)).is_greater(180.0)


func test_the_capsule_keeps_clear_of_the_big_rocks() -> void:
	var close := 0
	var all := 0
	for wave: Dictionary in _wave_list():
		for i in 40:
			var plan := _planned(wave, i)._plan.map(func(entry: Array) -> FullMeteorDefence.Rock: return entry[1])
			for capsule: FullMeteorDefence.Rock in plan.filter(func(rock: FullMeteorDefence.Rock) -> bool: return rock.kind == FullMeteorDefence.CAPSULE):
				all += 1
				for big: FullMeteorDefence.Rock in plan.filter(func(rock: FullMeteorDefence.Rock) -> bool: return rock.kind == FullMeteorDefence.BIG):
					close += int(FullMeteorDefence.new()._nearest_pass(capsule, big) < capsule.radius + big.radius)
	assert_int(all).is_equal(240)
	assert_int(close).override_failure_message("%d of %d capsules cross a big rock" % [close, all]).is_less_equal(2)


func test_the_number_of_rocks_left_never_rises() -> void:
	var defence := _planned(_wave_list()[-1], 5)
	defence.step(_config["countdown"])
	var before := defence.rocks_left()
	assert_int(before).is_equal(6 + 4 + 3 * 10)
	while not defence.is_over():
		var big := defence.rocks.filter(func(rock: FullMeteorDefence.Rock) -> bool: return rock.kind == FullMeteorDefence.BIG and rock.at.y > 300.0)
		if not big.is_empty():
			defence._damage(big[0], 9, big[0].at, false)
			defence._sweep()
		defence.step(FRAME)
		assert_int(defence.rocks_left()).is_less_equal(before)
		before = defence.rocks_left()
	assert_int(before).is_equal(0)


func test_tough_wave_needs_more_hits_and_a_blast_leaves_a_crack() -> void:
	# Arrange
	var defence := FullMeteorDefence.new()
	defence.configure(_config, {"rocks": {"big": 1}, "seconds": 20, "rooms": [LEFT, MIDDLE, RIGHT], "pace": 1.5, "tough": 1}, 1, 0.0, 10)
	while defence.rocks.is_empty():
		defence.step(FRAME)
	var big: FullMeteorDefence.Rock = defence.rocks[0]
	assert_int(big.hits_left).is_equal(4)
	big.at.y = 300.0
	# Act
	defence.blast(big.at)
	# Assert
	assert_int(big.hits_left).is_equal(1)
	defence._damage(big, 1, big.at, false)
	# The pieces do not get the pace of the wave.
	var fastest: float = _config["rocks"]["small"]["speed"][1]
	assert_array(defence.rocks.filter(func(rock: FullMeteorDefence.Rock) -> bool: return rock.is_piece)).has_size(2)
	for piece in defence.rocks.filter(func(rock: FullMeteorDefence.Rock) -> bool: return rock.is_piece):
		assert_float(piece.velocity.length()).is_less_equal(fastest + 0.01)


func test_untouched_wave_lets_every_big_rock_through() -> void:
	var defence := _fight({"big": 4, "small": 5}, 3)
	defence.rocks[0].alive = false
	while not defence.is_over():
		defence.step(0.1)
	var result := defence.result()
	assert_array(result["breaches"]).has_size(4)
	assert_int(result["hull_lost"]).is_equal(5)
	assert_str(result["judgement"]).is_equal("Hammered")
