## The five stock tiles at the top of the screen (issue #52): power, food, parts,
## waste and contact.
##
## Display only. Every tile answers three questions in the same places: how much
## there is, how it changes per day, and what that means in words. The ticks on
## the bars are the values where a rule changes (filth, supply drops, forecast).
class_name FullResourceBar
extends Control

const TILE_SIZE := Vector2(240, 108)
const GAP := 8.0
const POWER := &"power"
## Stocks in screen order; the key is the name used by [member FullColony.stocks].
const NAMES := {
	&"power": "Power",
	&"food": "Food",
	&"parts": "Parts",
	&"waste": "Waste",
	&"signal": "Contact",
}
const TOOLTIPS := {
	&"power": "Machines used / produced.\nToo little: the machines whose job is lowest in the priority list switch off.",
	&"food": "Everyone eats once a day.\nA missed meal: slower work and a bad mood.",
	&"parts": "Build machines, seal breaches, patch the hull\nand pay for the blasts of the meteor gun.",
	&"waste": "Recyclers and burners use it up.\nToo much makes the station filthy: extra faults and a bad mood.",
	&"signal": "Contact with Earth. High: supply drops and forecasts.\nAt zero for too long the station is given up.",
}
## A changed tile lights its frame and fades back over this many seconds.
const PULSE_SECONDS := 0.6

## The Colony node to read.
var colony: FullColony

var _tiles: Dictionary = {}
# Parts the cheapest machine costs; below that nothing can be built.
var _cheapest: float = INF


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for kind: StringName in NAMES:
		_tiles[kind] = _build_tile(kind, _tiles.size())
	_tiles[&"waste"]["meter"].ticks.assign([_share(&"waste", "waste", "filthy_above"), _share(&"waste", "waste", "foul_above")])
	_tiles[&"signal"]["meter"].ticks.assign([_share(&"signal", "signal", "forecast_min"), _share(&"signal", "signal", "supply_min")])
	for type: String in colony.config["palette"]:
		_cheapest = minf(_cheapest, colony.definition(StringName(type))["cost"])
	colony.stock_changed.connect(_on_stock_changed)


func _process(delta: float) -> void:
	if colony.stocks.is_empty():  # Until day 1 starts.
		return
	_refresh_power()
	_refresh_food()
	_refresh_parts()
	_refresh_waste()
	_refresh_contact()
	for kind: StringName in _tiles:
		var tile: Dictionary = _tiles[kind]
		tile["pulse"] = maxf(0.0, tile["pulse"] - delta / PULSE_SECONDS)
		tile["style"].border_color = tile["frame"].lerp(FullUiKit.TEXT_COLOR, tile["pulse"])


## Text of one tile field ("value", "net" or "note"), for tests.
func tile_text(kind: StringName, field: String) -> String:
	return _tiles[kind][field].text


func _build_tile(kind: StringName, index: int) -> Dictionary:
	var frame := Panel.new()
	var style := FullUiKit.style(FullUiKit.PANEL_COLOR, FullUiKit.LINE_COLOR, 2, 8, 0.0)
	frame.add_theme_stylebox_override("panel", style)
	frame.tooltip_text = TOOLTIPS[kind]
	add_child(frame)
	frame.position = Vector2(index * (TILE_SIZE.x + GAP), 0)
	frame.size = TILE_SIZE
	FullUiIcon.add_to(frame, Rect2(12, 9, 22, 22), kind)
	var title := FullUiKit.label_at(frame, Rect2(42, 7, 90, 26), 18, FullUiKit.DIM_COLOR)
	title.text = NAMES[kind]
	return {
		"style": style,
		"frame": FullUiKit.LINE_COLOR,
		"pulse": 0.0,
		"value": FullUiKit.label_at(frame, Rect2(12, 30, 128, 42), 34),
		"net": FullUiKit.label_at(frame, Rect2(110, 7, 118, 26), 17, FullUiKit.DIM_COLOR, HORIZONTAL_ALIGNMENT_RIGHT),
		"cap": FullUiKit.label_at(frame, Rect2(128, 40, 100, 28), 17, FullUiKit.DIM_COLOR, HORIZONTAL_ALIGNMENT_RIGHT),
		"meter": FullUiMeter.add_to(frame, Rect2(12, 73, 216, 7), FullUiIcon.COLORS[kind]),
		"note": FullUiKit.label_at(frame, Rect2(12, 82, 220, 22), 16),
	}


