## The `Colony` node of `src/colony.tscn` (story 014, design/game-brief.md 經營模式):
## stocks, machines, power and meals. One chain: the crew eats and leaves waste,
## recyclers turn waste into parts or burners turn it into power, parts build
## machines, and machines need power and crew time again.
##
## The player places machines, switches them on or off and orders the one priority
## list of the TaskBoard, which rules crew and power alike; nobody is commanded
## (VISION 3.2). Simple mode has no such node, and every system works unchanged
## without it.
##
## - A machine runs a cycle on power, then waits for a crew job (JobKind); then it
##   gives its stocks. Burners have no job; solar wings and arms have no cycle.
## - A crisis stops every machine in its room. Only a service arm goes on during a
##   fault, because repairing it is its job. Arms replace the modules of story 005.
## - Growth has a price: every few machines add one fault a day, and too much waste
##   adds more.
## - Parts beyond what the next machine needs become hull patches, so a station that
##   runs well gets back some of what the crises cost it.
##
## All numbers live in [constant CONFIG_PATH]. Everything starts with
## [method begin], on day 1. Time only moves through [method tick]; tests set
## [member auto_tick] to false. Placing and switching works in a pause too.
class_name Colony
extends Node

const CONFIG_PATH := "res://assets/data/colony.json"
const PANEL := preload("res://src/ui/colony_panel.gd")
## The stored stocks. Power is not stored: see [member power_supply].
const STOCKS: Array[StringName] = [&"food", &"parts", &"waste"]
# Keeps the colony's dice apart from the crisis scheduler's for the same seed.
const _SEED_MIX := 0x51ED270B
# Numbers the data file must have, as section -> keys; all 0 or more.
const _NUMBERS := {
	"caps": ["food", "parts", "waste"],
	"core": ["power", "power_when_down"],
	"job_seconds": ["grow", "recycle", "patch"],
	"meals": ["first", "stagger", "food", "waste", "hungry_work"],
	"crew": ["routine_max_fatigue", "idle_rest_from"],
	"waste": ["per_repair", "filthy_above", "fault_every"],
	"wear": ["machines_per_fault"],
	"patch": ["parts", "hull", "keep_parts"],
	"start": ["quiet_seconds", "quiet_gap"],
	"supply": ["parts"],
}

## Something happened at a machine (or, with slot -1, in a room), as stock -> change.
signal stock_moved(room_id: StringName, slot: int, amounts: Dictionary)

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
## Contents of [constant CONFIG_PATH]; empty when the file is broken.
var config: Dictionary
## When true the node ticks itself in _process and shows its panel.
var auto_tick: bool = true
## Stock name -> amount. Empty before [method begin].
var stocks: Dictionary = {}
## Every machine and blueprint, oldest first.
var machines: Array[Machine] = []
## Power delivered right now.
var power_supply: float = 0.0
## Power asked for right now; above the supply, machines go dark.
var power_demand: float = 0.0
## Machines finished in this run, for the result screen.
var built_count: int = 0
## Hull won back by patches in this run, for the result screen.
var hull_patched: float = 0.0
## Room graph, for room names and checks.
var map: StationMap
## All dice of the colony. [method begin] seeds it from the crisis director's run
## seed, so one printed seed replays the whole run.
var rng := RandomNumberGenerator.new()

var _ended: bool = false
var _clock: float = 0.0
var _next_machine_id: int = 1
# Stock -> [second, change] pairs of the last day, oldest first.
var _flows: Dictionary = {}
# Per colonist: clock time of the next meal, and whether the last one was missed.
var _next_meal: Array[float] = []
var _hungry: Array[bool] = []
# Progress towards the next fault caused by waste, 0 to 1.
var _filth: float = 0.0
# Open hull patch on the TaskBoard, or -1, and where the hull was last hit.
var _patch_task: int = -1
var _patch_room: StringName


func _ready() -> void:
	map = StationMap.new()
	map.setup(StationMap.load_data())
	if config.is_empty():
		config = load_config()
	if config.is_empty():
		set_process(false)
		return
	Events.day_started.connect(_on_day_started)
	Events.game_ended.connect(_on_game_ended)
	set_process(auto_tick)
	if auto_tick:
		var panel := PANEL.new()
		panel.colony = self
		add_child(panel)


