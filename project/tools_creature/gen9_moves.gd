extends SceneTree

# Creature Game: updates the battle engine's moves (data/pokemon_db.json
# "moves") to Gen 9 values from a local PokeAPI CSV dump, and their
# physical/special/status category (data/source_move_categories.json).
#
#   Godot --headless --path project --script res://tools_creature/gen9_moves.gd -- C:/pokeapi_csv [--write]
#
# Gen 9 values replace type, pp, power, accuracy (and the secondary effect
# chance where both have one). Blank Gen 9 power/accuracy (status, never-miss,
# fixed-damage moves) keep the engine's value. Effect codes are never changed.
# Without --write it only prints the changes.

const DB := "res://data/pokemon_db.json"
const CATEGORIES := "res://data/source_move_categories.json"
const ALIASES := {"faintattack": "feintattack", "hijumpkick": "highjumpkick"}
const CLASSES := {"1": "STATUS", "2": "PHYSICAL", "3": "SPECIAL"}
const FIELD_ORDER := ["name", "effect", "power", "type", "accuracy", "pp", "effect_chance", "category"]

func _csv(path: String) -> Array:
	var rows: Array = []
	var file := FileAccess.open(path, FileAccess.READ)
	var header := file.get_csv_line()
	while not file.eof_reached():
		var line := file.get_csv_line()
		if line.size() < header.size(): continue
		var row := {}
		for i in header.size(): row[header[i]] = line[i]
		rows.append(row)
	return rows

static func _norm(text: String) -> String:
	return text.to_lower().replace("_", "").replace(" ", "").replace("-", "")

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var csv_dir := args[0] if args.size() > 0 else "C:/pokeapi_csv"
	var write := "--write" in args
	var types := {}
	for row in _csv(csv_dir.path_join("types.csv")): types[row.id] = String(row.identifier).to_upper()
	var api := {}
	for row in _csv(csv_dir.path_join("moves.csv")): api[_norm(row.identifier)] = row

	var text := FileAccess.get_file_as_string(DB)
	var marker := "\"moves\": "
	var at := text.find(marker)
	assert(at > 0 and text.ends_with("}}"))
	var moves: Dictionary = JSON.parse_string(text.substr(at + marker.length(), text.length() - at - marker.length() - 1))
	var categories: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CATEGORIES))

	var changed := 0
	var unmatched: Array = []
	for key in moves:
		var move: Dictionary = moves[key]
		var id := _norm(String(key))
		id = String(ALIASES.get(id, id))
		if not api.has(id):
			unmatched.append(key)
			continue
		var row: Dictionary = api[id]
		var before := move.duplicate()
		move.type = types.get(row.type_id, move.type)
		if not String(row.pp).is_empty(): move.pp = int(row.pp)
		if not String(row.power).is_empty(): move.power = int(row.power)
		if not String(row.accuracy).is_empty(): move.accuracy = int(row.accuracy)
		if not String(row.effect_chance).is_empty() and int(move.get("effect_chance", 0)) > 0:
			move.effect_chance = int(row.effect_chance)
		move.category = CLASSES.get(String(row.damage_class_id), "STATUS")
		categories[String(key)] = move.category
		var diffs: Array = []
		for field in ["type", "power", "accuracy", "pp", "effect_chance"]:
			if str(before.get(field)) != str(move.get(field)) and not (before.get(field) is float and move.get(field) is int and int(before.get(field)) == move.get(field)):
				diffs.append("%s %s>%s" % [field, str(before.get(field)).trim_suffix(".0"), str(move.get(field))])
		if not diffs.is_empty():
			changed += 1
			print("MOVE %-16s %s" % [key, ", ".join(diffs)])
	print("MOVES total %d, changed %d, unmatched %s" % [moves.size(), changed, unmatched])

	if write:
		var parts: Array = []
		for key in moves:
			var move: Dictionary = moves[key]
			var fields: Array = []
			for field in FIELD_ORDER:
				if not move.has(field): continue
				var value = move[field]
				var encoded := JSON.stringify(value) if value is String else str(int(value))
				fields.append("\"%s\": %s" % [field, encoded])
			parts.append("%s: {%s}" % [JSON.stringify(String(key)), ", ".join(fields)])
		var out := text.substr(0, at) + marker + "{" + ", ".join(parts) + "}}"
		var file := FileAccess.open(DB, FileAccess.WRITE)
		file.store_string(out)
		file.close()
		var keys: Array = categories.keys()
		keys.sort()
		var lines: Array = []
		for key in keys: lines.append("  %s: %s" % [JSON.stringify(String(key)), JSON.stringify(String(categories[key]))])
		file = FileAccess.open(CATEGORIES, FileAccess.WRITE)
		file.store_string("{\r\n" + ",\r\n".join(lines) + "\r\n}")
		file.close()
		print("MOVES written")
	quit()
