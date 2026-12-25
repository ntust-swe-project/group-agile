## One machine, or the blueprint of one, standing in a slot of a room.
##
## Plain data. [FullColony] moves it through its states and [FullPowerGrid] sets
## [member powered]; the numbers come from `machines` in colony.json.
class_name FullMachine
extends RefCounted

## AUTO starts a cycle only while its stock rule allows it. Machines without
## such a rule (arm, solar wing, lounge, bunk) only know ON and OFF.
enum Mode { AUTO, ON, OFF }
## BLUEPRINT = not built yet; WAITING = no cycle started (see [member reason]);
## RUNNING = cycle in progress; READY = the result waits for a crew job.
## Machines without a cycle stay WAITING; look at [member powered] instead.
enum State { BLUEPRINT, WAITING, RUNNING, READY }

## Unique per run, assigned by [FullColony].
var id: int
## Key in `machines` of colony.json.
var type: StringName
## Room it stands in.
var room_id: StringName
## Slot in that room, 0 or 1.
var slot: int
## Set by the player through [method FullColony.set_mode].
var mode: Mode = Mode.AUTO
## Stock level at which AUTO stops (burner: at or below which it stops).
var limit: int = 0
## Current state.
var state: State = State.WAITING
## Seconds of the current cycle done. For a bar use [method FullColony.progress_ratio].
var progress: float = 0.0
## Consumers: gets power. Generators: delivers power right now.
var powered: bool = false
## Whether it asks for power now; a machine waiting for crew does not.
var wants_power: bool = true
## Its open build or crew job on the TaskBoard, or -1.
var task_id: int = -1
## Why it does nothing: "", "NO POWER", "NO WASTE", "WASTE LOW" (burner in AUTO
## saves the last waste), "ROOM DOWN", "OFF", "STOCK FULL", "STORM" or "NEEDS CREW".
var reason: String = ""
## True when it stands in its bonus room.
var is_home: bool = false


## True once the blueprint has been built.
func is_built() -> bool:
	return state != State.BLUEPRINT
