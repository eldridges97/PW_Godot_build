extends SceneTree
## After a crossing: fly fast at full zoom-out across the new island and count
## on-screen cells that are not yet built (the "void").
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _missing(base) -> int:
	var camera: Camera2D = main.get_viewport().get_camera_2d()
	var center: Vector2 = camera.get_screen_center_position()
	var half: Vector2 = main.get_viewport().get_visible_rect().size / camera.zoom / 2.0
	var missing := 0
	for gx in 7:
		for gy in 5:
			var p: Vector2 = center - half + Vector2(half.x * 2.0 * gx / 6.0, half.y * 2.0 * gy / 4.0)
			var local: Vector2 = base.to_local(p) / float(base.tile_size)
			var cell := Vector2i(floori(local.x), floori(local.y))
			var key = cell * base.tile_size if base.source_keys_are_pixels else cell
			if base.source_tiles.has(key) and not base.resident_fingerprints.has(key): missing += 1
	return missing
func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	preload("res://scripts/game_options.gd").values["zoom"] = true
	var dbg: Node = null
	for c in main.get_children():
		if c.has_method("_to_map_edge"): dbg = c
	dbg._set_flag("no_wild_encounters", true)
	for i in 60: await process_frame
	dbg._to_map_edge()
	main.world.player.position -= main.world.player.facing * 16.0 * 30.0
	var t := Time.get_ticks_msec()
	while main.archipelago.prepared.is_empty() and Time.get_ticks_msec() - t < 60000:
		await process_frame
	main.world.player.position += main.world.player.facing * 16.0 * 38.0
	for i in 600:
		await process_frame
		if main.edge_travel_busy: break
	while main.edge_travel_busy: await process_frame
	var world: Node = main.world
	dbg._toggle_fly()
	for i in 20: world.adjust_camera_zoom(-1)
	var base = world.get_node("GroundLayer/ExactBaseTileStream")
	var dir: Vector2 = -Vector2(world.player.facing)
	if dir == Vector2.ZERO: dir = Vector2.RIGHT
	var bad_frames := 0
	var frames := 0
	var worst := 0.0
	var last := Time.get_ticks_usec()
	var started := Time.get_ticks_msec()
	var turn := 0
	while Time.get_ticks_msec() - started < 12000:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000000.0
		worst = maxf(worst, dt * 1000.0)
		if dt > 0.05: print("LONG frame %d %.1f ms" % [frames, dt * 1000.0])
		last = now
		world.player.position += dir * 320.0 * dt
		frames += 1
		base = world.get_node_or_null("GroundLayer/ExactBaseTileStream")
		if base == null: continue
		var m := _missing(base)
		if m > 0:
			bad_frames += 1
			print("UNBUILT frame %d cells %d" % [frames, m])
		turn += 1
		if turn % 180 == 0: dir = Vector2(-dir.y, dir.x)
	print("VOID frames with unbuilt cells on screen %d of %d, worst frame %.1f ms, pending %s" % [bad_frames, frames, worst, base.progressive_pending])
	quit()
