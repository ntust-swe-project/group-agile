## Plays whole runs without a window to compare how much the player matters
## (issue #52). Not part of the game.
##
##     godot --headless --path . -s res://tools/full_mode_balance/simulate.gd -- <player> <first seed> <runs> [option ...]
##
## A player is a build order plus the habits it has, see [constant PLAYERS].
## Prints one line per run and one summary line. Options:
## - verbose: the stocks at the end of every day;
## - without=seal,overtime: the same player with these habits taken away, to see
##   what each one is worth;
## - set=crisis_damage:1.0: a what-if without editing the data. The path is a key
##   of colony.json, or starts with "ops." (station_ops.json), "defence."
##   (defence.json), "curve." (crisis_curve.tres), "upgrade." (levels owned from
##   the start, for example upgrade.tools:2) or "crew_body." (station.json, for
##   example crew_body.rise_per_sec). Can be given more than once;
## - fights: one line per meteor fight;
## - step=0.1: seconds per tick (default 1/30, about a frame at 2x speed).
##
## Meteor fights are played by tools/full_mode_balance/defence_bot.gd through the real
## MeteorDefence; `aim` of a player says how well: average, sharp, auto or none.
##
## The player looks at the screen every [constant REACTION] seconds and builds one
## machine at a time. It never misreads anything, so people will do a little worse.
##
## StationOps and Colony are typed as Node here: a -s script compiles before the
## autoloads exist, and naming those classes would drag in `Events`.
extends SceneTree

const REACTION := 2.0
const DEFENCE_BOT := preload("res://tools/full_mode_balance/defence_bot.gd")
# [machine, room] in the order a sensible player would build.
const PLAN := [
	[&"recycler", &"storage"], [&"burner", &"engine"], [&"arm", &"storage"], [&"grow_bed", &"garden"],
	[&"bunk", &"dorm"], [&"solar", &"engine"], [&"arm", &"bridge"], [&"lounge", &"dorm"],
	[&"recycler", &"lab"], [&"arm", &"lab"],
]
const PLAN_SOLAR_FIRST := [
	[&"recycler", &"storage"], [&"solar", &"engine"], [&"grow_bed", &"garden"], [&"bunk", &"dorm"],
	[&"arm", &"storage"], [&"burner", &"engine"], [&"lounge", &"dorm"], [&"arm", &"bridge"],
	[&"recycler", &"lab"], [&"arm", &"lab"],
]
# What somebody builds who follows the goals of the game and nothing else.
const PLAN_GOALS := [
	[&"recycler", &"storage"], [&"arm", &"storage"], [&"burner", &"engine"], [&"bunk", &"dorm"],
	[&"grow_bed", &"garden"], [&"lounge", &"dorm"], [&"recycler", &"lab"], [&"arm", &"lab"],
	[&"solar", &"engine"], [&"arm", &"bridge"],
]
# The same machines, never in the room that gives a bonus.
const PLAN_AWAY := [
	[&"recycler", &"lab"], [&"burner", &"storage"], [&"arm", &"lab"], [&"grow_bed", &"storage"],
	[&"bunk", &"dorm"], [&"solar", &"bridge"], [&"lounge", &"dorm"],
]
const PLAN_BAD := [
	[&"lounge", &"dorm"], [&"grow_bed", &"garden"], [&"recycler", &"lab"], [&"arm", &"lab"],
	[&"solar", &"bridge"], [&"burner", &"storage"],
]
## Every habit of a good player besides building:
## list = reorders the priority list and the parts it saves when a stock runs short,
## focus = marks the worst room as priority room, storm = switches the antennas
## off before a solar storm, and the three station orders.
const HABITS: Array[StringName] = [&"list", &"focus", &"storm", &"overtime", &"break", &"seal"]
## Player -> build plan ("plan"), machine types it never builds ("skip"), whether
## it has the [constant HABITS], parts it keeps while building ("keep"), whether
## it hires without a free bed ("hire_always"), antennas always off ("no_antenna"),
## only these habits ("only"), how it picks upgrades ("cards": best = the order of
## [constant UPGRADES], random, worst = that order backwards, or none), and how it
## fights ("aim", average when missing).
const PLAYERS := {
	"idle": {"plan": [], "aim": &"none"},
	"sensible": {"plan": PLAN, "habits": true},
	"sensible_auto": {"plan": PLAN, "habits": true, "aim": &"auto"},
	"sensible_sharp": {"plan": PLAN, "habits": true, "aim": &"sharp"},
	"sensible_noshoot": {"plan": PLAN, "habits": true, "aim": &"none"},
	"random_cards": {"plan": PLAN, "habits": true, "cards": "random"},
	"worst_cards": {"plan": PLAN, "habits": true, "cards": "worst"},
	"no_cards": {"plan": PLAN, "habits": true, "cards": "none"},
	"novice": {"plan": PLAN_GOALS, "only": [&"focus", &"seal", &"overtime"], "cards": "random"},
	"no_second_bed": {"plan": PLAN, "skip": [&"grow_bed"], "habits": true},
	"no_solar": {"plan": PLAN, "skip": [&"solar"], "habits": true},
	"no_burner": {"plan": PLAN, "skip": [&"burner"], "habits": true},
	"no_power": {"plan": PLAN, "skip": [&"burner", &"solar"], "habits": true},
	"no_lounge": {"plan": PLAN, "skip": [&"lounge"], "habits": true},
	"builder": {"plan": PLAN},
	"solar_first": {"plan": PLAN_SOLAR_FIRST, "habits": true},
	"crowded": {"plan": PLAN, "habits": true, "hire_always": true},
	"no_newcomer": {"plan": PLAN, "skip": [&"bunk"], "habits": true},
	"no_arm": {"plan": PLAN, "skip": [&"arm"], "habits": true},
	"neither": {"plan": PLAN, "skip": [&"arm", &"bunk"], "habits": true},
	"bad_order": {"plan": PLAN_BAD, "hire_always": true, "keep": 0.0},
	"away_from_home": {"plan": PLAN_AWAY, "habits": true},
	"no_recycler": {"plan": PLAN, "skip": [&"recycler"], "habits": true},
	"no_antenna": {"plan": PLAN, "habits": true, "no_antenna": true},
}
const UPGRADES: Array[StringName] = [&"plating", &"tools", &"twin", &"boots", &"coffee", &"bunks", &"charger", &"relay", &"shutters"]

