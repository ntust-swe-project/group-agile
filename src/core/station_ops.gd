## The `StationOps` node of Main (prototype for issue #52): everything the player
## can decide besides the task priority order, and what each room is good for.
##
## The player still never commands a colonist (VISION 3.2). They can
## - mark one room as the priority room: free colonists take its tasks first;
## - switch on "by specialty": a specialist looks at their own kind of task first;
## - give station orders that recharge: overtime, take a break, seal a room;
## - pick one of three upgrades every few days.
## A room with an unresolved crisis stops doing its job until it is fixed
## (`room_effects` in the data file), so which room is hit matters.
##
## Other systems ask this node for multipliers ([method repair_speed],
## [method damage_scale]) and work unchanged without it. All numbers live in
## [constant CONFIG_PATH]. Tests set [member auto_tick] to false.
class_name StationOps
extends Node

const CONFIG_PATH := "res://assets/data/station_ops.json"
const PANEL := preload("res://src/ui/ops_panel.gd")
const OVERTIME := &"overtime"
const BREAK := &"break"
const SEAL := &"seal"
const ORDERS: Array[StringName] = [OVERTIME, BREAK, SEAL]

## Three upgrade ids to choose from; answer with [method choose_upgrade].
signal upgrade_offered(ids: Array[StringName])
## The player gave [param order].
signal ordered(order: StringName)
## A colonist finished a repair in [param room_id].
signal repaired(index: int, room_id: StringName)

## Set by Main before the first frame.
var colonists: Node
## Set by Main before the first frame.
var crisis_director: Node
## Set by Main before the first frame.
var day_cycle: Node
## Set by Main before the first frame.
var station_integrity: Node
## Set by Main before the first frame.
var task_board: Node
## Contents of [constant CONFIG_PATH].
var config: Dictionary
## When true the node ticks itself in _process.
var auto_tick: bool = true
## Room whose tasks come first, or empty.
var focus_room: StringName = &""
## When true, specialists look at their own kind of task first.
var by_specialty: bool = false
## Upgrade id -> level.
var upgrades: Dictionary = {}
## Upgrades on offer right now; empty when none.
var offer: Array[StringName] = []
## Colonist index -> repairs finished.
var repairs: Dictionary = {}
## Picks the upgrade offers; seed it for a repeatable run.
var rng := RandomNumberGenerator.new()

var _cooldowns: Dictionary = {}
var _overtime_left: float = 0.0
# Room id -> seconds left sealed.
var _sealed: Dictionary = {}
var _ended: bool = false


func _ready() -> void:
	if config.is_empty():
		config = load_config()
	for order in ORDERS:
		_cooldowns[order] = 0.0
	Events.day_ended.connect(_on_day_ended)
	Events.game_ended.connect(_on_game_ended)
	set_process(auto_tick and not config.is_empty())
	if auto_tick and not config.is_empty():
		var panel := PANEL.new()
		panel.ops = self
		add_child(panel)


## Reads the data file; reports with push_error and returns {} when it is broken.
static func load_config(path: String = CONFIG_PATH) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_error("StationOps: %s is missing or not a JSON object" % path)
		return {}
	return data


func _process(delta: float) -> void:
	tick(delta)


## Advances cooldowns and timed orders, then hands every colonist its multipliers.
func tick(delta: float) -> void:
	if _ended:
		return
	var recharge := delta * _stat("cooldown")
	for order in ORDERS:
		_cooldowns[order] = maxf(0.0, _cooldowns[order] - recharge)
	_overtime_left = maxf(0.0, _overtime_left - delta)
	for room_id: StringName in _sealed.keys():
		_sealed[room_id] -= delta
		if _sealed[room_id] <= 0.0:
			_sealed.erase(room_id)
	if colonists == null:
		return
	for i in colonists.colonists.size():
		var colonist: Colonist = colonists.colonists[i]
		var person := profile(i)
		colonist.move_scale = person.get("move", 1.0) * _stat("move")
		colonist.fall_scale = _stat("fatigue_fall")
		colonist.rise_scale = person.get("fatigue_rise", 1.0) * _stat("fatigue_rise")
		if _overtime_left > 0.0:
			colonist.rise_scale *= config["orders"]["overtime"]["fatigue_rise"]


## Title, perk and personal multipliers of colonist [param index]; {} for extras.
func profile(index: int) -> Dictionary:
	var people: Array = config["colonists"]
	return people[index] if index < people.size() else {}


## Task kind colonist [param index] is best at, or empty.
func specialty(index: int) -> StringName:
	return StringName(profile(index).get("specialty", ""))


## Work seconds colonist [param index] does per second on a [param kind] task.
func repair_speed(index: int, kind: StringName) -> float:
	var speed := _stat("repair")
	if kind == specialty(index):
		speed *= profile(index)["specialty_speed"]
	if _overtime_left > 0.0:
		speed *= config["orders"]["overtime"]["repair"]
	return speed


## How far colonist [param index] is with their repair, 0 to 1; -1 without one.
func work_ratio(index: int) -> float:
	if task_board != null:
		for task: WorkTask in task_board.tasks:
			if task.claimed_by == index:
				return clampf(task.progress / task_board.task_work_seconds, 0.0, 1.0)
	return -1.0


## Share of the normal damage a crisis in [param room_id] does right now.
func damage_scale(room_id: StringName) -> float:
	return 0.0 if is_sealed(room_id) else _stat("damage")


