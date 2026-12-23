## Picture behind the start menu (story 012): the station from outside, with the
## planet and meteors above it. Static and drawn once; holds no text or buttons.
extends Control

const HULL := preload("res://assets/art/defence/hull.webp")
const ROCK_BIG := preload("res://assets/art/defence/rock_big_1.webp")
const ROCK_SMALL_A := preload("res://assets/art/defence/rock_small_1.webp")
const ROCK_SMALL_B := preload("res://assets/art/defence/rock_small_2.webp")

const SPACE_COLOR := Color(0.025, 0.032, 0.075)
const STAR_COUNT := 260
const STAR_SEED := 8
const PLANET_CENTER := Vector2(1500.0, 640.0)
const PLANET_RADIUS := 560.0
const PLANET_DARK := Color(0.022, 0.04, 0.1)
const PLANET_LIT := Color(0.2, 0.43, 0.68)
## Middle of the night side, in planet radii from the centre; the light comes from
## the opposite side.
const PLANET_SHADE_OFFSET := Vector2(0.3, 0.17)
const PLANET_RIM_COLOR := Color(0.62, 0.85, 1.0, 0.75)
const PLANET_POINTS := 160
const GLOW_COLOR := Color(0.3, 0.6, 1.0, 0.012)
const GLOW_RINGS := 14
const HULL_TOP := 700.0
const HULL_TINT := Color(0.8, 0.84, 0.92)
## [texture, centre on screen, height in px, turn in radians]
const ROCKS := [
	[ROCK_BIG, Vector2(1010.0, 130.0), 120.0, -0.5],
	[ROCK_SMALL_A, Vector2(1190.0, 300.0), 58.0, 0.4],
	[ROCK_SMALL_B, Vector2(1060.0, 330.0), 40.0, 1.1],
]

# Kept as a member: a canvas item does not hold on to the textures it draws.
var _planet_shade := _make_planet_shade()


func _draw() -> void:
	var area := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, area), SPACE_COLOR)
	_draw_stars(area)
	_draw_planet()
	for rock: Array in ROCKS:
		_draw_rock(rock[0], rock[1], rock[2], rock[3])
	var hull_size := HULL.get_size() * (area.x / HULL.get_width())
	draw_texture_rect(HULL, Rect2(Vector2(0.0, HULL_TOP), hull_size), false, HULL_TINT)


func _draw_stars(area: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = STAR_SEED
	for i in STAR_COUNT:
		var brightness := rng.randf_range(0.2, 0.95)
		var at := Vector2(rng.randf() * area.x, rng.randf() * area.y)
		draw_circle(at, 1.75 if brightness > 0.8 else 1.05, Color(0.85, 0.92, 1.0, brightness))


func _draw_planet() -> void:
	for ring in GLOW_RINGS:
		draw_circle(PLANET_CENTER, PLANET_RADIUS + 5.0 * (ring + 1), GLOW_COLOR)
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in PLANET_POINTS:
		var direction := Vector2.from_angle(TAU * i / PLANET_POINTS)
		points.append(PLANET_CENTER + direction * PLANET_RADIUS)
		uvs.append(Vector2(0.5, 0.5) + direction / 2.0)
	draw_colored_polygon(points, Color.WHITE, uvs, _planet_shade)
	draw_arc(PLANET_CENTER, PLANET_RADIUS, PI * 0.75, PI * 1.95, PLANET_POINTS, PLANET_RIM_COLOR, 4.0, true)


func _draw_rock(texture: Texture2D, at: Vector2, height: float, turn: float) -> void:
	draw_set_transform(at, turn, Vector2.ONE * (height / texture.get_height()))
	draw_texture(texture, -texture.get_size() / 2.0)
	draw_set_transform(Vector2.ZERO)


static func _make_planet_shade() -> GradientTexture2D:
	# The gradient starts at the middle of the night side and reaches the lit edge.
	var gradient := Gradient.new()
	gradient.set_color(0, PLANET_DARK)
	gradient.set_color(1, PLANET_LIT)
	gradient.set_offset(0, 0.45)
	var shade := GradientTexture2D.new()
	shade.gradient = gradient
	shade.width = 512
	shade.height = 512
	shade.fill = GradientTexture2D.FILL_RADIAL
	shade.fill_from = Vector2(0.5, 0.5) + PLANET_SHADE_OFFSET / 2.0
	shade.fill_to = shade.fill_from - PLANET_SHADE_OFFSET.normalized() * (0.5 + PLANET_SHADE_OFFSET.length() / 2.0)
	return shade
