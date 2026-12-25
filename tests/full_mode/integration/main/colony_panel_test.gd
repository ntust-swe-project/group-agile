# Issue #52: the colony screen in the running main scene, driven by real mouse and
# key events. Building works while paused, clicks meant for a slot never reach the
# priority room or the seal, and a newcomer gets a row of their own.
extends GdUnitTestSuite

const STORAGE_FREE := Vector2(585, 560)  # Right of both slots of Storage.

var _main: Node
var _ops: FullStationOps
var _colony: FullColony
var _panel: FullColonyPanel


func before_test() -> void:
	_main = auto_free((load("res://src/full_mode/main.tscn") as PackedScene).instantiate())
	_main.get_node("CrisisDirector").run_seed = 7
	add_child(_main)
	_ops = _main.get_node("StationOps")
	_colony = _main.get_node("Colony")
	_panel = _colony.get_node(FullColonyPanel.NODE_NAME)
	await _frames(2)
	_ops.get_child(0)._close_overlay()
	await _frames(2)
	# Time stands still, so nothing but the clicks changes the station.
	_press(KEY_SPACE)


func after_test() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _click(at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = button
		event.pressed = down
		get_tree().root.push_input(event, true)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	get_tree().root.push_input(event, true)


func _click_control(control: Control) -> void:
	_click(control.get_global_rect().get_center())


func _slot(room_id: StringName, slot: int) -> Vector2:
	return FullMachineLayer.slot_rect(_main.get_node("Station").map, room_id, slot).get_center()


func _pick(type: StringName) -> void:
	_click_control(_panel.build_panel().button_of(type))


func _overlay() -> Control:
	return _ops.get_child(0)._overlay


# --- building ---------------------------------------------------------------

func test_palette_then_slot_places_a_blueprint_while_paused() -> void:
	assert_bool(get_tree().paused).is_true()
	var parts: float = _colony.stocks[&"parts"]
	# Act
	_pick(&"recycler")
	assert_that(_panel.placing).is_equal(&"recycler")
	_click(_slot(&"storage", 0))
	# Assert
	var machine := _colony.machine_at(&"storage", 0)
	assert_object(machine).is_not_null()
	assert_that(machine.type).is_equal(&"recycler")
	assert_int(machine.state).is_equal(FullMachine.State.BLUEPRINT)
	assert_float(_colony.stocks[&"parts"]).is_equal(parts - 6.0)
	assert_that(_panel.placing).is_equal(&"")
	assert_that(_ops.focus_room).is_equal(&"")


func test_palette_then_slot_places_a_blueprint_while_running() -> void:
	_press(KEY_SPACE)
	assert_bool(get_tree().paused).is_false()
	_pick(&"burner")
	_click(_slot(&"engine", 1))
	assert_that(_colony.machine_at(&"engine", 1).type).is_equal(&"burner")


func test_right_click_while_placing_stops_and_does_not_seal() -> void:
	_pick(&"recycler")
	_click(_slot(&"lab", 0), MOUSE_BUTTON_RIGHT)
	assert_that(_panel.placing).is_equal(&"")
	assert_bool(_ops.is_sealed(&"lab")).is_false()
	# The same click outside build mode seals, as before.
	_click(_slot(&"lab", 0), MOUSE_BUTTON_RIGHT)
	assert_bool(_ops.is_sealed(&"lab")).is_true()


func test_escape_stops_placing() -> void:
	_pick(&"solar")
	_press(KEY_ESCAPE)
	assert_that(_panel.placing).is_equal(&"")


func test_click_beside_the_slots_while_placing_keeps_placing_and_sets_no_priority() -> void:
	_pick(&"recycler")
	_click(STORAGE_FREE)
	assert_that(_panel.placing).is_equal(&"recycler")
	assert_that(_ops.focus_room).is_equal(&"")


func test_illegal_slot_places_nothing_and_says_why() -> void:
	_pick(&"bunk")
	_click(_slot(&"lab", 0))
	await _frames(1)
	assert_object(_colony.machine_at(&"lab", 0)).is_null()
	assert_str(_panel._hint_text.text).is_equal("Only in Dorm")


func test_too_few_parts_places_nothing_and_says_why() -> void:
	_colony.stocks[&"parts"] = 2.0
	_pick(&"recycler")
	_click(_slot(&"storage", 0))
	await _frames(1)
	assert_object(_colony.machine_at(&"storage", 0)).is_null()
	assert_str(_panel._hint_text.text).is_equal("Needs 6 parts")


# --- machines and rooms -----------------------------------------------------

func test_clicking_a_machine_opens_the_inspector_and_sets_no_priority() -> void:
	_click(_slot(&"garden", 0))
	await _frames(1)
	assert_object(_panel.selected).is_same(_colony.machine_at(&"garden", 0))
	assert_that(_ops.focus_room).is_equal(&"")
	assert_str(_panel.build_panel()._title.text).is_equal("Grow bed")


func test_inspector_switches_the_machine_off_and_changes_its_limit() -> void:
	# Arrange
	_click(_slot(&"garden", 0))
	await _frames(1)
	var machine := _panel.selected
	var limit := machine.limit
	# Act
	_click_control(_panel.build_panel()._limit_box.get_child(1))
	assert_int(machine.limit).is_equal(limit + 2)
	_click_control(_panel.build_panel()._modes[FullMachine.Mode.OFF])
	# Assert
	assert_int(machine.mode).is_equal(FullMachine.Mode.OFF)


func test_cancelling_a_blueprint_in_the_inspector_returns_all_parts() -> void:
	# Arrange
	var parts: float = _colony.stocks[&"parts"]
	_pick(&"recycler")
	_click(_slot(&"storage", 0))
	_click(_slot(&"storage", 0))
	await _frames(1)
	# Act
	_click_control(_panel.build_panel()._remove)
	await _frames(1)
	# Assert
	assert_object(_colony.machine_at(&"storage", 0)).is_null()
	assert_float(_colony.stocks[&"parts"]).is_equal(parts)
	assert_object(_panel.selected).is_null()


func test_clicking_an_empty_slot_outside_build_mode_sets_the_priority_room() -> void:
	_click(_slot(&"lab", 1))
	assert_that(_ops.focus_room).is_equal(&"lab")


# --- priorities ---------------------------------------------------------------

func test_priority_list_shows_every_job_and_can_be_changed_while_paused() -> void:
	var board := _main.get_node("TaskBoard")
	var list: FullPriorityPanel = board.get_child(0)
	assert_int(list._rows.size()).is_equal(FullJobKind.ALL.size())
	var third: StringName = board.priority_order[2]
	# Act
	_click_control(list._rows[2]["up"])
	await _frames(1)
	# Assert
	assert_that(board.priority_order[1]).is_equal(third)
	assert_str(list.row_text(1)).starts_with("2. Grow food")


func test_keep_parts_stepper_changes_the_reserve() -> void:
	var list: FullPriorityPanel = _main.get_node("TaskBoard").get_child(0)
	var before := _colony.keep_parts
	_click_control(list._keep_up)
	assert_int(_colony.keep_parts).is_equal(before + 2)
	_click_control(list._keep_down)
	assert_int(_colony.keep_parts).is_equal(before)


# --- newcomers ----------------------------------------------------------------

func test_newcomer_choice_pauses_and_adds_a_crew_row() -> void:
	# Arrange
	_press(KEY_SPACE)
	_colony._on_day_ended(5)
	await _frames(2)
	assert_bool(get_tree().paused).is_true()
	var person: Dictionary = _colony.newcomer_offer[1]
	var cards: Array[Node] = _overlay().find_children("*", "Button", true, false)
	assert_int(cards.size()).is_equal(3)
	# Act
	_click_control(cards[1])
	await _frames(2)
	# Assert
	assert_bool(get_tree().paused).is_false()
	assert_int(_main.get_node("Colonists").colonists.size()).is_equal(4)
	assert_int(_panel.crew_panel().row_count()).is_equal(4)
	assert_str(_panel.crew_panel().row_text(3, "name")).is_equal(person["name"])


func test_sending_the_newcomers_away_gives_parts() -> void:
	var parts: float = _colony.stocks[&"parts"]
	_colony._on_day_ended(5)
	await _frames(2)
	_click_control(_overlay().find_children("*", "Button", true, false)[2])
	assert_float(_colony.stocks[&"parts"]).is_equal(parts + 6.0)
	assert_int(_main.get_node("Colonists").colonists.size()).is_equal(3)


func test_five_crew_rows_fit_in_the_panel_and_a_sixth_never_comes() -> void:
	for i in 3:
		_colony._on_day_ended(5)
		await _frames(2)
		if _overlay() != null:
			_click_control(_overlay().find_children("*", "Button", true, false)[0])
		await _frames(2)
	var crew := _panel.crew_panel()
	assert_int(crew.row_count()).is_equal(5)
	assert_bool(crew.get_global_rect().encloses(crew._rows[4]["row"].get_global_rect())).is_true()


func test_two_choices_at_once_are_shown_one_after_the_other() -> void:
	# Arrange
	_colony._on_day_ended(5)
	_ops._on_day_ended(int(_ops.config["upgrade_every_days"]))
	await _frames(2)
	# Act: answer the newcomers; the upgrade follows
	_click_control(_overlay().find_children("*", "Button", true, false)[2])
	await _frames(2)
	# Assert
	assert_object(_overlay()).is_not_null()
	assert_bool(get_tree().paused).is_true()
	_click_control(_overlay().find_children("*", "Button", true, false)[0])
	assert_int(_ops.upgrades.size()).is_equal(1)
	assert_object(_overlay()).is_null()


# --- what the screen says ------------------------------------------------------

func test_strip_shows_the_first_goal_then_the_build_step() -> void:
	await _frames(1)
	assert_str(_panel._strip.shown_text()).starts_with("GOAL Click RECYCLER")
	_pick(&"recycler")
	await _frames(1)
	assert_str(_panel._strip.shown_text()).starts_with("BUILD Click a glowing slot")


func test_tiles_warn_in_words_about_empty_food_and_filth() -> void:
	_colony.stocks[&"food"] = 0.0
	_colony.stocks[&"waste"] = 20.0
	await _frames(1)
	assert_str(_panel.resource_bar().tile_text(&"food", "note")).is_equal("EMPTY: meals missed")
	assert_str(_panel.resource_bar().tile_text(&"waste", "note")).starts_with("FILTHY")


func test_parts_tile_only_says_ready_when_a_machine_is_affordable() -> void:
	# Arrange
	_colony.set_keep_parts(2)
	# Act / Assert: the cheapest machine costs 5
	_colony.stocks[&"parts"] = 4.0
	await _frames(1)
	assert_str(_panel.resource_bar().tile_text(&"parts", "note")).is_equal("Too few to build")
	_colony.stocks[&"parts"] = 5.0
	await _frames(1)
	assert_str(_panel.resource_bar().tile_text(&"parts", "note")).is_equal("Ready to build")


func test_a_meal_floats_what_the_person_really_ate() -> void:
	# Arrange
	_colony.crew.members[1].trait_id = &"big_eater"
	var view: Control = _main.get_node("Station")._view
	view._popups.clear()
	# Act
	_colony.meal_eaten.emit(1, true)
	_colony.meal_eaten.emit(1, false)
	# Assert
	assert_str(view._popups[0]["text"]).is_equal("-2 food  +2 waste")
	assert_str(view._popups[1]["text"]).is_equal("NO FOOD")


func test_no_two_panels_of_the_screen_overlap() -> void:
	var rects: Array[Rect2] = []
	for node: Control in [_panel._strip, _panel._crew, _panel._build, _main.get_node("TaskBoard").get_child(0)]:
		rects.append(node.get_global_rect())
	for tile: Control in _panel.resource_bar().get_children():
		rects.append(tile.get_global_rect())
	rects.append(_panel.FORECAST_RECT)
	rects.append(Rect2(FullOpsPanel.ORDERS_POSITION, FullOpsPanel.ORDERS_SIZE))
	var screen := get_viewport().get_visible_rect()
	for i in rects.size():
		assert_bool(screen.encloses(rects[i])).is_true()
		for j in range(i + 1, rects.size()):
			assert_bool(rects[i].intersects(rects[j])).override_failure_message("%s overlaps %s" % [rects[i], rects[j]]).is_false()


# --- what the player is told ---

func test_priority_list_tells_arm_work_and_a_tired_crew_apart() -> void:
	# Arrange
	var list: FullPriorityPanel = _main.get_node("TaskBoard").get_child(0)
	for colonist: FullColonist in _colony.colonists.colonists:
		colonist.rest_now()
	var task_id: int = _colony.task_board.add_task(FullJobKind.GROW, &"garden")
	await _frames(2)
	assert_array(_count_texts(list)).contains(["crew too tired"])
	# Act
	_colony._arm_task_ids[task_id] = true
	await _frames(2)
	# Assert
	assert_array(_count_texts(list)).contains(["arm at work"])


func _count_texts(list: FullPriorityPanel) -> Array:
	return list._rows.map(func(row: Dictionary) -> String: return row["count"].text)


func test_placing_a_machine_saves_parts_for_it() -> void:
	_pick(&"recycler")
	await _frames(2)
	assert_that(_colony.saving_for).is_equal(&"recycler")
	_press(KEY_ESCAPE)
	await _frames(2)
	assert_that(_colony.saving_for).is_equal(&"")


func test_stopped_clock_is_announced_and_news_come_first() -> void:
	await _frames(2)
	assert_str(_panel._banner_text.text).starts_with("PAUSED")
	assert_bool(_panel._banner.visible).is_true()
	_press(KEY_SPACE)
	await _frames(2)
	assert_str(_panel._banner_text.text if _panel._banner.visible else "").not_contains("PAUSED")


func test_strip_shows_the_crisis_first_and_the_goal_behind_it() -> void:
	# Arrange
	var goal: String = _colony.config["goals"][0]["text"]
	await _frames(2)
	assert_str(_panel._strip.shown_text()).is_equal("GOAL " + goal)
	# Act
	_main.get_node("CrisisDirector").add_crisis(FullCrisisKind.MALFUNCTION, &"lab")
	_main.get_node("CrisisDirector").tick(0.001)
	await _frames(2)
	# Assert
	assert_str(_panel._strip.shown_text()).starts_with("PROBLEM Fault in Lab")
	assert_str(_panel._strip.next_text()).is_equal("GOAL:  " + goal)
