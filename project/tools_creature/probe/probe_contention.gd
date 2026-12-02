extends SceneTree
# Main-thread GDScript work per frame, with and without the island generator on a thread.
var th: Thread
var phase := 0
var t_phase := 0
var samples: Array = []
func _work() -> int:
	var t := Time.get_ticks_usec()
	var d := {}
	for i in 20000:
		d[Vector2i(i, i)] = {"a": i}
	return Time.get_ticks_usec() - t
func _initialize() -> void:
	t_phase = Time.get_ticks_msec()
func _process(_d: float) -> bool:
	samples.append(_work())
	if Time.get_ticks_msec() - t_phase < 8000: return false
	samples.sort()
	print("PHASE ", phase, " frames ", samples.size(), " median work us ", samples[samples.size()/2], " p90 ", samples[int(samples.size()*0.9)])
	samples.clear(); t_phase = Time.get_ticks_msec(); phase += 1
	if phase == 1:
		var A = load("res://scripts/creature_archipelago.gd")
		th = Thread.new(); th.start(A._generate_job.bind(515151, 1), Thread.PRIORITY_LOW)
	if phase == 3:
		th.wait_to_finish(); return true
	return false
