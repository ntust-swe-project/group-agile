## Plays whole runs of Colony mode without a window, to tune `assets/data/colony.json`
## (story 014). Not part of the game.
##
##     godot --headless --path . -s res://tools/balance/simulate_colony.gd -- <player> <first seed> <runs>
##
## player: "idle"   = never builds, takes the first upgrade;
##         "goals"  = builds what the goal line asks for, in its best room, and
##                    nothing else: a new player who follows the hints;
##         "full"   = "goals", then goes on building by PLAN;
##         "casual" = "full", but looks at the station only every 10 seconds.
## Prints one line per run: player, seed, won, day, integrity left, machines built,
## stocks, repairs by colonists and by arms, reason; then one line for each of days 1 to 3
## with the stocks and machines at its end.
extends SceneTree

const STEP := 0.1
const LOOK_SECONDS := 10.0
const UPGRADE_ORDER: Array[StringName] = [&"plating", &"tools", &"boots", &"coffee", &"bunks", &"relay", &"shutters"]
## Where a machine is put first; its home room comes before these.
const ROOM_ORDER: Array[StringName] = [&"storage", &"garden", &"lab", &"engine", &"bridge", &"dorm"]
## What "full" builds after the goals: power first, and an arm beside every machine.
const PLAN := [[&"arm", &"engine"], [&"solar", &"bridge"], [&"arm", &"bridge"], [&"recycler", &"lab"],
	[&"arm", &"lab"], [&"solar", &"dorm"], [&"arm", &"dorm"]]

var _ended := false
var _won := false
var _reason: StringName


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.get_node("/root/Events").game_ended.connect(func(won: bool, reason: StringName) -> void:
		_ended = true
		_won = won
		_reason = reason)
	for i in int(args[2]):
		await _play(args[0], int(args[1]) + i)
	quit()


func _play(player: String, run_seed: int) -> void:
	_ended = false
	var main: Node = load("res://src/colony.tscn").instantiate()
	var director := main.get_node("CrisisDirector")
	var ops := main.get_node("StationOps")
	var colony := main.get_node("Colony")
	var cycle := main.get_node("DayCycle")
	director.run_seed = run_seed
	ops.rng.seed = run_seed
	var systems := ["Colonists", "TaskBoard", "CrisisDirector", "StationOps", "Colony"]
	for path: String in systems:
		main.get_node(path).auto_tick = false
	root.add_child(main)
	cycle.set_process(false)
	await process_frame
	await process_frame
	var steps := 0
	var days := PackedStringArray()
	while not _ended:
		var day: int = cycle.current_day
		cycle.advance(STEP)
		for path: String in systems:
			main.get_node(path).tick(STEP)
		steps += 1
		if not ops.offer.is_empty():
			_choose_upgrade(ops)
		if player != "idle" and steps % roundi((LOOK_SECONDS if player == "casual" else 1.0) / STEP) == 0:
			_build(player, colony)
			_give_orders(ops, director)
		if day <= 3 and cycle.current_day != day:
			days.append("  day %d: %s machines=%d hull=%.0f" % [day, _stock_text(colony),
				colony.built_count, main.get_node("StationIntegrity").current])
	var fixed := 0
	for count: int in ops.repairs.values():
		fixed += count
	print("RUN %s %d %s %d %.1f built=%d %s fixed=%d/%d %s" % [player, run_seed, _won, cycle.current_day,
		main.get_node("StationIntegrity").current, colony.built_count, _stock_text(colony), fixed, ops.module_repairs, _reason])
	for line in days:
		print(line)
	main.free()
	await process_frame


func _stock_text(colony: Node) -> String:
	return "food=%d parts=%d waste=%d power=%d/%d" % [colony.stocks[&"food"], colony.stocks[&"parts"],
		colony.stocks[&"waste"], colony.power_demand, colony.power_supply]


func _choose_upgrade(ops: Node) -> void:
	for id in UPGRADE_ORDER:
		if ops.offer.has(id):
			ops.choose_upgrade(id)
			return


# Follows the goal line; afterwards "full" and "casual" go on with PLAN.
func _build(player: String, colony: Node) -> void:
	# One blueprint at a time, or a slow crew would get a whole list of them.
	if colony.machines.any(func(machine: RefCounted) -> bool: return not machine.is_built()):
		return
	for type: String in colony.current_goal()["types"]:
		if _place(colony, StringName(type)):
			return
	if colony.current_goal()["types"].is_empty() and player != "goals":
		for entry: Array in PLAN:
			if colony.machines.any(func(machine: RefCounted) -> bool:
					return machine.type == entry[0] and machine.room_id == entry[1]):
				continue
			# Not affordable yet: save up for it.
			if not colony.place(entry[0], entry[1], 0):
				colony.place(entry[0], entry[1], 1)
			return


func _place(colony: Node, type: StringName) -> bool:
	var rooms: Array = [StringName(colony.definition(type).get("home", "storage"))]
	rooms.append_array(ROOM_ORDER)
	for room_id: StringName in rooms:
		for slot in 2:
			if colony.place(type, room_id, slot):
				return true
	return false


# The priority room is where a breach is, and a seal goes to whoever repairs it.
func _give_orders(ops: Node, director: Node) -> void:
	ops.focus_room = &""
	for crisis: RefCounted in director.active_crises.values():
		if crisis.kind == &"breach":
			ops.focus_room = crisis.room_id
	for task: RefCounted in ops.task_board.tasks:
		if task.in_place and task.kind == &"breach" and task.progress < 1.0:
			ops.order_seal(task.room_id)
