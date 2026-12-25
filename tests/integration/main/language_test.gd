# Story 013: the language button changes the running game at once, without a new
# run, and every screen fits in both languages. The catalogue itself is checked by
# tests/unit/core/translation_test.gd.
extends GdUnitTestSuite

const MENU := "res://src/ui/start_menu.tscn"
const GAME := "res://src/main.tscn"
const CHINESE := "zh_TW"
const SCREEN := Rect2(0, 0, 1920, 1080)
# A panel may be this many px larger than planned (rounding, a wide digit).
const PANEL_SLACK := Vector2(8, 8)
# People, the title, key names and the button to the other language stay English.
const ENGLISH_ALLOWED: Array[String] = ["Ava", "Ben", "Cleo", "ORBIT", "SHIFT", "English"]

var _root: Node


func after_test() -> void:
	Language.use(Language.SOURCE)
	get_tree().paused = false
	Engine.time_scale = 1.0


# --- switching ------------------------------------------------------------------

func test_menu_button_changes_the_whole_menu_and_back() -> void:
	await _open(MENU)
	var english := _shown_texts()
	assert_array(english).contains(["Simple", "Quit", "Keep the station alive for 30 days.", "中文"])
	await _press_language()
	assert_array(_shown_texts()).contains(["簡單模式", "離開", "守住太空站，撐過 30 天。", "English"])
	await _press_language()
	assert_array(_shown_texts()).is_equal(english)


func test_button_in_the_game_changes_the_screen_and_the_run_goes_on() -> void:
	# Arrange: a run with a priority room, closed intro
	await _open_game()
	var ops: StationOps = _root.get_node("StationOps")
	ops.toggle_focus(&"lab")
	await _frames(2)
	var texts := _shown_texts()
	assert_array(texts).contains(["Priority room: Lab"])
	var run_seed: int = _root.get_node("CrisisDirector").run_seed
	# Act
	await _press_language()
	# Assert
	var status: Label = _root.get_node("Hud/StatusLabel")
	assert_str(status.text).starts_with("第 1 / 30 天\n完整度 ")
	assert_array(_shown_texts()).contains(["優先房間：實驗室", "[M] 音效：開啟", "Ava  船體工程師：修破洞 +50%"])
	assert_str(_root.get_node("Station").get_child(0).room_tags(&"lab")).is_equal("優先")
	assert_that(ops.focus_room).is_equal(&"lab")
	assert_int(_root.get_node("CrisisDirector").run_seed).is_equal(run_seed)
	assert_bool(get_tree().paused).is_false()


func test_button_works_over_the_pause_menu() -> void:
	await _open_game()
	var menu: Node = _root.get_node("PauseMenu")
	menu.open()
	var button: Button = menu.get_node("%LanguageButton")
	var at := button.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		get_tree().root.push_input(event, true)
	await _frames(2)
	assert_str(Language.current()).is_equal(CHINESE)
	assert_bool(menu.is_open()).is_true()
	assert_bool(get_tree().paused).is_true()


func test_open_upgrade_choice_is_translated_and_keeps_the_selected_card() -> void:
	# Arrange
	await _open_game()
	var ops: StationOps = _root.get_node("StationOps")
	ops.offer.assign([&"tools", &"boots"])
	ops.upgrade_offered.emit(ops.offer)
	await _frames(2)
	var cards: Array[Node] = _ops_panel()._overlay.find_children("*", "Button", true, false)
	(cards[1] as Button).grab_focus()
	# Act
	Language.use(CHINESE)
	await _frames(2)
	# Assert
	assert_str(cards[1].text).is_equal("磁力靴\n\n走路速度 +25%\n\n等級 1 / 3")
	assert_bool((cards[1] as Button).has_focus()).is_true()
	(cards[1] as Button).pressed.emit()
	assert_int(ops.upgrades[&"boots"]).is_equal(1)


# --- every screen, both languages -------------------------------------------------

func test_no_english_is_left_on_any_chinese_screen() -> void:
	var words := RegEx.create_from_string("[A-Za-z]{2,}")
	var left: Array[String] = []
	Language.use(CHINESE)
	for screen: String in _screens():
		await _show(screen)
		for text in _shown_texts():
			for found in words.search_all(text):
				if not found.get_string() in ENGLISH_ALLOWED:
					left.append("%s: %s" % [screen, text])
	assert_array(left).override_failure_message("Still English:\n" + "\n".join(left)).is_empty()


