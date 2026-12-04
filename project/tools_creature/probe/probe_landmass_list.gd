extends SceneTree
# Lists the landmass groups near the home island.  -- HOME_SEED
func _init() -> void:
	var home := int(OS.get_cmdline_user_args()[0])
	var a = load("res://scripts/creature_archipelago.gd")
	var seen := {}
	for y in range(-4, 5):
		var row := ""
		for x in range(-4, 5):
			var g: Dictionary = a.landmass_group(home, Vector2i(x, y))
			row += "." if g.is_empty() else String(g.type).substr(0, 1)
			if not g.is_empty() and not seen.has(str(g.members)):
				seen[str(g.members)] = true
				print("GROUP ", g.members, " ", g.type, " size ", g.size)
		print(row)
	quit()
