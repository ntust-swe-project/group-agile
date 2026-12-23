# Issue #52: the colony as a whole: data, stocks, filth, contact, waves, hull
# patches, score and whole days with the shipped data.
extends GdUnitTestSuite

const HARNESS := preload("res://tests/unit/core/colony_harness.gd")
const STOCKS: Array[StringName] = [&"food", &"parts", &"waste", &"signal"]

var _h: HARNESS
var _colony: Colony
var _ended: Array = []


func before_test() -> void:
	_ended = []
	Events.game_ended.connect(_record_end)
	_h = HARNESS.new(self)
	_colony = _h.colony


func after_test() -> void:
	Events.game_ended.disconnect(_record_end)


func _record_end(won: bool, reason: StringName) -> void:
	_ended.append([won, reason])


func _antenna() -> Machine:
	return _colony.machine_at(&"bridge", 0)


# --- data file ---

func test_every_reference_in_the_data_file_exists() -> void:
	# Arrange
	var data := Colony.load_config()
	var map := StationMap.new()
	map.setup(StationMap.load_data())
	var machines: Dictionary = data["machines"]
	var stocks: Dictionary = data["caps"]
	# Assert
	assert_array(data["palette"]).contains_exactly_in_any_order(machines.keys())
	assert_array(data["default_priority"].map(func(kind: String) -> StringName: return StringName(kind))) \
		.contains_exactly_in_any_order(JobKind.ALL)
	for kind: StringName in JobKind.ALL:
		assert_bool(data["jobs"].has(String(kind))).is_true()
	for id: String in machines:
		var def: Dictionary = machines[id]
		for room_id: String in def.get("rooms", []) + ([def["home"]] if def.has("home") else []):
			assert_bool(map.has_room(StringName(room_id))).override_failure_message("%s: room %s" % [id, room_id]).is_true()
		if def.has("job"):
			assert_bool(data["jobs"].has(def["job"])).is_true()
		for key in ["in", "out", "home_out"]:
			for stock: String in def.get(key, {}):
				assert_bool(stocks.has(stock)).override_failure_message("%s: stock %s" % [id, stock]).is_true()
		if def.has("auto"):
			assert_bool(stocks.has(def["auto"]["stock"])).is_true()
		assert_bool(def.has("name") and def.has("good") and def.has("bad") and def["cost"] > 0).is_true()
	for entry: Array in data["start"]["machines"]:
		assert_bool(machines.has(entry[0]) and map.has_room(StringName(entry[1]))).is_true()
	for trait_id: String in data["traits"]:
		for kind: String in data["traits"][trait_id].get("kinds", []):
			assert_bool(JobKind.ALL.has(StringName(kind))).is_true()
	for person: Dictionary in data["newcomers"]["people"]:
		assert_bool(JobKind.ALL.has(StringName(person["specialty"]))).is_true()
	for goal: Dictionary in data["goals"]:
		for type: String in goal.get("built", []):
			assert_bool(machines.has(type)).is_true()
	for room_id: String in [data["core"]["room"], data["patch"]["first_room"], data["salvage"]["room"]]:
		assert_bool(map.has_room(StringName(room_id))).is_true()
	assert_float(data["jobs"]["breach"]["seconds"]).is_equal(StationMap.load_data()["task_work_seconds"])


# --- stocks ---

func test_begin_sets_stocks_machines_and_crew_from_the_data_file() -> void:
	assert_float(_colony.stocks[&"food"]).is_equal(5.0)
	assert_float(_colony.stocks[&"parts"]).is_equal(12.0)
	assert_array(_colony.machines).has_size(2)
	assert_int(_colony.crew.members.size()).is_equal(3)
	assert_float(_colony.power_supply).is_equal(6.0)
	assert_float(_colony.power_demand).is_equal(3.0)


func test_stock_stays_between_zero_and_its_cap_and_reports_the_real_change() -> void:
	assert_float(_colony.add_stock(&"food", 100.0, "job")).is_equal(15.0)
	assert_float(_colony.add_stock(&"food", -100.0, "job")).is_equal(-20.0)
	assert_float(_colony.add_stock(&"food", -1.0, "job")).is_equal(0.0)


