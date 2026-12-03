extends SceneTree
## Tile name/upper counts per biome and route for one generated island.  -- SEED SIZE
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var res: Dictionary = SourceWorldGenerator.generate_exact_source_world(int(args[0]), int(args[1]))
	var by := {}
	for p in res.tiles:
		var t = res.tiles[p]
		var b: String = t.biome + "/" + (t.route_belongs_to.name if t.route_belongs_to != null else "-")
		if not by.has(b): by[b] = {}
		var k: String = t.name + "|" + t.name_upper
		by[b][k] = int(by[b].get(k, 0)) + 1
	for b in by:
		var items: Array = by[b].keys()
		items.sort_custom(func(x, y): return by[b][x] > by[b][y])
		var parts := []
		for k in items.slice(0, 40): parts.append("%s=%d" % [k, by[b][k]])
		print("NAMES ", b, ": ", ", ".join(parts))
	quit()