## Returns an empty string when [param data] is a valid config, otherwise what is
## wrong. Pure: no file access.
static func validate(data: Variant) -> String:
	if not data is Dictionary:
		return "config must be a JSON object"
	for section: String in _NUMBERS:
		if not data.get(section) is Dictionary:
			return "'%s' must be an object" % section
		for key: String in _NUMBERS[section]:
			if not _is_number(data[section], key):
				return "%s: '%s' must be a number, 0 or more" % [section, key]
	for key: String in ["fault_every", "machines_per_fault"]:
		if data["waste" if key == "fault_every" else "wear"][key] < 1:
			return "'%s' must be at least 1" % key
	for key: String in ["slots_per_room", "refund"]:
		if not _is_number(data, key):
			return "'%s' must be a number, 0 or more" % key
	for stock in STOCKS:
		if not data["start"].get("stocks") is Dictionary or not _is_number(data["start"]["stocks"], String(stock)):
			return "start: 'stocks' must give a number for %s" % stock
	if not data.get("machines") is Dictionary or data["machines"].is_empty():
		return "'machines' must be an object with at least one machine"
	for type: String in data["machines"]:
		var error := _validate_machine(data["machines"][type], data["job_seconds"])
		if error != "":
			return "machines.%s: %s" % [type, error]
	if not data.get("default_priority") is Array or not data.get("goals") is Array:
		return "'default_priority' and 'goals' must be lists"
	for kind: StringName in JobKind.ALL:
		if not data["default_priority"].has(String(kind)):
			return "default_priority is missing %s" % kind
	return ""


static func _validate_machine(def: Variant, job_seconds: Dictionary) -> String:
	if not def is Dictionary:
		return "must be an object"
	for key: String in ["name", "good", "bad"]:
		if not def.get(key) is String:
			return "'%s' must be a string" % key
	if not _is_number(def, "cost") or not _is_number(def, "build_seconds"):
		return "'cost' and 'build_seconds' must be numbers, 0 or more"
	if not typeof(def.get("power")) in [TYPE_INT, TYPE_FLOAT]:
		return "'power' must be a number"
	if def.has("job") and (not job_seconds.has(def["job"]) or not _is_number(def, "cycle_seconds")):
		return "a machine with a job needs a known 'job' and 'cycle_seconds'"
	return ""


static func _is_number(data: Dictionary, key: String) -> bool:
	return typeof(data.get(key)) in [TYPE_INT, TYPE_FLOAT] and data[key] >= 0


