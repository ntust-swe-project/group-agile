## The `Colony` node of Main (issue #52): stocks, machines, power, crew needs,
## waves and contact with Earth. One chain: the crew eats and leaves waste,
## recyclers turn waste into parts or burners turn it into power, parts build
## machines, and machines need power and crew time again.
##
## The player places machines, sets their mode and orders the one priority list
## of the TaskBoard; nobody is commanded (VISION 3.2). Rules that are pure live
## in [FullPowerGrid] and [FullCrew], texts in [FullColonyReport]. All numbers live in
## [constant CONFIG_PATH].
##
## Everything starts with [method begin], on day 1. Time only moves through
## [method tick]; tests set [member auto_tick] to false. Placing and changing
## machines works between ticks, so also while the game is paused.
class_name FullColony
extends Node

const CONFIG_PATH := "res://assets/data/full_mode/colony.json"
const PANEL := preload("res://src/full_mode/ui/colony_panel.gd")
## Draws the meteor fights: a node with a `colony` property. Loaded by path, so a
## station without it settles every wave by itself.
const DEFENCE_VIEW := "res://src/full_mode/ui/defence_view.gd"
## Value of [method days_left] for a stock that is not falling.
const NEVER := INF
# Parts spent on or returned by building do not count as income or use.
const _BUILD_CAUSES: Array[String] = ["build", "refund"]
const _LABOUR := &"labour"
# Keeps the colony's dice apart from the crisis scheduler's for the same seed.
const _SEED_MIX := 0x51ED270B
# The same for the dice that pick the upgrade offers.
const _OFFER_SEED_MIX := 0x2C1B3C6D

## A machine was placed, removed (then it is no longer in [member machines]) or
## changed state, power, mode, limit or reason.
signal machine_changed(machine: FullMachine)
## A stock jumped by [param amount]. The slow loss of contact is not announced.
## [param cause] is one of: job, cycle, meal, crisis, supply, newcomer, storm,
## patch, build, refund, wave.
signal stock_changed(stock: StringName, amount: float, cause: String)
## Something happened at a machine or in a room, as a short text to float there
## ("+2 food", "+3 hull"). [param slot] is -1 for the room itself.
signal feedback(room_id: StringName, slot: int, text: String, good: bool)
## Two people want to join; answer with [method choose_newcomer].
signal newcomer_offered(people: Array[Dictionary])
## A newcomer is now colonist [param index].
signal crew_joined(index: int)
## A solar storm began or ended.
signal storm_changed(active: bool)
## Colonist [param index] had mealtime; [param fed] is false for a missed meal.
signal meal_eaten(index: int, fed: bool)
## Rocks are coming. A view that wants to show the fight calls
## [method accept_defence] inside its handler, and [method settle_defence] when the
## player is done. If nobody accepts, auto-fire settles it before this returns.
signal defence_requested(defence: FullMeteorDefence, wave: Dictionary)
## The fight is over for the colony, also when the run ended in the middle of it;
## [param result] is then empty. A view must be gone or go now.
signal defence_ended(result: Dictionary)
## An announced wave hits now, after the fight when it has rocks. Keys as in
## [method next_wave]; `breaches` is what really got through.
signal wave_started(wave: Dictionary)
## The storm is over and every breach of the wave is repaired.
signal wave_ended(wave: Dictionary)

## Set by Main before the first frame.
var colonists: Node
## Set by Main before the first frame.
var task_board: Node
## Set by Main before the first frame.
var crisis_director: Node
## Set by Main before the first frame.
var day_cycle: Node
## Set by Main before the first frame.
var station_integrity: Node
## Set by Main before the first frame.
var ops: Node
## Contents of [constant CONFIG_PATH].
var config: Dictionary
## When true the node ticks itself in _process and builds its panel.
var auto_tick := true
## All dice of the colony. [method begin] seeds it, and the dice of the upgrade
## offers, from the crisis director's run seed when there is one, so one printed
## seed replays the whole run.
var rng := RandomNumberGenerator.new()
## food, parts, waste, signal (shown as "contact") -> amount.
var stocks: Dictionary = {}
## Every machine and blueprint, oldest first.
var machines: Array[FullMachine] = []
## Needs, mood and skills of the colonists.
var crew := FullCrew.new()
## Parts that hull patching never touches.
var keep_parts: int = 0
## Power delivered right now.
var power_supply: float = 0.0
## Power asked for right now; above the supply, machines go dark.
var power_demand: float = 0.0
## Seconds of solar storm left.
var storm_left: float = 0.0
## Seconds without any contact; at `lost_seconds` the run is lost.
var contact_lost_for: float = 0.0
## People to choose from right now; empty when nobody asks.
var newcomer_offer: Array[Dictionary] = []
## Hull patches finished.
var patches_done: int = 0
## The fight going on right now, or null.
var defence: FullMeteorDefence
## True when the rocks of a wave took the last of the hull, for the cause of a loss.
var lost_to_rocks: bool = false
## Hull that small rocks have cost in all fights so far.
var hull_lost_to_rocks: int = 0
## Breaches and faults repaired, by colonists and service arms together.
var crises_fixed: int = 0
## Machine type the player is about to place, or empty; set by [FullColonyPanel]. No
## hull patch takes parts away while there are too few for it.
var saving_for: StringName = &""

var _map: FullStationMap
var _begun: bool = false
var _ended: bool = false
var _clock: float = 0.0
var _next_machine_id: int = 1
# Flow name -> [second, amount] pairs of the last day, oldest first.
var _flows: Dictionary = {}
# Room id -> true, for rooms whose machines stand still this tick.
var _down_rooms: Dictionary = {}
# Room id -> true when a fault is the only thing wrong there.
var _fault_rooms: Dictionary = {}
# Every wave of the run with its floor already drawn.
var _waves: Array[Dictionary] = []
# Waves of today as [clock time, wave].
var _due_waves: Array = []
var _defence_config: Dictionary = {}
var _defence_accepted: bool = false
var _defence_view: Node
# Nodes whose clock the fight has stopped.
var _held: Array[Node] = []
# Waves in progress as {wave, crisis_ids, storm}.
var _running_waves: Array[Dictionary] = []
var _filth: float = 0.0
var _patch_room: StringName = &""
var _patch_task: int = -1
var _salvage_task_ids: Array[int] = []
# Task id -> true for what a service arm worked on in the last tick.
var _arm_task_ids: Dictionary = {}
var _built_types: Dictionary = {}
var _hired: Dictionary = {}
# Machine id -> what the UI was last told about it.
var _shown: Dictionary = {}


