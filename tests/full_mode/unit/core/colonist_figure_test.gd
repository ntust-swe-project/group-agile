## Sprites of story 009: every status has an animation in every sheet, and
## update() places, flips and plays it.
extends GdUnitTestSuite


func test_every_colonist_sheet_has_every_animation_with_frames() -> void:
	for frames: SpriteFrames in FullColonistFigure.FRAMES:
		for kind: FullColonistStatus.Kind in FullColonistStatus.Kind.values():
			var animation: StringName = FullColonistFigure.ANIMATIONS[kind]
			assert_bool(frames.has_animation(animation)).is_true()
			assert_int(frames.get_frame_count(animation)).is_greater(1)
			assert_bool(frames.get_animation_loop(animation)).is_true()


func test_animation_matches_status() -> void:
	assert_that(FullColonistFigure.ANIMATIONS[FullColonistStatus.Kind.MOVING]).is_equal(&"walk")
	assert_that(FullColonistFigure.ANIMATIONS[FullColonistStatus.Kind.WORKING]).is_equal(&"work")
	assert_that(FullColonistFigure.ANIMATIONS[FullColonistStatus.Kind.IDLE]).is_equal(&"stand")
	assert_that(FullColonistFigure.ANIMATIONS[FullColonistStatus.Kind.RESTING]).is_equal(&"lie")
	assert_that(FullColonistFigure.ANIMATIONS[FullColonistStatus.Kind.COLLAPSED]).is_equal(&"lie")


func test_height_is_lower_when_lying() -> void:
	assert_float(FullColonistFigure.height(FullColonistStatus.Kind.RESTING)).is_less(FullColonistFigure.height(FullColonistStatus.Kind.IDLE))
	assert_float(FullColonistFigure.height(FullColonistStatus.Kind.COLLAPSED)).is_equal(FullColonistFigure.height(FullColonistStatus.Kind.RESTING))


func test_create_gives_each_colonist_their_own_sheet_and_wraps_around() -> void:
	var first: AnimatedSprite2D = auto_free(FullColonistFigure.create(0))
	var second: AnimatedSprite2D = auto_free(FullColonistFigure.create(1))
	var wrapped: AnimatedSprite2D = auto_free(FullColonistFigure.create(FullColonistFigure.FRAMES.size()))
	assert_object(first.sprite_frames).is_not_same(second.sprite_frames)
	assert_object(wrapped.sprite_frames).is_same(first.sprite_frames)


func test_update_places_flips_and_plays() -> void:
	var sprite: AnimatedSprite2D = auto_free(FullColonistFigure.create(0))
	add_child(sprite)
	FullColonistFigure.update(sprite, Vector2(120, 340), FullColonistStatus.Kind.MOVING, -1.0)
	assert_vector(sprite.position).is_equal(Vector2(120, 340))
	assert_bool(sprite.flip_h).is_true()
	assert_that(sprite.animation).is_equal(&"walk")
	assert_bool(sprite.is_playing()).is_true()
	FullColonistFigure.update(sprite, Vector2(120, 340), FullColonistStatus.Kind.RESTING, 1.0)
	assert_bool(sprite.flip_h).is_false()
	assert_that(sprite.animation).is_equal(&"lie")


func test_update_keeps_the_frame_while_the_status_stays() -> void:
	var sprite: AnimatedSprite2D = auto_free(FullColonistFigure.create(0))
	add_child(sprite)
	FullColonistFigure.update(sprite, Vector2.ZERO, FullColonistStatus.Kind.MOVING, 1.0)
	sprite.frame = 5
	FullColonistFigure.update(sprite, Vector2(10, 0), FullColonistStatus.Kind.MOVING, 1.0)
	assert_int(sprite.frame).is_equal(5)


func test_override_clip_exists_for_every_colonist_and_wins_over_the_status() -> void:
	for index in FullColonistFigure.FRAMES.size():
		var sprite: AnimatedSprite2D = auto_free(FullColonistFigure.create(index))
		for clip: StringName in [&"run", &"carry", &"eat", &"stress", &"cheer"]:
			assert_bool(sprite.sprite_frames.has_animation(clip)).is_true()
			FullColonistFigure.update(sprite, Vector2.ZERO, FullColonistStatus.Kind.IDLE, 1.0, clip)
			assert_that(sprite.animation).is_equal(clip)
		FullColonistFigure.update(sprite, Vector2.ZERO, FullColonistStatus.Kind.IDLE, 1.0)
		assert_that(sprite.animation).is_equal(&"stand")
