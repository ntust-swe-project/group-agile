# Story 012 (production/epics/orbit-shift/story-012-start-menu.md): the list of
# game modes. The rules are pure functions; one test reads the shipped file.
extends GdUnitTestSuite


func _mode(id: String, available: bool = true) -> Dictionary:
	return {
		"id": id, "name": "Name " + id, "description": "How it plays.",
		"scene": "res://%s.tscn" % id, "available": available,
	}


func test_validate_well_formed_list_returns_no_error() -> void:
	# Arrange
	var data := {"modes": [_mode("a"), _mode("b", false)]}

	# Act
	var error := GameModes.validate(data)

	# Assert
	assert_str(error).is_empty()


func test_validate_unfinished_mode_without_scene_returns_no_error() -> void:
	# Arrange
	var mode := _mode("a", false)
	mode["scene"] = ""

	# Act
	var error := GameModes.validate({"modes": [mode]})

	# Assert
	assert_str(error).is_empty()


func test_validate_available_mode_without_description_or_scene_returns_error() -> void:
	for key: String in ["name", "description", "scene"]:
		# Arrange
		var mode := _mode("a")
		mode[key] = ""

		# Act
		var error := GameModes.validate({"modes": [mode]})

		# Assert
		assert_str(error).override_failure_message("empty '%s' was accepted" % key).is_not_empty()


func test_validate_malformed_data_returns_error() -> void:
	# Arrange — not an object, no list, a wrong entry, a missing key, a repeated id
	var no_flag := _mode("a")
	no_flag.erase("available")
	var bad: Array = [null, {}, {"modes": ["a"]}, {"modes": [no_flag]}, {"modes": [_mode("a"), _mode("a")]}]

	for data: Variant in bad:
		# Act
		var error := GameModes.validate(data)

		# Assert
		assert_str(error).override_failure_message("accepted: %s" % [data]).is_not_empty()


func test_available_unfinished_mode_is_left_out_and_order_kept() -> void:
	# Arrange
	var data := {"modes": [_mode("a"), _mode("b", false), _mode("c")]}

	# Act
	var ids := GameModes.available(data).map(func(mode: Dictionary) -> String: return mode["id"])

	# Assert
	assert_array(ids).is_equal(["a", "c"])


func test_load_modes_shipped_file_has_playable_modes_with_existing_scenes() -> void:
	# Act
	var modes := GameModes.load_modes()

	# Assert
	assert_array(modes).is_not_empty()
	for mode in modes:
		assert_bool(ResourceLoader.exists(mode["scene"])).override_failure_message(
			"mode '%s' points to a missing scene" % mode["id"]
		).is_true()
