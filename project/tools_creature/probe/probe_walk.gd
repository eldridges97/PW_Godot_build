extends SceneTree
# Walkability check for a generated island (no Surf).
#   probe_walk.gd -- SEED SIZE TYPE [shape] [landmasses]
# Generates the island like the game does (every landmark forced on), then
# floods it on foot (solid, water, lava, ledges and mountain edges block) and
# with CUT + RIDE (cuttable trees and bushes open; mountain edges and
# terrace ledges can be crossed both ways). It
# prints, per mode:
#   - the share of walkable land in the biggest connected area,
#   - how many separate areas of 200+ cells there are (rivers cutting land),
#   - whether each landmark entrance and the mountain top can be reached from
#     the biggest area (island chains: from the biggest area of each landmass
#     counts too, since landmasses are reached by sea).
const STEPS: Array[Vector2i] = [Vector2i(16, 0), Vector2i(-16, 0), Vector2i(0, 16), Vector2i(0, -16)]
const ENTRIES := {"mansion": "pkmnmansion_ext_locked", "regi": "cave1_door1", "mine": "stairs_down2", "fossil_lab": "pkmnmansion_ext_door"}

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_value := int(args[0])
	var size_index := int(args[1])
	var recipe_script = load("res://scripts/island_recipe.gd")
	recipe_script.force_type = args[2]
	# POKEWILDS_PROBE_JOIN="R,D[;offx,offy;span]": a big landmass piece joined on those sides.
	var join_env := OS.get_environment("POKEWILDS_PROBE_JOIN")
	if not join_env.is_empty():
		var parts := join_env.split(";")
		var hint := {"type": args[2], "join": Array(parts[0].split(",")), "edges": {}, "dry": 0.7, "offset": [0.0, 0.0], "span": 2}
		for side in hint.join: hint.edges[side] = 4242
		if parts.size() > 1: hint.offset = [float(parts[1].get_slice(",", 0)), float(parts[1].get_slice(",", 1))]
		if parts.size() > 2: hint.span = int(parts[2])
		recipe_script.landmass_hints[seed_value] = hint
	if args.size() > 3: recipe_script.force_shape = args[3]
	if args.size() > 4: recipe_script.force_landmasses = int(args[4])
	recipe_script.landmark_hints[seed_value] = ["mansion", "regi", "ruins", "oasis"]
	var res: Dictionary = SourceWorldGenerator.generate_exact_source_world(seed_value, size_index)
	if res.has("generation_error"):
		print("WALK %s %d FAILED" % [args[2], seed_value]); quit(); return
	var tiles: Dictionary = res.tiles
	# POKEWILDS_PROBE_SPRING=1: check the spring layout (rivers in flood).
	if OS.get_environment("POKEWILDS_PROBE_SPRING") == "1":
		var floods = load("res://scripts/creature_floods.gd")
		var flood: Dictionary = floods.plan(tiles)
		var kinds := {}
		for cell in flood: kinds[flood[cell]] = int(kinds.get(flood[cell], 0)) + 1
		floods.apply(tiles, flood)
		print("SPRING flood: ", kinds)
	var mountains: Dictionary = res.mountains
	var entries := {}
	for pos in tiles:
		var tile = tiles[pos]
		for kind in ENTRIES:
			if ENTRIES[kind] in [tile.name, tile.name_upper]:
				entries[kind] = pos
	# Mountain top: the mountain cell farthest from any non-mountain cell.
	var summit = null
	var best := -1
	var depth := {}
	var queue: Array = []
	for pos in mountains:
		for step in STEPS:
			if not mountains.has(pos + step):
				depth[pos] = 1; queue.append(pos); break
	var head := 0
	while head < queue.size():
		var pos: Vector2i = queue[head]; head += 1
		if int(depth[pos]) > best and _walkable(tiles.get(pos), true):
			best = int(depth[pos]); summit = pos
		for step in STEPS:
			var next: Vector2i = pos + step
			if mountains.has(next) and not depth.has(next):
				depth[next] = int(depth[pos]) + 1; queue.append(next)
	var line := "WALK %s %s seed=%d" % [args[2], recipe_script.shape(), seed_value]
	for ride in [false, true]:
		var areas := _areas(tiles, ride)
		var label: Dictionary = areas[0]
		var sizes: Array = areas[1]
		var total := 0
		var biggest := 0
		var second := []
		var big_id := -1
		var pieces := 0
		for id in sizes.size():
			total += int(sizes[id])
			if int(sizes[id]) >= 200: pieces += 1
			if int(sizes[id]) > biggest: biggest = int(sizes[id]); big_id = id
		var reach := []
		var targets := entries.duplicate()
		if summit != null: targets["summit"] = summit
		for kind in targets:
			var ok := "no"
			for step in STEPS + [Vector2i.ZERO]:
				var id = label.get(Vector2i(targets[kind]) + step, -1)
				if id == big_id: ok = "yes"; break
				if id >= 0 and int(sizes[id]) >= 2000 and ok == "no": ok = "own-area"
			reach.append("%s=%s" % [kind, ok])
			if ok != "yes" and ride:
				# What walls this target's area in: names of the blocking
				# tiles on its border (most common first).
				var target_id = -1
				for step in STEPS + [Vector2i.ZERO]:
					target_id = label.get(Vector2i(targets[kind]) + step, -1)
					if target_id >= 0: break
				var walls := {}
				if target_id >= 0:
					for pos in label:
						if label[pos] != target_id: continue
						for step in STEPS:
							var t = tiles.get(pos + step)
							if t != null and not label.has(pos + step):
								var key := "%s/%s" % [t.name, t.name_upper]
								walls[key] = int(walls.get(key, 0)) + 1
				var keys := walls.keys()
				keys.sort_custom(func(a, b): return walls[a] > walls[b])
				print("  BLOCKED %s area=%d at %s walls %s" % [kind, sizes[target_id] if target_id >= 0 else 0, str(targets[kind]), str(keys.slice(0, 8).map(func(k): return "%s:%d" % [k, walls[k]]))])
		if ride:
			var ids := range(sizes.size())
			ids.sort_custom(func(a, b): return sizes[a] > sizes[b])
			for id in ids.slice(1, 4):
				if int(sizes[id]) < 200: break
				var walls := {}
				var sample = null
				for pos in label:
					if label[pos] != id: continue
					sample = pos
					for step in STEPS:
						var t = tiles.get(pos + step)
						if t != null and not label.has(pos + step):
							var key := "%s/%s" % [t.name, t.name_upper]
							walls[key] = int(walls.get(key, 0)) + 1
				var keys := walls.keys()
				keys.sort_custom(func(a, b): return walls[a] > walls[b])
				print("  AREA size=%d near %s walls %s" % [sizes[id], str(sample), str(keys.slice(0, 5).map(func(k): return "%s:%d" % [k, walls[k]]))])
		line += " | %s: main %.0f%%, areas200+ %d, %s" % ["cut+ride" if ride else "foot", 100.0 * biggest / maxf(1, total), pieces, " ".join(reach)]
	print(line)
	quit()

static func _walkable(tile, ride: bool) -> bool:
	if tile == null or tile.is_water or tile.is_lava:
		return false
	if tile.is_solid and not (ride and ("ledges3" in tile.name_upper or tile.is_cuttable)):
		return false
	if tile.is_ledge or tile.is_bottom_mtn_layer or "ledges3" in tile.name_upper:
		return ride and (tile.is_bottom_mtn_layer or "ledges3" in tile.name_upper)
	return true

static func _areas(tiles: Dictionary, ride: bool) -> Array:
	var label := {}
	var sizes: Array = []
	for start in tiles:
		if label.has(start) or not _walkable(tiles[start], ride):
			continue
		var id := sizes.size()
		var queue: Array = [start]
		label[start] = id
		var head := 0
		while head < queue.size():
			var pos: Vector2i = queue[head]; head += 1
			for step in STEPS:
				var next: Vector2i = pos + step
				if not label.has(next) and _walkable(tiles.get(next), ride):
					label[next] = id; queue.append(next)
		sizes.append(queue.size())
	return [label, sizes]