func _ready() -> void:
	if config.is_empty():
		config = load_config()
	_map = FullStationMap.new()
	_map.setup(FullStationMap.load_data())
	Events.day_started.connect(_on_day_started)
	Events.day_ended.connect(_on_day_ended)
	Events.crisis_started.connect(_on_crisis_started)
	Events.crisis_resolved.connect(_on_crisis_resolved)
	Events.game_ended.connect(_on_game_ended)
	set_process(auto_tick and not config.is_empty())
	if auto_tick and not config.is_empty():
		var panel := PANEL.new()
		panel.colony = self
		add_child(panel)
		if ResourceLoader.exists(DEFENCE_VIEW):
			var view: Node = load(DEFENCE_VIEW).new()
			view.set("colony", self)
			add_child(view)


## Reads the data file; reports with push_error and returns {} when it is broken.
static func load_config(path: String = CONFIG_PATH) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_error("Colony: %s is missing or not a JSON object" % path)
		return {}
	return data


func _process(delta: float) -> void:
	tick(delta)


## Starts the colony: stocks, first machines, crew and the wave calendar. Runs
## on day_started(1); tests without a DayCycle call it themselves.
func begin() -> void:
	if _begun or config.is_empty():
		return
	_begun = true
	if crisis_director != null:
		rng.seed = crisis_director.run_seed ^ _SEED_MIX
		if ops != null:
			ops.rng.seed = crisis_director.run_seed ^ _OFFER_SEED_MIX
	for stock: String in config["caps"]:
		stocks[StringName(stock)] = float(config["start"][stock])
	keep_parts = int(config["patch"]["reserve"])
	_patch_room = StringName(config["patch"]["first_room"])
	if task_board != null:
		var order: Array[StringName] = []
		for kind: String in config["default_priority"]:
			order.append(StringName(kind))
		task_board.set_priority(order)
		task_board.job_finished.connect(_on_job_finished)
	if ops != null:
		ops.damage_base = config["crisis_damage"]
	for entry: Array in config["start"]["machines"]:
		var machine := _add_machine(StringName(entry[0]), StringName(entry[1]), int(entry[2]))
		machine.state = FullMachine.State.WAITING
	crew.setup(config, colonists.colonists.size() if colonists != null else 0, rng)
	_draw_waves()
	_find_down_rooms()
	_share_power(0.0)


## Advances everything by [param delta] seconds. Does nothing before
## [method begin], during a fight and after the run has ended.
func tick(delta: float) -> void:
	if not _begun or _ended or defence != null or delta <= 0.0:
		return
	_clock += delta
	_run_waves(delta)
	if _ended or defence != null:
		return
	_find_down_rooms()
	_share_power(delta)
	_run_cycles(delta)
	_run_arms(delta)
	_spread_filth(delta)
	_lose_contact(delta)
	if _ended:
		return
	crew.tick(delta, self)
	_send_broken_down_to_bed()
	_offer_patch()
	_offer_salvage()
	_refresh_reasons()


## Works out again who has power and why machines stand still, without moving
## time. A switch thrown while the game is paused shows its effect at once.
func refresh() -> void:
	if not _begun or _ended:
		return
	_find_down_rooms()
	_share_power(0.0)
	_refresh_reasons()


# --- the player's requests ----------------------------------------------------

## Why [param type] cannot be placed in [param slot] of [param room_id], as text
## for the player; "" when it can.
func can_place(type: StringName, room_id: StringName, slot: int) -> String:
	if not config["machines"].has(String(type)):
		return tr("Unknown machine")
	if not _map.has_room(room_id) or slot < 0 or slot >= int(config["slots_per_room"]):
		return tr("No slot there")
	var def := definition(type)
	var rooms: Array = def.get("rooms", [])
	if not rooms.is_empty() and not rooms.has(String(room_id)):
		var names := PackedStringArray()
		for id: String in rooms:
			names.append(room_name(StringName(id)))
		return tr("Only in %s") % tr(", ").join(names)
	if machine_at(room_id, slot) != null:
		return tr("Slot is taken")
	if stocks.get(&"parts", 0.0) < def["cost"]:
		return tr("Needs %d parts") % int(def["cost"])
	return ""


## Pays for a [param type] and puts its blueprint in the slot for the crew to
## build. False when [method can_place] gives a reason.
func place(type: StringName, room_id: StringName, slot: int) -> bool:
	if _ended or can_place(type, room_id, slot) != "":
		return false
	var def := definition(type)
	add_stock(&"parts", -def["cost"], "build")
	var machine := _add_machine(type, room_id, slot)
	machine.state = FullMachine.State.BLUEPRINT
	machine.task_id = _add_job(FullJobKind.BUILD, room_id, def["build_seconds"], machine.id)
	feedback.emit(room_id, slot, tr("-%d parts") % int(def["cost"]), false)
	machine_changed.emit(machine)
	return true


## What a [param type] would do in [param room_id], good and bad, before paying.
func preview(type: StringName, room_id: StringName) -> String:
	return FullColonyReport.preview(self, type, room_id)


## Parts that taking down [param machine] would give back now: all of them for a
## blueprint, the `refund` share (rounded down) for a built machine, and never
## more than the store still holds.
func refund_of(machine: FullMachine) -> int:
	var parts: float = definition(machine.type)["cost"]
	if machine.is_built():
		parts = floorf(parts * config["refund"])
	return int(minf(parts, config["caps"]["parts"] - stocks[&"parts"]))


## Takes the machine down and returns the parts of [method refund_of].
func remove_machine(id: int) -> void:
	var machine := machine_by_id(id)
	if machine == null or _ended:
		return
	var parts := refund_of(machine)
	if machine.task_id >= 0:
		task_board.cancel_task(machine.task_id)
		machine.task_id = -1
	machines.erase(machine)
	add_stock(&"parts", parts, "refund")
	feedback.emit(machine.room_id, machine.slot, tr("+%d parts") % parts, true)
	machine_changed.emit(machine)
	refresh()