var _ended := false
var _won := false
var _reason := ""
var _cause := ""
var _main: Node
var _verbose := false
var _show_fights := false
# Seconds per tick. The game ticks once per frame; coarse steps make it harder,
# because every job loses about one tick (0.1 cost the sensible player 4 of 42 wins).
var _step := 1.0 / 30.0
var _habits: Array[StringName] = []
var _changes: Array[PackedStringArray] = []
# How often each order was given in this run.
var _given: Dictionary = {}
# Sums of the fights of this run: big_total, big_stopped, hull_lost, ...
var _fights: Dictionary = {}
# Picks the cards of the "random" player; apart from the dice of the game.
var _dice := RandomNumberGenerator.new()
# What went wrong for how long, in crew or station seconds.
var _seconds: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var player: Dictionary = PLAYERS[args[0]]
	if player.get("habits", false):
		_habits = HABITS.duplicate()
	_habits.append_array(player.get("only", []))
	for arg in args.slice(3):
		if arg.begins_with("without="):
			for habit in arg.trim_prefix("without=").split(","):
				_habits.erase(StringName(habit))
		elif arg.begins_with("set="):
			_changes.append(arg.trim_prefix("set=").split(":"))
		elif arg.begins_with("step="):
			_step = float(arg.trim_prefix("step="))
		_verbose = _verbose or arg == "verbose"
		_show_fights = _show_fights or _verbose or arg == "fights"
	root.get_node("/root/Events").game_ended.connect(func(won: bool, reason: StringName) -> void:
		_ended = true
		_won = won
		_reason = reason
		_cause = _main.get_node("Colony").headline())
	var runs := int(args[2])
	var wins := 0
	var days: Array[int] = []
	var hulls: Array[int] = []
	var idle := 0.0
	var fights := {}
	for i in runs:
		var result: Dictionary = await _play(args[0], player, int(args[1]) + i)
		wins += int(result["won"])
		if result["won"]:
			hulls.append(roundi(result["hull"]))
		else:
			days.append(result["day"])
		idle += result["idle"] / runs
		for key: String in _fights:
			fights[key] = fights.get(key, 0) + _fights[key]
	days.sort()
	hulls.sort()
	print("SUM %s wins %d/%d lost on days %s hull at a win %s idle %.2f big stopped %.2f hits %.2f per fight: hull -%.1f parts +%.1f -%.1f" % [
		args[0], wins, runs, days, hulls, idle, _per(fights, "big_stopped", "big_total"), _per(fights, "shots_hit", "shots"),
		_per(fights, "hull_lost", "fights"), _per(fights, "parts_gained", "fights"), _per(fights, "parts_spent", "fights")])
	quit()


