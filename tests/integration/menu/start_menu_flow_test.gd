# Story 012 (production/epics/orbit-shift/story-012-start-menu.md): menu -> run ->
# menu -> run, with the real scenes and real buttons. SceneFlow.changer is replaced
# by _open(), which swaps the scene under this suite, because a real scene change
# would replace the test runner. Opened scenes do not process, so no game time passes.
extends GdUnitTestSuite

const MAIN_SCENE := "res://src/main.tscn"
const MENU_SCRIPT := preload("res://src/ui/start_menu.gd")
const PAUSE_SCENE := preload("res://src/ui/pause_menu.tscn")

var _scene: Node
var _opened: Array[String] = []


func before_test() -> void:
	_opened.clear()
	SceneFlow.changer = _open
	SceneFlow.game_scene = MAIN_SCENE


func after_test() -> void:
	SceneFlow.changer = Callable()
	SceneFlow.game_scene = MAIN_SCENE
	get_tree().paused = false
	if _scene != null:
		_scene.free()
		_scene = null


# Stands in for SceneTree.change_scene_to_file: frees the old scene, adds the new.
func _open(path: String) -> Error:
	_opened.append(path)
	if _scene != null:
		remove_child(_scene)
		_scene.queue_free()
	_scene = (load(path) as PackedScene).instantiate()
	_scene.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_scene)
	return OK


# Lets the scene that was just left be freed, as it is between frames in the game.
func _next_frame() -> void:
	await get_tree().process_frame


func _press(button_name: String) -> void:
	var owner_node: Node = _scene
	for layer: String in ["PauseMenu", "ResultScreen"]:
		var screen := _scene.get_node_or_null(layer)
		if screen != null and screen.get_node_or_null("%" + button_name) != null and screen.visible:
			owner_node = screen
	(owner_node.get_node("%" + button_name) as Button).pressed.emit()


func _start_first_mode() -> void:
	(_scene.get_node("%ModeList").get_child(0) as Button).pressed.emit()


func _cancel_key() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = &"ui_cancel"
	event.pressed = true
	return event


func test_menu_shows_one_card_per_mode_with_its_description() -> void:
	# Arrange
	var modes: Array[Dictionary] = []
	for id: String in ["one", "two"]:
		modes.append({"id": id, "name": id, "description": "about " + id, "scene": MAIN_SCENE})
	var menu: Control = auto_free((load(SceneFlow.MENU_SCENE) as PackedScene).instantiate())
	menu.modes = modes

	# Act
	add_child(menu)

	# Assert
	var cards := menu.get_node("%ModeList").get_children()
	assert_int(cards.size()).is_equal(2)
	assert_str(cards[1].get_node("%NameLabel").text).is_equal("two")
	assert_str(cards[1].get_node("%DescriptionLabel").text).is_equal("about two")


func test_menu_shipped_modes_shows_only_the_playable_ones() -> void:
	# Act
	_open(SceneFlow.MENU_SCENE)

	# Assert
	assert_int(_scene.get_node("%ModeList").get_child_count()).is_equal(GameModes.load_modes().size())


func test_menu_opens_with_first_mode_focused_for_the_keyboard() -> void:
	# Act
	_open(SceneFlow.MENU_SCENE)

	# Assert
	var first: Button = _scene.get_node("%ModeList").get_child(0)
	assert_bool(first.has_focus()).is_true()
	assert_bool(first.get_node("%Arrow").visible).is_true()


func test_menu_down_from_last_mode_reaches_quit() -> void:
	# Arrange
	_open(SceneFlow.MENU_SCENE)
	await _next_frame()
	var cards := _scene.get_node("%ModeList").get_children()

	# Act
	var below: Control = (cards[-1] as Button).find_valid_focus_neighbor(SIDE_BOTTOM)

	# Assert
	assert_object(below).is_same(_scene.get_node("%QuitButton"))