## Switches a machine. AUTO turns into ON for machines without a stock rule.
func set_mode(id: int, mode: FullMachine.Mode) -> void:
	var machine := machine_by_id(id)
	if machine == null:
		return
	if mode == FullMachine.Mode.AUTO and not has_auto(machine.type):
		mode = FullMachine.Mode.ON
	machine.mode = mode
	machine_changed.emit(machine)
	refresh()


## Changes the stock level of a machine's AUTO rule, within the range in the
## data file. The step for a stepper is `auto.step` of [method definition].
func set_limit(id: int, value: int) -> void:
	var machine := machine_by_id(id)
	if machine == null or not has_auto(machine.type):
		return
	var rule: Dictionary = definition(machine.type)["auto"]
	machine.limit = clampi(value, int(rule["min"]), int(rule["max"]))
	machine_changed.emit(machine)
	refresh()


## Changes how many parts hull patching leaves alone.
func set_keep_parts(value: int) -> void:
	keep_parts = clampi(value, 0, int(config["patch"]["reserve_max"]))


## Answers [member newcomer_offer]: index of the person, or -1 for the parts.
func choose_newcomer(choice: int) -> void:
	if newcomer_offer.is_empty() or choice >= newcomer_offer.size():
		return
	var offer := newcomer_offer
	newcomer_offer = []
	for i in offer.size():
		if i != choice:
			crew.return_trait(offer[i]["trait_id"])
	if choice < 0:
		add_stock(&"parts", config["newcomers"]["decline_parts"], "newcomer")
		return
	var person := offer[choice]
	_hired[person["name"]] = true
	var index: int = colonists.add_colonist(person["name"])
	if ops != null:
		ops.add_profile(person)
	crew.add_member(person["trait_id"])
	crew_joined.emit(index)


# --- questions ------------------------------------------------------------------

## Data entry of a machine type.
func definition(type: StringName) -> Dictionary:
	return config["machines"][String(type)]


## True when [param type] has a stock rule and so an AUTO mode.
func has_auto(type: StringName) -> bool:
	return definition(type).has("auto")


## True when [param room_id] gives [param type] its home bonus.
func is_home(type: StringName, room_id: StringName) -> bool:
	return definition(type).get("home", "") == String(room_id)


## The machine or blueprint in that slot, or null.
func machine_at(room_id: StringName, slot: int) -> FullMachine:
	for machine in machines:
		if machine.room_id == room_id and machine.slot == slot:
			return machine
	return null


## The machine with that id, or null.
func machine_by_id(id: int) -> FullMachine:
	for machine in machines:
		if machine.id == id:
			return machine
	return null


## Name of a room for the player.
func room_name(room_id: StringName) -> String:
	return tr(_map.get_room(room_id)["name"])


## 0 to 1: building for a blueprint, the cycle while running, the crew job once
## ready; 0 for machines without a cycle.
func progress_ratio(machine: FullMachine) -> float:
	if machine.state == FullMachine.State.RUNNING:
		return clampf(machine.progress / definition(machine.type)["cycle_seconds"], 0.0, 1.0)
	var task := _task(machine.task_id)
	return task.ratio() if task != null else 0.0


## Work speed of colonist [param index] on a [param kind] job from trait, skill,
## hunger, mood and missing parts. [FullStationOps] adds its own on top.
func work_scale(index: int, kind: StringName) -> float:
	if index < 0 or index >= crew.members.size():
		return 1.0
	var scale := crew.work_scale(index, kind)
	if kind == FullCrisisKind.BREACH and stocks["parts"] < config["breach"]["parts"]:
		scale *= config["breach"]["no_parts_speed"]
	return scale


## How fast colonist [param index] sleeps because of their trait.
func rest_scale(index: int) -> float:
	return crew.trait_of(index).get("fatigue_fall", 1.0) if index < crew.members.size() else 1.0


## Lifts the mood of colonist [param index] by [param amount] at once; it drifts
## back to its target afterwards. [FullStationOps] does this for a break.
func cheer_up(index: int, amount: float) -> void:
	if index >= 0 and index < crew.members.size():
		crew.members[index].mood = clampf(crew.members[index].mood + amount, 0.0, 100.0)


## Work seconds a [param kind] job takes.
func job_seconds(kind: StringName) -> float:
	return config["jobs"][String(kind)]["seconds"]


## Whether colonist [param index] may take [param task] now. Crisis work always;
## routine work only while fresh enough, so strength is left for a crisis, and
## never a job that a running service arm owns.
func may_claim(index: int, task: FullWorkTask) -> bool:
	if FullJobKind.is_crisis(task.kind) or not _begun:
		return true
	var limit: float = config["crew"]["routine_max_fatigue"]
	if task.kind == FullJobKind.SALVAGE:
		limit = config["salvage"]["max_fatigue"]
	return colonists.colonists[index].fatigue < limit and not _arm_owns(task)


## True when a service arm is doing [param task] or will do it: nobody needs to
## come for it.
func is_arm_job(task: FullWorkTask) -> bool:
	return not task.is_claimed() and (_arm_task_ids.has(task.id) or _arm_owns(task))


## True when somebody could take [param task] but for being asleep or too tired.
func is_crew_too_tired(task: FullWorkTask) -> bool:
	if colonists == null:
		return false
	for i in colonists.colonists.size():
		if colonists.colonists[i].state != FullColonist.State.RESTING and may_claim(i, task):
			return false
	return true


## Fatigue from which a colonist with nothing to do goes to bed. Higher during a
## dorm crisis, when sleep is slow and ends early.
func idle_rest_from() -> float:
	var crisis: bool = colonists != null and colonists.dorm_has_unresolved_crisis()
	return config["crew"]["crisis_rest_from" if crisis else "idle_rest_from"]


## Change per day of [param stock] over the last day, without building.
func net_per_day(stock: StringName) -> float:
	return _flow_per_day(stock)


## Days until [param stock] is gone at this rate; INF when it is not falling.
func days_left(stock: StringName) -> float:
	var net := net_per_day(stock)
	return stocks.get(stock, 0.0) / -net if net < -0.01 else NEVER


