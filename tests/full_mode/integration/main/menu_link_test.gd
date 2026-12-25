# The full colony mode shares the start menu, the pause menu and the language
# switch with the other modes.
extends GdUnitTestSuite

const MAIN_SCENE := "res://src/full_mode/main.tscn"

var _main: Node
var _opened: Array[String] = []


func before_test() -> void:
	_opened.clear()
	SceneFlow.changer = func(path: String) -> Error:
		_opened.append(path)
		return OK
	_main = auto_free((load(MAIN_SCENE) as PackedScene).instantiate())
	add_child(_main)
	await get_tree().process_frame
	(_main.get_node("StationOps").get_child(0) as FullOpsPanel)._close_overlay()


func after_test() -> void:
	SceneFlow.changer = Callable()
	get_tree().paused = false
	Engine.time_scale = 1.0


func test_menu_button_pauses_the_run_and_leads_back_to_the_start_menu() -> void:
	var menu := _main.get_node("PauseMenu")
	# Act
	(menu.get_node("%MenuButton") as Button).pressed.emit()
	assert_bool(menu.is_open()).is_true()
	assert_bool(get_tree().paused).is_true()
	(menu.get_node("%ToMenuButton") as Button).pressed.emit()
	# Assert
	assert_array(_opened).contains_exactly([SceneFlow.MENU_SCENE])


func test_result_screen_leads_back_to_the_start_menu() -> void:
	Events.game_ended.emit(false, FullDayCycle.REASON_INTEGRITY)
	# Act
	(_main.get_node("ResultScreen").get_node("%ToMenuButton") as Button).pressed.emit()
	# Assert
	assert_array(_opened).contains_exactly([SceneFlow.MENU_SCENE])


# The panel has its own language button, so the one of the pause menu is hidden.
func test_there_is_one_language_button() -> void:
	assert_bool((_main.get_node("PauseMenu/LanguageButton") as Button).visible).is_false()


func test_menu_button_stays_beside_the_station_in_both_languages() -> void:
	var button: Button = _main.get_node("PauseMenu/MenuButton")
	for locale: String in ["en", "zh_TW"]:
		Language.use(locale)
		await get_tree().process_frame
		assert_float(button.get_global_rect().end.x).is_less_equal(1900.0)
	Language.use(Language.SOURCE)


func test_menu_button_is_hidden_while_the_meteors_fall() -> void:
	assert_bool(_main.get_node("PauseMenu/MenuButton").is_in_group(FullUiKit.HIDDEN_IN_FIGHT)).is_true()


func test_both_catalogues_are_used_in_one_game() -> void:
	Language.use("zh_TW")
	var shared := tr("Full colony")
	var own := tr("Lounge")
	Language.use(Language.SOURCE)
	assert_str(shared).is_equal("完整經營模式")
	assert_str(own).is_not_equal("Lounge")
