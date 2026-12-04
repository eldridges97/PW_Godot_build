extends SceneTree
# Checks that grid cells near home get distinct island seeds.  -- HOME_SEED
func _init() -> void:
	var home := int(OS.get_cmdline_user_args()[0])
	var a = load("res://scripts/creature_archipelago.gd")
	var seen := {}
	var dup := 0
	for y in range(-20, 21):
		for x in range(-20, 21):
			var s := int(a.derived_island(home, Vector2i(x, y)).seed)
			if seen.has(s): dup += 1; print("DUP ", Vector2i(x, y), " = ", seen[s])
			seen[s] = Vector2i(x, y)
	print("SEEDS ", seen.size(), " duplicates ", dup)
	quit()
