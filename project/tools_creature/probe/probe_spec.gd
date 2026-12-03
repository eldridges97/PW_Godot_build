extends SceneTree
## render_spec for tile names (base|upper).  -- base:upper ...
func _init() -> void:
	for pair in OS.get_cmdline_user_args():
		var parts: PackedStringArray = pair.split(":")
		var tile := SourceTile.new(parts[0], Vector2i.ZERO, parts[1] if parts.size() > 1 else "", true, null)
		for upper in [false, true]:
			var spec := SourceWorldData.render_spec(tile, upper, 0, 0)
			if spec.is_empty(): continue
			print("SPEC %s upper=%s size=%s region=%s offset=%s solid=%s" % [pair, upper, spec.get("size"), spec.get("region"), spec.get("offset", Vector2.ZERO), tile.is_solid])
	quit()