func _refresh_power() -> void:
	var supply := colony.power_supply
	var demand := colony.power_demand
	var tile: Dictionary = _tiles[POWER]
	var off := 0
	for machine in colony.machines:
		if machine.reason == "NO POWER":
			off += 1
	var spare := roundi(supply - demand)
	FullUiKit.write(tile["value"], "%d / %d" % [roundi(demand), roundi(supply)])
	FullUiKit.write(tile["net"], tr("%d spare") % spare if spare >= 0 else tr("%d short") % -spare, FullUiKit.DIM_COLOR)
	FullUiKit.write(tile["cap"], "used / max", FullUiKit.DIM_COLOR)
	tile["meter"].ratio = demand / supply if supply > 0.0 else 1.0
	if off > 0:
		_note(tile, (tr("%d machine OFF") if off == 1 else tr("%d machines OFF")) % off, FullUiKit.DANGER_COLOR)
	elif colony.storm_left > 0.0:
		_note(tile, tr("Storm: no solar, %d s") % ceili(colony.storm_left), FullUiKit.WARN_COLOR)
	elif colony.is_room_down(StringName(colony.config["core"]["room"])):
		_note(tile, tr("Engine down: core at %d") % colony.config["core"]["power_when_down"], FullUiKit.WARN_COLOR)
	elif spare <= 1:
		_note(tile, "Almost full", FullUiKit.WARN_COLOR)
	else:
		_note(tile, "No machine lacks power", FullUiKit.GOOD_COLOR)


func _refresh_food() -> void:
	var tile := _refresh_stock(&"food")
	var left := colony.days_left(&"food")
	if colony.stocks[&"food"] < 1.0:
		_note(tile, "EMPTY: meals missed", FullUiKit.DANGER_COLOR)
	elif left < 99.0:
		_note(tile, tr("%.1f days left") % left, FullUiKit.WARN_COLOR if left < 2.0 else FullUiKit.DIM_COLOR)
	else:
		_note(tile, "Enough for everyone", FullUiKit.GOOD_COLOR)


func _refresh_parts() -> void:
	var tile := _refresh_stock(&"parts")
	var parts: float = colony.stocks[&"parts"]
	if parts < 1.0:
		_note(tile, "EMPTY: slow repairs", FullUiKit.DANGER_COLOR)
	elif parts < _cheapest:
		_note(tile, "Too few to build", FullUiKit.DIM_COLOR)
	elif parts < colony.keep_parts:
		_note(tile, tr("Saving for machines (%d)") % colony.keep_parts, FullUiKit.DIM_COLOR)
	else:
		_note(tile, "Ready to build", FullUiKit.GOOD_COLOR)


func _refresh_waste() -> void:
	var tile := _refresh_stock(&"waste")
	var waste: float = colony.stocks[&"waste"]
	var limits: Dictionary = colony.config["waste"]
	if waste > limits["foul_above"]:
		_note(tile, "FOUL: many extra faults", FullUiKit.DANGER_COLOR)
	elif waste > limits["filthy_above"]:
		_note(tile, "FILTHY: extra faults", FullUiKit.WARN_COLOR)
	elif waste < 1.0:
		_note(tile, "None to recycle or burn", FullUiKit.WARN_COLOR)
	else:
		_note(tile, tr("Clean (filthy above %d)") % limits["filthy_above"], FullUiKit.GOOD_COLOR)


func _refresh_contact() -> void:
	var tile := _refresh_stock(&"signal")
	var contact: float = colony.stocks[&"signal"]
	var limits: Dictionary = colony.config["signal"]
	if colony.contact_lost_for > 0.0:
		_note(tile, tr("LOST: run ends in %d s") % ceili(limits["lost_seconds"] - colony.contact_lost_for), FullUiKit.DANGER_COLOR)
	elif contact < limits["forecast_min"]:
		_note(tile, "No forecast, no supplies", FullUiKit.DANGER_COLOR)
	elif contact < limits["supply_min"]:
		_note(tile, "Too weak for supplies", FullUiKit.WARN_COLOR)
	else:
		_note(tile, "Supply drops arrive", FullUiKit.GOOD_COLOR)


# Value, change per day and bar: the same for every stored stock.
func _refresh_stock(kind: StringName) -> Dictionary:
	var tile: Dictionary = _tiles[kind]
	var amount: float = colony.stocks[kind]
	var cap: float = colony.config["caps"][String(kind)]
	FullUiKit.write(tile["value"], str(floori(amount + 0.001)))
	FullUiKit.write(tile["net"], tr("%s / day") % FullUiKit.signed(colony.net_per_day(kind)), FullUiKit.DIM_COLOR)
	FullUiKit.write(tile["cap"], tr("max %d") % cap, FullUiKit.DIM_COLOR)
	tile["meter"].ratio = amount / cap
	return tile


# The frame takes the colour of a warning; the words say the same thing.
func _note(tile: Dictionary, text: String, color: Color) -> void:
	FullUiKit.write(tile["note"], text, color)
	tile["frame"] = color if color in [FullUiKit.WARN_COLOR, FullUiKit.DANGER_COLOR] else FullUiKit.LINE_COLOR


func _share(kind: StringName, section: String, key: String) -> float:
	return float(colony.config[section][key]) / float(colony.config["caps"][String(kind)])


# Contact fades a little every frame; only real steps light the tile.
func _on_stock_changed(stock: StringName, amount: float, _cause: String) -> void:
	if absf(amount) >= 0.9 and _tiles.has(stock):
		_tiles[stock]["pulse"] = 1.0
