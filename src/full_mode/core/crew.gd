## What the crew eats, how it feels and what it has learned (issue #52).
##
## Pure logic next to [FullColonist], which owns walking, fatigue and sleep. Index
## in [member members] = index in the Colonists node. Numbers come from `crew`
## and `traits` in colony.json.
class_name FullCrew
extends RefCounted


## One person's needs, mood and experience.
class Member:
	## Key in `traits` of colony.json.
	var trait_id: StringName
	## 0 to 100; drifts towards [method FullCrew.mood_target].
	var mood: float
	## True from a missed meal until the next one eaten.
	var hungry: bool = false
	## Meals missed in a row; every one makes hunger worse, up to `hungry_levels`.
	var missed_meals: int = 0
	## Seconds of breakdown left; 0 = fine.
	var breakdown_left: float = 0.0
	## Seconds until the next meal.
	var next_meal: float
	## Job kind -> jobs finished.
	var jobs_done: Dictionary = {}


## Everyone, in Colonists order.
var members: Array[Member] = []

var _config: Dictionary
var _traits: Dictionary
# Traits nobody has yet; newcomers draw from here.
var _deck: Array[StringName] = []


## Creates [param count] members and deals each a different trait with
## [param rng]. [param config] is the whole of colony.json.
func setup(config: Dictionary, count: int, rng: RandomNumberGenerator) -> void:
	_config = config["crew"]
	_traits = config["traits"]
	members.clear()
	_deck.clear()
	for id: String in _traits:
		_deck.insert(rng.randi_range(0, _deck.size()), StringName(id))
	for i in count:
		add_member(draw_trait())


## Takes a trait nobody has yet; empty when all are dealt.
func draw_trait() -> StringName:
	return _deck.pop_front() if not _deck.is_empty() else &""


## Puts a trait back that was offered but not taken.
func return_trait(trait_id: StringName) -> void:
	if trait_id != &"":
		_deck.append(trait_id)


## Adds one member with [param trait_id] and the starting mood.
func add_member(trait_id: StringName) -> void:
	var member := Member.new()
	member.trait_id = trait_id
	member.mood = _config["mood_start"]
	# Staggered, so meals do not all fall in the same second.
	member.next_meal = fmod(_config["meal_stagger"] * members.size(), _config["meal_every"]) + _config["first_meal"]
	members.append(member)


## Advances meals, mood and breakdowns by [param delta] seconds. Food and waste
## go through [method FullColony.add_stock].
func tick(delta: float, colony: FullColony) -> void:
	for i in members.size():
		var member := members[i]
		member.next_meal -= delta
		while member.next_meal <= 0.0:
			member.next_meal += _config["meal_every"]
			_eat(i, colony)
		var step: float = _config["mood_per_second"] * delta
		member.mood = move_toward(member.mood, mood_target(i, colony), step)
		if member.breakdown_left > 0.0:
			member.breakdown_left = maxf(0.0, member.breakdown_left - delta)
			if member.breakdown_left == 0.0:
				member.mood = _config["breakdown_mood"]
		elif member.mood <= _config["breakdown_at"]:
			member.breakdown_left = _config["breakdown_seconds"]


## Work speed of member [param index] on a [param kind] job: trait, skill,
## hunger and mood. 1.0 = normal.
func work_scale(index: int, kind: StringName) -> float:
	var member := members[index]
	var perk := trait_of(index)
	var scale: float = perk.get("work", 1.0)
	if perk.get("kinds", []).has(String(kind)):
		scale *= perk["kind_speed"]
	scale *= 1.0 + _config["skill_step"] * skill_level(index, kind)
	if member.hungry:
		scale *= pow(_config["hungry_work"], _hunger_level(member))
	if member.mood < _config["strained_below"]:
		scale *= _config["strained_work"]
	elif member.mood > _config["inspired_above"]:
		scale *= _config["inspired_work"]
	return scale


