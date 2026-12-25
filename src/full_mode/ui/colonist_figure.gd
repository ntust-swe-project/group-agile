## Shows one colonist as a prerendered 2D sprite (story 009).
##
## The single place that turns "who, where, what status, which way" into a
## picture. The sheets are 3D models rendered to flat images outside the game
## (`tools/colonist_bake/`); the game itself has no 3D nodes. Reads no game
## state, only the arguments.
class_name FullColonistFigure
extends RefCounted

## One [SpriteFrames] per colonist, by index; more colonists reuse them in turn.
const FRAMES: Array[SpriteFrames] = [
	preload("res://assets/art/colonists/full_mode/ava.tres"),
	preload("res://assets/art/colonists/full_mode/ben.tres"),
	preload("res://assets/art/colonists/full_mode/cleo.tres"),
]
## Animation per [enum FullColonistStatus.Kind]; the status symbol tells apart the
## kinds that share one.
const ANIMATIONS := {
	FullColonistStatus.Kind.MOVING: &"walk",
	FullColonistStatus.Kind.WORKING: &"work",
	FullColonistStatus.Kind.IDLE: &"stand",
	FullColonistStatus.Kind.RESTING: &"lie",
	FullColonistStatus.Kind.COLLAPSED: &"lie",
}
## Sheet layout, set by `tools/colonist_bake/` (bake.py and pack.py).
const CELL_SIZE := 192.0
const FLOOR_FROM_CELL_BOTTOM := 13.0
## Sheet pixels to screen pixels: a colonist is about 120 px tall.
const SPRITE_SCALE := 0.8
## Heights above the feet on screen, for placing bars and labels.
const STANDING_HEIGHT := 124.0
const LYING_HEIGHT := 60.0


## Height of the figure above the feet, for placing bars and labels.
static func height(kind: FullColonistStatus.Kind) -> float:
	return LYING_HEIGHT if ANIMATIONS[kind] == &"lie" else STANDING_HEIGHT


## New sprite for the colonist at [param index]; the caller adds it to the tree.
static func create(index: int) -> AnimatedSprite2D:
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = FRAMES[index % FRAMES.size()]
	sprite.centered = false
	sprite.offset = Vector2(-CELL_SIZE / 2.0, FLOOR_FROM_CELL_BOTTOM - CELL_SIZE)
	sprite.scale = Vector2.ONE * SPRITE_SCALE
	return sprite


## Puts [param sprite]'s feet at [param feet] and plays the animation of
## [param kind]. [param facing] is -1.0 (left) or 1.0 (right). A non-empty
## [param override] plays that clip instead: "run", "carry", "eat", "stress" or
## "cheer".
static func update(sprite: AnimatedSprite2D, feet: Vector2, kind: FullColonistStatus.Kind, facing: float, override: StringName = &"") -> void:
	sprite.position = feet
	sprite.flip_h = facing < 0.0
	# play() keeps the current frame when the animation is already playing.
	sprite.play(override if override != &"" else ANIMATIONS[kind])