## Work-seconds per day as (wanted by jobs and crises, available from the crew).
## Salvage is left out of the first: it only fills spare time. The second leaves
## out the sleep that the work itself causes.
func labour() -> Vector2:
	if colonists == null:
		return Vector2.ZERO
	var available := 0.0
	for i in colonists.colonists.size():
		if i < crew.members.size() and crew.members[i].breakdown_left > 0.0:
			continue
		var colonist: FullColonist = colonists.colonists[i]
		var fall := colonist.fall_per_sec * colonist.fall_scale
		var rise := colonist.rise_per_sec * colonist.rise_scale
		if fall + rise > 0.0:
			available += _day_length() * fall / (fall + rise)
	return Vector2(_flow_per_day(_LABOUR), available)


## The next announced wave as {day, type, name, floor, rooms, rocks, seconds,
## breaches}, or {} when none is near enough or the station cannot see it coming.
## `floor` is "" for a storm. type: debris, storm or both. `rocks` is kind ->
## number; `breaches` counts the big ones until the wave has hit.
func next_wave() -> Dictionary:
	if not forecast_ok():
		return {}
	var today := _today()
	for wave in _waves:
		if not wave["started"] and wave["day"] >= today:
			return wave if wave["day"] - today <= int(config["waves"]["announce_days"]) else {}
	return {}


## False while contact is too low, or the bridge too damaged, for a forecast.
func forecast_ok() -> bool:
	if stocks.get(&"signal", 0.0) < config["signal"]["forecast_min"]:
		return false
	return ops == null or ops.can_forecast()


## The worst problem with its causes, or the current goal when all is well.
func headline() -> String:
	return FullColonyReport.headline(self)


## The [param count] most urgent lines as {tag, text}, see [method FullColonyReport.lines].
func report(count: int) -> Array[Dictionary]:
	return FullColonyReport.lines(self, count)


## True while Earth still sends the supply drop with the upgrades.
func supply_ok() -> bool:
	return stocks.get(&"signal", 0.0) >= config["signal"]["supply_min"]


## Unloads a supply drop; [FullStationOps] calls it together with the upgrades.
func take_supply() -> void:
	add_stock(&"parts", config["signal"]["supply_parts"], "supply")
	add_stock(&"waste", config["signal"]["supply_waste"], "supply")


## 0 to 100. A win counts hull, mood, contact and crew; a loss only how many
## days the station lasted.
func final_score(won: bool, days: int) -> int:
	var parts: Dictionary = config["score"]
	if not won:
		var total: int = day_cycle.total_days if day_cycle != null else 30
		return roundi(parts["loss_max"] * clampf(float(days) / total, 0.0, 1.0))
	var hull: float = station_integrity.current / station_integrity.max_value if station_integrity != null else 0.0
	return roundi(parts["win_base"] + parts["integrity"] * hull
			+ parts["mood"] * crew.average_mood() / 100.0
			+ parts["signal"] * stocks["signal"] / config["caps"]["signal"]
			+ parts["crew"] * minf(1.0, crew.members.size() / float(config["crew"]["max"])))


## True while there is enough waste around to cause faults and bad moods.
func is_filthy() -> bool:
	return stocks["waste"] > config["waste"]["filthy_above"]


## True while the overtime order runs.
func is_overtime() -> bool:
	return ops != null and ops.overtime_left() > 0.0


## Beds in the dorm, built bunks included.
func beds() -> int:
	var count := int(config["crew"]["base_beds"])
	for machine in machines:
		if machine.is_built() and machine.mode != FullMachine.Mode.OFF:
			count += int(definition(machine.type).get("beds", 0))
	return count


## Mood bonus of a running lounge. A second lounge adds nothing.
func comfort() -> float:
	var best := 0.0
	for machine in machines:
		if machine.powered:
			best = maxf(best, definition(machine.type).get("mood", 0.0))
	return best


## True when the machines of [param room_id] stand still: crisis or seal.
func is_room_down(room_id: StringName) -> bool:
	return _down_rooms.has(room_id)


## Whether a machine of one of [param types] was ever finished.
func has_built(types: Array) -> bool:
	return types.any(func(type: String) -> bool: return _built_types.has(StringName(type)))


## Machines of one of [param types] that stand finished right now; any type when
## the list is empty.
func count_built(types: Array = []) -> int:
	return machines.filter(func(machine: FullMachine) -> bool:
		return machine.is_built() and (types.is_empty() or types.has(String(machine.type)))).size()


## Power that everything switched on asks for when it runs. Steadier than
## [member power_demand], which leaves out machines that wait for crew.
func installed_use() -> float:
	var used := 0.0
	for machine in machines:
		if machine.mode != FullMachine.Mode.OFF:
			used += maxf(0.0, -power_in(machine.type, machine.room_id))
	return used


## The goal the player works towards as {text, built}, or {} when all are met.
## `built` lists the machine types that would meet it.
func current_goal() -> Dictionary:
	return FullColonyReport.goal(self)


## Seconds since [method begin].
func elapsed() -> float:
	return _clock


## Changes a stock within 0 and its cap and returns what really changed.
## [param cause]: see [signal stock_changed].
func add_stock(stock: StringName, amount: float, cause: String) -> float:
	var before: float = stocks[stock]
	stocks[stock] = clampf(before + amount, 0.0, config["caps"][String(stock)])
	var change: float = stocks[stock] - before
	if change == 0.0:
		return 0.0
	if not _BUILD_CAUSES.has(cause):
		_log_flow(stock, change)
	stock_changed.emit(stock, change, cause)
	return change


# --- power, cycles and arms -----------------------------------------------------

func _add_machine(type: StringName, room_id: StringName, slot: int) -> FullMachine:
	var machine := FullMachine.new()
	machine.id = _next_machine_id
	_next_machine_id += 1
	machine.type = type
	machine.room_id = room_id
	machine.slot = slot
	machine.is_home = is_home(type, room_id)
	if has_auto(type):
		machine.limit = int(definition(type)["auto"]["limit"])
	else:
		machine.mode = FullMachine.Mode.ON
	machines.append(machine)
	return machine


