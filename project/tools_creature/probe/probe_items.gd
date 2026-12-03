extends SceneTree
## Visible canvas items on screen at full zoom-out, grouped by parent.
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	var world: Node = main.world
	world.set_gameplay_enabled(true)
	world.visible = true
	preload("res://scripts/game_options.gd").values["zoom"] = true
	for i in 20: world.adjust_camera_zoom(-1)
	for i in 120: await process_frame
	var cam := root.get_viewport().get_camera_2d()
	var view := Rect2(cam.get_screen_center_position() - root.get_visible_rect().size / cam.zoom * 0.5, root.get_visible_rect().size / cam.zoom)
	var groups := {}
	var total := 0
	for n in world.find_children("*", "CanvasItem", true, false):
		var c := n as CanvasItem
		if not c.is_visible_in_tree(): continue
		if c is Node2D and not view.grow(32).has_point((c as Node2D).global_position) and not (c is TileMapLayer): continue
		var key := "%s/%s:%s" % [c.get_parent().name, "" if c.get_parent() == world else "", c.get_class()]
		groups[key] = int(groups.get(key, 0)) + 1
		total += 1
	var keys := groups.keys()
	keys.sort_custom(func(a, b): return groups[a] > groups[b])
	for k in keys.slice(0, 25): print("ITEMS %5d %s" % [groups[k], k])
	print("ITEMS total %d; render objects %d" % [total, Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
	quit()
