# Checks the integration skeleton: src/full_mode/main.tscn is a mode of the start menu,
# loads, and has one child node per system named in EPIC.md (整合約定).
extends GdUnitTestSuite

const MAIN_SCENE_PATH := "res://src/full_mode/main.tscn"

# System nodes under Main, in the order EPIC.md lists them.
const SYSTEM_NODES := [
	"DayCycle", "StationIntegrity", "Station", "Colonists",
	"TaskBoard", "CrisisDirector", "AutoRepair", "ResultScreen",
]


func test_start_menu_offers_this_scene_as_a_mode() -> void:
	# Act
	var scenes := GameModes.load_modes().map(func(mode: Dictionary) -> String: return mode["scene"])

	# Assert
	assert_array(scenes).contains([MAIN_SCENE_PATH])


func test_main_scene_instantiates_with_root_named_main() -> void:
	# Arrange
	var packed: PackedScene = load(MAIN_SCENE_PATH)

	# Act
	var main: Node = auto_free(packed.instantiate())

	# Assert
	assert_object(main).is_not_null()
	assert_str(String(main.name)).is_equal("Main")


func test_main_scene_has_one_node_per_system_in_contract_order() -> void:
	# Arrange
	var main: Node = auto_free((load(MAIN_SCENE_PATH) as PackedScene).instantiate())

	# Act — keep only system nodes, so a story may add other children (e.g. a
	# HUD) without breaking this check; renaming, dropping or reordering a
	# system node still fails
	var names := []
	for child in main.get_children():
		if String(child.name) in SYSTEM_NODES:
			names.append(String(child.name))

	# Assert
	assert_array(names).is_equal(SYSTEM_NODES)
