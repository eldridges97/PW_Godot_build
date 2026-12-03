extends SceneTree
## Landmark rotation hints override the recipe's random landmark rolls.
func _init() -> void:
	var r = load("res://scripts/island_recipe.gd")
	var tested := 0
	for s in range(1000, 1200):
		var plain: Dictionary = r.for_seed(s)
		if bool(plain.mansion) and bool(plain.regi): continue
		r.landmark_hints[s] = ["mansion", "regi", "ruins", "oasis"]
		var hinted: Dictionary = r.for_seed(s)
		r.landmark_hints.erase(s)
		print("HINT seed %d %s: mansion %s->%s regi %s->%s ruins %s->%s (desert %s)" % [s, plain.type, plain.mansion, hinted.mansion, plain.regi, hinted.regi, plain.ruins, hinted.ruins, hinted.desert])
		tested += 1
		if tested >= 5: break
	quit()
