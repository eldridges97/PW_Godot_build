extends SceneTree
## Cost of creating source tiles and drawing Java random numbers.
func _init() -> void:
	var route := SourceRoute.new("forest1", 20)
	var t := Time.get_ticks_usec()
	for i in 100000:
		SourceTile.new("green1", Vector2i(i * 16, 0), "tree2", true, route)
	print("BENCH 100k SourceTile.new: %d ms" % ((Time.get_ticks_usec() - t) / 1000))
	t = Time.get_ticks_usec()
	for i in 100000:
		SourceTile.new("green1", Vector2i(i * 16, 0), "tree2", true, route, false)
	print("BENCH 100k SourceTile.new no flags: %d ms" % ((Time.get_ticks_usec() - t) / 1000))
	t = Time.get_ticks_usec()
	for i in 100000:
		OS.get_thread_caller_id() == OS.get_main_thread_id()
	print("BENCH 100k thread check: %d ms" % ((Time.get_ticks_usec() - t) / 1000))
	t = Time.get_ticks_usec()
	var r := SourceJavaRandom.new(12345)
	for i in 100000:
		r.next_int(100)
	print("BENCH 100k next_int: %d ms" % ((Time.get_ticks_usec() - t) / 1000))
	t = Time.get_ticks_usec()
	for i in 100000:
		SourceLibGDXMath.distance(Vector2(i, 3), Vector2(5, 7))
	print("BENCH 100k distance: %d ms" % ((Time.get_ticks_usec() - t) / 1000))
	t = Time.get_ticks_usec()
	for i in 100000:
		SourceWorldData.is_upper_solid("tree2")
	print("BENCH 100k is_upper_solid: %d ms" % ((Time.get_ticks_usec() - t) / 1000))
	quit()