func _play(player_name: String, player: Dictionary, run_seed: int) -> Dictionary:
	_ended = false
	_given = {}
	_fights = {}
	_main = load("res://src/full_mode/main.tscn").instantiate()
	var colonists := _main.get_node("Colonists")
	var board := _main.get_node("TaskBoard")
	var director := _main.get_node("CrisisDirector")
	var ops := _main.get_node("StationOps")
	var colony := _main.get_node("Colony")
	director.run_seed = run_seed
	_dice.seed = run_seed
	_seconds = {"hungry": 0.0, "strained": 0.0, "inspired": 0.0, "dark": 0.0, "filthy": 0.0}
	# The same order as the nodes in main.tscn, so a run here is a run there:
	# DayCycle (advanced by hand below), Colonists, TaskBoard, CrisisDirector,
	# StationOps, Colony.
	var systems := [colonists, board, director, ops, colony]
	for system: Node in systems:
		system.auto_tick = false
	root.add_child(_main)
	var bot := DEFENCE_BOT.new(run_seed)
	colony.defence_requested.connect(func(defence: FullMeteorDefence, wave: Dictionary) -> void:
		colony.accept_defence()
		bot.play(defence, player.get("aim", &"average"))
		_count_fight(defence, wave)
		colony.settle_defence(defence.result()))
	var cycle := _main.get_node("DayCycle")
	cycle.set_process(false)
	for change in _changes:
		_apply_change(change[0], float(change[1]), colony, ops, director, colonists)
	await process_frame
	await process_frame
	var hull := _main.get_node("StationIntegrity")
	var shown_day := 1
	var idle := 0.0
	var alive := 0.0
	var lowest := INF
	var lowest_day := 1
	var by_day := PackedInt32Array()
	var until_look := 0.0
	while not _ended:
		cycle.advance(_step)
		if _ended:
			break
		if cycle.current_day != shown_day:
			if _verbose:
				_print_day(shown_day, hull, colony)
			if shown_day % 5 == 0:
				by_day.append(roundi(hull.current))
			shown_day = cycle.current_day
		until_look -= _step
		if until_look <= 0.0:
			until_look = REACTION
			_decide(player, player_name == "idle", ops, director, board, colony, hull)
		for system: Node in systems:
			if not _ended:
				system.tick(_step)
		if hull.current < lowest:
			lowest = hull.current
			lowest_day = cycle.current_day
		for member in colony.crew.members:
			_seconds["hungry"] += _step * int(member.hungry)
			_seconds["strained"] += _step * int(member.mood < colony.config["crew"]["strained_below"])
			_seconds["inspired"] += _step * int(member.mood > colony.config["crew"]["inspired_above"])
		var crew_size: int = colony.crew.members.size()
		_seconds["dark"] += _step * crew_size * int(colony.power_demand > colony.power_supply)
		_seconds["filthy"] += _step * crew_size * int(colony.is_filthy())
		for colonist: FullColonist in colonists.colonists:
			alive += _step
			if colonist.state == FullColonist.State.IDLE:
				idle += _step
	var result := {"won": _won, "day": cycle.current_day, "hull": hull.current, "idle": idle / maxf(alive, _step)}
	for key: String in _seconds:
		_seconds[key] = roundi(100.0 * _seconds[key] / maxf(alive, _step))
	print("RUN %s %d %s day %d hull %.1f score %d patches %d idle %.2f low %d on day %d hull every 5 days %s percent of the time %s orders %s %s | %s" % [
		player_name, run_seed, "won" if _won else "lost", result["day"], result["hull"],
		colony.final_score(_won, result["day"] if _won else result["day"] - 1), colony.patches_done,
		result["idle"], floori(lowest), lowest_day, by_day, JSON.stringify(_seconds), _given, _reason, _cause])
	_main.free()
	await process_frame
	return result


