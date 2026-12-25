## Everything in the meteor defence that flies apart, glows and fades: sparks,
## fragments, dust, rings, short texts, and the shake of the picture.
##
## Decoration only: nothing here changes the fight, and it has dice of its own so
## the simulation stays repeatable. Light is drawn on a second, additive canvas
## over the solid pieces.
## No full-screen flash and nothing that blinks, because of photosensitivity; the
## shake stays within [constant REDUCED].
class_name FullDefenceEffects
extends Node2D

## The picture never moves further than this many pixels.
const REDUCED := 10.0
## Oldest pieces go first above this, so a wild moment cannot slow the game down.
const MAX_BITS := 420
const SHAKE_SECONDS := 0.38
const HOT := Color(1.0, 0.62, 0.22)
const COOL := Color(0.45, 0.9, 1.0)

enum Kind { SPARK, CHIP, PUFF, RING, GLOW }


# One flying piece. Plain fields, because hundreds are moved every frame.
class Bit:
	extends RefCounted
	var kind: Kind
	var at: Vector2
	var speed: Vector2
	var drag: float = 0.0
	var fall: float = 0.0
	var size: float
	var grow: float = 0.0
	var angle: float = 0.0
	var spin: float = 0.0
	var age: float = 0.0
	var life: float
	var color: Color
	var picture: String = ""


## Draws the short texts; whoever shows the effects puts it above the picture.
var lettering := Node2D.new()

var _bits: Array[Bit] = []
# Rising texts as {at, text, color, size, age}.
var _texts: Array[Dictionary] = []
var _light: Node2D
var _dice := RandomNumberGenerator.new()
var _shake: float = 0.0
var _shake_clock: float = 0.0


func _ready() -> void:
	_light = Node2D.new()
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = additive
	_light.draw.connect(_draw_light)
	lettering.draw.connect(_draw_words)
	add_child(_light)


## Moves everything on by [param delta] real seconds.
func step(delta: float) -> void:
	for bit in _bits:
		bit.age += delta
		bit.speed *= exp(-bit.drag * delta)
		bit.speed.y += bit.fall * delta
		bit.at += bit.speed * delta
		bit.angle += bit.spin * delta
		bit.size = maxf(0.0, bit.size + bit.grow * delta)
	_bits = _bits.filter(func(bit: Bit) -> bool: return bit.age < bit.life)
	if _bits.size() > MAX_BITS:
		_bits = _bits.slice(_bits.size() - MAX_BITS)
	for text in _texts:
		text["age"] += delta
	_texts = _texts.filter(func(text: Dictionary) -> bool: return text["age"] < text["life"])
	_shake = maxf(0.0, _shake - delta / SHAKE_SECONDS)
	_shake_clock += delta
	queue_redraw()
	_light.queue_redraw()
	lettering.queue_redraw()


## Forgets everything, for the next fight.
func clear() -> void:
	_bits.clear()
	_texts.clear()
	_shake = 0.0


## Shakes the picture; [param strength] 1 is the hardest hit there is. A weaker
## shake never cuts a stronger one short.
func shake(strength: float) -> void:
	_shake = maxf(_shake, minf(sqrt(strength), 1.0))


## Where the shake has moved the picture now.
func shake_offset() -> Vector2:
	var reach := REDUCED * _shake * _shake
	var swing := Vector2(sin(_shake_clock * 71.0) + 0.4 * sin(_shake_clock * 113.0), cos(_shake_clock * 83.0) + 0.4 * sin(_shake_clock * 97.0))
	return swing.limit_length(1.0) * reach


## A short text that rises and fades: "+3 parts". It goes under another one that has
## just appeared there, because two on top of each other cannot be read.
func say(at: Vector2, words: String, color: Color, size: int = 26, life: float = 1.1) -> void:
	for i in _texts.size():
		for other in _texts:
			if other["age"] < 0.5 and absf(other["at"].x - at.x) < 120.0 and absf(other["at"].y - at.y) < 34.0:
				at.y = other["at"].y + 34.0
	# Near the edge it moves in, or nobody could read it.
	_texts.append({"at": at.clamp(Vector2(130.0, 130.0), FullDefenceStage.AREA - Vector2(130.0, 20.0)), "text": words, "color": color, "size": size, "age": 0.0, "life": life})


# --- the recipes ---------------------------------------------------------------

