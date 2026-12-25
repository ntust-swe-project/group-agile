# The Chinese version: every text the player can read has an entry in
# assets/i18n/full_mode_zh_TW.po, the entries can be filled in and drawn, and a change of
# language reaches the running game.
#
# When a test here lists strings after you added or changed text: put each of them
# in zh_TW.po as msgid, letter for letter, with the Chinese as msgstr.
extends GdUnitTestSuite

const CATALOGUE := "res://assets/i18n/full_mode_zh_TW.po"
const DATA_DIR := "res://assets/data/full_mode"
const CODE_DIRS: Array[String] = ["res://src/full_mode/ui", "res://src/full_mode/core"]
const SCENE_DIRS: Array[String] = ["res://src/full_mode", "res://src/full_mode/ui"]
# Language names are shown untranslated; GameConfig only writes to the log.
const SKIPPED_FILES: Array[String] = ["language.gd", "game_config.gd"]
const TEST_SETTINGS := "user://translation_test.cfg"
const PLACEHOLDER := "%[+\\-0-9.]*[a-zA-Z%]"
## Only for words that mean something else there; see ColonyReport.state_text().
const MACHINE := &"machine"

var _translation: Translation


func before() -> void:
	_translation = load(CATALOGUE)


func after_test() -> void:
	Language.settings_path = ""
	Language.use(Language.SOURCE)
	get_tree().paused = false
	Engine.time_scale = 1.0
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(TEST_SETTINGS)


# --- the catalogue is complete ------------------------------------------------

func test_every_text_in_the_data_files_is_translated() -> void:
	var texts: Array[String] = []
	var names: Array[String] = []
	for path in _files(DATA_DIR, "json") + [FullStationMap.DATA_PATH] as Array[String]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		_collect_texts(data, texts)
		# People keep their names.
		names.append_array(data.get("newcomers", {}).get("people", []).map(func(person: Dictionary) -> String: return person["name"]))
		if path == FullStationMap.DATA_PATH:
			names.append_array(data["colonists"])
	texts.assign(texts.filter(func(text: String) -> bool: return not names.has(text)))
	assert_int(texts.size()).is_greater(80)
	_assert_translated(texts)


# Names that the code changes or picks before it shows them.
func test_every_derived_name_is_translated() -> void:
	var config := FullColony.load_config()
	var texts: Array[String] = ["part"]
	texts.append_array(FullBuildPanel.STOCK_NAMES.values())
	for stock: String in config["caps"]:
		texts.append(FullColonyReport.stock_name(StringName(stock)))
	for floor_name: String in config["waves"]["floor_names"]:
		texts.append(floor_name.to_lower())
		texts.append(floor_name.to_lower().trim_suffix(" floor"))
	_assert_translated(texts)


func test_every_text_in_the_code_is_translated() -> void:
	var texts: Array[String] = []
	for entry in _texts_in_all_code():
		texts.append(entry["text"])
	assert_int(texts.size()).is_greater(150)
	_assert_translated(texts)


# An entry is no use when the code never asks for it. A Label or Button looks up
# its own text, but only a whole one: what is filled in, joined, listed or drawn
# has to go through tr() first.
func test_every_text_that_is_put_together_or_drawn_goes_through_tr() -> void:
	var bare: Array[String] = []
	for entry in _texts_in_all_code():
		if _needs_tr(entry):
			bare.append("%s: \"%s\"" % [entry["file"], entry["text"].c_escape()])
	assert_array(bare).override_failure_message(
			"Wrap in tr(), or in _t() in a static function, before filling in, joining or drawing:\n" + "\n".join(bare)).is_empty()


func test_the_check_for_tr_knows_good_from_bad() -> void:
	var good := """
	label.text = "Free bed"
	text = tr("Food gone in %s days") % 3
	text = _t("No food") + _t("Fault")
	popup(at, tr("NO FOOD"))
	button = make("%dx" % 2)
	push_warning("Cannot save %s" % path)
	"""
	var bad := """
	text = "Food gone in %s days" % 3
	text = ("Free bed" if free else "No free bed") + why
	text += "No food"
	text = tr("%s is down") % "Storage"
	text = tr("%s: %s") % [name, "OFF" if off else tr("ON")]
	lines.append("Fault")
	popup(at, "NO FOOD")
	text = "{who} joins us".format(names)
	"""
	assert_array(_texts_in_code(good).filter(_needs_tr)).is_empty()
	assert_array(_texts_in_code(bad).filter(_needs_tr).map(func(entry: Dictionary) -> String: return entry["text"])).contains_exactly([
		"Food gone in %s days", "No free bed", "No food", "Storage", "OFF", "Fault", "NO FOOD", "{who} joins us"])


