extends SceneTree
## Renders the single-battle screen (foe sprite + Gen 4 style HUD) to PNGs
## without loading a world. Needs a window (not --headless):
##   Godot_console.exe --path . --script res://tools_creature/probe/preview_battle_screen.gd -- OUT_DIR species...
## Each picture is the 320x180 game screen; pairs are "foe player".

var pairs := [["lokix", "raging_bolt"], ["arboliva", "machoke"], ["cetitan", "kingambit"],
	["flittle", "pecharunt"], ["wailord", "pikachu"], ["gyarados", "iron_treads"]]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := "user://battle_preview" if args.is_empty() else args[0]
	if args.size() > 2:
		pairs.clear()
		for i in range(1, args.size() - 1, 2):
			pairs.append([args[i], args[i + 1]])
	DirAccess.make_dir_recursive_absolute(out_dir)
	change_scene_to_file("res://scenes/main.tscn")
	await create_timer(4.0).timeout
	var main := current_scene
	# Hide the title/setup screens and every other layer: only the battle shows.
	for layer in main.find_children("*", "CanvasLayer", true, false):
		if layer.name != "UI": (layer as CanvasLayer).visible = false
	for child in main.get_node("UI").get_children():
		if child is CanvasItem and child.name != "BattlePanel":
			(child as CanvasItem).visible = false
	for child in main.get_children():
		if child is CanvasItem: (child as CanvasItem).visible = false
	var n := 0
	for pair in pairs:
		var foe: Dictionary = BattleEngine.make_pokemon(pair[0], 30 + n * 7)
		var mine: Dictionary = BattleEngine.make_pokemon(pair[1], 55 + n * 9)
		mine.hp = int(mine.max_hp * 0.6)
		var lo := int(BattleEngine.exp_for_level(mine.species, mine.level))
		var hi := int(BattleEngine.exp_for_level(mine.species, mine.level + 1))
		mine.exp = lo + int((hi - lo) * (0.25 + 0.15 * n))
		if n % 2 == 1:
			mine.status = "POISON"
			foe.status = "SLEEP"
		main.battle_active = true
		main.battle_is_double = false
		main.battle_context = {"kind": "wild", "pvp": true}
		main.battle_enemy = foe
		main.battle_player = mine
		main.battle_panel.visible = true
		main.source_single_hud.visible = true
		main.enemy_sprite.visible = true
		main.player_battle_sprite.visible = true
		main._set_double_battle_layout()
		main._refresh_battle_sprites()
		main._update_battle_hud()
		main.enemy_hud.visible = false
		main.player_hud.visible = false
		for i in 4: await process_frame
		if n == 0:
			for c in main.source_single_hud.get_children():
				if c is Control and c.visible:
					print("NODE ", c.name, " pos ", c.position, " size ", c.size, " scale ", c.scale,
						" ", c.text if c is Label else "")
		var image := root.get_texture().get_image()
		var path := "%s/battle_%d_%s.png" % [out_dir, n, pair[0]]
		image.save_png(path)
		print("PREVIEW ", path, " ", image.get_size())
		n += 1
	quit()