## True while [param room_id] has an unresolved crisis.
func is_down(room_id: StringName) -> bool:
	if crisis_director == null:
		return false
	for crisis: Crisis in crisis_director.active_crises.values():
		if crisis.room_id == room_id:
			return true
	return false


## What the station loses while [param room_id] is down, for display.
func effect_text(room_id: StringName) -> String:
	return config["room_effects"].get(String(room_id), {}).get("text", "")


## Makes [param room_id] the priority room, or clears it when it already is.
func toggle_focus(room_id: StringName) -> void:
	focus_room = &"" if focus_room == room_id else room_id


## Seconds until [param order] can be given again.
func cooldown_left(order: StringName) -> float:
	return _cooldowns[order]


## Seconds of overtime left.
func overtime_left() -> float:
	return _overtime_left


## True while [param room_id] is sealed: no damage, and nobody starts work there.
func is_sealed(room_id: StringName) -> bool:
	return _sealed.has(room_id)


## Seconds [param room_id] stays sealed.
func seal_left(room_id: StringName) -> float:
	return _sealed.get(room_id, 0.0)


## True when [param order] would do something now.
func can_order(order: StringName) -> bool:
	if _ended or _cooldowns[order] > 0.0:
		return false
	return order != BREAK or (not colonists.dorm_has_unresolved_crisis() and not _tired().is_empty())


## Everyone repairs faster and tires faster for a while. False when not ready.
func order_overtime() -> bool:
	if not can_order(OVERTIME):
		return false
	_overtime_left = config["orders"]["overtime"]["duration"]
	_start_cooldown(OVERTIME)
	return true


## Sends everyone who is somewhat tired to the dorm now. False when not ready,
## when the dorm has a crisis, or when nobody is tired enough.
func order_break() -> bool:
	if not can_order(BREAK):
		return false
	for colonist in _tired():
		colonist.rest_now()
	_start_cooldown(BREAK)
	return true


## Seals [param room_id] for a while. False when not ready.
func order_seal(room_id: StringName) -> bool:
	if not can_order(SEAL):
		return false
	_sealed[room_id] = config["orders"]["seal"]["duration"] * _stat("seal")
	_start_cooldown(SEAL)
	return true


## The next crisis if the bridge can see it coming, else null.
func forecast() -> Dictionary:
	if crisis_director == null or _stat("forecast") <= 0.0:
		return {}
	var next: Dictionary = crisis_director.next_crisis()
	return next if not next.is_empty() and next["seconds"] <= config["forecast_seconds"] else {}


## Takes upgrade [param id] from the current [member offer]. False when it is
## not on offer.
func choose_upgrade(id: StringName) -> bool:
	if not offer.has(id):
		return false
	upgrades[id] = upgrades.get(id, 0) + 1
	offer = []
	return true


## Called by TaskBoard when colonist [param index] finishes a task.
func record_repair(index: int, room_id: StringName) -> void:
	repairs[index] = repairs.get(index, 0) + 1
	repaired.emit(index, room_id)


## 0-100: how far the run got, and for a win how much of the station is left.
## Pure. A loss earns less than 55; a win 60, up to 100 with half the station left.
static func score(won: bool, days_survived: int, total_days: int, integrity_ratio: float) -> int:
	if won:
		return roundi(60.0 + 40.0 * clampf(integrity_ratio * 2.0, 0.0, 1.0))
	return roundi(55.0 * clampf(float(days_survived) / maxi(total_days, 1), 0.0, 1.0))


## Letter for [param points] from the `grades` table; "D" below all of them.
func grade(points: int) -> String:
	for letter: String in config["grades"]:
		if points >= config["grades"][letter]:
			return letter
	return "D"


# Upgrades, then the room that provides this stat if it is down.
func _stat(stat: String) -> float:
	var value := 1.0
	for id: StringName in upgrades:
		var upgrade: Dictionary = config["upgrades"][String(id)]
		if upgrade["stat"] == stat:
			value += upgrade["per_level"] * upgrades[id]
	for room_id: String in config["room_effects"]:
		var effect: Dictionary = config["room_effects"][room_id]
		if effect["stat"] == stat and is_down(StringName(room_id)):
			value *= effect["scale"]
	return value


func _tired() -> Array[Colonist]:
	var tired: Array[Colonist] = []
	for colonist: Colonist in colonists.colonists:
		if colonist.state != Colonist.State.RESTING and colonist.fatigue >= config["orders"]["break"]["min_fatigue"]:
			tired.append(colonist)
	return tired


func _start_cooldown(order: StringName) -> void:
	_cooldowns[order] = config["orders"][String(order)]["cooldown"]
	ordered.emit(order)


func _on_day_ended(day: int) -> void:
	if _ended or day % int(config["upgrade_every_days"]) != 0:
		return
	if day_cycle != null and day >= day_cycle.total_days:
		return
	var pool: Array[StringName] = []
	for id: String in config["upgrades"]:
		if upgrades.get(StringName(id), 0) < int(config["upgrades"][id]["max_level"]):
			pool.append(StringName(id))
	offer = []
	while not pool.is_empty() and offer.size() < int(config["upgrade_choices"]):
		offer.append(pool.pop_at(rng.randi() % pool.size()))
	if not offer.is_empty():
		upgrade_offered.emit(offer)


func _on_game_ended(_won: bool, _reason: StringName) -> void:
	_ended = true
	offer = []
