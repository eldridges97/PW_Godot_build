extends SceneTree
## Recipe stats over many seeds, and the first flat / snowless seed per type.
func _init() -> void:
	var r = load("res://scripts/island_recipe.gd")
	var count := {}
	var flat := {}
	var stats := {"mountains": 0, "snow": 0, "volcano": 0, "legend": 0}
	var n := 2000
	for s in range(1, n + 1):
		var rec: Dictionary = r.for_seed(s)
		count[rec.type] = int(count.get(rec.type, 0)) + 1
		if rec.mountains: stats.mountains += 1
		if rec.snow != "none" and rec.snow != "ash": stats.snow += 1
		if rec.volcano: stats.volcano += 1
		for k in rec.islets:
			if not k in ["sandbar", "rock", "volcano", "iceberg"]:
				stats.legend += 1
				break
		if not rec.mountains and not flat.has(rec.type): flat[rec.type] = s
	print("RECIPES types ", count)
	print("RECIPES percent of islands: mountains %d%%, snow %d%%, volcano %d%%, any legend islet %d%%" % [stats.mountains * 100 / n, stats.snow * 100 / n, stats.volcano * 100 / n, stats.legend * 100 / n])
	print("RECIPES first flat seed per type ", flat)
	quit()
