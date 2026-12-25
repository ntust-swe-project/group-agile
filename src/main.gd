## Root of the game scenes: `src/main.tscn` (Simple mode) and `src/colony.tscn`
## (Colony mode). Holds no game logic.
##
## Systems never look each other up. When one system must call another's
## methods, Main hands it a reference in [method _ready] (EPIC.md 整合約定).
## Convention: the receiving script declares a property named after the
## source node in snake_case, typed loosely so it works before the source has
## a script, and Main assigns it. Nodes without that property are skipped.
## [codeblock]
## # src/crisis_director/crisis_director.gd
## var station_integrity: Node  # set by Main before the first frame
## [/codeblock]
## Children run [method Node._ready] before Main does, so a system must not
## use an injected reference inside its own [method Node._ready].
extends Node

## Wiring table: [target node, property on target, source node].
## Add a row here when a story needs another system's methods.
const INJECTIONS := [
	[^"CrisisDirector", "station_integrity", ^"StationIntegrity"],
	[^"Station", "colonists", ^"Colonists"],
	[^"CrisisDirector", "day_cycle", ^"DayCycle"],
	[^"CrisisDirector", "station", ^"Station"],
	[^"TaskBoard", "colonists", ^"Colonists"],
	[^"ResultScreen", "day_cycle", ^"DayCycle"],
	[^"ResultScreen", "station_integrity", ^"StationIntegrity"],
	[^"ResultScreen", "colonists", ^"Colonists"],
	[^"AutoRepair", "crisis_director", ^"CrisisDirector"],
	[^"StationOps", "colonists", ^"Colonists"],
	[^"StationOps", "crisis_director", ^"CrisisDirector"],
	[^"StationOps", "day_cycle", ^"DayCycle"],
	[^"StationOps", "task_board", ^"TaskBoard"],
	[^"TaskBoard", "ops", ^"StationOps"],
	[^"CrisisDirector", "ops", ^"StationOps"],
	[^"Station", "ops", ^"StationOps"],
	[^"ResultScreen", "ops", ^"StationOps"],
]

## The same for the Colony node, which only `src/colony.tscn` has (story 014).
const COLONY_INJECTIONS := [
	[^"Colony", "colonists", ^"Colonists"],
	[^"Colony", "task_board", ^"TaskBoard"],
	[^"Colony", "crisis_director", ^"CrisisDirector"],
	[^"Colony", "day_cycle", ^"DayCycle"],
	[^"Colony", "station_integrity", ^"StationIntegrity"],
	[^"Colony", "ops", ^"StationOps"],
	[^"TaskBoard", "colony", ^"Colony"],
	[^"Station", "colony", ^"Colony"],
	[^"StationOps", "colony", ^"Colony"],
	[^"ResultScreen", "colony", ^"Colony"],
]


func _ready() -> void:
	inject_dependencies()


## Applies every row of [constant INJECTIONS] and [constant COLONY_INJECTIONS]. A
## row is a no-op when either node is missing or the target does not declare the
## property, so it is safe to call on the bare skeleton and again after scripts
## change.
func inject_dependencies() -> void:
	for row: Array in INJECTIONS + COLONY_INJECTIONS:
		var target := get_node_or_null(row[0])
		var source := get_node_or_null(row[2])
		if target == null or source == null:
			continue
		if row[1] in target:
			target.set(row[1], source)