func test_menu_language_button_is_reached_with_the_arrow_keys_and_back() -> void:
	# Arrange
	_open(SceneFlow.MENU_SCENE)
	await _next_frame()
	var card: Button = _scene.get_node("%ModeList").get_child(0)
	var language: Button = _scene.get_node("%LanguageButton")

	# Assert
	assert_object(card.find_valid_focus_neighbor(SIDE_RIGHT)).is_same(language)
	assert_object(language.find_valid_focus_neighbor(SIDE_LEFT)).is_same(card)


func test_menu_to_run_and_back_starts_a_fresh_run() -> void:
	# Arrange — a run with some progress and damage
	_open(SceneFlow.MENU_SCENE)
	_start_first_mode()
	await _next_frame()
	var first_run := _scene.get_instance_id()
	_scene.get_node("DayCycle").current_day = 7
	_scene.get_node("StationIntegrity").current = 12.0
	_scene.get_node("Colonists").colonists[0].fatigue = 90.0

	# Act
	_press("MenuButton")
	_press("ToMenuButton")
	await _next_frame()
	_start_first_mode()
	await _next_frame()

	# Assert
	assert_array(_opened).is_equal([SceneFlow.MENU_SCENE, MAIN_SCENE, SceneFlow.MENU_SCENE, MAIN_SCENE])
	assert_int(_scene.get_instance_id()).is_not_equal(first_run)
	assert_bool(is_instance_id_valid(first_run)).is_false()
	assert_int(_scene.get_node("DayCycle").current_day).is_equal(1)
	assert_float(_scene.get_node("StationIntegrity").current).is_equal(_scene.get_node("StationIntegrity").max_value)
	assert_float(_scene.get_node("Colonists").colonists[0].fatigue).is_equal(0.0)
	# Only the intro of the new run (story 011) pauses it.
	_scene.get_node("StationOps").get_child(0)._close_overlay()
	assert_bool(get_tree().paused).is_false()


func test_result_screen_play_again_reopens_the_same_mode_from_day_one() -> void:
	# Arrange
	_open(SceneFlow.MENU_SCENE)
	_start_first_mode()
	await _next_frame()
	_scene.get_node("DayCycle").current_day = 7
	Events.game_ended.emit(false, DayCycle.REASON_INTEGRITY)

	# Act
	_press("PlayAgainButton")
	await _next_frame()

	# Assert
	assert_str(_opened[-1]).is_equal(MAIN_SCENE)
	assert_int(_scene.get_node("DayCycle").current_day).is_equal(1)
	assert_bool(_scene.get_node("ResultScreen").visible).is_false()


func test_result_screen_back_to_menu_opens_the_menu() -> void:
	# Arrange
	_open(MAIN_SCENE)
	Events.game_ended.emit(true, &"survived")

	# Act
	_press("ToMenuButton")
	await _next_frame()

	# Assert
	assert_object(_scene.get_script()).is_same(MENU_SCRIPT)


func test_play_again_after_another_mode_opens_that_mode() -> void:
	# Arrange — any scene other than the default stands in for a second mode
	SceneFlow.start(get_tree(), SceneFlow.MENU_SCENE)

	# Act
	SceneFlow.play_again(get_tree())

	# Assert
	assert_array(_opened).is_equal([SceneFlow.MENU_SCENE, SceneFlow.MENU_SCENE])


func test_pause_menu_cancel_key_pauses_then_continues() -> void:
	# Arrange
	var pause: CanvasLayer = auto_free(PAUSE_SCENE.instantiate())
	add_child(pause)

	# Act
	pause._unhandled_input(_cancel_key())
	var paused_after_first := get_tree().paused
	pause._unhandled_input(_cancel_key())

	# Assert
	assert_bool(paused_after_first).is_true()
	assert_bool(get_tree().paused).is_false()
	assert_bool(pause.is_open()).is_false()


func test_pause_menu_after_game_ended_stays_out_of_the_way() -> void:
	# Arrange
	var pause: CanvasLayer = auto_free(PAUSE_SCENE.instantiate())
	add_child(pause)
	pause.open()

	# Act
	Events.game_ended.emit(false, DayCycle.REASON_INTEGRITY)
	pause._unhandled_input(_cancel_key())

	# Assert
	assert_bool(pause.visible).is_false()
	assert_bool(pause.is_open()).is_false()
	assert_bool(get_tree().paused).is_false()