func test_every_text_in_the_scenes_is_translated() -> void:
	var texts: Array[String] = []
	var pattern := RegEx.create_from_string("(?m)^(?:tooltip_)?text = \"((?:[^\"\\\\]|\\\\.)*)\"")
	for folder in SCENE_DIRS:
		for path in _files(folder, "tscn"):
			for found in pattern.search_all(FileAccess.get_file_as_string(path)):
				texts.append(found.get_string(1).c_unescape())
	assert_int(texts.size()).is_greater(2)
	_assert_translated(texts)


# --- the entries work ---------------------------------------------------------

func test_placeholders_match_in_both_languages() -> void:
	var wrong: Array[String] = []
	for source in _translation.get_message_list():
		var target := String(_translation.get_message(source))
		if target == "":
			continue  # Only there with a context: single words, nothing to fill in.
		# %s and %d are filled in order; {names} may move.
		if _found(PLACEHOLDER, source) != _found(PLACEHOLDER, target) \
				or _sorted(_found("\\{\\w+\\}", source)) != _sorted(_found("\\{\\w+\\}", target)):
			wrong.append("%s  =>  %s" % [source, target])
	assert_array(wrong).override_failure_message("Placeholders differ:\n" + "\n".join(wrong)).is_empty()


func test_the_font_has_every_character() -> void:
	var font: FontFile = load(Language.FONT_PATH)
	var missing := {}
	for source in _translation.get_message_list():
		for letter in String(_translation.get_message(source)) + String(_translation.get_message(source, MACHINE)):
			if letter != "\n" and not font.has_char(letter.unicode_at(0)):
				missing[letter] = source
	assert_dict(missing).override_failure_message(
			"Not in %s (use another word, or see tools/font/subset.py): %s" % [Language.FONT_PATH, missing]).is_empty()


func test_the_extra_font_does_not_move_english_text() -> void:
	var plain: FontFile = ThemeDB.fallback_font.duplicate()
	plain.fallbacks = []
	assert_int(ThemeDB.fallback_font.fallbacks.size()).is_greater(0)
	for size in range(10, 60):
		assert_float(ThemeDB.fallback_font.get_ascent(size)).is_equal(plain.get_ascent(size))
		assert_float(ThemeDB.fallback_font.get_descent(size)).is_equal(plain.get_descent(size))


# --- choosing a language ------------------------------------------------------

func test_automated_runs_are_english_and_never_touch_the_settings_of_the_player() -> void:
	assert_bool(Language.is_automated()).is_true()
	assert_str(Language.settings_path).is_empty()
	assert_str(Language.current()).is_equal("en")
	assert_str(tr("Hungry")).is_equal("Hungry")


func test_first_start_is_chinese_and_the_choice_is_remembered() -> void:
	Language.settings_path = TEST_SETTINGS
	assert_str(Language.saved()).is_equal("zh_TW")
	# Another setting in the same file survives.
	var file := ConfigFile.new()
	file.set_value("sound", "muted", true)
	file.save(TEST_SETTINGS)
	Language.use("zh_TW")
	assert_str(Language.other_name()).is_equal("English")
	# Act
	Language.toggle()
	# Assert
	assert_str(Language.current()).is_equal("en")
	assert_str(Language.saved()).is_equal("en")
	assert_str(Language.other_name()).is_equal("中文")
	file.load(TEST_SETTINGS)
	assert_bool(file.get_value("sound", "muted", false)).is_true()
	Language.toggle()
	assert_str(Language.saved()).is_equal("zh_TW")


func test_a_broken_or_unknown_choice_falls_back_to_the_default() -> void:
	Language.settings_path = TEST_SETTINGS
	var file := ConfigFile.new()
	file.set_value("language", "locale", "xx")
	file.save(TEST_SETTINGS)
	assert_str(Language.saved()).is_equal(Language.DEFAULT)


# --- the running game ---------------------------------------------------------

