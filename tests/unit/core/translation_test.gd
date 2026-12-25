# Story 013: every text the player can read has a Chinese entry in
# assets/i18n/zh_TW.po, and the entries can be filled in and drawn. The running
# game in both languages is in tests/integration/main/language_test.gd.
#
# When a test here lists strings after you added or changed text: put each of them
# in zh_TW.po as msgid, letter for letter, with the Chinese as msgstr.
extends GdUnitTestSuite

const CATALOGUE := "res://assets/i18n/zh_TW.po"
const DATA_DIR := "res://assets/data"
const CODE_DIRS: Array[String] = ["res://src/ui", "res://src/core"]
const SCENE_DIRS: Array[String] = ["res://src", "res://src/ui"]
# Shows the names of the languages, which are never translated.
const SKIPPED_FILES: Array[String] = ["language.gd"]
const TEST_SETTINGS := "user://translation_test.cfg"
const PLACEHOLDER := "%[+\\-0-9.]*[a-zA-Z%]"

var _translation: Translation


func before() -> void:
	_translation = load(CATALOGUE)


func after_test() -> void:
	Language.settings_path = ""
	Language.use(Language.SOURCE)
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(TEST_SETTINGS)


# --- the catalogue is complete ------------------------------------------------

func test_every_text_in_the_data_files_is_translated() -> void:
	var texts: Array[String] = []
	var names: Array = []
	for path in _files(DATA_DIR, "json") + [StationMap.DATA_PATH] as Array[String]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		_collect_texts(data, texts)
		if path == StationMap.DATA_PATH:
			names = data["colonists"]
	# People keep their names.
	texts.assign(texts.filter(func(text: String) -> bool: return not names.has(text)))
	assert_int(texts.size()).is_greater(30)
	_assert_translated(texts)


func test_people_keep_their_names() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(StationMap.DATA_PATH))
	Language.use("zh_TW")
	for person: String in data["colonists"]:
		assert_str(tr(person)).is_equal(person)


# The priority panel makes these names out of the kinds of work.
func test_every_kind_of_work_is_translated() -> void:
	var texts: Array[String] = []
	for kind in JobKind.ALL:
		texts.append(String(kind).capitalize())
	_assert_translated(texts)


func test_every_text_in_the_code_is_translated() -> void:
	var texts: Array[String] = []
	for entry in _texts_in_all_code():
		texts.append(entry["text"])
	assert_int(texts.size()).is_greater(60)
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
	draw_string(font, at, "NO FOOD")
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
	assert_int(texts.size()).is_greater(10)
	_assert_translated(texts)
	# Git on Windows may check a scene out with CRLF line ends. A text over two
	# lines then holds a \r and no longer matches its entry: use two labels.
	assert_array(texts.filter(func(text: String) -> bool: return text.contains("\n"))).is_empty()


# --- the entries work ---------------------------------------------------------

func test_placeholders_match_in_both_languages() -> void:
	var wrong: Array[String] = []
	for source in _translation.get_message_list():
		var target := String(_translation.get_message(source))
		# %s and %d are filled in order; {names} may move.
		if _found(PLACEHOLDER, source) != _found(PLACEHOLDER, target) \
				or _sorted(_found("\\{\\w+\\}", source)) != _sorted(_found("\\{\\w+\\}", target)):
			wrong.append("%s  =>  %s" % [source, target])
	assert_array(wrong).override_failure_message("Placeholders differ:\n" + "\n".join(wrong)).is_empty()


func test_the_font_has_every_character() -> void:
	var font: FontFile = load(Language.FONT_PATH)
	var missing := {}
	for source in _translation.get_message_list():
		for letter in String(_translation.get_message(source)) + "".join(Language.NAMES.values()):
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
	assert_str(tr("Paused")).is_equal("Paused")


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


# --- helpers ------------------------------------------------------------------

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
				for entry in _texts_in_code(_without_validators(FileAccess.get_file_as_string(path).replace("\r\n", "\n"))):
					entry["file"] = path.get_file()
					entries.append(entry)
	return entries


# validate() of a data file and its helpers return messages for the log, not for the player.
func _without_validators(code: String) -> String:
	return RegEx.create_from_string("(?m)^static func _?validate\\w*\\(.*\\n(?:[\\t#].*\\n|\\n)*").sub(code, "", true)


# True for a text that is not directly inside tr() although no Label will look it
# up as it is. A text in an appended {dictionary} is data; whoever shows it translates.
func _needs_tr(entry: Dictionary) -> bool:
	if entry["in_tr"]:
		return false
	return RegEx.create_from_string("^[)\\s]*(%|\\+|\\.format\\()").search(entry["after"]) != null \
			or RegEx.create_from_string("[%+]=?\\s*$|% \\[|append\\([^{]*$|draw_string|_draw_text\\(").search(entry["before"]) != null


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
