# Issue #52: meals, mood, breakdowns, traits, skills and newcomers.
extends GdUnitTestSuite

const HARNESS := preload("res://tests/full_mode/unit/core/colony_harness.gd")

var _h: HARNESS
var _colony: FullColony
var _crew: FullCrew


func before_test() -> void:
	_h = HARNESS.new(self)
	_colony = _h.colony
	_crew = _colony.crew
	# Traits are dealt by seed; the tests want ordinary people.
	for member in _crew.members:
		member.trait_id = &""


func test_setup_deals_a_different_trait_to_everyone_and_repeats_for_a_seed() -> void:
	# Arrange
	var traits := []
	for round in 2:
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var crew := FullCrew.new()
		crew.setup(_colony.config, 3, rng)
		traits.append(crew.members.map(func(member: FullCrew.Member) -> StringName: return member.trait_id))
	# Assert
	assert_array(traits[0]).is_equal(traits[1])
	for id: StringName in traits[0]:
		assert_int(traits[0].count(id)).is_equal(1)


func test_meal_costs_food_and_leaves_waste() -> void:
	# Arrange
	var waste: float = _colony.stocks[&"waste"]
	# Act: the first meal is due after 15 s
	_crew.tick(15.0, _colony)
	# Assert
	assert_float(_colony.stocks[&"food"]).is_equal(4.0)
	assert_float(_colony.stocks[&"waste"]).is_equal(waste + 2.0)
	assert_bool(_crew.members[0].hungry).is_false()


func test_missed_meal_slows_work_and_shows_as_a_mood_cause_until_fed() -> void:
	# Arrange
	var before := _colony.work_scale(0, FullJobKind.GROW)
	_colony.stocks[&"food"] = 0.0
	# Act
	_crew.tick(15.0, _colony)
	# Assert
	assert_bool(_crew.members[0].hungry).is_true()
	assert_float(_colony.work_scale(0, FullJobKind.GROW)).is_equal_approx(before * 0.7, 0.001)
	assert_array(_h.cause_texts(0)).contains(["Hungry"])
	_colony.stocks[&"food"] = 5.0
	_crew.tick(60.0, _colony)
	assert_array(_h.cause_texts(0)).not_contains(["Hungry"])


func test_every_further_missed_meal_makes_hunger_worse_up_to_its_limit() -> void:
	# Arrange
	var before := _colony.work_scale(0, FullJobKind.GROW)
	_colony.stocks[&"food"] = 0.0
	# Act / Assert
	for meals in [1, 2, 3]:
		_crew.tick(15.0 if meals == 1 else 60.0, _colony)
		_crew.members[0].mood = 60.0
		var level := mini(meals, 2)
		assert_float(_colony.work_scale(0, FullJobKind.GROW)).is_equal_approx(before * pow(0.7, level), 0.001)
		assert_array(_h.cause_texts(0)).contains(["Hungry" if level == 1 else "Starving"])
	_colony.stocks[&"food"] = 5.0
	_crew.tick(60.0, _colony)
	assert_int(_crew.members[0].missed_meals).is_equal(0)


func test_food_dorm_and_hull_show_as_mood_causes() -> void:
	_colony.stocks[&"food"] = 10.0
	assert_array(_h.cause_texts(0)).contains_exactly(["Plenty of food"])
	_h.break_room(FullCrisisKind.MALFUNCTION, &"dorm")
	_h.integrity.apply_damage(65.0)
	assert_array(_h.cause_texts(0)).contains_exactly(["Damaged dorm", "Hull is failing", "Plenty of food"])


func test_two_people_on_offer_never_share_a_picture() -> void:
	for round in 40:
		_colony.newcomer_offer = []
		Events.day_ended.emit(5)
		assert_array(_colony.newcomer_offer).has_size(2)
		assert_float(_colony.newcomer_offer[0]["sprite"]).is_not_equal(_colony.newcomer_offer[1]["sprite"])
		_colony.choose_newcomer(-1)


func test_filth_and_overtime_show_as_mood_causes() -> void:
	assert_array(_h.cause_texts(0)).is_empty()
	_colony.stocks[&"waste"] = 19.0
	_h.ops.order_overtime()
	assert_array(_h.cause_texts(0)).contains_exactly(["Filthy station", "Overtime"])
	assert_float(_crew.mood_target(0, _colony)).is_equal(60.0 - 15.0 - 20.0)


func test_trait_can_cancel_a_cause() -> void:
	_crew.members[0].trait_id = &"thrill_seeker"
	_h.ops.order_overtime()
	assert_float(_crew.mood_target(0, _colony)).is_equal(60.0)
	assert_float(_crew.mood_target(1, _colony)).is_equal(40.0)