func test_rate_ignores_building_and_gives_the_days_left() -> void:
	# Arrange: a full day passed without any event
	_colony._clock = 100.0
	_colony._flows.clear()
	# Act
	_colony.add_stock(&"parts", -6.0, "build")
	_colony.add_stock(&"food", -2.0, "meal")
	# Assert
	assert_float(_colony.net_per_day(&"parts")).is_equal(0.0)
	assert_float(_colony.days_left(&"parts")).is_equal(INF)
	assert_float(_colony.net_per_day(&"food")).is_equal(-2.0)
	assert_float(_colony.days_left(&"food")).is_equal(1.5)
	_colony._clock = 161.0
	assert_float(_colony.net_per_day(&"food")).is_equal(0.0)


func test_crew_without_parts_and_recycler_salvages_a_part() -> void:
	# Arrange
	_colony.stocks[&"parts"] = 0.0
	# Act
	_h.run(40.0)
	# Assert
	assert_float(_colony.stocks[&"parts"]).is_greater_equal(1.0)


func test_only_one_salvage_job_is_open_and_none_with_enough_parts() -> void:
	_h.run_colony(5.0)
	assert_array(_h.jobs_of(JobKind.SALVAGE)).has_size(1)
	_h.board.apply_work(_h.jobs_of(JobKind.SALVAGE)[0].id, 100.0)
	_colony.stocks[&"parts"] = 20.0
	_h.run_colony(1.0)
	assert_array(_h.jobs_of(JobKind.SALVAGE)).is_empty()


func test_waiting_salvage_leaves_the_list_once_there_are_enough_parts() -> void:
	# Arrange: a part of the work is done, but nobody holds the job
	_h.run_colony(0.1)
	_h.jobs_of(JobKind.SALVAGE)[0].progress = 5.0
	# Act
	_colony.stocks[&"parts"] = 20.0
	_h.run_colony(0.1)
	# Assert
	assert_array(_h.jobs_of(JobKind.SALVAGE)).is_empty()
	_colony.stocks[&"parts"] = 19.0
	_h.run_colony(0.1)
	assert_array(_h.jobs_of(JobKind.SALVAGE)).has_size(1)


# --- filth, wear and crises ---

func test_filth_causes_faults_where_most_machines_stand() -> void:
	# Arrange
	_h.built(&"recycler", &"garden", 1).mode = Machine.Mode.OFF
	_colony.stocks[&"waste"] = 19.0
	# Act: 1 per 30 s, and nobody repairs
	for i in 310:
		_colony.stocks[&"waste"] = 19.0
		_colony.tick(0.1)
		_h.director.tick(0.1)
	# Assert
	var active: Array = _h.director.active_crises.values()
	assert_array(active).has_size(1)
	assert_that(active[0].room_id).is_equal(&"garden")
	assert_that(active[0].kind).is_equal(CrisisKind.MALFUNCTION)


func test_four_built_machines_wear_out_one_fault_a_day() -> void:
	# Arrange
	_h.director.curve.latest_start_day_fraction = 0.8
	_h.built(&"solar", &"engine", 0)
	Events.day_started.emit(2)
	assert_dict(_h.director.next_crisis()).is_empty()
	_h.built(&"solar", &"engine", 1)
	# Act
	Events.day_started.emit(3)
	# Assert: announced like any crisis
	assert_that(_h.director.next_crisis()["kind"]).is_equal(CrisisKind.MALFUNCTION)


func test_repaired_breach_leaves_waste_and_costs_a_part() -> void:
	# Arrange
	var parts: float = _colony.stocks[&"parts"]
	var waste: float = _colony.stocks[&"waste"]
	_h.break_room(CrisisKind.BREACH, &"lab")
	# Act
	_h.board.apply_work(_h.jobs_of(CrisisKind.BREACH)[0].id, 100.0)
	# Assert
	assert_float(_colony.stocks[&"parts"]).is_equal(parts - 1.0)
	assert_float(_colony.stocks[&"waste"]).is_equal(waste + 1.0)


func test_repair_by_an_arm_counts_as_a_fixed_crisis_and_says_so() -> void:
	# Arrange
	var texts := []
	_h.built(&"arm", &"lab")
	_h.tire_everyone()
	_h.run_colony(0.1)
	_h.break_room(CrisisKind.MALFUNCTION, &"lab")
	_colony.feedback.connect(func(_room: StringName, _slot: int, text: String, _good: bool) -> void: texts.append(text))
	# Act: 6 s of work, no colonist near
	_h.run_colony(8.0)
	# Assert
	assert_dict(_h.director.active_crises).is_empty()
	assert_dict(_h.ops.repairs).is_empty()
	assert_int(_colony.crises_fixed).is_equal(1)
	assert_array(texts).contains(["FIXED BY ARM"])


