extends SceneTree
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	for i in 300: await process_frame
	var by_parent := {}
	for node in root.find_children("*", "Sprite2D", true, false):
		var p: Node = node.get_parent()
		var key := "%s/%s (%s)" % [p.get_parent().name if p.get_parent() else "", p.name, (p.get_script() as Script).resource_path.get_file() if p.get_script() else p.get_class()]
		if p.name.begins_with("@"): key = "%s (%s)" % [p.get_parent().name, p.get_class()]
		by_parent[key] = int(by_parent.get(key, 0)) + 1
	var keys := by_parent.keys()
	keys.sort_custom(func(a, b): return by_parent[a] > by_parent[b])
	for k in keys.slice(0, 15): print("PERF sprites ", by_parent[k], " under ", k)
	var cs := {}
	for node in root.find_children("*", "CollisionShape2D", true, false):
		var k: String = node.get_parent().get_parent().name if node.get_parent().get_parent() else "?"
		cs[k] = int(cs.get(k, 0)) + 1
	print("PERF shapes ", cs)
	quit()