func _find_down_rooms() -> void:
	_down_rooms.clear()
	_fault_rooms.clear()
	if crisis_director != null:
		var breached := {}
		for crisis: FullCrisis in crisis_director.active_crises.values():
			_down_rooms[crisis.room_id] = true
			if crisis.kind == FullCrisisKind.BREACH:
				breached[crisis.room_id] = true
			else:
				_fault_rooms[crisis.room_id] = true
		for room_id: StringName in breached:
			_fault_rooms.erase(room_id)
	if ops != null:
		for room_id in _map.room_ids:
			if ops.is_sealed(room_id):
				_down_rooms[room_id] = true
				_fault_rooms.erase(room_id)


# Supply first, because a burner may light up in this very tick.
func _share_power(delta: float) -> void:
	var core: Dictionary = config["core"]
	var core_room := StringName(core["room"])
	var core_hit: bool = crisis_director != null and crisis_director.active_crises.values().any(
			func(crisis: FullCrisis) -> bool: return crisis.room_id == core_room)
	power_supply = core["power_when_down"] if core_hit else core["power"]
	for machine in machines:
		if FullPowerGrid.power_of(machine.type, config["machines"]) > 0.0:
			_run_generator(machine, delta)
			if machine.powered:
				power_supply += power_in(machine.type, machine.room_id)
		else:
			machine.wants_power = _wants_power(machine)
	var order: Array[StringName] = []
	if task_board != null:
		order = task_board.priority_order
	power_demand = FullPowerGrid.allocate(machines, power_supply, order, config["machines"])


## Power of a [param type] standing in [param room_id], home bonus included.
func power_in(type: StringName, room_id: StringName) -> float:
	var def := definition(type)
	return def.get("power", 0.0) + (def.get("home_power", 0.0) if is_home(type, room_id) else 0.0)


# With a delta of 0 nothing starts or burns; it only says what would run.
func _run_generator(machine: FullMachine, delta: float) -> void:
	machine.powered = false
	if not _is_active(machine):
		return
	var def := definition(machine.type)
	if not def.has("cycle_seconds"):
		machine.powered = not (def.get("solar", false) and storm_left > 0.0)
		return
	if machine.state != FullMachine.State.RUNNING and _rule_allows(machine) and _has_inputs(def):
		if delta <= 0.0:
			machine.powered = true
			return
		_start_cycle(machine, def)
	if machine.state == FullMachine.State.RUNNING:
		machine.powered = true
		machine.progress += delta
		if machine.progress >= def["cycle_seconds"]:
			machine.state = FullMachine.State.WAITING


# Built, switched on and not in a room that stands still. A fault alone does not
# stop an arm: repairing it is what the arm is for.
func _is_active(machine: FullMachine) -> bool:
	if not machine.is_built() or machine.mode == FullMachine.Mode.OFF:
		return false
	if not _down_rooms.has(machine.room_id):
		return true
	return definition(machine.type).has("arm_speed") and _fault_rooms.has(machine.room_id)


func _wants_power(machine: FullMachine) -> bool:
	if not _is_active(machine) or machine.state == FullMachine.State.READY:
		return false
	var def := definition(machine.type)
	if not def.has("cycle_seconds") or machine.state == FullMachine.State.RUNNING:
		return true
	return _rule_allows(machine) and _has_inputs(def)


# The AUTO rule. ON always starts a cycle.
func _rule_allows(machine: FullMachine) -> bool:
	if machine.mode == FullMachine.Mode.ON:
		return true
	var rule: Dictionary = definition(machine.type)["auto"]
	var amount: float = stocks[StringName(rule["stock"])]
	return amount > machine.limit if rule["run"] == "above" else amount < machine.limit


func _has_inputs(def: Dictionary) -> bool:
	for stock: String in def.get("in", {}):
		if stocks[StringName(stock)] < def["in"][stock]:
			return false
	return true


func _start_cycle(machine: FullMachine, def: Dictionary) -> void:
	var text := PackedStringArray()
	for stock: String in def.get("in", {}):
		add_stock(StringName(stock), -def["in"][stock], "cycle")
		text.append(FullColonyReport.amount_text(-def["in"][stock], StringName(stock)))
	if not text.is_empty():
		feedback.emit(machine.room_id, machine.slot, "  ".join(text), false)
	machine.state = FullMachine.State.RUNNING
	machine.progress = 0.0


func _run_cycles(delta: float) -> void:
	for machine in machines:
		var def := definition(machine.type)
		if not machine.powered or not def.has("job"):
			continue
		if machine.state == FullMachine.State.WAITING:
			# Another machine may have taken the last input in this tick.
			if not _has_inputs(def):
				continue
			_start_cycle(machine, def)
		machine.progress += delta
		if machine.progress >= def["cycle_seconds"]:
			machine.state = FullMachine.State.READY
			var kind := StringName(def["job"])
			machine.task_id = _add_job(kind, machine.room_id, job_seconds(kind), machine.id)


# Arms work on what nobody has taken; a job a colonist already holds stays theirs.
func _run_arms(delta: float) -> void:
	_arm_task_ids.clear()
	if task_board == null:
		return
	for machine in machines:
		if not machine.powered or not definition(machine.type).has("arm_speed"):
			continue
		var best: FullWorkTask = null
		for task: FullWorkTask in task_board.tasks:
			if task.room_id != machine.room_id or task.is_claimed():
				continue
			if not FullJobKind.ARM_OWNED.has(task.kind) and task.kind != FullCrisisKind.MALFUNCTION:
				continue
			if best == null or task_board.rank_of(task) < task_board.rank_of(best):
				best = task
		if best != null:
			_arm_task_ids[best.id] = true
			task_board.apply_work(best.id, definition(machine.type)["arm_speed"] * delta)


func _arm_owns(task: FullWorkTask) -> bool:
	if not FullJobKind.ARM_OWNED.has(task.kind):
		return false
	for machine in machines:
		if machine.room_id == task.room_id and machine.powered and definition(machine.type).has("arm_speed"):
			return true
	return false