func test_run_opens_calmly_and_loses_no_crisis() -> void:
	# Arrange / Act
	var station := HARNESS.new(self, 21, true)
	var pending: Array = station.director._pending
	# Assert
	assert_int(pending.size()).is_equal(2)
	assert_float(pending[0][0]).is_greater_equal(_colony.config["start"]["quiet_seconds"])


func test_run_seed_decides_the_upgrade_offers() -> void:
	# Arrange: whatever the dice of StationOps were set to before
	var offers := []
	for round in 2:
		var station := HARNESS.new(self, 99)
		station.ops.rng.seed = 1000 + round
		station.colony._begun = false
		station.colony.machines.clear()
		station.board.job_finished.disconnect(station.colony._on_job_finished)
		station.colony.begin()
		station.ops._on_day_ended(3)
		offers.append(station.ops.offer.duplicate())
	# Assert
	assert_array(offers[0]).has_size(3)
	assert_array(offers[0]).is_equal(offers[1])


func test_colony_scales_crisis_damage_with_its_data() -> void:
	# Arrange
	var colony: Colony = auto_free(Colony.new())
	colony.auto_tick = false
	colony.config = Colony.load_config()
	colony.config["crisis_damage"] = 0.5
	colony.ops = _h.ops
	add_child(colony)
	# Act
	colony.begin()
	# Assert
	assert_float(_h.ops.damage_scale(&"lab")).is_equal(0.5)


# --- hull patches ---

func test_patch_respects_keep_parts_and_works_where_the_last_breach_was() -> void:
	# Arrange
	_h.break_room(CrisisKind.BREACH, &"lab")
	_h.integrity.apply_damage(20.0)
	var hull := _h.integrity.current
	_colony.stocks[&"parts"] = 10.0
	# Act / Assert: keep 8 plus 3 for the patch
	_h.run_colony(0.1)
	assert_array(_h.jobs_of(JobKind.PATCH)).is_empty()
	_colony.set_keep_parts(6)
	_h.run_colony(0.1)
	assert_float(_colony.stocks[&"parts"]).is_equal(7.0)
	var patch: WorkTask = _h.jobs_of(JobKind.PATCH)[0]
	assert_that(patch.room_id).is_equal(&"lab")
	_h.board.apply_work(patch.id, 100.0)
	assert_float(_h.integrity.current).is_equal(hull + 3.0)
	assert_int(_colony.patches_done).is_equal(1)


# A hull below 94 and parts for one patch, but nobody who would take the job.
func _waiting_patch() -> WorkTask:
	_h.integrity.apply_damage(20.0)
	_colony.stocks[&"parts"] = 12.0
	_h.run_colony(0.1)
	assert_float(_colony.stocks[&"parts"]).is_equal(9.0)
	return _h.jobs_of(JobKind.PATCH)[0]


func test_waiting_patch_gives_its_parts_back_when_more_are_saved() -> void:
	_waiting_patch()
	_colony.set_keep_parts(12)
	_h.run_colony(0.1)
	assert_array(_h.jobs_of(JobKind.PATCH)).is_empty()
	assert_float(_colony.stocks[&"parts"]).is_equal(12.0)


func test_waiting_patch_gives_its_parts_back_when_the_hull_is_whole() -> void:
	_waiting_patch()
	_h.integrity.repair(50.0)
	_h.run_colony(0.1)
	assert_array(_h.jobs_of(JobKind.PATCH)).is_empty()
	assert_float(_colony.stocks[&"parts"]).is_equal(12.0)


func test_patch_that_was_begun_or_taken_is_not_called_off() -> void:
	# Arrange
	var patch := _waiting_patch()
	_colony.set_keep_parts(12)
	# Act / Assert
	patch.claimed_by = 0
	_h.run_colony(0.1)
	assert_array(_h.jobs_of(JobKind.PATCH)).is_equal([patch])
	patch.claimed_by = -1
	patch.progress = 3.0
	_h.run_colony(0.1)
	assert_array(_h.jobs_of(JobKind.PATCH)).is_equal([patch])


