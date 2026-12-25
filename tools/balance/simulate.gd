## Plays whole runs without a window to compare how much the player's decisions
## matter in simple mode (story 011). Not part of the game.
##
##     godot --headless --path . -s res://tools/balance/simulate.gd -- <player> <first seed> <runs> [config.json]
##
## player: "old"     = the game before story 011, without modules;
##         "idle"    = no decisions; the upgrade choice cannot be skipped, so it takes the first card;
##         "modules" = "idle", but spends every build point on a module (story 005);
##         "orders"  = priority room, orders and sensible upgrades, but no modules;
##         "good"    = "orders" and "modules" together, as a player paying attention would.
##         "casual"  = "good", but looks at the station only every CASUAL_LOOK seconds.
## "orders", "good" and "casual" can go without one decision, to see what it is worth:
## good-nofocus, good-nospecialty, good-noseal, good-noovertime, good-nobreak.
## config.json replaces `assets/data/station_ops.json`, to try other numbers.
## Prints one line per run: player, seed, won, day, integrity left, repairs by
## colonists, repairs by modules, reason, repairs per colonist.
extends SceneTree

const STEP := 0.1
## Game seconds between two looks of the "casual" player: 2.5 real seconds at 4x.
const CASUAL_LOOK := 10.0
## What "orders" and "good" take first when it is on offer.
const UPGRADE_ORDER: Array[StringName] = [&"plating", &"tools", &"boots", &"coffee", &"bunks", &"relay", &"shutters"]
## Where "modules" and "good" build first: rooms whose loss slows everything else.
const MODULE_ORDER: Array[StringName] = [&"engine", &"dorm", &"lab", &"garden", &"storage", &"bridge"]

var _ended := false
var _won := false
var _reason := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var events := root.get_node("/root/Events")
	events.game_ended.connect(func(won: bool, reason: StringName) -> void:
		_ended = true
		_won = won
		_reason = reason)
	for i in int(args[2]):
		await _play(args[0], int(args[1]) + i, args[3] if args.size() > 3 else "")
	quit()


func _play(player: String, run_seed: int, config_path: String) -> void:
	_ended = false
	var main: Node = load("res://src/main.tscn").instantiate()
	var director := main.get_node("CrisisDirector")
	var ops := main.get_node("StationOps")
	var auto_repair := main.get_node("AutoRepair")
	director.run_seed = run_seed
	ops.rng.seed = run_seed
	if config_path != "":
		ops.config = ops.load_config(config_path)
	for path in ["CrisisDirector", "StationOps", "Colonists", "TaskBoard", "AutoRepair"]:
		main.get_node(path).auto_tick = false
	root.add_child(main)
	if player == "old":
		for path in ["CrisisDirector", "TaskBoard", "ResultScreen", "Station"]:
			main.get_node(path).ops = null
	var cycle := main.get_node("DayCycle")
	cycle.set_process(false)
	await process_frame
	await process_frame
	var steps := 0
	while not _ended:
		cycle.advance(STEP)
		steps += 1
		if player != "old":
			# The upgrade choice pauses the game, so nobody can miss it.
			if not player.begins_with("casual") or not ops.offer.is_empty() or steps % roundi(CASUAL_LOOK / STEP) == 0:
				_decide(player, ops, director, auto_repair, main.get_node("TaskBoard"))
			ops.tick(STEP)
		main.get_node("Colonists").tick(STEP)
		main.get_node("TaskBoard").tick(STEP)
		director.tick(STEP)
		auto_repair.tick(STEP)
	var fixed := 0
	for count: int in ops.repairs.values():
		fixed += count
	print("RUN %s %d %s %d %.1f %d %d %s %s" % [player, run_seed, _won, cycle.current_day,
		main.get_node("StationIntegrity").current, fixed, ops.module_repairs, _reason,
		"/".join([ops.repairs.get(0, 0), ops.repairs.get(1, 0), ops.repairs.get(2, 0)])])
	main.free()
	await process_frame


func _decide(player: String, ops: Node, director: Node, auto_repair: Node, board: Node) -> void:
	var skipped := player.get_slice("-", 1) if player.contains("-") else ""
	player = player.get_slice("-", 0)
	var gives_orders := player in ["orders", "good", "casual"]
	if not ops.offer.is_empty():
		var pick: StringName = ops.offer[0]
		if gives_orders:
			for id in UPGRADE_ORDER:
				if ops.offer.has(id):
					pick = id
					break
		ops.choose_upgrade(pick)
	if player in ["modules", "good", "casual"]:
		for room_id in MODULE_ORDER:
			auto_repair.build(room_id)
	if not gives_orders:
		return
	ops.by_specialty = skipped != "nospecialty"
	var active: Array = director.active_crises.values()
	var worst: StringName = &""
	var best := 0.0
	for crisis in active:
		# A module will fix this one by itself.
		if crisis.kind == &"malfunction" and auto_repair.modules.has(crisis.room_id):
			continue
		# Breaches hurt most; a broken dorm or engine slows everything else.
		var weight: float = director.curve.damage_per_second(crisis.kind)
		if crisis.room_id in [&"dorm", &"engine"]:
			weight += 0.2
		if ops.is_sealed(crisis.room_id):
			weight = 0.0
		if weight > best:
			best = weight
			worst = crisis.room_id
	if skipped != "nofocus":
		# Nothing to fix: have them wait where the bridge sees the next crisis.
		ops.focus_room = worst if worst != &"" or ops.forecast().is_empty() else ops.forecast()["room_id"]
	if skipped != "noseal":
		# A seal shuts out who is still on the way, so wait until somebody is inside.
		for task in board.tasks:
			if task.in_place and task.kind == &"breach" and task.progress < 1.0:
				ops.order_seal(task.room_id)
	if active.size() >= 2 and skipped != "noovertime":
		ops.order_overtime()
	if active.is_empty() and ops.forecast().is_empty() and skipped != "nobreak":
		ops.order_break()
