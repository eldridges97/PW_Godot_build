extends SceneTree
var th: Thread
var t0 := 0
var frames := 0
func _init() -> void:
	var A = load("res://scripts/creature_archipelago.gd")
	th = Thread.new()
	t0 = Time.get_ticks_msec()
	th.start(A._generate_job.bind(424242, 1), Thread.PRIORITY_LOW)
func _process(_d: float) -> bool:
	frames += 1
	if th.is_alive(): return false
	print("PREGEN ok=", th.wait_to_finish(), " ms=", Time.get_ticks_msec()-t0, " main frames=", frames, " cached=", SourceWorldCache.has_cache(424242, 1))
	return true