func _reason_for(machine: FullMachine) -> String:
	if not machine.is_built():
		return "" if _is_being_done(machine) else "NEEDS CREW"
	if machine.state == FullMachine.State.READY:
		return "" if _is_being_done(machine) else "NEEDS CREW"
	if machine.mode == FullMachine.Mode.OFF:
		return "OFF"
	if not _is_active(machine):
		return "ROOM DOWN"
	if machine.powered:
		return ""
	var def := definition(machine.type)
	if def.get("solar", false):
		return "STORM"
	if machine.wants_power and def.get("power", 0.0) < 0.0:
		return "NO POWER"
	if not _has_inputs(def):
		return "NO WASTE"
	if def.has("auto") and not _rule_allows(machine):
		return "WASTE LOW" if def["auto"]["run"] == "above" else "STOCK FULL"
	return ""


func _refresh_reasons() -> void:
	for machine in machines:
		_set_reason(machine, _reason_for(machine))


func _is_being_done(machine: FullMachine) -> bool:
	var task := _task(machine.task_id)
	return task != null and (task.is_claimed() or _arm_owns(task))


func _set_reason(machine: FullMachine, reason: String) -> void:
	# One signal per visible change, not one per tick.
	var now := [reason, machine.state, machine.powered]
	if _shown.get(machine.id) == now:
		return
	_shown[machine.id] = now
	machine.reason = reason
	machine_changed.emit(machine)


# --- filth, contact and crew ------------------------------------------------------

func _spread_filth(delta: float) -> void:
	if not is_filthy() or crisis_director == null:
		return
	var rule: Dictionary = config["waste"]
	_filth += delta / (rule["foul_fault_every"] if stocks["waste"] > rule["foul_above"] else rule["fault_every"])
	if _filth < 1.0:
		return
	_filth = 0.0
	# Rubbish gets into the wiring where most machines stand.
	var counts := {}
	for machine in machines:
		if machine.is_built():
			counts[machine.room_id] = counts.get(machine.room_id, 0) + 1
	var worst := _map.room_ids[0]
	for room_id in _map.room_ids:
		if counts.get(room_id, 0) > counts.get(worst, 0):
			worst = room_id
	crisis_director.add_crisis(FullCrisisKind.MALFUNCTION, worst)


func _lose_contact(delta: float) -> void:
	var before: float = stocks[&"signal"]
	stocks[&"signal"] = maxf(0.0, before - config["signal"]["decay_per_day"] / _day_length() * delta)
	_log_flow(&"signal", stocks[&"signal"] - before)
	contact_lost_for = contact_lost_for + delta if stocks[&"signal"] <= 0.0 else 0.0
	if contact_lost_for >= config["signal"]["lost_seconds"] and day_cycle != null:
		day_cycle.lose(FullDayCycle.REASON_CONTACT)


func _send_broken_down_to_bed() -> void:
	if colonists == null:
		return
	for i in crew.members.size():
		var colonist: FullColonist = colonists.colonists[i]
		var broken := crew.members[i].breakdown_left > 0.0
		if broken and not colonist.must_rest:
			colonist.rest_now()
		colonist.must_rest = broken


# --- jobs ---------------------------------------------------------------------------

func _task(task_id: int) -> FullWorkTask:
	return task_board.find_task(task_id) if task_board != null and task_id >= 0 else null


func _add_job(kind: StringName, room_id: StringName, seconds: float, machine_id: int = -1) -> int:
	if task_board == null:
		return -1
	var id: int = task_board.add_task(kind, room_id, -1, seconds, machine_id)
	if kind != FullJobKind.SALVAGE and not _arm_owns(_task(id)):
		_log_flow(_LABOUR, seconds)
	return id


func _offer_patch() -> void:
	if task_board == null or station_integrity == null:
		return
	var rule: Dictionary = config["patch"]
	# The machine in the player's hand comes first, or it stays out of reach.
	var is_saving: bool = saving_for != &"" and stocks["parts"] < definition(saving_for)["cost"]
	if _patch_task >= 0:
		# Its parts are already set aside: give them back when they are wanted
		# elsewhere, or when there is nothing left to patch.
		if (is_saving or station_integrity.current > rule["below"] or stocks["parts"] < keep_parts) \
				and _withdraw(_patch_task, false):
			_patch_task = -1
			_gain({"parts": rule["parts"]}, "patch", _patch_room, -1)
		return
	if is_saving or station_integrity.current > rule["below"] or stocks["parts"] < keep_parts + rule["parts"]:
		return
	add_stock(&"parts", -rule["parts"], "patch")
	feedback.emit(_patch_room, -1, FullColonyReport.amount_text(-rule["parts"], &"parts"), false)
	_patch_task = _add_job(FullJobKind.PATCH, _patch_room, job_seconds(FullJobKind.PATCH))


# Takes a job nobody holds off the board. With `even_begun` false, work already
# done on it is not thrown away. True when it is gone.
func _withdraw(task_id: int, even_begun: bool) -> bool:
	var task := _task(task_id)
	if task == null or task.is_claimed() or (task.progress > 0.0 and not even_begun):
		return false
	task_board.cancel_task(task_id)
	return true


func _offer_salvage() -> void:
	var rule: Dictionary = config["salvage"]
	if task_board == null:
		return
	if stocks["parts"] >= rule["below"]:
		# Above the limit it would only bring waste.
		_salvage_task_ids = _salvage_task_ids.filter(func(id: int) -> bool: return not _withdraw(id, true))
		return
	if _salvage_task_ids.size() >= int(rule["open"]):
		return
	_salvage_task_ids.append(_add_job(FullJobKind.SALVAGE, StringName(rule["room"]), job_seconds(FullJobKind.SALVAGE)))


func _on_job_finished(kind: StringName, room_id: StringName, machine_id: int, worker: int) -> void:
	if _ended:
		return
	if worker >= 0 and worker < crew.members.size():
		crew.record_job(worker, kind)
	match kind:
		FullCrisisKind.BREACH, FullCrisisKind.MALFUNCTION:
			crises_fixed += 1
			if worker < 0:
				feedback.emit(room_id, -1, tr("FIXED BY ARM"), true)
			_gain({"waste": config["waste"]["per_crisis"]}, "crisis", room_id, -1)
			if kind == FullCrisisKind.BREACH:
				_gain({"parts": -config["breach"]["parts"]}, "crisis", room_id, -1)
		FullJobKind.PATCH:
			_patch_task = -1
			patches_done += 1
			station_integrity.repair(config["patch"]["integrity"])
			feedback.emit(room_id, -1, tr("+%d hull") % int(config["patch"]["integrity"]), true)
		FullJobKind.SALVAGE:
			_salvage_task_ids = _salvage_task_ids.filter(func(id: int) -> bool: return _task(id) != null)
			_gain({"parts": config["salvage"]["parts"], "waste": config["salvage"]["waste"]}, "job", room_id, -1)
		_:
			_finish_machine_job(machine_by_id(machine_id))


