extends SceneTree
# (also used as a colour helper by probe_genmap.gd)
# Island maps from the world cache: 2 px per cell, coloured by surface.
const OUT := "C:/Users/Spencer/AppData/Local/Temp/claude/79b0503c76eed0ee/d3ca54ab-c547-4a3a-82b4-a284d0781ddb/scratchpad/maps"
func _color(t) -> Color:
	var n: String = t.name; var u: String = t.name_upper
	if "ledges3red" in u: return Color(0.55, 0.15, 0.1)
	if "ledges3olive" in u: return Color(0.4, 0.4, 0.15)
	if "sea_rock" in u: return Color(0.6, 0.6, 0.65)
	if "coral" in u or "seaweed" in u: return Color(0.9, 0.45, 0.6)
	if n.begins_with("wade") or n.begins_with("pool"): return Color(0.7, 0.92, 0.82)
	if u.begins_with("shoalbar"): return Color(0.95, 0.55, 0.2)
	if u.begins_with("shoal"): return Color(0.35, 0.78, 0.80) if u.begins_with("shoal1") else (Color(0.25, 0.68, 0.78) if u.begins_with("shoal2") else Color(0.2, 0.55, 0.78))
	if "pkmnmansion" in n + u: return Color(1, 0, 1)
	if "fairy" in n + u: return Color(0.9, 0.5, 0.8)
	if "city_" in n + u: return Color(0.25, 0.25, 0.28)
	if "swamp" in n + u: return Color(0.45, 0.35, 0.15) if "tree" not in u else Color(0.2, 0.3, 0.1)
	if "haunted" in n + u: return Color(0.35, 0.4, 0.6) if "tree" not in u else Color(0.15, 0.15, 0.35)
	if t.is_water: return Color(0.2, 0.35, 0.8) if "water2" in n else Color(0.3, 0.55, 0.95)
	if "lava" in n: return Color(1, 0.3, 0)
	if "volcano" in n or "volcanic" in n or "ash" in n: return Color(0.35, 0.15, 0.12)
	if "snow" in n or "tundra" in n or "ice" in n: return Color(0.95, 0.97, 1)
	if "sand" in n or "beach" in n: return Color(0.95, 0.85, 0.55)
	if "desert" in n: return Color(0.85, 0.65, 0.3)
	if "mountain" in n or "rock" in n: return Color(0.5, 0.45, 0.4)
	if "graveyard" in n or "grave" in u: return Color(0.4, 0.3, 0.45)
	if "savanna" in n: return Color(0.75, 0.75, 0.3)
	if "tree" in u or "tree" in n: return Color(0.1, 0.4, 0.15)
	if "green" in n or "grass" in n or "flower" in n: return Color(0.4, 0.75, 0.35)
	return Color(0.6, 0.6, 0.6)
func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var names := {}
	for a in OS.get_cmdline_user_args(): names[a] = true
	for f in DirAccess.get_files_at(ProjectSettings.globalize_path("user://world_cache")):
		if not f.begins_with("exact_v2_") or (not names.is_empty() and not names.has(f)): continue
		var parts := f.trim_suffix(".bin").split("_")
		var res: Dictionary = SourceWorldCache.load_result(int(parts[2]), int(parts[3]))
		if res.is_empty(): continue
		var bl: Vector2i = Vector2i(res.bottom_left) / 16; var tr: Vector2i = Vector2i(res.top_right) / 16
		var size := tr - bl + Vector2i.ONE
		var img := Image.create(size.x * 2, size.y * 2, false, Image.FORMAT_RGB8)
		img.fill(Color(0.05, 0.05, 0.15))
		var biomes := {}
		for p in res.tiles:
			var t = res.tiles[p]
			var c := Vector2i(p / 16) - bl
			# world y grows north in the source data: flip so north is up
			var y := size.y - 1 - c.y
			img.fill_rect(Rect2i(c.x * 2, y * 2, 2, 2), _color(t))
			if not t.biome.is_empty(): biomes[t.biome] = int(biomes.get(t.biome, 0)) + 1
		img.save_png(OUT + "/" + f.trim_suffix(".bin") + ".png")
		print("MAP ", f, " ", size, " biomes ", biomes)
	quit()