func test_mood_moves_slowly_towards_its_target() -> void:
	_crew.tick(2.0, _colony)
	assert_float(_crew.members[0].mood).is_equal(69.0)


func test_powered_lounge_lifts_the_mood_target() -> void:
	_h.built(&"lounge", &"dorm")
	_h.run_colony(0.1)
	assert_float(_crew.mood_target(0, _colony)).is_equal(75.0)


func test_breakdown_sends_to_bed_for_its_time_and_ends_with_a_better_mood() -> void:
	# Arrange
	_crew.members[0].mood = 14.0
	_colony.stocks[&"food"] = 0.0
	_crew.members[0].hungry = true
	# Act
	_h.run(1.0)
	# Assert
	var ava: FullColonist = _h.colonists.colonists[0]
	assert_bool(ava.is_down()).is_true()
	assert_int(ava.state).is_equal(FullColonist.State.RESTING)
	# Rested long before, but it stays in bed until the 40 s are over
	_h.run(38.0)
	assert_bool(ava.is_down()).is_true()
	_h.run(2.0)
	assert_bool(ava.is_down()).is_false()
	assert_float(_crew.members[0].mood).is_between(33.0, 35.0)


func test_everyone_broken_down_at_once_loses_the_run() -> void:
	# Arrange
	var reasons := []
	var on_end := func(_won: bool, reason: StringName) -> void: reasons.append(reason)
	Events.game_ended.connect(on_end)
	for member in _crew.members:
		member.mood = 10.0
	# Act
	_h.run(1.0)
	Events.game_ended.disconnect(on_end)
	# Assert
	assert_array(reasons).is_equal([FullDayCycle.REASON_COLONISTS])


func test_every_sixth_job_of_a_kind_teaches_a_level_up_to_three() -> void:
	var before := _crew.work_scale(0, FullJobKind.RECYCLE)
	for i in 5:
		_crew.record_job(0, FullJobKind.RECYCLE)
	assert_float(_crew.work_scale(0, FullJobKind.RECYCLE)).is_equal(before)
	_crew.record_job(0, FullJobKind.RECYCLE)
	assert_float(_crew.work_scale(0, FullJobKind.RECYCLE)).is_equal_approx(before * 1.15, 0.001)
	assert_float(_crew.work_scale(0, FullJobKind.GROW)).is_equal(before)
	for i in 100:
		_crew.record_job(0, FullJobKind.RECYCLE)
	assert_int(_crew.skill_level(0, FullJobKind.RECYCLE)).is_equal(3)


func test_breach_repair_is_half_speed_without_parts() -> void:
	var before := _colony.work_scale(0, FullCrisisKind.BREACH)
	_colony.stocks[&"parts"] = 0.0
	assert_float(_colony.work_scale(0, FullCrisisKind.BREACH)).is_equal(before * 0.5)
	assert_float(_colony.work_scale(0, FullCrisisKind.MALFUNCTION)).is_equal(before)


func test_accepted_newcomer_becomes_the_fourth_colonist_with_a_profile() -> void:
	# Arrange
	Events.day_ended.emit(5)
	assert_array(_colony.newcomer_offer).has_size(2)
	var person := _colony.newcomer_offer[1]
	# Act
	_colony.choose_newcomer(1)
	_h.run(0.1)
	# Assert
	assert_array(_colony.newcomer_offer).is_empty()
	assert_int(_h.colonists.colonists.size()).is_equal(4)
	assert_str(_h.colonists.colonists[3].display_name).is_equal(person["name"])
	assert_str(_h.ops.specialty(3)).is_equal(person["specialty"])
	assert_that(_crew.members[3].trait_id).is_equal(person["trait_id"])
	# Three beds for four people
	assert_array(_h.cause_texts(0)).contains(["Not enough beds"])


func test_declined_newcomer_gives_parts() -> void:
	Events.day_ended.emit(5)
	_colony.choose_newcomer(-1)
	assert_float(_colony.stocks[&"parts"]).is_equal(18.0)
	assert_int(_crew.members.size()).is_equal(3)


func test_nobody_asks_on_other_days_without_contact_or_with_a_full_crew() -> void:
	Events.day_ended.emit(4)
	assert_array(_colony.newcomer_offer).is_empty()
	_colony.stocks[&"signal"] = 29.0
	Events.day_ended.emit(5)
	assert_array(_colony.newcomer_offer).is_empty()
	_colony.stocks[&"signal"] = 60.0
	_crew.add_member(&"")
	_crew.add_member(&"")
	Events.day_ended.emit(11)
	assert_array(_colony.newcomer_offer).is_empty()
