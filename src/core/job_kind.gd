## Kinds of work on the task board: the two crisis kinds plus the routine jobs of
## Colony mode (story 014).
##
## [constant CrisisKind.ALL] stays two long on purpose: the crisis scheduler loops
## over it, so a routine kind in that list would be scheduled as a crisis.
class_name JobKind
extends RefCounted

## Harvest a finished grow bed.
const GROW := &"grow"
## Put a blueprint together.
const BUILD := &"build"
## Empty a finished recycler.
const RECYCLE := &"recycle"
## Turn spare parts into hull.
const PATCH := &"patch"

## Every kind a task can have.
const ALL: Array[StringName] = [CrisisKind.BREACH, CrisisKind.MALFUNCTION, GROW, BUILD, RECYCLE, PATCH]
## Work a service arm does in its own room. Never a breach, a hull
## patch or building.
const ARM_CAN_DO: Array[StringName] = [CrisisKind.MALFUNCTION, GROW, RECYCLE]


## True for a breach or a malfunction, false for routine work.
static func is_crisis(kind: StringName) -> bool:
	return CrisisKind.ALL.has(kind)