func _count_fight(defence: FullMeteorDefence, wave: Dictionary) -> void:
	var result := defence.result()
	_fights["fights"] = _fights.get("fights", 0) + 1
	for key: String in ["big_total", "big_stopped", "hull_lost", "parts_gained", "parts_spent", "shots", "shots_hit"]:
		_fights[key] = _fights.get(key, 0) + result[key]
	if _show_fights:
		print("  fight on day %d: big %d/%d rocks %d/%d hull -%d parts +%d -%d food +%d combo %d hits %d/%d spare %d bolts %d %.1f s %s" % [
			wave["day"], result["big_stopped"], result["big_total"], result["rocks_destroyed"], result["rocks_total"], result["hull_lost"],
			result["parts_gained"], result["parts_spent"], result["food_gained"], result["best_combo"], result["shots_hit"], result["shots"],
			roundi(defence.spare_power), defence.bolts_per_shot, defence.elapsed, result["judgement"]])


func _per(sums: Dictionary, part: String, whole: String) -> float:
	return float(sums.get(part, 0)) / maxf(sums.get(whole, 0), 1.0)


func _apply_change(path: String, value: float, colony: Node, ops: Node, director: Node, colonists: Node) -> void:
	var keys := path.split(".")
	match keys[0]:
		"curve":
			director.curve.set(keys[1], value)
		"upgrade":
			ops.upgrades[StringName(keys[1])] = int(value)
		"crew_body":
			for colonist: FullColonist in colonists.colonists:
				colonist.set(keys[1], value)
		_:
			var data: Variant = colony.config
			if keys[0] == "ops":
				data = ops.config
				keys.remove_at(0)
			elif keys[0] == "defence":
				# The colony reads the file at the first wave, so give it ours first.
				if colony._defence_config.is_empty():
					colony._defence_config = FullMeteorDefence.load_config()
				data = colony._defence_config
				keys.remove_at(0)
			for key in keys.slice(0, -1):
				data = data[int(key)] if data is Array else data[key]
			# A misspelt path would otherwise measure nothing and look like a result.
			assert(data.has(keys[-1]), "set=%s: no such number" % path)
			data[keys[-1]] = value
			# Already copied when the run began.
			ops.damage_base = colony.config["crisis_damage"]


func _print_day(day: int, hull: Node, colony: Node) -> void:
	var stocks: Dictionary = colony.stocks
	var labour: Vector2 = colony.labour()
	print("  day %d hull %d food %d parts %d waste %d contact %d crew %d mood %d power %d/%d labour %d/%d | %s" % [day,
		hull.current, stocks["food"], stocks["parts"], stocks["waste"], stocks["signal"], colony.crew.members.size(),
		colony.crew.average_mood(), colony.power_demand, colony.power_supply, labour.x, labour.y, colony.headline()])


# --- the player -----------------------------------------------------------------

func _decide(player: Dictionary, idle_player: bool, ops: Node, director: Node, board: Node, colony: Node, hull: Node) -> void:
	if not ops.offer.is_empty():
		var pick: StringName = ops.offer[0]
		if not idle_player:
			var liked := UPGRADES.duplicate()
			if player.get("cards", "best") == "worst":
				liked.reverse()
			for id in liked:
				if ops.offer.has(id):
					pick = id
					break
			if player.get("cards", "best") == "random":
				pick = ops.offer[_dice.randi_range(0, ops.offer.size() - 1)]
		if player.get("cards", "best") == "none":
			ops.offer.clear()
		else:
			ops.choose_upgrade(pick)
	if not colony.newcomer_offer.is_empty():
		var hire: bool = player.get("hire_always", false) or colony.beds() > colony.crew.members.size()
		colony.choose_newcomer(0 if hire and not idle_player else -1)
	if player.get("no_antenna", false):
		_switch_antennas(colony, FullMachine.Mode.OFF)
	elif _habits.has(&"storm"):
		var wave: Dictionary = colony.next_wave()
		var storm_today: bool = not wave.is_empty() and wave["type"] != &"debris" \
				and wave["day"] == _main.get_node("DayCycle").current_day
		_switch_antennas(colony, FullMachine.Mode.OFF if storm_today else FullMachine.Mode.AUTO)
	if _habits.has(&"list"):
		_order_list(board, colony, hull)
	_give_orders(ops, director, board, colony)
	_build(player, colony)


func _switch_antennas(colony: Node, mode: FullMachine.Mode) -> void:
	for machine in colony.machines:
		if machine.type == &"antenna" and machine.mode != mode:
			colony.set_mode(machine.id, mode)


