# Not a suite: the systems of main.tscn wired together for the colony tests, with
# the shipped data files, explicit ticks and a crisis curve that schedules nothing,
# so a test only sees the crises it makes itself.
extends RefCounted

const COLONISTS_SCRIPT := preload("res://src/full_mode/core/colonists.gd")
const BOARD_SCRIPT := preload("res://src/full_mode/core/task_board.gd")
const DIRECTOR_SCRIPT := preload("res://src/full_mode/core/crisis_director.gd")
const STEP := 0.1

var colonists: Node
var board: Node
var director: Node
var ops: FullStationOps
var integrity: FullStationIntegrity
var cycle: FullDayCycle
var colony: FullColony


# `real_curve` true = the shipped daily crises, for whole-run tests.
func _init(suite: Node, run_seed: int = 7, real_curve: bool = false) -> void:
	colonists = COLONISTS_SCRIPT.new()
	board = BOARD_SCRIPT.new()
	director = DIRECTOR_SCRIPT.new()
	ops = FullStationOps.new()
	colony = FullColony.new()
	integrity = FullStationIntegrity.new()
	cycle = FullDayCycle.new()
	director.run_seed = run_seed
	ops.rng.seed = run_seed
	if not real_curve:
		var quiet := FullCrisisCurve.new()
		quiet.base_crises = 0.0
		quiet.growth_per_day = 0.0
		quiet.min_crises_per_day = 0
		quiet.max_crises_per_day = 0
		quiet.breach_damage_per_second = 0.5
		quiet.malfunction_damage_per_second = 0.2
		director.curve = quiet
	board.colonists = colonists
	board.ops = ops
	board.colony = colony
	director.station_integrity = integrity
	director.day_cycle = cycle
	director.ops = ops
	for system: Node in [ops, colony]:
		system.colonists = colonists
		system.task_board = board
		system.crisis_director = director
		system.day_cycle = cycle
		system.station_integrity = integrity
	ops.colony = colony
	colony.ops = ops
	# Children of one node, so freeing it frees the whole station.
	var root: Node = suite.auto_free(Node.new())
	for system: Node in [colonists, board, director, ops, colony]:
		system.auto_tick = false
		root.add_child(system)
	suite.add_child(root)
	# Outside the tree: their _ready would start the clock by itself.
	suite.auto_free(integrity)
	suite.auto_free(cycle)
	integrity.configure(100.0)
	cycle.configure(60.0, 30)
	cycle.start()


# Whole station, in the order of the nodes in main.tscn.
func run(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		cycle.advance(STEP)
		for system: Node in [colonists, board, director, ops, colony]:
			system.tick(STEP)


# Only the colony: machines and stocks without anyone working.
func run_colony(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		colony.tick(STEP)


# Places a machine for free and finishes it at once.
func built(type: StringName, room_id: StringName, slot: int = 0) -> FullMachine:
	var before: float = colony.stocks[&"parts"]
	colony.stocks[&"parts"] = 30.0
	assert(colony.place(type, room_id, slot))
	colony.stocks[&"parts"] = before
	var machine := colony.machine_at(room_id, slot)
	board.apply_work(machine.task_id, 1000.0)
	return machine


func break_room(kind: StringName, room_id: StringName) -> int:
	var id: int = director.add_crisis(kind, room_id)
	director.tick(0.001)
	return id


# Everyone too tired to take routine work, but still able to fix a crisis.
func tire_everyone(fatigue: float = 99.0) -> void:
	for colonist: FullColonist in colonists.colonists:
		colonist.fatigue = fatigue


func jobs_of(kind: StringName) -> Array:
	return board.tasks.filter(func(task: FullWorkTask) -> bool: return task.kind == kind)


func cause_texts(index: int) -> Array:
	return colony.crew.mood_causes(index, colony).map(func(cause: Dictionary) -> String: return cause["text"])
