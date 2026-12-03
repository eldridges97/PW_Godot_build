extends SceneTree
func _init() -> void:
	for p in ["res://scripts/creature_archipelago.gd", "res://scripts/dark_mode.gd", "res://scripts/pokemon_ecology.gd", "res://scripts/source_forest_boss.gd", "res://scripts/source_island_generator.gd", "res://scripts/ball_mechanics.gd", "res://scripts/ball_capture_screen.gd", "res://scripts/tree_canopy_overlay.gd", "res://scripts/random_world_weather.gd", "res://scripts/world_environment_system.gd", "res://scripts/coop_remote_player.gd", "res://scripts/world_travel_view.gd", "res://scripts/main.gd", "res://scripts/world.gd", "res://scripts/source_resident_tile_layer.gd", "res://scripts/source_route_data.gd", "res://scripts/source_exact_world_adapter.gd", "res://scripts/touch_controls.gd", "res://scripts/creature_debug.gd", "res://scripts/world_base_m74_3_9_14.gd", "res://scripts/creature_debug.gd", "res://scripts/source_resident_tile_layer.gd", "res://scripts/source_resident_collision_layer.gd", "res://scripts/creature_island_job.gd", "res://scripts/creature_eggs.gd", "res://scripts/creature_autosave.gd", "res://scripts/battle_engine.gd", "res://scripts/source_battle_rules.gd", "res://scripts/gen3_overhaul.gd"]:
		var s: GDScript = load(p)
		print("PARSE ", p, " ", s != null and s.can_instantiate())
	var A = load("res://scripts/creature_archipelago.gd")
	print("mix ", A._mix(12345), " ", posmod(A._mix(12345), 2147483646))
	quit()