# One blueprint at a time, always the first of the plan that is still missing.
# The machines the station starts with are not part of any plan.
func _build(player: Dictionary, colony: Node) -> void:
	var have := {}
	for machine in colony.machines:
		if not machine.is_built():
			return
		if machine.id <= colony.config["start"]["machines"].size():
			continue
		var key := [machine.type, machine.room_id]
		have[key] = have.get(key, 0) + 1
	var wanted := {}
	for step: Array in player["plan"]:
		if player.get("skip", []).has(step[0]):
			continue
		wanted[step] = wanted.get(step, 0) + 1
		if have.get(step, 0) >= wanted[step]:
			continue
		if colony.stocks["parts"] >= colony.definition(step[0])["cost"] + player.get("keep", 1.0):
			for slot in int(colony.config["slots_per_room"]):
				if colony.place(step[0], step[1], slot):
					break
		return


# The job that makes the scarcest stock goes right behind the crises.
func _order_list(board: Node, colony: Node, hull: Node) -> void:
	var order: Array[StringName] = []
	for kind: String in colony.config["default_priority"]:
		order.append(StringName(kind))
	var first: StringName = &""
	if colony.stocks["food"] < 3.0:
		first = &"grow"
	elif colony.stocks["signal"] < 45.0:
		first = &"uplink"
	elif colony.stocks["waste"] > 14.0:
		first = &"recycle"
	elif hull.current < 60.0:
		first = &"patch"
	if first != &"":
		order.erase(first)
		order.insert(2, first)
	board.set_priority(order)
	colony.set_keep_parts(2 if hull.current < 60.0 else int(colony.config["patch"]["reserve"]))


func _give_orders(ops: Node, director: Node, board: Node, colony: Node) -> void:
	var active: Array = director.active_crises.values()
	# Damage per second of each room: all of it, and the part nobody works on.
	var damage := {}
	var unattended := {}
	for crisis: FullCrisis in active:
		if ops.is_sealed(crisis.room_id):
			continue
		var weight: float = director.curve.damage_per_second(crisis.kind)
		damage[crisis.room_id] = damage.get(crisis.room_id, 0.0) + weight
		for task: FullWorkTask in board.tasks:
			if task.crisis_id == crisis.id and not task.is_claimed():
				# Without beds or power everything else goes wrong too.
				var extra := 0.4 if crisis.room_id in [&"dorm", &"engine"] else 0.0
				unattended[crisis.room_id] = unattended.get(crisis.room_id, 0.0) + weight + extra
	if _habits.has(&"focus"):
		# Never without a crisis: a priority room also pulls people to its routine
		# jobs.
		ops.focus_room = _largest(damage)
	if _habits.has(&"seal"):
		# A seal stops the damage, not the repair of somebody already on the way.
		var room_id := _largest(damage)
		if room_id != &"" and damage[room_id] >= 0.5 and not unattended.has(room_id) and ops.order_seal(room_id):
			_count(&"seal")
	var tired := 0.0
	var sleepy := 0
	var sad: bool = colony.crew.average_mood() < 60.0
	for colonist: FullColonist in colony.colonists.colonists:
		if colonist.state != FullColonist.State.RESTING:
			tired = maxf(tired, colonist.fatigue)
			sleepy += int(colonist.fatigue >= (30.0 if sad else 45.0))
	if _habits.has(&"overtime") and active.size() >= 3 and tired < 80.0 and ops.order_overtime():
		_count(&"overtime")
	# Sleep while it is quiet: when the mood is low, and right before a wave.
	if _habits.has(&"break") and active.is_empty() and (sleepy >= 2 or (tired >= 35.0 and _wave_is_near(colony))) and ops.order_break():
		_count(&"break")


# True in the last seconds before a debris wave, but not too late to sleep.
func _wave_is_near(colony: Node) -> bool:
	var wave: Dictionary = colony.next_wave()
	if wave.is_empty() or wave["breaches"] == 0:
		return false
	var cycle := _main.get_node("DayCycle")
	var seconds: float = (wave["day"] - cycle.current_day) * cycle.day_length - cycle._elapsed + colony.config["waves"]["start_second"]
	return seconds > 8.0 and seconds < 25.0


func _largest(amounts: Dictionary) -> StringName:
	var best: StringName = &""
	for room_id: StringName in amounts:
		if best == &"" or amounts[room_id] > amounts[best]:
			best = room_id
	return best


func _count(order: StringName) -> void:
	_given[order] = _given.get(order, 0) + 1