func test_switching_changes_the_screen_at_once_and_back() -> void:
	var main := await _start_game()
	var colony: FullColony = main.get_node("Colony")
	var panel: FullColonyPanel = colony.get_node(FullColonyPanel.NODE_NAME)
	var ops_panel: FullOpsPanel = main.get_node("StationOps").get_child(0)
	var day: Label = main.get_node("Hud/StatusLabel")
	var tip: Button = panel.build_panel().button_of(&"recycler")
	ops_panel._close_overlay()
	await _frames(2)
	var english := [day.text, tip.tooltip_text, panel.resource_bar().tile_text(&"food", "net"), colony.headline(), colony.room_name(&"lab")]
	# Act: the button, not the script
	ops_panel._language_button.pressed.emit()
	await _frames(2)
	# Assert
	assert_str(day.text).is_equal("第 1/30 天")
	assert_str(tip.tooltip_text).starts_with("回收機：")
	assert_str(panel.resource_bar().tile_text(&"food", "net")).starts_with("每天")
	assert_str(colony.headline()).contains("倉庫")
	assert_str(colony.room_name(&"lab")).is_equal("實驗室")
	# The tag is found by the rules, not by reading the sentence.
	assert_str(panel._strip.shown_text()).starts_with("GOAL ")
	assert_array(panel.build_panel()._goal_types).contains_exactly([&"recycler"])
	assert_str(ops_panel._language_button.text).is_equal("English")
	ops_panel._language_button.pressed.emit()
	await _frames(2)
	assert_array([day.text, tip.tooltip_text, panel.resource_bar().tile_text(&"food", "net"), colony.headline(), colony.room_name(&"lab")]).is_equal(english)


func test_no_english_is_left_on_the_chinese_screen() -> void:
	var main := await _start_game()
	Language.use("zh_TW")
	await _frames(3)
	var pattern := RegEx.create_from_string("[A-Za-z]{3,}")
	var left: Array[String] = []
	for kind: String in ["Label", "Button"]:
		for control: Control in main.find_children("*", kind, true, false):
			# What the control draws, as it translates its own text.
			for found in pattern.search_all(control.atr(control.get("text"))):
				if not found.get_string() in ["Ava", "Ben", "Cleo", "ORBIT", "SHIFT", "Esc", "English"] and control.is_visible_in_tree():
					left.append(control.get("text"))
	assert_array(left).is_empty()


func test_switching_translates_an_open_choice_and_keeps_it_open() -> void:
	var main := await _start_game()
	var ops: FullStationOps = main.get_node("StationOps")
	var ops_panel: FullOpsPanel = ops.get_child(0)
	ops_panel._close_overlay()
	await _frames(2)
	ops.offer.assign([&"tools", &"boots"])
	ops.upgrade_offered.emit(ops.offer)
	# Act
	Language.use("zh_TW")
	await _frames(2)
	# Assert
	assert_bool(get_tree().paused).is_true()
	assert_bool(ops_panel._overlay.is_inside_tree()).is_true()
	var labels: Array = ops_panel._overlay.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	assert_array(labels).contains(["另外送來 4 零件，包裝留下 2 廢棄物。", "等級 1 / 3"])
	ops_panel._overlay.find_children("*", "Button", true, false)[1].pressed.emit()
	assert_int(ops.upgrades[&"boots"]).is_equal(1)
	assert_object(ops_panel._overlay).is_null()


# A bed does not go to work, and a machine that is off is not a button.
func test_a_machine_has_its_own_words_for_working_and_off() -> void:
	assert_str(FullColonyReport.state_text("OFF")).is_equal("OFF")
	Language.use("zh_TW")
	assert_str(FullColonyReport.state_text("WORKING")).is_equal("運作中")
	assert_str(tr("WORKING")).is_equal("工作中")
	assert_str(FullColonyReport.state_text("OFF")).is_equal("已關閉")
	assert_str(tr("OFF")).is_equal("關閉")
	# The other states have one word for everything.
	assert_str(FullColonyReport.state_text("NO POWER")).is_equal(tr("NO POWER")).is_not_equal("NO POWER")


func test_switching_translates_the_result_screen() -> void:
	var main := await _start_game()
	Events.game_ended.emit(false, FullDayCycle.REASON_CONTACT)
	var body: Label = main.get_node("ResultScreen").get_node("%BodyLabel")
	var english := body.text
	Language.use("zh_TW")
	assert_str(body.text).starts_with("敗因：與地球失去通訊太久")
	Language.use("en")
	assert_str(body.text).is_equal(english)


