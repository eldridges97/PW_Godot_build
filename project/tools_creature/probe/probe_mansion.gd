extends SceneTree
# Re-runs one island like generate_validated attempt 0 and lists every mansion
# exterior tile whose final state differs from when it was placed.
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_value := int(args[0]) if args.size() > 0 else 277345626
	var size_index := int(args[1]) if args.size() > 1 else 3
	var g = SourceIslandGenerator.new(Vector2i.ZERO, SourceWorldGenerator.source_radius_for_size(size_index),
		SourceJavaRandom.new(seed_value ^ 0x50C3E811), SourceJavaRandom.new(seed_value),
		SourceJavaRandom.new(seed_value ^ 0x6F72657374), SourceJavaRandom.new(seed_value ^ 0x506F6B656D6F6E))
	g.generate_complete([])
	var report: Dictionary = preload("res://scripts/source_generation_validator.gd").validate(g)
	print("MANSION seed ", seed_value, " ok ", report.ok, " errors ", report.errors)
	for p in g.tiles_to_add:
		if g.tiles_to_add[p].name_upper == "pokemon_mansion_key": print("MANSION key at cell ", Vector2i(p / 16), " on ", g.tiles_to_add[p].name, " biome ", g.tiles_to_add[p].biome)
	for record in g.validation_records:
		var changed := 0
		var area := Rect2i()
		var first := true
		for pos in record.exterior:
			var c := Vector2i(pos / 16)
			if first: area = Rect2i(c, Vector2i.ONE); first = false
			else: area = area.expand(c)
			var tile = g.tiles_to_add.get(pos)
			var now: Array = [] if tile == null else preload("res://scripts/source_generation_validator.gd").signature(tile)
			if now != record.exterior[pos]:
				changed += 1
				if changed <= 12:
					print("  ", record.kind, " cell ", c, " was ", record.exterior[pos].slice(0, 2), " now ", now.slice(0, 2), " biome ", "" if tile == null else tile.biome, " route ", "" if tile == null or tile.route_belongs_to == null else tile.route_belongs_to.name)
		print("MANSION ", record.kind, " area ", area, " tiles ", record.exterior.size(), " changed ", changed)
	quit()