## Levels learned in [param kind], 0 to `skill_max`.
func skill_level(index: int, kind: StringName) -> int:
	return mini(int(_config["skill_max"]), int(members[index].jobs_done.get(kind, 0)) / int(_config["skill_jobs"]))


## Counts one finished [param kind] job for member [param index].
func record_job(index: int, kind: StringName) -> void:
	var done := members[index].jobs_done
	done[kind] = done.get(kind, 0) + 1


## Trait entry (name, text, numbers) of member [param index]; {} without one.
func trait_of(index: int) -> Dictionary:
	return _traits.get(String(members[index].trait_id), {})


## Mood member [param index] drifts towards: the base plus every listed cause.
func mood_target(index: int, colony: FullColony) -> float:
	var target: float = _config["mood_base"]
	for cause in mood_causes(index, colony):
		target += cause["amount"]
	return clampf(target, 0.0, 100.0)


## Everything that moves the mood target away from its base right now, as
## {text: String, amount: float}, in no particular order.
func mood_causes(index: int, colony: FullColony) -> Array[Dictionary]:
	var causes: Array[Dictionary] = []
	var amounts: Dictionary = _config["mood"]
	var perk := trait_of(index)
	if members[index].hungry:
		var level := _hunger_level(members[index])
		causes.append({"text": "Hungry" if level == 1 else "Starving", "amount": amounts["hungry"] * level})
	if colony.is_filthy():
		causes.append({"text": "Filthy station", "amount": amounts["filthy"]})
		_add_trait_cause(causes, perk, "filthy_mood")
	if colony.is_overtime():
		causes.append({"text": "Overtime", "amount": amounts["overtime"]})
		_add_trait_cause(causes, perk, "overtime_mood")
	if colony.stocks["signal"] < colony.config["signal"]["no_contact_below"]:
		causes.append({"text": "No word from Earth", "amount": amounts["no_contact"]})
	if perk.has("signal_mood") and colony.stocks["signal"] > perk["signal_above"]:
		_add_trait_cause(causes, perk, "signal_mood")
	if colony.colonists != null and colony.colonists.dorm_has_unresolved_crisis():
		causes.append({"text": "Damaged dorm", "amount": amounts["dorm_damaged"]})
	if colony.station_integrity != null and colony.station_integrity.current < _config["fear_below_hull"]:
		causes.append({"text": "Hull is failing", "amount": amounts["hull_failing"]})
	if not members[index].hungry and colony.stocks["food"] >= _config["well_fed_from"]:
		causes.append({"text": "Plenty of food", "amount": amounts["well_fed"]})
	if members.size() > colony.beds():
		causes.append({"text": "Not enough beds", "amount": amounts["crowded"]})
	var comfort := colony.comfort()
	if comfort > 0.0:
		causes.append({"text": "Lounge", "amount": comfort})
	return causes


## Average mood, 0 to 100; 0 without crew.
func average_mood() -> float:
	var total := 0.0
	for member in members:
		total += member.mood
	return total / members.size() if not members.is_empty() else 0.0


func _eat(index: int, colony: FullColony) -> void:
	var food: float = _config["meal_food"] * trait_of(index).get("eat", 1.0)
	var fed: bool = colony.stocks["food"] >= food
	members[index].hungry = not fed
	members[index].missed_meals = 0 if fed else members[index].missed_meals + 1
	if fed:
		colony.add_stock(&"food", -food, "meal")
		colony.add_stock(&"waste", _config["meal_waste"], "meal")
	colony.meal_eaten.emit(index, fed)


# At least 1 for anyone hungry, also when a test only sets the flag.
func _hunger_level(member: Member) -> int:
	return clampi(member.missed_meals, 1, int(_config["hungry_levels"]))


func _add_trait_cause(causes: Array[Dictionary], perk: Dictionary, key: String) -> void:
	if perk.has(key):
		causes.append({"text": perk["name"], "amount": perk[key]})
