extends SceneTree
func _init() -> void:
	var dir := ProjectSettings.globalize_path("user://world_cache")
	var files := DirAccess.get_files_at(dir)
	var n := 0
	for f in files:
		if not f.begins_with("exact_v2_") or n >= 8: continue
		var parts := f.trim_suffix(".bin").split("_")
		var res: Dictionary = SourceWorldCache.load_result(int(parts[2]), int(parts[3]))
		if res.is_empty(): continue
		n += 1
		var bl: Vector2i = res.bottom_left; var tr: Vector2i = res.top_right
		var land := Rect2i(); var first := true
		for p in res.tiles:
			var t = res.tiles[p]
			if t.is_water: continue
			var c := Vector2i(p / 16)
			if first: land = Rect2i(c, Vector2i.ONE); first = false
			else: land = land.expand(c)
		var b := Rect2i(bl / 16 if abs(bl.x) > 2000 else bl, Vector2i.ZERO)
		print("MARGIN ", f, " bl ", bl, " tr ", tr, " land ", land)
	quit()
