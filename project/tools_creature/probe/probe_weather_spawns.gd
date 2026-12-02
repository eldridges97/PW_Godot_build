extends SceneTree
# Share of each species in the wild-spawn pool under each weather (real
# world.gd _day_night_eligible_pokemon), versus clear weather.
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 20: await process_frame
	var world = main.world
	var weather = world.get_node_or_null("WorldEnvironmentSystem/RandomWorldWeather")
	print("SPAWN weather node ", weather)
	var pool := ["squirtle", "charmander", "pikachu", "caterpie", "pidgey", "geodude", "swinub", "gastly", "bulbasaur", "magikarp"]
	load("res://scripts/creature_seasons.gd").current = "summer"
	world.set("world_elapsed_seconds", 1440.0 * 0.3) # midday
	for kind in ["clear", "rain", "storm", "snow", "sandstorm", "fog", "ashfall"]:
		if weather != null:
			weather.kind = kind
			weather.strength = 0.0 if kind == "clear" else 0.8
		var counts := {}
		var total := 0
		for i in 2000:
			for s in world._day_night_eligible_pokemon(pool):
				counts[s] = int(counts.get(s, 0)) + 1
				total += 1
		var line := ""
		for s in pool:
			line += "%s %d%%  " % [s.substr(0, 6), roundi(100.0 * int(counts.get(s, 0)) / total)]
		print("SPAWN %-9s %s" % [kind, line])
	quit()
