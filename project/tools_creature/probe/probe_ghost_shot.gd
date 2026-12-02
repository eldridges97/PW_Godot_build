extends SceneTree
## The hidden GHOST's battle frames, fitted, on the battle screen.  -- OUT_DIR
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = "user://ghost" if args.is_empty() else args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	change_scene_to_file("res://scenes/main.tscn")
	await create_timer(4.0).timeout
	var main := current_scene
	for layer in main.find_children("*", "CanvasLayer", true, false):
		if layer.name != "UI": (layer as CanvasLayer).visible = false
	for child in main.get_node("UI").get_children():
		if child is CanvasItem and child.name != "BattlePanel":
			(child as CanvasItem).visible = false
	for child in main.get_children():
		if child is CanvasItem: (child as CanvasItem).visible = false
	main.battle_active = true
	main.battle_is_double = false
	main.battle_context = {"kind": "ghost", "ghost_revealed": false}
	main.battle_enemy = BattleEngine.make_pokemon("gastly", 20)
	main.battle_player = BattleEngine.make_pokemon("pikachu", 25)
	main.battle_panel.visible = true
	main.source_single_hud.visible = true
	main.enemy_sprite.visible = true
	main.player_battle_sprite.visible = true
	main._set_double_battle_layout()
	main._refresh_battle_sprites()
	main._update_battle_hud()
	main._play_source_ghost_intro(true)
	for i in 50: await process_frame
	root.get_texture().get_image().save_png(out_dir + "/ghost_intro.png")
	print("GHOST saved")
	quit()
