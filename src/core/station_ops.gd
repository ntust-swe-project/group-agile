## The `StationOps` node of Main (story 011, simple mode): what the player decides
## besides the task priority order and the auto-repair modules, and what each
## room is good for.
##
## The player still never commands a colonist (VISION 3.2). They can
## - mark one room as the priority room: free colonists take its tasks first and
##   wait there when there is nothing to do;
## - switch on "by specialty": a free specialist takes their own kind of task, even
##   when somebody else is nearer;
## - give station orders that recharge: overtime, take a break, seal a room;
## - pick one of three upgrades every few days.
## A room with an unresolved crisis stops doing its job until it is fixed, by a
## colonist or by a module (`room_effects` in the data file). A seal stops the
## damage and lets no new worker in: whoever is still on the way gives up, whoever
## is inside goes on, and so does a module.
##
## Other systems ask this node for multipliers ([method repair_speed],
## [method damage_scale]) and work unchanged without it. All numbers live in
## [constant CONFIG_PATH]; without a valid file every multiplier is 1 and no
## order works. Tests set [member auto_tick] to false.
class_name StationOps
extends Node

const CONFIG_PATH := "res://assets/data/station_ops.json"
const PANEL := preload("res://src/ui/ops_panel.gd")
const AUTO_REPAIR := preload("res://src/core/auto_repair.gd")
const OVERTIME := &"overtime"
const BREAK := &"break"
const SEAL := &"seal"
const ORDERS: Array[StringName] = [OVERTIME, BREAK, SEAL]
## Values an upgrade or a damaged room can change; 1.0 = no change.
const STATS: Array[String] = [
	"move", "repair", "fatigue_rise", "fatigue_fall", "damage", "cooldown", "seal", "forecast",
]
## Numbers every order needs in the data file; all greater than 0.
const ORDER_KEYS := {
	OVERTIME: ["duration", "cooldown", "repair", "fatigue_rise"],
	BREAK: ["cooldown", "min_fatigue", "rest_to"],
	SEAL: ["duration", "cooldown"],
}
## Keys whose numbers are multipliers; texts show them as a change in percent.
const SCALE_KEYS: Array[String] = ["specialty_speed", "move", "fatigue_rise", "repair", "scale"]

## Three upgrade ids to choose from; answer with [method choose_upgrade].
signal upgrade_offered(ids: Array[StringName])
## The player gave [param order].
signal ordered(order: StringName)

## Set by Main before the first frame.
var colonists: Node
## Set by Main before the first frame.
var crisis_director: Node
## Set by Main before the first frame.
var day_cycle: Node
## Set by Main before the first frame.
var task_board: Node
## Set by Main in Colony mode only (story 014); the panel explains that mode then.
var colony: Node
## Where _ready loads [member config] from.
var config_path: String = CONFIG_PATH
## Contents of [member config_path]; empty when the file is broken.
var config: Dictionary
## When true the node ticks itself in _process and shows its panel.
var auto_tick: bool = true
## Room whose tasks come first, or empty.
var focus_room: StringName = &""
## When true, specialists claim their own kind of task before anyone else.
var by_specialty: bool = false
## Upgrade id -> level.
var upgrades: Dictionary = {}
## Upgrades on offer right now; empty when none.
var offer: Array[StringName] = []
## Colonist index -> repairs finished.
var repairs: Dictionary = {}
## Repairs finished without a colonist: by auto-repair modules (story 005), or by
## service arms in Colony mode (story 014).
var module_repairs: int = 0
## Picks the upgrade offers; seed it for a repeatable run.
var rng := RandomNumberGenerator.new()

# Order id -> seconds until it can be given again.
var _cooldowns: Dictionary = {OVERTIME: 0.0, BREAK: 0.0, SEAL: 0.0}
var _overtime_left: float = 0.0
# Room id -> seconds left sealed.
var _sealed: Dictionary = {}
var _ended: bool = false


func _ready() -> void:
	if config.is_empty():
		config = load_config(config_path)
	if config.is_empty():
		set_process(false)
		return
	Events.day_ended.connect(_on_day_ended)
	Events.task_completed.connect(_on_task_completed)
	Events.game_ended.connect(_on_game_ended)
	set_process(auto_tick)
	if auto_tick:
		var panel := PANEL.new()
		panel.ops = self
		add_child(panel)


