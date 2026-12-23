## Sprites of story 009: every status has an animation in every sheet, and
## update() places, flips and plays it.
extends GdUnitTestSuite


func test_every_colonist_sheet_has_every_animation_with_frames() -> void:
	for frames: SpriteFrames in ColonistFigure.FRAMES:
		for kind: ColonistStatus.Kind in ColonistStatus.Kind.values():
			var animation: StringName = ColonistFigure.ANIMATIONS[kind]
			assert_bool(frames.has_animation(animation)).is_true()
			assert_int(frames.get_frame_count(animation)).is_greater(1)
			assert_bool(frames.get_animation_loop(animation)).is_true()


func test_animation_matches_status() -> void:
	assert_that(ColonistFigure.ANIMATIONS[ColonistStatus.Kind.MOVING]).is_equal(&"walk")
	assert_that(ColonistFigure.ANIMATIONS[ColonistStatus.Kind.WORKING]).is_equal(&"work")
	assert_that(ColonistFigure.ANIMATIONS[ColonistStatus.Kind.IDLE]).is_equal(&"stand")
	assert_that(ColonistFigure.ANIMATIONS[ColonistStatus.Kind.RESTING]).is_equal(&"lie")
	assert_that(ColonistFigure.ANIMATIONS[ColonistStatus.Kind.COLLAPSED]).is_equal(&"lie")


func test_height_is_lower_when_lying() -> void:
	assert_float(ColonistFigure.height(ColonistStatus.Kind.RESTING)).is_less(ColonistFigure.height(ColonistStatus.Kind.IDLE))
	assert_float(ColonistFigure.height(ColonistStatus.Kind.COLLAPSED)).is_equal(ColonistFigure.height(ColonistStatus.Kind.RESTING))


func test_create_gives_each_colonist_their_own_sheet_and_wraps_around() -> void:
	var first: AnimatedSprite2D = auto_free(ColonistFigure.create(0))
	var second: AnimatedSprite2D = auto_free(ColonistFigure.create(1))
	var wrapped: AnimatedSprite2D = auto_free(ColonistFigure.create(ColonistFigure.FRAMES.size()))
	assert_object(first.sprite_frames).is_not_same(second.sprite_frames)
	assert_object(wrapped.sprite_frames).is_same(first.sprite_frames)


func test_update_places_flips_and_plays() -> void:
	var sprite: AnimatedSprite2D = auto_free(ColonistFigure.create(0))
	add_child(sprite)
	ColonistFigure.update(sprite, Vector2(120, 340), ColonistStatus.Kind.MOVING, -1.0)
	assert_vector(sprite.position).is_equal(Vector2(120, 340))
	assert_bool(sprite.flip_h).is_true()
	assert_that(sprite.animation).is_equal(&"walk")
	assert_bool(sprite.is_playing()).is_true()
	ColonistFigure.update(sprite, Vector2(120, 340), ColonistStatus.Kind.RESTING, 1.0)
	assert_bool(sprite.flip_h).is_false()
	assert_that(sprite.animation).is_equal(&"lie")


func test_update_keeps_the_frame_while_the_status_stays() -> void:
	var sprite: AnimatedSprite2D = auto_free(ColonistFigure.create(0))
	add_child(sprite)
	ColonistFigure.update(sprite, Vector2.ZERO, ColonistStatus.Kind.MOVING, 1.0)
	sprite.frame = 5
	ColonistFigure.update(sprite, Vector2(10, 0), ColonistStatus.Kind.MOVING, 1.0)
	assert_int(sprite.frame).is_equal(5)


func test_override_clip_exists_for_every_colonist_and_wins_over_the_status() -> void:
	for index in ColonistFigure.FRAMES.size():
		var sprite: AnimatedSprite2D = auto_free(ColonistFigure.create(index))
		for clip: StringName in [&"run", &"carry", &"eat", &"stress", &"cheer"]:
			assert_bool(sprite.sprite_frames.has_animation(clip)).is_true()
			ColonistFigure.update(sprite, Vector2.ZERO, ColonistStatus.Kind.IDLE, 1.0, clip)
			assert_that(sprite.animation).is_equal(clip)
		ColonistFigure.update(sprite, Vector2.ZERO, ColonistStatus.Kind.IDLE, 1.0)
		assert_that(sprite.animation).is_equal(&"stand")