func test_no_patch_takes_the_parts_for_the_machine_the_player_is_placing() -> void:
	# Arrange: 11 parts are enough for a patch, but not for this machine
	_colony.config["machines"]["arm"]["cost"] = 12
	_h.integrity.apply_damage(20.0)
	_colony.stocks[&"parts"] = 11.0
	_colony.saving_for = &"arm"
	# Act / Assert
	_h.run_colony(0.1)
	assert_array(_h.jobs_of(JobKind.PATCH)).is_empty()
	_colony.saving_for = &""
	_h.run_colony(0.1)
	assert_array(_h.jobs_of(JobKind.PATCH)).has_size(1)


func test_no_patch_above_94_and_hull_never_exceeds_its_maximum() -> void:
	_h.integrity.apply_damage(5.0)
	_h.run_colony(0.1)
	assert_array(_h.jobs_of(JobKind.PATCH)).is_empty()
	_h.integrity.repair(50.0)
	assert_float(_h.integrity.current).is_equal(100.0)


func test_repair_does_not_revive_a_lost_station() -> void:
	_h.integrity.apply_damage(100.0)
	_h.integrity.repair(50.0)
	assert_float(_h.integrity.current).is_equal(0.0)


# --- contact ---

func test_contact_at_zero_loses_after_90_seconds_not_after_89() -> void:
	# Arrange
	_antenna().mode = Machine.Mode.OFF
	_colony.stocks[&"signal"] = 0.0
	# Act / Assert
	for i in 89:
		_colony.tick(1.0)
	assert_array(_ended).is_empty()
	_colony.tick(1.0)
	assert_array(_ended).is_equal([[false, DayCycle.REASON_CONTACT]])


func test_contact_coming_back_resets_the_countdown() -> void:
	_colony.stocks[&"signal"] = 0.0
	_h.run_colony(10.0)
	_colony.add_stock(&"signal", 12.0, "job")
	_h.run_colony(0.1)
	assert_float(_colony.contact_lost_for).is_equal(0.0)


func test_low_contact_stops_supply_and_forecast() -> void:
	# Arrange
	_h.director.add_crisis(CrisisKind.BREACH, &"lab", 5.0)
	assert_dict(_h.ops.forecast()).is_not_empty()
	# Act / Assert
	_colony.stocks[&"signal"] = 39.0
	Events.day_ended.emit(3)
	assert_array(_h.ops.offer).is_empty()
	_colony.stocks[&"signal"] = 24.0
	assert_dict(_h.ops.forecast()).is_empty()
	_colony.stocks[&"signal"] = 40.0
	var parts: float = _colony.stocks[&"parts"]
	Events.day_ended.emit(6)
	assert_array(_h.ops.offer).is_not_empty()
	assert_float(_colony.stocks[&"parts"]).is_equal(parts + 4.0)


# --- waves ---

func test_wave_is_announced_two_days_ahead_with_its_floor() -> void:
	_h.cycle.current_day = 3
	assert_dict(_colony.next_wave()).is_empty()
	_h.cycle.current_day = 4
	var wave := _colony.next_wave()
	assert_int(wave["day"]).is_equal(6)
	assert_that(wave["type"]).is_equal(&"debris")
	assert_array(["Upper floor", "Lower floor"]).contains([wave["floor"]])


func test_debris_breaches_the_announced_floor_and_ends_when_repaired() -> void:
	# Arrange
	var over := []
	_colony.wave_ended.connect(func(wave: Dictionary) -> void: over.append(wave["day"]))
	_h.cycle.current_day = 6
	var wave := _colony.next_wave()
	Events.day_started.emit(6)
	# Act: starts at second 20, two breaches 3 s apart
	for i in 240:
		_h.director.tick(0.1)
		_colony.tick(0.1)
	# Assert
	var breaches: Array = _h.jobs_of(CrisisKind.BREACH)
	assert_array(breaches).has_size(2)
	for task: WorkTask in breaches:
		assert_bool(wave["rooms"].has(task.room_id)).is_true()
	assert_array(over).is_empty()
	for task: WorkTask in breaches:
		_h.board.apply_work(task.id, 100.0)
	_colony.tick(0.1)
	assert_array(over).is_equal([6])


# Starts the storm of day 10 and stops right after its first tick.
func _start_storm() -> void:
	Events.day_started.emit(10)
	_h.run_colony(20.1)