# --- helpers ------------------------------------------------------------------

func _start_game() -> Node:
	var main: Node = auto_free((load("res://src/full_mode/main.tscn") as PackedScene).instantiate())
	main.get_node("CrisisDirector").run_seed = 7
	add_child(main)
	await _frames(2)
	return main


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _assert_translated(texts: Array[String]) -> void:
	var missing: Array[String] = []
	for text in texts:
		if text != "" and String(_translation.get_message(text)) == "" and not missing.has(text):
			missing.append(text)
	assert_array(missing).override_failure_message("%d text(s) without an entry in %s:\n%s" % [
		missing.size(), CATALOGUE, "\n".join(missing.map(func(text: String) -> String: return "msgid \"%s\"" % text.c_escape().replace("\\'", "'")))]).is_empty()


func _files(folder: String, extension: String) -> Array[String]:
	var paths: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() == extension:
			paths.append(folder.path_join(file))
	return paths


func _collect_texts(value: Variant, into: Array[String]) -> void:
	if value is Dictionary:
		for key: String in value:
			_collect_texts(value[key], into)
	elif value is Array:
		for entry: Variant in value:
			_collect_texts(entry, into)
	elif value is String and _is_for_players(value):
		into.append(value)


func _texts_in_all_code() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for folder in CODE_DIRS:
		for path in _files(folder, "gd"):
			if not SKIPPED_FILES.has(path.get_file()):
				for entry in _texts_in_code(FileAccess.get_file_as_string(path).replace("\r\n", "\n")):
					entry["file"] = path.get_file()
					entries.append(entry)
	return entries


# True for a text that is not directly inside tr() although no Label will look it
# up as it is. A text in an appended {dictionary} is data; whoever shows it translates.
func _needs_tr(entry: Dictionary) -> bool:
	if entry["in_tr"]:
		return false
	return RegEx.create_from_string("^[)\\s]*(%|\\+|\\.format\\()").search(entry["after"]) != null \
			or RegEx.create_from_string("[%+]=?\\s*$|% \\[|append\\([^{]*$|popup\\(|_plate_text\\(|draw_string|outlined\\(").search(entry["before"]) != null


# Every string given to tr() and its relatives, and everything else that reads
# like text: a Label translates its own text, so not all of it is inside tr().
# Each as {text, before, after, in_tr}, with the rest of its line around it.
# &"ids", ^"paths", comments and messages for the log do not count.
func _texts_in_code(code: String) -> Array[Dictionary]:
	var texts: Array[Dictionary] = []
	var pattern := RegEx.create_from_string("#[^\\n]*|\"\"\"([\\s\\S]*?)\"\"\"|([&^]?)\"((?:[^\"\\\\\\n]|\\\\.)*)\"")
	for found in pattern.search_all(code):
		if found.get_string(0).begins_with("#") or found.get_string(2) != "":
			continue
		var text := (found.get_string(1) + found.get_string(3)).c_unescape()
		var line := code.substr(code.rfind("\n", found.get_start()) + 1, found.get_start() - code.rfind("\n", found.get_start()) - 1)
		if line.contains("push_error(") or line.contains("push_warning(") or line.contains("assert(") or line.contains("print("):
			continue
		var in_tr := line.ends_with("tr(") or line.ends_with("_t(") or line.ends_with("translate(")
		if _is_for_players(text) or in_tr:
			texts.append({"text": text, "before": line, "after": code.substr(found.get_end(), 40).get_slice("\n", 0), "in_tr": in_tr})
	return texts


# Words that start with a capital, or more than one word; ids are neither.
func _is_for_players(text: String) -> bool:
	if text.contains("://") or text.begins_with("#"):
		return false
	var words := RegEx.create_from_string(PLACEHOLDER + "|\\{\\w+\\}").sub(text, "", true).strip_edges()
	if RegEx.create_from_string("[A-Za-z]{2}").search(words) == null:
		return false
	return words.contains(" ") or RegEx.create_from_string("^[^a-z]*[A-Z]").search(words) != null


func _found(pattern: String, text: String) -> Array:
	return RegEx.create_from_string(pattern).search_all(text).map(func(found: RegExMatch) -> String: return found.get_string())


func _sorted(items: Array) -> Array:
	items.sort()
	return items
