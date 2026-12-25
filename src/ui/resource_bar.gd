## The four stock tiles at the top of the screen in Colony mode (story 014): power,
## food, parts and waste. Each shows how much there is, how it changes per day, and
## in words what is wrong.
##
## Display only; reads [Colony] every frame.
class_name ResourceBar
extends Control

const TILE_SIZE := Vector2(257, 84)
const GAP := 8.0
const POWER := &"power"
const NAMES := {&"power": "Power", &"food": "Food", &"parts": "Parts", &"waste": "Waste"}
const TITLE_FONT_SIZE := 20
const VALUE_FONT_SIZE := 30
const NOTE_FONT_SIZE := 18

## The Colony node to read.
var colony: Colony

# Stock -> its labels: value, net and note.
var _tiles: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for stock: StringName in NAMES:
		var tile := UiKit.panel(self, Rect2(Vector2(_tiles.size() * (TILE_SIZE.x + GAP), 0), TILE_SIZE))
		UiIcon.add_to(tile, Rect2(12, 9, 24, 24), stock)
		UiKit.label(tile, Rect2(44, 6, 90, 30), TITLE_FONT_SIZE, UiKit.DIM_COLOR).text = NAMES[stock]
		_tiles[stock] = {
			"value": UiKit.label(tile, Rect2(12, 38, 112, 40), VALUE_FONT_SIZE),
			"net": UiKit.label(tile, Rect2(116, 6, 130, 30), TITLE_FONT_SIZE, UiKit.DIM_COLOR, HORIZONTAL_ALIGNMENT_RIGHT),
			"note": UiKit.label(tile, Rect2(108, 42, 138, 32), NOTE_FONT_SIZE, UiKit.WARN_COLOR, HORIZONTAL_ALIGNMENT_RIGHT),
		}


func _process(_delta: float) -> void:
	if colony.stocks.is_empty():  # Until day 1 starts.
		return
	_refresh_power()
	for stock in Colony.STOCKS:
		var tile: Dictionary = _tiles[stock]
		tile["value"].text = "%d / %d" % [floori(colony.stocks[stock]), colony.config["caps"][String(stock)]]
		tile["net"].text = tr("%s / day") % UiKit.signed(colony.net_per_day(stock))
		tile["note"].text = _warning(stock)


## Text of one tile field ("value", "net" or "note"), for tests.
func tile_text(stock: StringName, field: String) -> String:
	return _tiles[stock][field].text


func _refresh_power() -> void:
	var tile: Dictionary = _tiles[POWER]
	var spare := roundi(colony.power_supply - colony.power_demand)
	tile["value"].text = "%d / %d" % [roundi(colony.power_demand), roundi(colony.power_supply)]
	tile["net"].text = tr("%d spare") % spare if spare >= 0 else tr("%d short") % -spare
	if colony.is_core_down():
		tile["note"].text = tr("Engine damaged")
	elif spare < 0:
		tile["note"].text = tr("Machines off")
	else:
		tile["note"].text = ""


func _warning(stock: StringName) -> String:
	match stock:
		&"food":
			for i in colony.colonists.colonists.size():
				if colony.is_hungry(i):
					return tr("Crew is hungry")
		&"parts":
			if not _can_afford_any():
				return tr("Can't build")
		&"waste":
			if colony.is_filthy():
				return tr("Extra faults")
	return ""


func _can_afford_any() -> bool:
	return colony.config["machines"].values().any(
			func(def: Dictionary) -> bool: return def["cost"] <= colony.stocks[&"parts"])
