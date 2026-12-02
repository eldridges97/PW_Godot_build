extends SceneTree
func _init() -> void:
	var t := Time.get_ticks_msec()
	var res: Dictionary = SourceWorldCache.load_result(1794718396844435, 0)
	print("load ms ", Time.get_ticks_msec()-t, " keys ", res.keys())
	t = Time.get_ticks_msec()
	var ew = SourceExactWorldAdapter.from_generator_result(res, SourceJavaRandom.new(1794718396844435 ^ 0x535041574E))
	print("adapter ms ", Time.get_ticks_msec()-t)
	print("bounds ", ew.bounds(), " spawn ", ew.spawn_cell, " tiles ", ew.tiles.size())
	var land := Rect2i(); var first := true; var water := 0
	for p in ew.tiles:
		var tile = ew.tiles[p]
		if tile.is_water: water += 1; continue
		var c := Vector2i(p / 16)
		if first: land = Rect2i(c, Vector2i.ONE); first = false
		else: land = land.expand(c)
	print("land extent ", land, " water ", water)
	quit()