func test_no_text_leaves_its_panel_or_the_screen(locale: String, _test_parameters := [["en"], ["zh_TW"]]) -> void:
	Language.use(locale)
	var wrong: Array[String] = []
	for screen: String in _screens():
		await _show(screen)
		for control in _shown_controls():
			var rect := control.get_global_rect()
			if not SCREEN.encloses(rect):
				wrong.append("%s: '%s' leaves the screen: %s" % [screen, control.text, rect])
			var parent := control.get_parent()
			while parent is Control:
				var frame: Rect2 = (parent as Control).get_global_rect()
				if frame.has_area() and not frame.grow(0.5).encloses(rect):
					wrong.append("%s: '%s' %s leaves %s %s" % [screen, control.text, rect, parent.name, frame])
				parent = parent.get_parent()
		if screen != "menu":
			# These panels have a fixed place; longer text would make them grow.
			for panel: Control in _ops_panel().find_children("*", "PanelContainer", true, false):
				var planned := panel.custom_minimum_size + PANEL_SLACK
				if panel.is_visible_in_tree() and (panel.size.x > planned.x or panel.size.y > planned.y):
					wrong.append("%s: panel at %s grew from %s to %s" % [screen, panel.position, panel.custom_minimum_size, panel.size])
	assert_array(wrong).override_failure_message("\n".join(wrong)).is_empty()


# --- helpers ------------------------------------------------------------------------

func _screens() -> Dictionary:
	return {
		"menu": func() -> void: pass,
		"intro": func() -> void: _ops_panel()._show_intro(),
		"quiet": func() -> void: pass,
		"busy": _make_busy,
		"bridge down": func() -> void: _break_rooms([&"bridge", &"storage", &"dorm"]),
		"pause menu": func() -> void: _root.get_node("PauseMenu").open(),
		"upgrades 1": _offer.bind(0),
		"upgrades 2": _offer.bind(3),
		"upgrades 3": _offer.bind(4),
		"lost": func() -> void: Events.game_ended.emit(false, DayCycle.REASON_COLONISTS),
		"won": func() -> void: Events.game_ended.emit(true, &"survived"),
	}


func _show(screen: String) -> void:
	if screen == "menu":
		await _open(MENU)
	else:
		await _open_game()
	_screens()[screen].call()
	await _frames(3)


# The longest texts: everything on, everybody has had enough, a crisis in sight.
func _make_busy() -> void:
	var ops: StationOps = _root.get_node("StationOps")
	var director := _root.get_node("CrisisDirector")
	var auto_repair := _root.get_node("AutoRepair")
	for room_id: StringName in auto_repair.map.room_ids:
		auto_repair.build_points.add(auto_repair.module_cost)
		auto_repair.build(room_id)
	ops.toggle_focus(&"engine")
	ops.order_overtime()
	ops.order_seal(&"lab")
	for colonist: Colonist in ops.colonists.colonists:
		colonist.fatigue = colonist.fatigue_max
	director._pending = [[director._clock + 11.0, Crisis.new(99, CrisisKind.BREACH, &"garden", 1, 0.0)]]
	_break_rooms([&"engine", &"engine", &"lab", &"lab", &"garden", &"garden", &"dorm", &"dorm", &"storage"])


func _break_rooms(room_ids: Array[StringName]) -> void:
	var director := _root.get_node("CrisisDirector")
	for i in room_ids.size():
		var kind: StringName = CrisisKind.ALL[i % CrisisKind.ALL.size()]
		director._fire(Crisis.new(200 + i, kind, room_ids[i], 1, 0.0), director._clock)


func _offer(first: int) -> void:
	var ops: StationOps = _root.get_node("StationOps")
	var ids: Array = ops.config["upgrades"].keys().slice(first, first + int(ops.config["upgrade_choices"]))
	ops.offer.assign(ids)
	ops.upgrade_offered.emit(ops.offer)


func _open(path: String) -> void:
	if is_instance_valid(_root):
		_root.free()
	get_tree().paused = false
	_root = auto_free((load(path) as PackedScene).instantiate())
	add_child(_root)
	await _frames(2)


func _open_game() -> void:
	await _open(GAME)
	_ops_panel()._close_overlay()
	await _frames(2)


func _ops_panel() -> Node:
	return _root.get_node("StationOps").get_child(0)


func _press_language() -> void:
	(_root.find_child("LanguageButton", true, false) as Button).pressed.emit()
	await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _shown_controls() -> Array[Control]:
	var controls: Array[Control] = []
	for kind: String in ["Label", "Button"]:
		for control: Control in _root.find_children("*", kind, true, false):
			if control.is_visible_in_tree() and control.get("text") != "":
				controls.append(control)
	return controls


# What is drawn: a Label or Button translates its own text.
func _shown_texts() -> Array[String]:
	var texts: Array[String] = []
	for control in _shown_controls():
		texts.append(control.atr(control.get("text")) if control.can_auto_translate() else control.get("text"))
	return texts