func _finish_machine_job(machine: FullMachine) -> void:
	if machine == null:
		return
	machine.task_id = -1
	var was_ready := machine.state == FullMachine.State.READY
	machine.state = FullMachine.State.WAITING
	machine.progress = 0.0
	if was_ready:
		var out: Dictionary = output_of(machine.type, machine.is_home)
		_gain(out, "job", machine.room_id, machine.slot)
	else:
		_built_types[machine.type] = true
		feedback.emit(machine.room_id, machine.slot, tr("BUILT"), true)
	machine_changed.emit(machine)


## Stock -> amount one finished cycle of [param type] gives.
func output_of(type: StringName, home: bool) -> Dictionary:
	var def := definition(type)
	var out: Dictionary = def.get("out", {}).duplicate()
	if home:
		for stock: String in def.get("home_out", {}):
			out[stock] = out.get(stock, 0.0) + def["home_out"][stock]
	return out


func _gain(amounts: Dictionary, cause: String, room_id: StringName, slot: int) -> void:
	var text := PackedStringArray()
	var good := false
	for stock: String in amounts:
		var change := add_stock(StringName(stock), amounts[stock], cause)
		if change != 0.0:
			text.append(FullColonyReport.amount_text(change, StringName(stock)))
			good = good or (change > 0.0 and stock != "waste")
	if not text.is_empty():
		feedback.emit(room_id, slot, "  ".join(text), good)


# --- waves ----------------------------------------------------------------------------

# Draws every floor up front, so the forecast tells the truth.
func _draw_waves() -> void:
	var rows := {}
	for room_id in _map.room_ids:
		var y: float = _map.get_room(room_id)["pos"][1]
		if not rows.has(y):
			rows[y] = []
		rows[y].append(room_id)
	var heights := rows.keys()
	heights.sort()
	var floor_names: Array = config["waves"]["floor_names"]
	for entry: Dictionary in config["waves"]["list"]:
		var wave := {
			"day": int(entry["day"]), "type": StringName(entry["type"]),
			"name": config["waves"]["names"][entry["type"]],
			"floor": "", "rooms": [], "rocks": entry.get("rocks", {}), "seconds": entry.get("seconds", 0),
			"breaches": int(entry.get("rocks", {}).get("big", 0)), "started": false, "seed": 0,
		}
		# How hard the fight is; MeteorDefence reads these.
		for key: String in ["pace", "tough", "peak", "practice"]:
			if entry.has(key):
				wave[key] = entry[key]
		if wave["type"] != &"storm":
			wave["seed"] = rng.randi()
			var row := rng.randi_range(0, heights.size() - 1)
			wave["floor"] = floor_names[row] if row < floor_names.size() else tr("Floor %d") % (row + 1)
			wave["rooms"] = rows[heights[row]]
		_waves.append(wave)


func _schedule_waves(day: int) -> void:
	for wave in _waves:
		if wave["day"] == day:
			_due_waves.append([_clock + config["waves"]["start_second"], wave])


func _run_waves(delta: float) -> void:
	if storm_left > 0.0:
		storm_left = maxf(0.0, storm_left - delta)
		if storm_left == 0.0:
			storm_changed.emit(false)
	while defence == null and not _ended and not _due_waves.is_empty() and _due_waves[0][0] <= _clock:
		var wave: Dictionary = _due_waves.pop_front()[1]
		wave["started"] = true
		if wave["type"] == &"storm":
			_start_wave(wave, {})
		else:
			_open_defence(wave)
	if defence != null:
		return
	for running: Dictionary in _running_waves.duplicate():
		if running["crisis_ids"].is_empty() and (running["wave"]["type"] == &"debris" or storm_left <= 0.0):
			_running_waves.erase(running)
			wave_ended.emit(running["wave"])


func _start_wave(wave: Dictionary, crisis_ids: Dictionary) -> void:
	_running_waves.append({"wave": wave, "crisis_ids": crisis_ids})
	if wave["type"] != &"debris":
		storm_left = config["waves"]["storm_seconds"]
		# Switched on is what counts, also while it waits for crew or for contact to
		# drop: only then is switching it off in time a clear choice.
		_find_down_rooms()
		for machine in machines:
			if _is_active(machine) and definition(machine.type).get("job", "") == String(FullJobKind.UPLINK):
				_gain({"signal": -config["waves"]["antenna_on_loss"]}, "storm", machine.room_id, machine.slot)
				break
		storm_changed.emit(true)
	wave_started.emit(wave)


# --- meteor defence ---------------------------------------------------------------------

## Tells the colony that somebody shows [member defence]: every clock of the
## station stops until [method settle_defence]. Call it inside the handler of
## [signal defence_requested]. If [param view] leaves the tree before that, the
## colony settles the fight, so a run can never get stuck.
func accept_defence(view: Node = null) -> void:
	if defence == null or _defence_accepted:
		return
	_defence_accepted = true
	for system: Node in [day_cycle, colonists, task_board, crisis_director, ops, self]:
		if system != null and system.is_processing():
			system.set_process(false)
			_held.append(system)
	if view != null:
		_defence_view = view
		view.tree_exiting.connect(_on_view_gone, CONNECT_DEFERRED)