## Light at the muzzle of the gun.
func muzzle(at: Vector2, way: Vector2) -> void:
	_glow(at + way * 10.0, 34.0, COOL, 0.07)
	_glow(at + way * 4.0, 16.0, Color.WHITE, 0.05)
	for i in 3:
		_spark(at, way.rotated(_dice.randf_range(-0.35, 0.35)) * _dice.randf_range(260.0, 620.0), COOL, 0.12, 2.5)


## A bolt strikes a rock and it does not break yet.
func chip(at: Vector2, way: Vector2, picture: String, color: Color) -> void:
	_glow(at, 30.0, color, 0.1)
	for i in 7:
		_spark(at, (-way).rotated(_dice.randf_range(-1.1, 1.1)) * _dice.randf_range(140.0, 520.0), color, 0.26, 2.5)
	for i in 3:
		_fragment(at, (-way).rotated(_dice.randf_range(-0.9, 0.9)) * _dice.randf_range(80.0, 230.0), picture, _dice.randf_range(6.0, 10.0), 0.5)
	_puff(at, -way * 30.0, 16.0, Color(0.6, 0.55, 0.5, 0.3), 0.4)


## A rock of [param radius] flies apart. [param drift] is how it was moving.
func burst(at: Vector2, radius: float, drift: Vector2, picture: String, color: Color) -> void:
	var amount := clampf(radius / 40.0, 0.7, 2.2)
	_glow(at, radius * 1.9, color, 0.16)
	_glow(at, radius * 0.9, Color.WHITE, 0.07)
	_ring(at, radius * 0.7, 340.0 * amount, color, 0.3)
	for i in roundi(9.0 * amount):
		var way := Vector2.from_angle(_dice.randf() * TAU)
		_fragment(at + way * radius * 0.4, drift * 0.6 + way * _dice.randf_range(70.0, 300.0), picture,
				radius * _dice.randf_range(0.14, 0.34), _dice.randf_range(0.5, 0.95))
	for i in roundi(12.0 * amount):
		_spark(at, drift * 0.4 + Vector2.from_angle(_dice.randf() * TAU) * _dice.randf_range(160.0, 640.0), color, 0.4, 3.0)
	for i in roundi(4.0 * amount):
		_puff(at, drift * 0.3 + Vector2.from_angle(_dice.randf() * TAU) * 50.0, radius * 0.7, Color(0.5, 0.46, 0.43, 0.32), 0.75)


## Something hits the hull at [param at]; [param hard] when it tears it open.
func impact(at: Vector2, hard: bool) -> void:
	var amount := 1.0 if hard else 0.45
	_glow(at, 190.0 * amount, HOT, 0.3)
	_ring(at, 24.0, 620.0 * amount, HOT, 0.32)
	for i in roundi(34.0 * amount):
		var way := Vector2.from_angle(_dice.randf_range(-PI * 0.95, -PI * 0.05))
		_spark(at, way * _dice.randf_range(220.0, 900.0), HOT, _dice.randf_range(0.3, 0.75), 3.5, 700.0)
	for i in roundi(11.0 * amount):
		_fragment(at, Vector2.from_angle(_dice.randf_range(-PI * 0.9, -PI * 0.1)) * _dice.randf_range(120.0, 460.0),
				FullDefenceArt.SMALL[i % 3], _dice.randf_range(7.0, 18.0), 0.9, 620.0)
	for i in roundi(9.0 * amount):
		_puff(at + Vector2(_dice.randf_range(-50.0, 50.0), 0.0), Vector2(_dice.randf_range(-90.0, 90.0), _dice.randf_range(-70.0, -10.0)),
				_dice.randf_range(26.0, 50.0) * (0.6 + amount * 0.6), Color(0.45, 0.43, 0.44, 0.42), _dice.randf_range(0.7, 1.4))


## The blast of [param radius] at [param at].
func blast(at: Vector2, radius: float) -> void:
	_glow(at, radius * 1.25, COOL, 0.26)
	# Grows to its full reach, so what it catches is what the ring passes.
	_ring(at, radius * 0.25, radius * 0.75 / 0.24, COOL, 0.24)
	_ring(at, radius * 0.9, radius * 0.35, COOL, 0.42)
	for i in 30:
		var way := Vector2.from_angle(i * TAU / 30.0)
		_spark(at + way * radius * 0.3, way * _dice.randf_range(radius * 2.6, radius * 4.2), COOL, 0.32, 3.0)


