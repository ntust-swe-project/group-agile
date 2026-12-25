# Story 014: Colony mode as a player meets it: its scene and wiring, real clicks on
# the panels, and the first three days. Also that Simple mode has none of it.
extends GdUnitTestSuite

const STEP := 0.1
const SEEDS: Array[int] = [1, 2, 3]
const TICKED: Array[String] = ["Colonists", "TaskBoard", "CrisisDirector", "StationOps", "Colony"]
const MAIN_SCRIPT := preload("res://src/main.gd")
const PRIORITY_PANEL_SCRIPT := preload("res://src/ui/priority_panel.gd")

var _main: Node
var _colony: Colony


# [param with_panels]: the systems still tick only by hand, but show their screens.
func _start(run_seed: int, with_panels: bool = false) -> void:
	_main = auto_free((load("res://src/colony.tscn") as PackedScene).instantiate())
	_colony = _main.get_node("Colony")
	_main.get_node("CrisisDirector").run_seed = run_seed
	_main.get_node("StationOps").rng.seed = run_seed
	for path in TICKED:
		_main.get_node(path).auto_tick = with_panels
	add_child(_main)
	for path in TICKED:
		_main.get_node(path).set_process(false)
	_main.get_node("DayCycle").set_process(false)
	await get_tree().process_frame
	await get_tree().process_frame


func after_test() -> void:
	get_tree().paused = false
	if is_instance_valid(_main) and _main.is_inside_tree():
		_main.get_parent().remove_child(_main)


func _step() -> void:
	_main.get_node("DayCycle").advance(STEP)
	for path in TICKED:
		_main.get_node(path).tick(STEP)


func _panel() -> ColonyPanel:
	return _colony.get_child(0)