## Returns an empty string when [param data] is a valid config, otherwise what
## is wrong. Pure: no file access.
static func validate(data: Variant) -> String:
	if not data is Dictionary:
		return "config must be a JSON object"
	for key: String in ["forecast_seconds", "upgrade_every_days", "upgrade_choices"]:
		if not _is_positive(data, key):
			return "'%s' must be a number greater than 0" % key
	if not data.get("colonists") is Array:
		return "'colonists' must be a list"
	for key: String in ["room_effects", "orders", "upgrades", "grades"]:
		if not data.get(key) is Dictionary:
			return "'%s' must be an object" % key
	for person: Dictionary in data["colonists"]:
		for key: String in ["specialty_speed", "move", "fatigue_rise"]:
			if not _is_positive(person, key):
				return "colonists: '%s' must be a number greater than 0" % key
	for order: StringName in ORDER_KEYS:
		for key: String in ORDER_KEYS[order]:
			if not _is_positive(data["orders"].get(String(order), {}), key):
				return "orders.%s: '%s' must be a number greater than 0" % [order, key]
	for id: String in data["upgrades"]:
		var upgrade: Dictionary = data["upgrades"][id]
		if not upgrade.get("stat") in STATS or not _is_number(upgrade, "per_level") or not _is_positive(upgrade, "max_level"):
			return "upgrades.%s: needs a known 'stat', 'per_level' and 'max_level'" % id
	for id: String in data["room_effects"]:
		var effect: Dictionary = data["room_effects"][id]
		# An empty stat: another system stops by itself (nobody rests in a damaged dorm).
		if not (effect.get("stat") in STATS or effect.get("stat") == "") or not _is_number(effect, "scale"):
			return "room_effects.%s: needs a known 'stat' and a 'scale'" % id
	return ""


