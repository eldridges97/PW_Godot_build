extends SceneTree
## PC controls check: Tab / WASD / E / Q / Esc / M and mouse clicks on the
## pause menu, printing the menu state after each.
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _key(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		for i in 3: await process_frame
	for i in 5: await process_frame
func _mouse(pos: Vector2, button: MouseButton) -> void:
	var m := InputEventMouseMotion.new(); m.position = pos; m.global_position = pos
	Input.warp_mouse(pos)
	Input.parse_input_event(m)
	for i in 3: await process_frame
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = pos; e.global_position = pos
		e.button_index = button; e.pressed = pressed
		Input.parse_input_event(e)
		for i in 3: await process_frame
	for i in 5: await process_frame
func _row_pos(i: int) -> Vector2:
	var row: Control = main.game_menu_box.get_node("Option%d" % i)
	return row.get_screen_transform() * (row.size / 2.0)
func _state(label: String) -> void:
	print("KEYS %-12s menu_open=%s index=%d detail=%s map=%s quit=%s" % [label, main.game_menu_open,
		main.game_menu_index, main.game_menu_detail_open, main.game_menu_map_screen.visible, main.quit_prompt_open])
func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	main.world.visible = true
	main.coop_menu.visible = false
	for i in 30: await process_frame
	_state("start")
	await _key(KEY_TAB); _state("tab")
	await _key(KEY_S); _state("s")
	await _key(KEY_ESCAPE); _state("esc")
	await _key(KEY_M); _state("m")
	await _key(KEY_M); _state("m again")
	await _key(KEY_M); _state("m")
	await _key(KEY_ESCAPE); _state("esc")
	await _key(KEY_TAB); _state("tab")
	print("ROW4 at ", _row_pos(4))
	await _mouse(_row_pos(4), MOUSE_BUTTON_LEFT); _state("click MAP")
	await _mouse(Vector2(5, 5), MOUSE_BUTTON_RIGHT); _state("right click")
	await _mouse(_row_pos(5), MOUSE_BUTTON_LEFT); _state("click GUIDE")
	await _key(KEY_Q); _state("q")
	await _key(KEY_ENTER); _state("enter")
	await _key(KEY_ESCAPE); _state("esc")
	await _key(KEY_ESCAPE); _state("esc quit?")
	quit()