func _click(point: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	for is_down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = is_down
		event.position = point
		event.global_position = point
		get_tree().root.push_input(event, true)
	await get_tree().process_frame


# --- scene and wiring ---------------------------------------------------------

func test_colony_injections_rows_name_existing_nodes_and_properties() -> void:
	# Arrange — a typo in the table is skipped silently at runtime, so catch it here
	var main: Node = auto_free((load("res://src/colony.tscn") as PackedScene).instantiate())

	for row: Array in MAIN_SCRIPT.COLONY_INJECTIONS:
		# Act
		var target := main.get_node_or_null(row[0])
		var source := main.get_node_or_null(row[2])

		# Assert
		assert_object(source).override_failure_message("no node %s" % row[2]).is_not_null()
		assert_bool(target != null and row[1] in target).override_failure_message(
				"%s has no property %s" % [row[0], row[1]]).is_true()


func test_colony_scene_uses_service_arms_instead_of_repair_modules() -> void:
	# Arrange
	var main: Node = auto_free((load("res://src/colony.tscn") as PackedScene).instantiate())

	# Assert
	assert_object(main.get_node_or_null("AutoRepair")).is_null()
	assert_object(main.get_node_or_null("Colony")).is_not_null()


func test_simple_mode_has_no_colony_and_its_own_curve() -> void:
	# Arrange
	_main = auto_free((load("res://src/main.tscn") as PackedScene).instantiate())
	add_child(_main)
	await get_tree().process_frame

	# Assert
	assert_object(_main.get_node_or_null("Colony")).is_null()
	assert_object(_main.get_node("TaskBoard").colony).is_null()
	assert_array(_main.get_node("TaskBoard").priority_order).contains_exactly_in_any_order(CrisisKind.ALL)
	assert_str(_main.get_node("CrisisDirector").curve_path).is_equal("res://assets/data/crisis_curve.tres")


# --- the panels ---------------------------------------------------------------------

func test_build_list_shows_cost_power_and_side_effect_of_every_machine() -> void:
	# Arrange
	await _start(1, true)

	for type: String in _colony.config["machines"]:
		# Act
		var def := _colony.definition(StringName(type))
		var labels := _panel()._build.button_of(StringName(type)).find_children("*", "Label", true, false)
		var text := " | ".join(labels.map(func(label: Label) -> String: return label.text))

		# Assert
		assert_str(text).contains("%d parts" % int(def["cost"]))
		assert_str(text).contains("%+d power" % int(def["power"]))
		assert_str(text).contains(def["bad"])


func test_click_machine_then_slot_places_a_blueprint_even_in_a_pause() -> void:
	# Arrange
	await _start(1, true)
	_main.get_node("StationOps").get_child(0)._close_overlay()
	await get_tree().process_frame
	get_tree().paused = true

	# Act
	await _click(_panel()._build.button_of(&"recycler").get_global_rect().get_center())
	var held := _panel().placing
	await _click(MachineLayer.slot_rect(_colony.map, &"storage", 0).get_center())

	# Assert
	assert_that(held).is_equal(&"recycler")
	assert_object(_colony.machine_at(&"storage", 0)).is_not_null()
	assert_that(_panel().placing).is_equal(&"")


func test_click_on_a_forbidden_slot_says_why_and_keeps_the_machine_in_hand() -> void:
	# Arrange
	await _start(1, true)
	_panel().placing = &"recycler"

	# Act
	_panel().click(MachineLayer.slot_rect(_colony.map, &"garden", 0).get_center())
	await get_tree().process_frame

	# Assert
	assert_str(_panel()._goal.text).is_equal(_colony.placement_error(&"recycler", &"garden", 0))
	assert_that(_panel().placing).is_equal(&"recycler")


func test_click_on_a_machine_opens_its_switches() -> void:
	# Arrange
	await _start(1, true)
	var bed := _colony.machines[0]

	# Act
	_panel().click(MachineLayer.slot_rect(_colony.map, bed.room_id, bed.slot).get_center())
	await get_tree().process_frame
	_panel()._build._switch.pressed.emit()

	# Assert
	assert_object(_panel().selected).is_same(bed)
	assert_bool(bed.is_on).is_false()


func test_right_click_seals_a_room_while_switches_are_open_but_not_while_placing() -> void:
	# Arrange
	await _start(1, true)
	var intro: Node = _main.get_node("StationOps").get_child(0)
	intro._close_overlay()
	await get_tree().process_frame
	var ops: StationOps = _main.get_node("StationOps")
	var lab := Vector2(960, 530)

	# Act / Assert — in the middle of placing it only puts the machine back
	_panel().placing = &"recycler"
	await _click(lab, MOUSE_BUTTON_RIGHT)
	assert_that(_panel().placing).is_equal(&"")
	assert_bool(ops.is_sealed(&"lab")).is_false()

	# Act / Assert — with switches open it seals and closes them
	_panel().selected = _colony.machines[0]
	await _click(lab, MOUSE_BUTTON_RIGHT)
	assert_object(_panel().selected).is_null()
	assert_bool(ops.is_sealed(&"lab")).is_true()


func test_stock_tiles_show_amount_and_change_of_all_four() -> void:
	# Arrange
	await _start(1, true)

	for stock: StringName in ResourceBar.NAMES:
		# Assert
		assert_str(_panel()._bar.tile_text(stock, "value")).is_not_empty()
		assert_str(_panel()._bar.tile_text(stock, "net")).is_not_empty()


func test_priority_list_shows_every_kind_of_work_above_the_forecast() -> void:
	# Arrange
	await _start(1, true)
	var panel: Control = _main.get_node("TaskBoard").get_child(0)
	await get_tree().process_frame

	# Act
	var last: Label = panel._priority_labels.back()

	# Assert — the forecast panel starts at y = 896
	assert_int(panel._priority_labels.size()).is_equal(JobKind.ALL.size())
	assert_float(last.get_global_rect().end.y).is_less_equal(896.0)


# --- the first three days -----------------------------------------------------------------

func test_start_can_pay_for_what_the_first_goal_asks() -> void:
	# Arrange
	await _start(1)

	# Act
	var goal := _colony.current_goal()

	# Assert
	assert_str(goal["text"]).is_not_empty()
	for type: String in goal["types"]:
		assert_float(_colony.definition(StringName(type))["cost"]).is_less_equal(_colony.stocks[&"parts"])


func test_first_seconds_are_quiet_so_there_is_time_to_build() -> void:
	for run_seed in SEEDS:
		# Arrange
		await _start(run_seed)

		# Act
		var next: Dictionary = _main.get_node("CrisisDirector").next_crisis()

		# Assert
		assert_float(next.get("seconds", INF)).is_greater_equal(float(_colony.config["start"]["quiet_seconds"]))
		_main.free()


func test_every_one_of_the_first_three_days_builds_something_by_following_the_goal() -> void:
	for run_seed in SEEDS:
		# Arrange
		await _start(run_seed)
		var ops: StationOps = _main.get_node("StationOps")
		var cycle: DayCycle = _main.get_node("DayCycle")
		var placed := {1: 0, 2: 0, 3: 0}
		var days_without_goal := 0

		# Act — a player who only does what the goal line says
		while cycle.current_day <= 3 and cycle.is_running():
			_step()
			if not ops.offer.is_empty():
				ops.choose_upgrade(ops.offer[0])
			if _colony.current_goal()["text"] == "":
				days_without_goal += 1
			if _place_goal():
				placed[cycle.current_day] += 1

		# Assert
		assert_int(days_without_goal).is_equal(0)
		for day: int in placed:
			assert_int(placed[day]).override_failure_message(
					"seed %d: nothing to build on day %d" % [run_seed, day]).is_greater(0)
		assert_float(_main.get_node("StationIntegrity").current).is_greater(50.0)
		_main.free()


# Puts a machine the goal asks for in the first room that takes it.
func _place_goal() -> bool:
	for machine in _colony.machines:
		if not machine.is_built():
			return false
	# The last goal names no type: any machine will do.
	var types: Array = _colony.current_goal()["types"]
	for type: String in types if not types.is_empty() else _colony.config["machines"].keys():
		var home: String = _colony.definition(StringName(type)).get("home", "storage")
		for room_id: StringName in [StringName(home)] + _colony.map.room_ids:
			for slot in int(_colony.config["slots_per_room"]):
				if _colony.place(StringName(type), room_id, slot):
					return true
	return false
