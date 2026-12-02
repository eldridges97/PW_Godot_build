extends SceneTree
var pid := -1
var t0 := 0
func _avg(tex: Texture2D) -> Color:
	var img := tex.get_image(); var c := Color(0,0,0,0); var n := 0
	for y in img.get_height():
		for x in img.get_width():
			c += img.get_pixel(x, y); n += 1
	return c / n
func _initialize() -> void:
	# Pack/season textures are installed by the game normally; the pack loads in main. Load it the same way.
	var BW = load("res://scripts/world_boundary_water.gd")
	for tick in [0, 15, 30, 45]:
		var t: Texture2D = BW.water_frame(tick)
		print("SEA tick ", tick, " size ", t.get_size(), " avg ", _avg(t))
	t0 = Time.get_ticks_msec()
	pid = OS.create_process(OS.get_executable_path(), PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://scripts/creature_island_job.gd", "--", "626262", "1"]))
	print("JOB pid ", pid)
func _process(_d: float) -> bool:
	if OS.is_process_running(pid): return false
	print("JOB done ms ", Time.get_ticks_msec() - t0, " cached ", SourceWorldCache.has_cache(626262, 1))
	return true