## Something good is taken in at [param at]: parts from ore, food from a capsule.
func gain(at: Vector2, color: Color) -> void:
	_ring(at, 20.0, 170.0, color, 0.45)
	for i in 14:
		_spark(at, Vector2.from_angle(i * TAU / 14.0) * 210.0, color, 0.5, 2.5)


## Air streams out of a breach; called again and again while it is open.
func leak(at: Vector2) -> void:
	_puff(at + Vector2(_dice.randf_range(-10.0, 10.0), 0.0), Vector2(_dice.randf_range(-26.0, 26.0), _dice.randf_range(-190.0, -120.0)),
			14.0, Color(0.78, 0.84, 0.92, 0.2), 0.9)
	if _dice.randf() < 0.3:
		_spark(at, Vector2(_dice.randf_range(-130.0, 130.0), _dice.randf_range(-330.0, -150.0)), HOT, 0.5, 2.5, 600.0)


## Smoke behind a big rock and other slow trails.
func trail(at: Vector2, size: float, color: Color) -> void:
	_puff(at + Vector2(_dice.randf_range(-size, size), _dice.randf_range(-size, size)) * 0.4, Vector2.ZERO, size, color, 0.7)


# --- making and drawing pieces ---------------------------------------------------

func _add(kind: Kind, at: Vector2, speed: Vector2, size: float, color: Color, life: float) -> Bit:
	var bit := Bit.new()
	bit.kind = kind
	bit.at = at
	bit.speed = speed
	bit.size = size
	bit.color = color
	bit.life = life
	_bits.append(bit)
	return bit


func _spark(at: Vector2, speed: Vector2, color: Color, life: float, width: float, fall: float = 0.0) -> void:
	var bit := _add(Kind.SPARK, at, speed, width, color, life * _dice.randf_range(0.7, 1.2))
	bit.drag = 3.2
	bit.fall = fall


func _fragment(at: Vector2, speed: Vector2, picture: String, size: float, life: float, fall: float = 0.0) -> void:
	var bit := _add(Kind.CHIP, at, speed, size, Color.WHITE, life)
	bit.picture = picture
	bit.angle = _dice.randf() * TAU
	bit.spin = _dice.randf_range(-9.0, 9.0)
	bit.drag = 0.9
	bit.fall = fall


func _puff(at: Vector2, speed: Vector2, size: float, color: Color, life: float) -> void:
	var bit := _add(Kind.PUFF, at, speed, size, color, life)
	bit.grow = size * 1.3
	bit.drag = 1.6


func _ring(at: Vector2, size: float, grow: float, color: Color, life: float) -> void:
	_add(Kind.RING, at, Vector2.ZERO, size, color, life).grow = grow


func _glow(at: Vector2, size: float, color: Color, life: float) -> void:
	_add(Kind.GLOW, at, Vector2.ZERO, size, color, life)


func _draw() -> void:
	for bit in _bits:
		var left := 1.0 - bit.age / bit.life
		if bit.kind == Kind.CHIP:
			FullDefenceArt.rock(self, bit.picture, bit.at, bit.size, bit.angle, Color(0.95, 0.92, 0.9, minf(1.0, left * 2.5)))
		elif bit.kind == Kind.PUFF:
			FullDefenceArt.spot(self, bit.at, bit.size, Color(bit.color, bit.color.a * left))


func _draw_words() -> void:
	for text in _texts:
		var share: float = text["age"] / text["life"]
		# Fast at first, then it hangs long enough to read.
		var at: Vector2 = text["at"] - Vector2(0.0, 58.0 * (1.0 - pow(1.0 - share, 3.0)))
		FullUiKit.outlined(lettering, at - Vector2(200.0, 0.0), text["text"], text["size"], Color(text["color"], minf(1.0, (1.0 - share) * 3.0)), HORIZONTAL_ALIGNMENT_CENTER, 400.0)


func _draw_light() -> void:
	for bit in _bits:
		var left := 1.0 - bit.age / bit.life
		match bit.kind:
			Kind.SPARK:
				_light.draw_line(bit.at, bit.at - bit.speed * 0.028, Color(bit.color, left), bit.size * (0.4 + 0.6 * left), true)
			Kind.RING:
				_light.draw_arc(bit.at, bit.size, 0.0, TAU, 48, Color(bit.color, left * 0.85), 1.0 + 7.0 * left, true)
			Kind.GLOW:
				FullDefenceArt.spot(_light, bit.at, bit.size, Color(bit.color, left * 0.9))
