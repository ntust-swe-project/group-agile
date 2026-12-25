## Which language the player reads (story 013), autoload `Language`: Traditional
## Chinese or English.
##
## English is the source text in the code, the scenes and the data files; the
## Chinese is in `assets/i18n/zh_TW.po`. Text is translated where it is shown: a
## Label or Button looks up its own text, anything filled in, joined or drawn goes
## through tr() first. After a switch Godot sends NOTIFICATION_TRANSLATION_CHANGED
## to every node; a panel that keeps finished text writes it again there.
##
## A person playing gets the saved choice, or Chinese the first time. Every
## automated run gets English, whatever the locale of the computer, and leaves
## the player's settings file alone: see [method is_automated]. A test that wants
## Chinese calls [method use] and goes back to [constant SOURCE] afterwards.
extends Node

const SOURCE := "en"
## The languages, in the order the button goes through them, each by its own name.
const NAMES := {"en": "English", "zh_TW": "中文"}
const DEFAULT := "zh_TW"
const SETTINGS_PATH := "user://settings.cfg"
const FONT_PATH := "res://assets/fonts/noto_sans_tc_subset.woff2"

## File the choice is kept in; "" (automated runs) reads and writes nothing. A
## test may point this at a file of its own.
var settings_path: String = ""


func _ready() -> void:
	_add_font()
	if is_automated():
		use(SOURCE)
		return
	settings_path = SETTINGS_PATH
	use(saved())


## True without a window, for a script started with -s and for gdUnit4 started
## from the editor: nobody sits there to read, and tests compare English text.
func is_automated() -> bool:
	return DisplayServer.get_name() == "headless" or Array(OS.get_cmdline_args()).any(
			func(arg: String) -> bool: return arg in ["-s", "--script"] or arg.contains("gdUnit4"))


## Shows everything in [param locale], a key of [constant NAMES].
func use(locale: String) -> void:
	TranslationServer.set_locale(locale)


## The language on screen now, a key of [constant NAMES].
func current() -> String:
	var locale := TranslationServer.get_locale()
	return locale if NAMES.has(locale) else SOURCE


## Name of the language that [method toggle] goes to, for the button.
func other_name() -> String:
	return NAMES[_other()]


## Goes to the other language and remembers it.
func toggle() -> void:
	use(_other())
	if settings_path == "":
		return
	var file := ConfigFile.new()
	file.load(settings_path)  # Keeps other settings; a missing file is fine.
	file.set_value("language", "locale", current())
	var error := file.save(settings_path)
	if error != OK:
		push_warning("Language: cannot save %s (%s)" % [settings_path, error_string(error)])


## The saved choice, or [constant DEFAULT] when there is none or it is unknown.
func saved() -> String:
	var file := ConfigFile.new()
	if settings_path == "" or file.load(settings_path) != OK:
		return DEFAULT
	var locale := str(file.get_value("language", "locale", DEFAULT))
	return locale if NAMES.has(locale) else DEFAULT


func _other() -> String:
	var locales := NAMES.keys()
	return locales[(locales.find(current()) + 1) % locales.size()]


# The built-in font has no Chinese. As a fallback the extra font only draws what
# is missing, and its lines are no taller (tools/font/subset.py), so English text
# keeps its size and place.
func _add_font() -> void:
	var font: Font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else null
	if font == null:
		push_error("Language: %s is missing; run the import once" % FONT_PATH)
		return
	var fallbacks := ThemeDB.fallback_font.fallbacks
	if not fallbacks.has(font):
		fallbacks.append(font)
		ThemeDB.fallback_font.fallbacks = fallbacks
