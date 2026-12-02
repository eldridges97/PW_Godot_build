extends SceneTree
## Battle text mid-typing and finished, light and dark mode.  -- OUT_DIR
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = "user://text" if args.is_empty() else args[0]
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
	var Options = load("res://scripts/game_options.gd")
	for dark in [false, true]:
		Options.values["dark_mode"] = dark
		main._apply_game_options()
		var foe: Dictionary = BattleEngine.make_pokemon("gastly", 20)
		var mine: Dictionary = BattleEngine.make_pokemon("pikachu", 25)
		main.battle_active = true
		main.battle_is_double = false
		main.battle_context = {"kind": "wild"}
		main.battle_enemy = foe
		main.battle_player = mine
		main.battle_panel.visible = true
		main.source_single_hud.visible = true
		main.enemy_sprite.visible = true
		main.player_battle_sprite.visible = true
		main._set_double_battle_layout()
		main._refresh_battle_sprites()
		main._update_battle_hud()
		main._start_battle_text("Wild GASTLY appeared!")
		for i in 12: await process_frame
		root.get_texture().get_image().save_png("%s/text_%s_typing.png" % [out_dir, "dark" if dark else "light"])
		for i in 120: await process_frame
		root.get_texture().get_image().save_png("%s/text_%s_done.png" % [out_dir, "dark" if dark else "light"])
		print("TEXT saved ", dark, " modulate ", main.battle_status.modulate, " self ", main.battle_status.self_modulate, " color ", main.battle_status.get_theme_color("font_color"))
	quit()
