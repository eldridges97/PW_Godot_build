extends SceneTree
## Generates islands and prints the Regi door to mansion door distance.  -- SEED...
func _initialize() -> void:
	for raw in OS.get_cmdline_user_args():
		var result: Dictionary = SourceWorldGenerator.generate_exact_source_world(int(raw), 1)
		var door := Vector2i.ZERO
		var mansion := Vector2i.ZERO
		for t in (result.get("tiles", {}) as Dictionary).values():
			if t == null: continue
			if t.name == "cave1_door1": door = t.position
			if "pkmnmansion_ext_locked" in t.name_upper or (t.name_upper == "pkmnmansion_ext_door" and t.route_belongs_to != null and t.route_belongs_to.name != "oasis1"): mansion = t.position
		print("GAP seed %s regi %s mansion %s cells %.0f error %s" % [raw, door / 16, mansion / 16, Vector2(door - mansion).length() / 16.0, result.get("generation_error", "")])
	quit()