## Reads and validates [param path]. Pushes an error and returns {} when the file
## is missing, not JSON, or invalid.
static func load_config(path: String = CONFIG_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Colony: file not found: %s" % path)
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var error := validate(data)
	if error != "":
		push_error("Colony: %s: %s" % [path, error])
		return {}
	return data


func _process(delta: float) -> void:
	tick(delta)


## Hands out the starting stocks, machines and priority list. Runs once, on
## day_started(1).
func begin() -> void:
	if not stocks.is_empty() or config.is_empty():
		return
	rng.seed = crisis_director.run_seed ^ _SEED_MIX
	for stock in STOCKS:
		stocks[stock] = float(config["start"]["stocks"][String(stock)])
	var order: Array[StringName] = []
	order.assign(config["default_priority"])
	task_board.priority_order = order
	task_board.job_finished.connect(_on_job_finished)
	if ops != null:
		ops.upgrade_offered.connect(_on_supply_drop)
	_patch_room = StringName(config["supply"]["room"])
	for entry: Array in config["start"]["machines"]:
		_add_machine(StringName(entry[0]), StringName(entry[1]), int(entry[2])).state = Machine.State.WAITING
	for i in colonists.colonists.size():
		_next_meal.append(config["meals"]["first"] + i * config["meals"]["stagger"])
		_hungry.append(false)
	refresh()


## Advances meals, power, cycles, arms and filth by [param delta] seconds. Does
## nothing before [method begin] and after the run has ended.
func tick(delta: float) -> void:
	if stocks.is_empty() or _ended or delta <= 0.0:
		return
	_clock += delta
	_serve_meals()
	_run_generators(delta)
	_share_power()
	_run_cycles(delta)
	_run_arms(delta)
	_spread_filth(delta)
	_offer_patch()
	_refresh_stops()


## Works out again who has power and why machines stand still, without moving time,
## so a switch thrown in a pause shows its effect at once.
func refresh() -> void:
	if stocks.is_empty() or _ended:
		return
	_run_generators(0.0)
	_share_power()
	_refresh_stops()


# --- the player's requests ----------------------------------------------------

## Why [param type] cannot be placed in [param slot] of [param room_id], as text for
## the player; "" when it can.
func placement_error(type: StringName, room_id: StringName, slot: int) -> String:
	if _ended or stocks.is_empty() or not map.has_room(room_id) or slot < 0 or slot >= int(config["slots_per_room"]):
		return tr("No slot there")
	if not allows_room(type, room_id):
		return tr("Not in this room")
	if machine_at(room_id, slot) != null:
		return tr("This slot is taken")
	if stocks[&"parts"] < definition(type)["cost"]:
		return tr("Needs %d parts") % int(definition(type)["cost"])
	return ""


## Pays for a [param type] and puts its blueprint in the slot for the crew to
## build. False when [method placement_error] gives a reason.
func place(type: StringName, room_id: StringName, slot: int) -> bool:
	if placement_error(type, room_id, slot) != "":
		return false
	var def := definition(type)
	# Paid for, not used up: building stays out of the change per day.
	stocks[&"parts"] -= def["cost"]
	var machine := _add_machine(type, room_id, slot)
	machine.task_id = task_board.add_task(JobKind.BUILD, room_id, -1, def["build_seconds"], machine.id)
	stock_moved.emit(room_id, slot, {&"parts": -def["cost"]})
	refresh()
	return true


## Parts that taking down [param machine] gives back: all of them for a blueprint,
## the `refund` share, rounded down, for a built machine.
func refund_of(machine: Machine) -> int:
	var cost: float = definition(machine.type)["cost"]
	return floori(cost * config["refund"]) if machine.is_built() else int(cost)


## Takes [param machine] down and returns the parts of [method refund_of], as far as
## the store has room.
func remove(machine: Machine) -> void:
	if _ended or not machines.has(machine):
		return
	task_board.cancel_task(machine.task_id)
	machines.erase(machine)
	var back := minf(refund_of(machine), config["caps"]["parts"] - stocks[&"parts"])
	stocks[&"parts"] += back
	stock_moved.emit(machine.room_id, machine.slot, {&"parts": back})
	refresh()


## Switches [param machine] on or off.
func set_on(machine: Machine, is_on: bool) -> void:
	machine.is_on = is_on
	refresh()


# --- questions ------------------------------------------------------------------

## Data entry of a machine type.
func definition(type: StringName) -> Dictionary:
	return config["machines"][String(type)]


## True when [param type] may stand in [param room_id], whatever it costs.
func allows_room(type: StringName, room_id: StringName) -> bool:
	var rooms: Array = definition(type).get("rooms", [])
	return rooms.is_empty() or rooms.has(String(room_id))


## True when [param room_id] gives [param type] its bonus.
func is_home(type: StringName, room_id: StringName) -> bool:
	return definition(type).get("home", "") == String(room_id)


## The machine or blueprint in that slot, or null.
func machine_at(room_id: StringName, slot: int) -> Machine:
	for machine in machines:
		if machine.room_id == room_id and machine.slot == slot:
			return machine
	return null


## Power of a [param type] in [param room_id], bonus included: above 0 delivers,
## below 0 uses.
func power_in(type: StringName, room_id: StringName) -> float:
	var def := definition(type)
	return def["power"] + (def.get("home_power", 0.0) if is_home(type, room_id) else 0.0)


## Stock -> amount one finished cycle of [param type] gives in [param room_id].
func output_of(type: StringName, room_id: StringName) -> Dictionary:
	var def := definition(type)
	var out: Dictionary = def.get("out", {}).duplicate()
	if is_home(type, room_id):
		for stock: String in def.get("home_out", {}):
			out[stock] = out.get(stock, 0.0) + def["home_out"][stock]
	return out


## 0 to 1: building for a blueprint, the cycle while running, the crew job once
## ready; 0 for machines without a cycle.
func progress_of(machine: Machine) -> float:
	if machine.state == Machine.State.RUNNING:
		return clampf(machine.progress / definition(machine.type)["cycle_seconds"], 0.0, 1.0)
	var task: WorkTask = task_board.find_task(machine.task_id)
	return task.ratio() if task != null else 0.0


## Change of [param stock] over the last day, without what the player spent on or got
## back for machines. Scaled up while the first day is still young.
func net_per_day(stock: StringName) -> float:
	var day: float = day_cycle.day_length
	var total := 0.0
	for entry: Array in _flows.get(stock, []):
		if entry[0] > _clock - day:
			total += entry[1]
	return total * day / clampf(_clock, day / 2.0, day)


## True while there is enough waste around to cause faults.
func is_filthy() -> bool:
	return stocks.get(&"waste", 0.0) > config["waste"]["filthy_above"]


## True while colonist [param index] goes without a meal.
func is_hungry(index: int) -> bool:
	return index < _hungry.size() and _hungry[index]


## True while the core gives less power because of a crisis in its room.
func is_core_down() -> bool:
	return _crisis_kinds(StringName(config["core"]["room"])) != []


## The goal the player works towards as {text, types}; `types` lists the machines
## that would meet it. After the last goal `types` is empty.
func current_goal() -> Dictionary:
	for goal: Dictionary in config["goals"]:
		var types: Array = goal["types"]
		var count := machines.filter(func(machine: Machine) -> bool:
			return machine.is_built() and (types.is_empty() or types.has(String(machine.type)))).size()
		if count < goal["count"]:
			return goal
	return {"text": config["last_goal"], "types": []}


# --- asked by the TaskBoard -------------------------------------------------------

## Work speed of colonist [param index]; slower when hungry.
func work_scale(index: int) -> float:
	return config["meals"]["hungry_work"] if is_hungry(index) else 1.0


## Whether colonist [param index] may take [param task] now. Never what a service arm
## will do; otherwise crisis work always, and routine work while fresh enough.
func may_claim(index: int, task: WorkTask) -> bool:
	if _has_arm_for(task):
		return false
	return JobKind.is_crisis(task.kind) or colonists.colonists[index].fatigue < config["crew"]["routine_max_fatigue"]


## Fatigue from which a colonist with nothing to do goes to bed.
func idle_rest_from() -> float:
	return config["crew"]["idle_rest_from"]


# --- stocks and meals -------------------------------------------------------------

# Changes stocks within 0 and their caps, and tells what really changed.
func _move(amounts: Dictionary, room_id: StringName, slot: int) -> void:
	var moved := {}
	for stock: String in amounts:
		var id := StringName(stock)
		var before: float = stocks[id]
		stocks[id] = clampf(before + amounts[stock], 0.0, config["caps"][stock])
		if stocks[id] != before:
			moved[id] = stocks[id] - before
			_log_flow(id, moved[id])
	if not moved.is_empty():
		stock_moved.emit(room_id, slot, moved)


func _log_flow(stock: StringName, change: float) -> void:
	var entries: Array = _flows.get_or_add(stock, [])
	while not entries.is_empty() and entries[0][0] <= _clock - day_cycle.day_length:
		entries.pop_front()
	entries.append([_clock, change])


# Everybody eats once a day. A missed meal means slow work until the next one.
func _serve_meals() -> void:
	var rule: Dictionary = config["meals"]
	for i in _next_meal.size():
		if _clock < _next_meal[i]:
			continue
		_next_meal[i] += day_cycle.day_length
		_hungry[i] = stocks[&"food"] < rule["food"]
		if not _hungry[i]:
			_move({"food": -rule["food"], "waste": rule["waste"]}, colonists.colonists[i].mover.room_id, -1)


# --- power, cycles and arms -----------------------------------------------------

func _add_machine(type: StringName, room_id: StringName, slot: int) -> Machine:
	var machine := Machine.new()
	machine.id = _next_machine_id
	_next_machine_id += 1
	machine.type = type
	machine.room_id = room_id
	machine.slot = slot
	machines.append(machine)
	return machine


# Kinds of the unresolved crises in [param room_id].
func _crisis_kinds(room_id: StringName) -> Array:
	return crisis_director.active_crises.values().filter(
		func(crisis: Crisis) -> bool: return crisis.room_id == room_id).map(
		func(crisis: Crisis) -> StringName: return crisis.kind)


# True when a crisis stops [param machine]. A fault does not stop an arm.
func _is_stopped_by_crisis(machine: Machine) -> bool:
	var kinds := _crisis_kinds(machine.room_id)
	return kinds.has(CrisisKind.BREACH) or (not kinds.is_empty() and not definition(machine.type).has("arm_speed"))


func _is_active(machine: Machine) -> bool:
	return machine.is_built() and machine.is_on and not _is_stopped_by_crisis(machine)


# Enough waste to start a cycle. `keep` is what the machine leaves for others.
func _has_inputs(def: Dictionary) -> bool:
	for stock: String in def.get("in", {}):
		if stocks[StringName(stock)] < def["in"][stock] + def.get("keep", {}).get(stock, 0.0):
			return false
	return true


# True when nothing the machine is there for would fit in the store.
func _is_output_full(def: Dictionary) -> bool:
	var wanted: Array = def.get("out", {}).keys().filter(func(stock: String) -> bool: return stock != "waste")
	return not wanted.is_empty() and wanted.all(func(stock: String) -> bool:
		return stocks[StringName(stock)] >= config["caps"][stock])


func _can_start(def: Dictionary) -> bool:
	return _has_inputs(def) and not _is_output_full(def)


# With a delta of 0 nothing starts or burns; it only says what delivers.
func _run_generators(delta: float) -> void:
	power_supply = config["core"]["power_when_down" if is_core_down() else "power"]
	for machine in machines:
		var def := definition(machine.type)
		if def["power"] <= 0.0:
			continue
		machine.powered = _is_active(machine)
		if machine.powered and def.has("cycle_seconds"):
			if machine.state == Machine.State.RUNNING:
				machine.progress += delta
				if machine.progress >= def["cycle_seconds"]:
					machine.state = Machine.State.WAITING
			if machine.state == Machine.State.WAITING:
				machine.powered = _can_start(def)
				if machine.powered and delta > 0.0:
					_start_cycle(machine, def)
		if machine.powered:
			power_supply += power_in(machine.type, machine.room_id)


func _share_power() -> void:
	for machine in machines:
		var def := definition(machine.type)
		machine.wants_power = def["power"] < 0.0 and _is_active(machine) and machine.state != Machine.State.READY \
				and (machine.state == Machine.State.RUNNING or _can_start(def))
	power_demand = PowerGrid.allocate(machines, power_supply, task_board.priority_order, config["machines"])


func _start_cycle(machine: Machine, def: Dictionary) -> void:
	var used := {}
	for stock: String in def.get("in", {}):
		used[stock] = -def["in"][stock]
	_move(used, machine.room_id, machine.slot)
	machine.state = Machine.State.RUNNING
	machine.progress = 0.0


func _run_cycles(delta: float) -> void:
	for machine in machines:
		var def := definition(machine.type)
		if not machine.powered or not def.has("job"):
			continue
		if machine.state == Machine.State.WAITING:
			# Another machine may have taken the last input in this tick.
			if not _can_start(def):
				continue
			_start_cycle(machine, def)
		machine.progress += delta
		if machine.progress >= def["cycle_seconds"]:
			machine.state = Machine.State.READY
			var kind: String = def["job"]
			machine.task_id = task_board.add_task(StringName(kind), machine.room_id, -1, config["job_seconds"][kind], machine.id)


# Arms work on what nobody has taken; a job a colonist already holds stays theirs.
func _run_arms(delta: float) -> void:
	for machine in machines:
		var def := definition(machine.type)
		if not def.has("arm_speed") or not machine.powered:
			continue
		var best: WorkTask = null
		for task: WorkTask in task_board.tasks:
			if task.room_id == machine.room_id and not task.is_claimed() and JobKind.ARM_CAN_DO.has(task.kind) \
					and (best == null or task_board.rank_of(task) < task_board.rank_of(best)):
				best = task
		if best != null:
			task_board.apply_work(best.id, def["arm_speed"] * delta)


func _has_arm_for(task: WorkTask) -> bool:
	return JobKind.ARM_CAN_DO.has(task.kind) and machines.any(func(machine: Machine) -> bool:
		return machine.room_id == task.room_id and machine.powered and definition(machine.type).has("arm_speed"))


func _refresh_stops() -> void:
	for machine in machines:
		machine.stop = _stop_of(machine)


func _stop_of(machine: Machine) -> Machine.Stop:
	if not machine.is_built():
		return Machine.Stop.NONE
	if not machine.is_on:
		return Machine.Stop.OFF
	if _is_stopped_by_crisis(machine):
		return Machine.Stop.ROOM_DOWN
	if machine.state == Machine.State.READY:
		var task: WorkTask = task_board.find_task(machine.task_id)
		var is_being_done := task != null and (task.is_claimed() or _has_arm_for(task))
		return Machine.Stop.NONE if is_being_done else Machine.Stop.NEEDS_CREW
	if machine.powered:
		return Machine.Stop.NONE
	if machine.wants_power:
		return Machine.Stop.NO_POWER
	var def := definition(machine.type)
	return Machine.Stop.STOCK_FULL if _is_output_full(def) else Machine.Stop.NO_WASTE


# --- faults, jobs and events ------------------------------------------------------

func _spread_filth(delta: float) -> void:
	if not is_filthy():
		return
	_filth += delta / config["waste"]["fault_every"]
	if _filth >= 1.0:
		_filth = 0.0
		crisis_director.add_crisis(CrisisKind.MALFUNCTION, map.room_ids[rng.randi() % map.room_ids.size()])


# More machines, more faults, in the rooms where the machines stand.
func _wear_out() -> void:
	var built := machines.filter(func(machine: Machine) -> bool: return machine.is_built())
	var curve: CrisisCurve = crisis_director.curve
	if curve == null:
		return
	# 18 machines at 12 per fault: one fault for sure, and a second one every other day.
	var expected: float = built.size() / config["wear"]["machines_per_fault"]
	for i in floori(expected) + int(rng.randf() < fmod(expected, 1.0)):
		var delay := rng.randf_range(curve.min_start_delay_seconds, day_cycle.day_length * curve.latest_start_day_fraction)
		crisis_director.add_crisis(CrisisKind.MALFUNCTION, built[rng.randi() % built.size()].room_id, delay)


# The parts are set aside when the job is offered, so nothing else can spend them.
func _offer_patch() -> void:
	var rule: Dictionary = config["patch"]
	if _patch_task >= 0 or stocks[&"parts"] < rule["keep_parts"] + rule["parts"] \
			or station_integrity.current > station_integrity.max_value - rule["hull"]:
		return
	_move({"parts": -rule["parts"]}, _patch_room, -1)
	_patch_task = task_board.add_task(JobKind.PATCH, _patch_room, -1, config["job_seconds"]["patch"])


func _on_job_finished(task: WorkTask) -> void:
	if _ended:
		return
	if JobKind.is_crisis(task.kind):
		_move({"waste": config["waste"]["per_repair"]}, task.room_id, -1)
		if task.kind == CrisisKind.BREACH:
			_patch_room = task.room_id
		return
	if task.kind == JobKind.PATCH:
		_patch_task = -1
		station_integrity.repair(config["patch"]["hull"])
		hull_patched += config["patch"]["hull"]
		return
	for machine in machines:
		if machine.id != task.machine_id:
			continue
		var was_built := machine.is_built()
		machine.task_id = -1
		machine.state = Machine.State.WAITING
		if was_built:
			_move(output_of(machine.type, machine.room_id), machine.room_id, machine.slot)
		else:
			built_count += 1
		return


# The supply drop of the upgrades also brings parts, so a station that spent
# everything can always start again.
func _on_supply_drop(_ids: Array[StringName]) -> void:
	_move({"parts": config["supply"]["parts"]}, StringName(config["supply"]["room"]), -1)


func _on_day_started(day: int) -> void:
	if _ended:
		return
	if day == 1:
		begin()
	_wear_out()
	if day == 1:
		# Time to read the screen and place the first machine. Last, so it also moves
		# worn machines back. The director has scheduled the day by now: it stands
		# before this node in the scene.
		crisis_director.hold_until(config["start"]["quiet_seconds"], config["start"]["quiet_gap"])


func _on_game_ended(_won: bool, _reason: StringName) -> void:
	_ended = true
