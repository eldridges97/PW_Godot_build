extends SceneTree
# Prints the background-job command-line arguments for one landmass piece.  -- HOME GX GY
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var arch = load("res://scripts/creature_archipelago.gd")
	var home := int(a[0]); var grid := Vector2i(int(a[1]), int(a[2]))
	var group: Dictionary = arch.landmass_group(home, grid)
	var island: Dictionary = arch.derived_island(home, grid)
	print("JOBARGS ", island.seed, " ", group.size, " - ", Marshalls.variant_to_base64(arch.landmass_hint(home, grid, group)))
	quit()
