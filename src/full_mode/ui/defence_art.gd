## Pictures of the meteor defence, or a plain shape for each one that is missing.
##
## Every measure here comes from looking at the pictures: where the roof of the
## hull runs, where the barrel turns, where the bolts come out. Change a picture
## and these are the only numbers to check. Shapes instead of pictures keep a
## checkout without the art playable.
class_name FullDefenceArt
extends RefCounted

const DIR := "res://assets/art/defence/"
const BIG: Array[String] = ["rock_big_1", "rock_big_2"]
const SMALL: Array[String] = ["rock_small_1", "rock_small_2", "rock_small_3"]
## Height of the roof line inside the hull picture, from its top edge.
const HULL_ROOF := 196.0
## Height of the round platform the gun stands on, above the roof line.
const PLATFORM_HEIGHT := 58.0
## Middle of the round hinge in the barrel picture; the barrel turns around it.
const BARREL_HINGE := Vector2(57, 77)
## Where the bolts leave the barrel, in the picture.
const BARREL_MUZZLE := Vector2(458, 77)

const _ROCK_COLOR := Color(0.55, 0.49, 0.42)
const _BIG_COLOR := Color(0.36, 0.33, 0.32)
const _GOLD_COLOR := Color(0.92, 0.72, 0.25)
const _METAL_COLOR := Color(0.86, 0.88, 0.9)
const _HULL_COLOR := Color(0.2, 0.25, 0.34)

static var _loaded: Dictionary = {}
static var _soft: GradientTexture2D


## The picture called [param name], or null when it is not in the project.
static func texture(name: String) -> Texture2D:
	if not _loaded.has(name):
		var path := DIR + name + ".webp"
		_loaded[name] = _with_mipmaps(load(path)) if ResourceLoader.exists(path) else null
	return _loaded[name]


# The rocks are drawn at a third of their size and less, and they turn: without
# smaller copies they would shimmer. Made here, so no import setting can lose them.
static func _with_mipmaps(picture: Texture2D) -> Texture2D:
	var image := picture.get_image()
	if image == null:
		return picture
	if image.is_compressed():
		image.decompress()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## A round spot that fades out to its edge: glow, smoke and dust.
static func soft_spot() -> Texture2D:
	if _soft == null:
		var ramp := Gradient.new()
		ramp.set_color(0, Color.WHITE)
		ramp.set_color(1, Color(1, 1, 1, 0))
		ramp.add_point(0.45, Color(1, 1, 1, 0.42))
		_soft = GradientTexture2D.new()
		_soft.gradient = ramp
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 128
		_soft.height = 128
	return _soft


## Draws a soft spot around [param at] on [param canvas].
static func spot(canvas: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	canvas.draw_texture_rect(soft_spot(), Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, color)


## Draws the rock picture [param name] around [param at], [param radius] being
## half of its longer side, turned by [param angle].
static func rock(canvas: CanvasItem, name: String, at: Vector2, radius: float, angle: float, tint: Color = Color.WHITE) -> void:
	canvas.draw_set_transform(at, angle, Vector2.ONE)
	var picture := texture(name)
	if picture != null:
		var size := picture.get_size()
		size *= radius * 2.0 / maxf(size.x, size.y)
		canvas.draw_texture_rect(picture, Rect2(-size / 2.0, size), false, tint)
	else:
		_plain_rock(canvas, name, radius, tint)
	canvas.draw_set_transform(Vector2.ZERO)


## Draws the supply capsule, upright, [param radius] being half its height.
static func capsule(canvas: CanvasItem, at: Vector2, radius: float, angle: float, tint: Color = Color.WHITE) -> void:
	if texture("capsule") != null:
		rock(canvas, "capsule", at, radius, angle, tint)
		return
	canvas.draw_set_transform(at, angle, Vector2.ONE)
	canvas.draw_circle(Vector2.ZERO, radius, _METAL_COLOR * tint)
	canvas.draw_rect(Rect2(-radius * 0.7, -radius * 0.12, radius * 1.4, radius * 0.24), FullUiKit.GOOD_COLOR)
	canvas.draw_set_transform(Vector2.ZERO)


## Draws the hull with its roof line at [param roof], [param width] wide.
static func hull(canvas: CanvasItem, roof: float, width: float) -> void:
	var picture := texture("hull")
	if picture != null:
		canvas.draw_texture_rect(picture, Rect2(0.0, roof - HULL_ROOF, width, picture.get_size().y * width / picture.get_size().x), false)
		return
	canvas.draw_rect(Rect2(0.0, roof, width, 700.0), _HULL_COLOR)
	canvas.draw_rect(Rect2(width / 2.0 - 150.0, roof - PLATFORM_HEIGHT, 300.0, PLATFORM_HEIGHT), _HULL_COLOR.lightened(0.15))
	for i in 4:
		canvas.draw_rect(Rect2(clampf(width * i / 3.0 - 35.0, 0.0, width - 70.0), roof - 30.0, 70.0, 700.0), _HULL_COLOR.lightened(0.1))


## Draws the barrel with its hinge at [param hinge], pointing along [param angle]
## with the muzzle [param length] away, pushed back by [param recoil] pixels.
static func barrel(canvas: CanvasItem, hinge: Vector2, angle: float, length: float, recoil: float) -> void:
	# Turned over when it points left, so the light stays on the upper side.
	var flip := -1.0 if cos(angle) < 0.0 else 1.0
	canvas.draw_set_transform(hinge - Vector2.from_angle(angle) * recoil, angle, Vector2(1.0, flip))
	var picture := texture("gun_barrel")
	if picture != null:
		var unit := length / (BARREL_MUZZLE.x - BARREL_HINGE.x)
		canvas.draw_texture_rect(picture, Rect2(-BARREL_HINGE * unit, picture.get_size() * unit), false)
	else:
		canvas.draw_circle(Vector2.ZERO, 30.0, _METAL_COLOR.darkened(0.4))
		for side: float in [-1.0, 1.0]:
			canvas.draw_rect(Rect2(0.0, side * 14.0 - 7.0, length, 14.0), _METAL_COLOR)
	canvas.draw_set_transform(Vector2.ZERO)


## Draws the foot of the gun with its lower edge at [param floor_at].
static func gun_base(canvas: CanvasItem, floor_at: Vector2, width: float) -> void:
	var picture := texture("gun_base")
	if picture != null:
		var size := picture.get_size() * width / picture.get_size().x
		canvas.draw_texture_rect(picture, Rect2(floor_at - Vector2(size.x / 2.0, size.y), size), false)
		return
	canvas.draw_colored_polygon(PackedVector2Array([
		floor_at + Vector2(-width / 2.0, 0.0), floor_at + Vector2(-width * 0.3, -width * 0.4),
		floor_at + Vector2(width * 0.3, -width * 0.4), floor_at + Vector2(width / 2.0, 0.0)]), _METAL_COLOR.darkened(0.15))


static func _plain_rock(canvas: CanvasItem, name: String, radius: float, tint: Color) -> void:
	var points := PackedVector2Array()
	var bend := name.hash() % 7
	for i in 9:
		points.append(Vector2.from_angle(i * TAU / 9.0) * radius * (0.78 + 0.22 * absf(sin(i * 2.1 + bend))))
	var color := _ROCK_COLOR
	if name in BIG:
		color = _BIG_COLOR
	elif name == "rock_gold":
		color = _GOLD_COLOR
	canvas.draw_colored_polygon(points, color * tint)
	points.append(points[0])
	canvas.draw_polyline(points, Color(1.0, 0.55, 0.15) if name in BIG else color.darkened(0.6), 4.0)
