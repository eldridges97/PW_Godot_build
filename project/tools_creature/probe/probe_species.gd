extends SceneTree
## Which species exist with an overworld sprite.  -- names...
func _init() -> void:
	var ok := []; var missing := []
	for n in OS.get_cmdline_user_args():
		var has := not PokemonData.info(n).is_empty() and PokemonData.texture(n, "overworld") != null
		(ok if has else missing).append(n)
	print("SPECIES ok: ", " ".join(ok))
	print("SPECIES missing: ", " ".join(missing))
	quit()