## Reads and validates [param path]. Pushes an error and returns {} when the
## file is missing, not JSON, or invalid.
static func load_config(path: String = CONFIG_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("StationOps: file not found: %s" % path)
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var error := validate(data)
	if error != "":
		push_error("StationOps: %s: %s" % [path, error])
		return {}
	return data


func _process(delta: float) -> void:
	tick(delta)


## Advances cooldowns and timed orders, then hands every colonist its multipliers.
func tick(delta: float) -> void:
	if _ended or config.is_empty():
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
	var people: Array = config.get("colonists", [])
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
	var task: WorkTask = task_board.task_of(index) if task_board != null else null
	return task.ratio() if task != null else -1.0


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


# --- texts, filled in from the numbers they describe --------------------------

## What the station loses while [param room_id] is down, for example "Walking -40%".
func effect_text(room_id: StringName) -> String:
	return _fill(config.get("room_effects", {}).get(String(room_id), {}))


## What one level of upgrade [param id] does, for example "Repair speed +25%".
func upgrade_text(id: StringName) -> String:
	return _fill(config["upgrades"][String(id)])


## What colonist [param index] is good at, for example "breach repair +75%".
func perk_text(index: int) -> String:
	return _fill(profile(index), "perk")


## What [param order] does and costs, with the upgrades counted in.
func order_text(order: StringName) -> String:
	var values: Dictionary = config["orders"][String(order)].duplicate()
	if order == SEAL:
		values["duration"] *= _stat("seal")
	return _fill(values)


# Puts the numbers of [param values] into its own text, in the language on
# screen, so the two cannot disagree.
static func _fill(values: Dictionary, text_key: String = "text") -> String:
	var shown := {}
	for key: String in values:
		if not _is_number(values, key):
			continue
		if key in SCALE_KEYS:
			shown[key] = "%+d%%" % roundi((values[key] - 1.0) * 100.0)
		elif key == "per_level":
			shown[key] = "%+d%%" % roundi(values[key] * 100.0)
		else:
			shown[key] = str(roundi(values[key]))
	return String(TranslationServer.translate(values.get(text_key, ""))).format(shown)


# --- priority room and orders -------------------------------------------------

## Makes [param room_id] the priority room, or clears it when it already is.
func toggle_focus(room_id: StringName) -> void:
	focus_room = &"" if focus_room == room_id else room_id


## Seconds until [param order] can be given again.
func cooldown_left(order: StringName) -> float:
	return _cooldowns[order]


## Seconds of overtime left.
func overtime_left() -> float:
	return _overtime_left


## True while [param room_id] is sealed: no damage, and nobody new works there.
func is_sealed(room_id: StringName) -> bool:
	return _sealed.has(room_id)


## Seconds [param room_id] stays sealed.
func seal_left(room_id: StringName) -> float:
	return _sealed.get(room_id, 0.0)


## True when [param order] would do something now.
func can_order(order: StringName) -> bool:
	if _ended or config.is_empty() or _cooldowns[order] > 0.0:
		return false
	return order != BREAK or (not colonists.dorm_has_unresolved_crisis() and not _tired().is_empty())


## Everyone repairs faster and tires faster for a while. False when not ready.
func order_overtime() -> bool:
	if not can_order(OVERTIME):
		return false
	_overtime_left = config["orders"]["overtime"]["duration"]
	_start_cooldown(OVERTIME)
	return true


## Sends everyone who is somewhat tired to the dorm now; a repair they drop
## starts over. False when not ready, when the dorm has a crisis, or when nobody
## is tired enough.
func order_break() -> bool:
	if not can_order(BREAK):
		return false
	for colonist in _tired():
		colonist.rest_now(config["orders"]["break"]["rest_to"])
	_start_cooldown(BREAK)
	return true


## Seals [param room_id] for a while. False when not ready.
func order_seal(room_id: StringName) -> bool:
	if not can_order(SEAL):
		return false
	_sealed[room_id] = config["orders"]["seal"]["duration"] * _stat("seal")
	_start_cooldown(SEAL)
	return true


## The next crisis if the bridge can see it coming, else {}. Keys as in
## CrisisDirector.next_crisis().
func forecast() -> Dictionary:
	if crisis_director == null or config.is_empty() or _stat("forecast") <= 0.0:
		return {}
	var next: Dictionary = crisis_director.next_crisis()
	return next if not next.is_empty() and next["seconds"] <= config["forecast_seconds"] else {}


# --- upgrades and results -------------------------------------------------------

## Takes upgrade [param id] from the current [member offer]. False when it is
## not on offer.
func choose_upgrade(id: StringName) -> bool:
	if not offer.has(id):
		return false
	upgrades[id] = upgrades.get(id, 0) + 1
	offer = []
	return true


## Called by TaskBoard when a crisis is repaired by colonist [param index], or by a
## service arm (-1).
func record_repair(index: int) -> void:
	if index < 0:
		module_repairs += 1
		return
	repairs[index] = repairs.get(index, 0) + 1


## 0-100: how far the run got, and for a win how much of the station is left.
## Pure. A loss earns less than 55; a win 60, up to 100 with half the station left.
static func score(won: bool, days_survived: int, total_days: int, integrity_ratio: float) -> int:
	if won:
		return roundi(60.0 + 40.0 * clampf(integrity_ratio * 2.0, 0.0, 1.0))
	return roundi(55.0 * clampf(float(days_survived) / maxi(total_days, 1), 0.0, 1.0))


## Letter for [param points] from the `grades` table; "D" below all of them.
func grade(points: int) -> String:
	for letter: String in config.get("grades", {}):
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
	var effects: Dictionary = config.get("room_effects", {})
	for room_id: String in effects:
		if effects[room_id]["stat"] == stat and is_down(StringName(room_id)):
			value *= effects[room_id]["scale"]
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


static func _is_number(data: Dictionary, key: String) -> bool:
	return typeof(data.get(key)) in [TYPE_INT, TYPE_FLOAT]


static func _is_positive(data: Dictionary, key: String) -> bool:
	return _is_number(data, key) and data[key] > 0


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


func _on_task_completed(task_id: int, _crisis_id: int) -> void:
	if task_id == AUTO_REPAIR.MODULE_TASK_ID:
		module_repairs += 1


func _on_game_ended(_won: bool, _reason: StringName) -> void:
	_ended = true
	offer = []
