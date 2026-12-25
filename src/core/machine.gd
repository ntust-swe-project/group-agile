## One machine, or the blueprint of one, standing in a slot of a room (story 014).
##
## Plain data. [Colony] moves it through its states and [PowerGrid] sets
## [member powered]; the numbers come from `machines` in `assets/data/colony.json`.
class_name Machine
extends RefCounted

## BLUEPRINT = not built yet; WAITING = no cycle started; RUNNING = cycle in
## progress; READY = the result waits for a crew job. Machines without a cycle
## stay WAITING; look at [member powered] instead.
## BLUEPRINT -> WAITING -> RUNNING -> READY -> WAITING; a burner skips READY.
enum State { BLUEPRINT, WAITING, RUNNING, READY }
## Why a machine does nothing right now; NONE = it works.
enum Stop { NONE, OFF, ROOM_DOWN, NO_POWER, NO_WASTE, STOCK_FULL, NEEDS_CREW }

## Unique per run, assigned by [Colony].
var id: int
## Key in `machines` of the data file.
var type: StringName
## Room it stands in.
var room_id: StringName
## Slot in that room, counted from 0.
var slot: int
## Switched on by the player; an OFF machine uses no power and starts nothing.
var is_on: bool = true
## Current state.
var state: State = State.BLUEPRINT
## Seconds of the current cycle done.
var progress: float = 0.0
## Consumers: gets power. Generators: delivers power right now.
var powered: bool = false
## Whether it asks for power now; one that waits for crew or waste does not.
var wants_power: bool = false
## Its open build or crew job on the TaskBoard, or -1.
var task_id: int = -1
## Why it stands still.
var stop: Stop = Stop.NONE


## True once the blueprint has been built.
func is_built() -> bool:
	return state != State.BLUEPRINT
