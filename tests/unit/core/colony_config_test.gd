# Story 014: the shape of assets/data/colony.json and what it promises the player.
extends GdUnitTestSuite

var _config: Dictionary


func before_test() -> void:
	_config = Colony.load_config()


func test_validate_shipped_file_is_accepted() -> void:
	assert_str(Colony.validate(_config)).is_empty()


func test_validate_not_an_object_is_refused() -> void:
	assert_str(Colony.validate([])).is_not_empty()


func test_validate_missing_section_names_it() -> void:
	# Arrange
	_config.erase("meals")

	# Act
	var error := Colony.validate(_config)

	# Assert
	assert_str(error).contains("meals")


func test_validate_negative_number_names_the_key() -> void:
	# Arrange
	_config["caps"]["parts"] = -1

	# Act
	var error := Colony.validate(_config)

	# Assert
	assert_str(error).contains("parts")


func test_validate_zero_machines_per_fault_is_refused() -> void:
	# Arrange — the rule divides by it
	_config["wear"]["machines_per_fault"] = 0

	# Act
	var error := Colony.validate(_config)

	# Assert
	assert_str(error).contains("machines_per_fault")


func test_validate_machine_without_a_side_effect_text_is_refused() -> void:
	# Arrange — the build list must always say what a machine costs the station
	_config["machines"]["burner"].erase("bad")

	# Act
	var error := Colony.validate(_config)

	# Assert
	assert_str(error).contains("burner")


func test_validate_machine_with_unknown_job_is_refused() -> void:
	# Arrange
	_config["machines"]["recycler"]["job"] = "dance"

	# Act
	var error := Colony.validate(_config)

	# Assert
	assert_str(error).contains("recycler")


func test_validate_priority_list_without_a_kind_names_it() -> void:
	# Arrange
	_config["default_priority"].erase("build")

	# Act
	var error := Colony.validate(_config)

	# Assert
	assert_str(error).contains("build")


func test_shipped_texts_match_the_shipped_numbers() -> void:
	# Arrange — the player reads these texts before paying
	var machines: Dictionary = _config["machines"]
	var recycler: Dictionary = machines["recycler"]
	var bed: Dictionary = machines["grow_bed"]

	# Assert
	assert_str(recycler["good"]).is_equal("%d waste -> %d part" % [recycler["in"]["waste"], recycler["out"]["parts"]])
	assert_str(recycler["home_good"]).contains("%d parts" % (recycler["out"]["parts"] + recycler["home_out"]["parts"]))
	assert_str(bed["good"]).is_equal("+%d food" % bed["out"]["food"])
	assert_str(bed["home_good"]).contains("+%d food" % (bed["out"]["food"] + bed["home_out"]["food"]))
	assert_str(bed["bad"]).contains("%d waste" % bed["out"]["waste"])
	assert_str(machines["burner"]["home_good"]).contains("+%d power" % (machines["burner"]["power"] + machines["burner"]["home_power"]))


func test_shipped_colony_curve_is_its_own_file() -> void:
	# Arrange — story 014 must not change the numbers of Simple mode
	var scene: PackedScene = load("res://src/colony.tscn")
	var main: Node = auto_free(scene.instantiate())

	# Act
	var path: String = main.get_node("CrisisDirector").curve_path

	# Assert
	assert_str(path).is_not_equal("res://assets/data/crisis_curve.tres")
	assert_object(load(path)).is_instanceof(CrisisCurve)