func test_storm_stops_solar_power_for_its_time() -> void:
	# Arrange
	var solar := _h.built(&"solar", &"engine")
	_h.run_colony(0.1)
	assert_float(_colony.power_supply).is_equal(10.0)
	# Act / Assert
	_start_storm()
	assert_float(_colony.power_supply).is_equal(6.0)
	assert_str(solar.reason).is_equal("STORM")
	_h.run_colony(30.1)
	assert_float(_colony.power_supply).is_equal(10.0)


func test_storm_costs_contact_only_with_a_powered_antenna() -> void:
	# Arrange
	var before: float = _colony.stocks[&"signal"]
	var decay := 14.0 / 60.0 * 20.1
	# Act / Assert: off is safe
	_antenna().mode = Machine.Mode.OFF
	_start_storm()
	assert_float(_colony.stocks[&"signal"]).is_equal_approx(before - decay, 0.1)


func test_storm_hits_a_powered_antenna() -> void:
	var before: float = _colony.stocks[&"signal"]
	# Longer than one message takes, so it is still sending when the storm comes
	_colony.config["machines"]["antenna"]["cycle_seconds"] = 100.0
	_start_storm()
	assert_float(_colony.stocks[&"signal"]).is_equal_approx(before - 14.0 / 60.0 * 20.1 - 25.0, 0.1)


func test_storm_hits_an_antenna_that_waits_for_crew() -> void:
	# Arrange: the message is ready, so the antenna draws no power
	_h.tire_everyone()
	_h.run_colony(21.0)
	assert_int(_antenna().state).is_equal(Machine.State.READY)
	var before: float = _colony.stocks[&"signal"]
	# Act
	_start_storm()
	# Assert
	assert_float(_colony.stocks[&"signal"]).is_equal_approx(before - 14.0 / 60.0 * 20.1 - 25.0, 0.1)


func test_storm_spares_an_antenna_in_a_room_that_is_down() -> void:
	var before: float = _colony.stocks[&"signal"]
	_h.break_room(CrisisKind.BREACH, &"bridge")
	_start_storm()
	assert_float(_colony.stocks[&"signal"]).is_equal_approx(before - 14.0 / 60.0 * 20.1, 0.1)


# --- texts and score ---

func test_headline_names_an_open_crisis_at_any_hull_and_who_comes() -> void:
	# Arrange
	_h.break_room(CrisisKind.BREACH, &"bridge")
	assert_float(_h.integrity.current).is_greater(99.0)
	assert_str(_colony.headline()).starts_with("Breach in Bridge: forecast offline <- nobody is free")
	# Act
	_h.board.tick(0.0)
	# Assert
	assert_str(_colony.headline()).contains("is on ")
	_h.break_room(CrisisKind.MALFUNCTION, &"lab")
	assert_str(_colony.headline()).starts_with("Breach in Bridge: forecast offline, and 1 more <- ")


func test_headline_says_when_everybody_is_too_tired_or_an_arm_does_it() -> void:
	# Arrange
	for colonist: Colonist in _h.colonists.colonists:
		colonist.rest_now()
	_h.break_room(CrisisKind.MALFUNCTION, &"lab")
	assert_str(_colony.headline()).contains("<- everyone is asleep or too tired")
	# Act
	_h.built(&"arm", &"lab")
	_h.run_colony(0.1)
	# Assert
	assert_str(_colony.headline()).contains("<- the service arm is on it")


func test_each_order_is_taught_once_when_it_would_help() -> void:
	# Arrange
	_h.break_room(CrisisKind.BREACH, &"bridge")
	_h.board.tick(0.0)
	# Act / Assert
	assert_str(_colony.headline()).contains("TIP: click the room")
	_h.ops.toggle_focus(&"bridge")
	assert_str(_colony.headline()).contains("TIP: right click the room to seal it")
	_h.ops.order_seal(&"garden")
	assert_str(_colony.headline()).not_contains("TIP")
	_h.break_room(CrisisKind.BREACH, &"lab")
	assert_str(_colony.headline()).contains("TIP: press Q")
	_h.ops.order_overtime()
	assert_str(_colony.headline()).not_contains("TIP")


func test_headline_is_never_steady_with_a_damaged_hull() -> void:
	# Arrange: every goal met, no wave in sight
	_colony.config["goals"] = []
	assert_str(_colony.headline()).is_equal("All systems steady")
	# Act
	_h.integrity.apply_damage(45.0)
	_colony.stocks[&"parts"] = 5.0
	# Assert
	assert_str(_colony.headline()).is_equal("Hull at 55 <- no spare parts to patch it: you save 8 for building")


