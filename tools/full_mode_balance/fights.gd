## Plays only the meteor fights, without the colony around them, to tune
## assets/data/full_mode/defence.json and the wave list in seconds instead of minutes.
## Not part of the game.
##
##     godot --headless --path . -s res://tools/full_mode_balance/fights.gd -- [runs] [spare power] [parts] [option ...]
##
## Prints one line per wave and player: share of the big rocks stopped, breaches,
## hull lost, parts gained and spent, share of the shots that hit, best combo,
## seconds. Options: set=gun.energy:10 changes a number of defence.json,
## wave=22.peak:4 one of the wave of that day, aims=average,auto plays only these,
## bolts=2 and recharge=1.4 are the two upgrades.
extends SceneTree

const DEFENCE_BOT := preload("res://tools/full_mode_balance/defence_bot.gd")
const AIMS: Array[StringName] = [&"sharp", &"average", &"auto", &"none"]
const COLUMNS: Array[String] = ["big_stopped", "breached", "hull_lost", "parts_gained", "parts_spent", "shots_hit", "best_combo", "seconds"]


func _initialize() -> void:
	var numbers: Array[float] = [100.0, 3.0, 10.0]
	var place := 0
	var config := FullMeteorDefence.load_config()
	var upgrades := {}
	var aims := AIMS
	var changes: Array[PackedStringArray] = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("set="):
			var change := arg.trim_prefix("set=").split(":")
			var keys := change[0].split(".")
			var data: Variant = config
			for key in keys.slice(0, -1):
				data = data[key]
			assert(data.has(keys[-1]), "%s: no such number" % arg)
			data[keys[-1]] = float(change[1])
		elif arg.begins_with("aims="):
			aims = []
			for aim in arg.trim_prefix("aims=").split(","):
				aims.append(StringName(aim))
		elif arg.begins_with("wave="):
			changes.append(arg.trim_prefix("wave=").replace(":", ".").split(".", true, 2))
		elif arg.contains("="):
			upgrades[arg.get_slice("=", 0)] = float(arg.get_slice("=", 1))
		else:
			numbers[place] = float(arg)
			place += 1
	var colony: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/full_mode/colony.json"))
	for wave: Dictionary in colony["waves"]["list"]:
		for change in changes:
			if int(change[0]) == int(wave["day"]):
				(wave["rocks"] if wave["rocks"].has(change[1]) else wave)[change[1]] = float(change[2])
	print("%-4s %-8s %s" % ["day", "aim", " ".join(COLUMNS)])
	for aim in aims:
		var all := {}
		for wave: Dictionary in colony["waves"]["list"]:
			if wave.has("rocks"):
				var sums := _play(wave, aim, config, upgrades, int(numbers[0]), numbers[1], int(numbers[2]))
				_print_line(str(int(wave["day"])), aim, sums)
				for key: String in sums:
					all[key] = all.get(key, 0.0) + sums[key]
		_print_line("all", aim, all)
	quit()


func _play(wave: Dictionary, aim: StringName, config: Dictionary, upgrades: Dictionary, runs: int, spare: float, parts: int) -> Dictionary:
	var sums := {"runs": 0.0}
	wave["rooms"] = [&"left", &"middle", &"right"]
	for i in runs:
		var defence := FullMeteorDefence.new()
		defence.configure(config, wave, i, spare, parts, upgrades)
		DEFENCE_BOT.new(i).play(defence, aim)
		var result := defence.result()
		result["seconds"] = defence.elapsed
		result["breached"] = result["breaches"].size()
		sums["runs"] += 1.0
		for key: String in COLUMNS + (["big_total", "shots"] as Array[String]):
			sums[key] = sums.get(key, 0.0) + result[key]
	return sums


func _print_line(day: String, aim: StringName, sums: Dictionary) -> void:
	var line := "%-4s %-8s" % [day, aim]
	for column in COLUMNS:
		var whole: String = {"big_stopped": "big_total", "shots_hit": "shots"}.get(column, "runs")
		line += " %*.2f" % [column.length(), sums[column] / maxf(sums[whole], 1.0)]
	print(line)
