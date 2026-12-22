## Plays whole runs without a window to compare how much the player matters
## (prototype for issue #52). Not part of the game.
##
##     godot --headless --path . -s res://tools/balance/simulate.gd -- <player> <first seed> <runs> [config.json]
##
## player: "old"  = the game without StationOps (before #52);
##         "idle" = never touches anything, takes the first upgrade offered;
##         "good" = simple rules a paying-attention player would follow.
## Prints one line per run: player, seed, won, day, integrity left, repairs, reason.
extends SceneTree

const STEP := 0.1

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
		await _play(args[0], int(args[1]) + i)
	quit()


func _play(player: String, run_seed: int) -> void:
	_ended = false
	var main: Node = load("res://src/main.tscn").instantiate()
	var director := main.get_node("CrisisDirector")
	var ops := main.get_node("StationOps")
	director.run_seed = run_seed
	ops.rng.seed = run_seed
	var args := OS.get_cmdline_user_args()
	if args.size() > 3:
		ops.config = ops.load_config(args[3])
	for path in ["CrisisDirector", "StationOps", "Colonists", "TaskBoard"]:
		main.get_node(path).auto_tick = false
	root.add_child(main)
	if player == "old":
		for path in ["CrisisDirector", "TaskBoard", "ResultScreen", "Station"]:
			main.get_node(path).ops = null
	var cycle := main.get_node("DayCycle")
	cycle.set_process(false)
	await process_frame
	await process_frame
	while not _ended:
		cycle.advance(STEP)
		if player != "old":
			_decide(player, ops, director)
			ops.tick(STEP)
		main.get_node("Colonists").tick(STEP)
		main.get_node("TaskBoard").tick(STEP)
		director.tick(STEP)
	var fixed := 0
	for count: int in ops.repairs.values():
		fixed += count
	print("RUN %s %d %s %d %.1f %d %s" % [player, run_seed, _won, cycle.current_day,
		main.get_node("StationIntegrity").current, fixed, _reason])
	main.free()
	await process_frame


func _decide(player: String, ops: Node, director: Node) -> void:
	if not ops.offer.is_empty():
		var pick: StringName = ops.offer[0]
		if player == "good":
			for id: StringName in [&"plating", &"tools", &"boots", &"coffee", &"bunks", &"relay", &"shutters"]:
				if ops.offer.has(id):
					pick = id
					break
		ops.choose_upgrade(pick)
	if player != "good":
		return
	ops.by_specialty = true
	var active: Array = director.active_crises.values()
	var worst: StringName = &""
	var best := 0.0
	for crisis in active:
		# Breaches hurt most; a broken dorm or engine slows everything else.
		var weight: float = director.curve.damage_per_second(crisis.kind)
		if crisis.room_id in [&"dorm", &"engine"]:
			weight += 0.2
		if ops.is_sealed(crisis.room_id):
			weight = 0.0
		if weight > best:
			best = weight
			worst = crisis.room_id
	ops.focus_room = worst
	if active.size() >= 3 and ops.can_order(&"seal") and worst != &"":
		ops.order_seal(worst)
	if active.size() >= 2:
		ops.order_overtime()
	if active.is_empty() and ops.forecast().is_empty():
		ops.order_break()