## Books what the fight cost and brought, starts the breaches and the storm, and
## lets the clocks run again. [param result] is [method FullMeteorDefence.result]; a
## fight that is not over is first played to its end with auto-fire. Does nothing
## without a fight.
func settle_defence(result: Dictionary = {}) -> void:
	if defence == null:
		return
	if result.is_empty() or not defence.is_over():
		defence.finish()
		result = defence.result()
	var wave := defence.wave
	_close_defence()
	var breached: Array = result["breaches"]
	wave["breaches"] = breached.size()
	var room_id: StringName = breached[0] if not breached.is_empty() else wave["rooms"][1]
	_gain({"parts": -result["parts_spent"]}, "wave", room_id, -1)
	_gain({"parts": result["parts_gained"], "food": result["food_gained"]}, "wave", room_id, -1)
	if result["hull_lost"] > 0 and station_integrity != null:
		feedback.emit(room_id, -1, tr("-%d hull") % int(result["hull_lost"]), false)
		# Set first: the result screen asks for the cause while this call still runs.
		hull_lost_to_rocks += int(result["hull_lost"])
		lost_to_rocks = station_integrity.current <= result["hull_lost"]
		station_integrity.apply_damage(result["hull_lost"])
	# The last hit may have ended the run.
	if not _ended:
		var ids := {}
		for i in breached.size():
			if crisis_director != null:
				ids[crisis_director.add_crisis(FullCrisisKind.BREACH, breached[i], i * config["waves"]["breach_gap_seconds"])] = true
		_start_wave(wave, ids)
	defence_ended.emit(result)


## True while a view shows a fight and the station waits for it.
func is_defending() -> bool:
	return defence != null and _defence_accepted


func _open_defence(wave: Dictionary) -> void:
	if _defence_config.is_empty():
		_defence_config = FullMeteorDefence.load_config()
		if _defence_config.is_empty():
			# Reported already; the run goes on without rocks.
			wave["breaches"] = 0
			_start_wave(wave, {})
			return
	defence = FullMeteorDefence.new()
	var upgrades := {}
	if ops != null:
		upgrades = {"bolts": roundi(ops.upgrade_factor("gun_bolts")), "recharge": ops.upgrade_factor("gun_recharge")}
	defence.configure(_defence_config, wave, wave["seed"], power_supply - power_demand, int(stocks["parts"]), upgrades)
	defence.parts_room = int(config["caps"]["parts"])
	defence.food_room = int(config["caps"]["food"] - stocks["food"])
	_defence_accepted = false
	defence_requested.emit(defence, wave)
	if defence != null and not _defence_accepted:
		settle_defence()


func _close_defence() -> void:
	defence = null
	_defence_accepted = false
	for system in _held:
		if is_instance_valid(system):
			system.set_process(true)
	_held.clear()
	if is_instance_valid(_defence_view):
		_defence_view.tree_exiting.disconnect(_on_view_gone)
	_defence_view = null


# Not when the whole scene goes, as for a new run.
func _on_view_gone() -> void:
	if is_defending() and is_inside_tree() and not is_queued_for_deletion():
		settle_defence()


# --- days and events --------------------------------------------------------------------

func _on_day_started(day: int) -> void:
	if day == 1:
		begin()
	if not _begun or _ended:
		return
	if day == 1 and crisis_director != null:
		# Time to read the screen and place the first machine.
		crisis_director.hold_until(config["start"]["quiet_seconds"])
	_schedule_waves(day)
	_wear_out()


# More machines, more faults: growth has a price in crew time.
func _wear_out() -> void:
	if crisis_director == null or crisis_director.curve == null:
		return
	var built := machines.filter(func(machine: FullMachine) -> bool: return machine.is_built())
	var curve: FullCrisisCurve = crisis_director.curve
	for i in built.size() / int(config["wear"]["machines_per_fault"]):
		var delay := rng.randf_range(curve.min_start_delay_seconds, _day_length() * curve.latest_start_day_fraction)
		crisis_director.add_crisis(FullCrisisKind.MALFUNCTION, built[rng.randi_range(0, built.size() - 1)].room_id, delay)


func _on_day_ended(day: int) -> void:
	var rule: Dictionary = config.get("newcomers", {})
	if not _begun or _ended or colonists == null or not rule["days"].has(float(day)):
		return
	if stocks["signal"] < rule["min_signal"] or crew.members.size() >= int(config["crew"]["max"]):
		return
	var pool: Array = rule["people"].filter(func(person: Dictionary) -> bool: return not _hired.has(person["name"]))
	newcomer_offer = []
	while newcomer_offer.size() < int(rule["choices"]) and not pool.is_empty():
		var person: Dictionary = pool.pop_at(rng.randi_range(0, pool.size() - 1)).duplicate()
		# Two people drawn from one picture would look like one person twice.
		var others := pool.filter(func(other: Dictionary) -> bool: return other["sprite"] != person["sprite"])
		pool = others if not others.is_empty() else pool
		person["trait_id"] = crew.draw_trait()
		person["trait"] = config["traits"].get(String(person["trait_id"]), {})
		newcomer_offer.append(person)
	if not newcomer_offer.is_empty():
		newcomer_offered.emit(newcomer_offer)


func _on_crisis_started(_crisis_id: int, kind: StringName, room_id: StringName) -> void:
	if not _begun:
		return
	_log_flow(_LABOUR, job_seconds(kind))
	if kind == FullCrisisKind.BREACH:
		_patch_room = room_id


func _on_crisis_resolved(crisis_id: int) -> void:
	for running in _running_waves:
		running["crisis_ids"].erase(crisis_id)


func _on_game_ended(_won: bool, _reason: StringName) -> void:
	_ended = true
	newcomer_offer = []
	if defence != null:
		_close_defence()
		defence_ended.emit({})


# --- bookkeeping ---------------------------------------------------------------------------

func _today() -> int:
	return day_cycle.current_day if day_cycle != null else int(_clock / _day_length()) + 1


func _day_length() -> float:
	return day_cycle.day_length if day_cycle != null else 60.0


# One entry per second is enough for a daily rate and keeps the list short.
func _log_flow(flow: StringName, amount: float) -> void:
	if amount == 0.0:
		return
	var entries: Array = _flows.get_or_add(flow, [])
	var second := floori(_clock)
	if not entries.is_empty() and entries[-1][0] == second:
		entries[-1][1] += amount
	else:
		entries.append([second, amount])


func _flow_per_day(flow: StringName) -> float:
	var day := _day_length()
	var entries: Array = _flows.get(flow, [])
	while not entries.is_empty() and entries[0][0] < floori(_clock - day):
		entries.pop_front()
	var total := 0.0
	for entry: Array in entries:
		total += entry[1]
	# Before the first day is over, half a day is the shortest base for a rate.
	return total * day / clampf(_clock, day / 2.0, day)
