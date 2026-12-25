## Kinds of work on the task board: the two crisis kinds plus the routine jobs
## of the colony (issue #52).
##
## [constant FullCrisisKind.ALL] stays two long on purpose: the crisis scheduler
## loops over it, so a routine kind in that list would be scheduled as a crisis.
class_name FullJobKind
extends RefCounted

## Harvest a finished grow bed.
const GROW := &"grow"
## Put a blueprint together.
const BUILD := &"build"
## Empty a finished recycler.
const RECYCLE := &"recycle"
## Send a finished antenna message.
const UPLINK := &"uplink"
## Turn spare parts into hull integrity.
const PATCH := &"patch"
## Pick parts out of the junk by hand.
const SALVAGE := &"salvage"

## Every kind a task can have.
const ALL := [FullCrisisKind.BREACH, FullCrisisKind.MALFUNCTION, GROW, BUILD, RECYCLE, UPLINK, PATCH, SALVAGE]
## Jobs a service arm takes over in its own room.
const ARM_OWNED := [GROW, RECYCLE, UPLINK]


## True for a breach or a malfunction, false for routine work.
static func is_crisis(kind: StringName) -> bool:
	return FullCrisisKind.ALL.has(kind)