func test_low_hull_line_names_the_power_cut_too() -> void:
	# Arrange
	_h.integrity.apply_damage(70.0)
	_h.built(&"recycler", &"lab").mode = Machine.Mode.ON
	_h.break_room(CrisisKind.BREACH, &"engine")
	# Act: 3 power for a grow bed, an antenna and a recycler
	_h.run_colony(0.1)
	# Assert
	assert_str(_colony.headline()).is_equal("Hull at 30 <- Breach in Engine <- 1 machine without power <- Engine is down")


func test_goal_stays_in_the_second_line_during_a_crisis() -> void:
	_h.break_room(CrisisKind.BREACH, &"lab")
	var lines := _colony.report(2)
	assert_str(lines[0]["tag"]).is_equal(ColonyReport.PROBLEM)
	assert_dict(lines[1]).is_equal({"tag": ColonyReport.GOAL, "text": _colony.config["goals"][0]["text"]})


func test_goal_waits_while_its_machine_is_being_built() -> void:
	# Arrange
	assert_array(_colony.current_goal()["built"]).is_equal(["recycler"])
	# Act
	_colony.place(&"recycler", &"storage", 0)
	# Assert: no second one is asked for
	assert_str(_colony.headline()).is_equal("The crew is building the Recycler: watch it rise")
	assert_array(_colony.current_goal()["built"]).is_empty()


func test_power_goal_only_shows_when_power_is_nearly_used_up() -> void:
	# Arrange
	_h.built(&"recycler", &"storage")
	_h.built(&"arm", &"storage", 1)
	_h.run_colony(0.1)
	assert_float(_colony.installed_use()).is_equal(7.0)
	assert_array(_colony.current_goal()["built"]).contains(["burner"])
	# Act: 2 of 6 are free again
	_colony.set_mode(_colony.machine_at(&"storage", 0).id, Machine.Mode.OFF)
	_colony.set_mode(_antenna().id, Machine.Mode.OFF)
	# Assert
	assert_array(_colony.current_goal()["built"]).is_equal(["bunk"])


func test_storm_forecast_tells_to_switch_the_antenna_off() -> void:
	# Arrange
	_h.cycle.current_day = 9
	assert_str(_colony.headline()).contains("ANTENNA OFF")
	# Act
	_colony.set_mode(_antenna().id, Machine.Mode.OFF)
	# Assert
	assert_str(_colony.headline()).ends_with("The antenna is off, so it is safe")


func test_lessons_name_the_worst_room_and_one_thing_to_try() -> void:
	# Arrange
	_h.break_room(CrisisKind.BREACH, &"lab")
	for i in 100:
		_h.director.tick(0.1)
	# Act / Assert
	var told := "\n".join(ColonyReport.lessons(_colony, false))
	var lost := roundi(10.0 * 0.5 * float(_colony.config["crisis_damage"]))
	assert_str(told).contains("Most hull lost in: Lab %d" % lost).contains("Next time: build a RECYCLER first")
	_h.built(&"recycler", &"storage")
	_h.built(&"arm", &"storage", 1)
	assert_str("\n".join(ColonyReport.lessons(_colony, false))).contains("SEAL it")
	assert_str("\n".join(ColonyReport.lessons(_colony, true))).not_contains("Next time")

func test_headline_shows_the_first_goal_when_all_is_well() -> void:
	_h.run_colony(1.0)
	assert_str(_colony.headline()).is_equal(_colony.config["goals"][0]["text"])
	_h.built(&"recycler", &"storage")
	assert_str(_colony.headline()).is_equal(_colony.config["goals"][1]["text"])


func test_headline_follows_the_cause_back_to_the_engine() -> void:
	# Arrange: everyone hungry, engine down, antenna before the grow bed
	_colony.stocks[&"food"] = 0.0
	_h.board.priority_order.erase(JobKind.UPLINK)
	_h.board.priority_order.push_front(JobKind.UPLINK)
	_h.break_room(CrisisKind.BREACH, &"engine")
	_h.built(&"recycler", &"lab").mode = Machine.Mode.ON
	_h.board.priority_order.erase(JobKind.RECYCLE)
	_h.board.priority_order.push_front(JobKind.RECYCLE)
	# Act
	_h.run_colony(16.0)
	_colony.machine_at(&"garden", 0).reason = "NO POWER"
	# Assert
	assert_str(_colony.headline()).is_equal("1 of 3 crew are hungry <- Grow bed NO POWER <- Engine is down")


func test_score_counts_what_is_left_for_a_win_and_only_days_for_a_loss() -> void:
	# Arrange
	for member in _colony.crew.members:
		member.mood = 100.0
	_colony.stocks[&"signal"] = 100.0
	# Assert: 50 + 20 + 15 + 10 + 5 x 3/5
	assert_int(_colony.final_score(true, 30)).is_equal(98)
	assert_int(_colony.final_score(false, 15)).is_equal(23)
	assert_int(_colony.final_score(false, 0)).is_equal(0)


func test_labour_compares_wanted_work_with_what_the_crew_can_give() -> void:
	# Arrange
	_colony._clock = 100.0
	_colony._flows.clear()
	# Act
	_colony.place(&"recycler", &"storage", 0)
	# Assert: 12 s to build; 3 people x 60 s x 6 / (6 + 3), the runner tires slower
	assert_float(_colony.labour().x).is_equal(12.0)
	assert_float(_colony.labour().y).is_between(120.0, 130.0)


# --- whole days ---

func test_same_seed_gives_the_same_station_on_day_five() -> void:
	# Arrange / Act
	var results := []
	for round in 2:
		var station := HARNESS.new(self, 99, true)
		station.colony.place(&"recycler", &"storage", 0)
		station.run(240.0)
		var state := STOCKS.map(func(stock: StringName) -> float: return station.colony.stocks[stock])
		state.append(station.integrity.current)
		results.append(state)
		# Later rounds share the Events bus, so silence this one.
		for system: Node in [station.colonists, station.board, station.director, station.ops, station.colony]:
			system._ended = true
	# Assert
	assert_array(results[0]).is_equal(results[1])


func test_work_in_the_priority_room_is_faster() -> void:
	# Arrange
	var usual: float = _h.ops.repair_speed(0, JobKind.GROW, &"garden")
	_h.ops.toggle_focus(&"garden")
	# Act
	var speed: float = _h.ops.repair_speed(0, JobKind.GROW, &"garden")
	# Assert
	assert_float(speed).is_equal_approx(usual * _h.ops.config["priority_room_speed"], 0.001)
	assert_float(_h.ops.repair_speed(0, JobKind.GROW, &"lab")).is_equal(usual)


func test_break_lifts_the_mood_of_those_it_sends_to_bed() -> void:
	# Arrange
	var tired: Crew.Member = _h.colony.crew.members[0]
	var fresh: Crew.Member = _h.colony.crew.members[1]
	tired.mood = 40.0
	fresh.mood = 40.0
	_h.colonists.colonists[0].fatigue = 60.0
	# Act
	_h.ops.order_break()
	# Assert
	assert_float(tired.mood).is_equal(40.0 + _h.ops.config["orders"]["break"]["mood"])
	assert_float(fresh.mood).is_equal(40.0)


func test_mood_never_rises_above_its_maximum() -> void:
	_h.colony.cheer_up(0, 500.0)
	assert_float(_h.colony.crew.members[0].mood).is_equal(100.0)


func test_station_without_a_colony_keeps_the_old_rules() -> void:
	# Arrange
	_h.board.colony = null
	_h.ops.colony = null
	_h.tire_everyone(80.0)
	# Act
	_h.board.tick(0.0)
	# Assert: nobody goes to bed early and a crisis takes its default time
	for colonist: Colonist in _h.colonists.colonists:
		assert_int(colonist.state).is_equal(Colonist.State.IDLE)
	var id: int = _h.board.add_task(CrisisKind.BREACH, &"lab")
	assert_float(_h.board.find_task(id).work_seconds).is_equal(_h.board.task_work_seconds)
	# Assert: the priority room only changes the order, and a break is only sleep
	var usual: float = _h.ops.repair_speed(0, CrisisKind.BREACH, &"lab")
	_h.ops.focus_room = &"lab"
	assert_float(_h.ops.repair_speed(0, CrisisKind.BREACH, &"lab")).is_equal(usual)
	assert_bool(_h.ops.order_break()).is_true()


func test_nothing_moves_before_the_colony_begins() -> void:
	var colony: Colony = auto_free(Colony.new())
	colony.auto_tick = false
	add_child(colony)
	colony.tick(1.0)
	assert_dict(colony.stocks).is_empty()
	assert_str(colony.headline()).is_empty()
