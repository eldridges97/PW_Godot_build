extends SceneTree
func _init():
	var n := 0
	for s in PokemonData.all_species():
		var e: Dictionary = PokemonData.info(s)
		if s.begins_with("mega") or "mega" in String(e.get("name","")).to_lower():
			print("MEGA ", s, " biomes ", e.get("spawn_biomes"), " ow ", not String(e.get("overworld","")).is_empty(), " rarity ", e.get("rarity", e.get("spawn_weight", "")))
	for b in ["VOLCANO", "FOREST", "DESERT", "BEACH", "GRASS", "MOUNTAIN", "GRAVEYARD", "TUNDRA"]:
		var sp := PokemonData.species_for_biome(b)
		var megas := sp.filter(func(x): return x.begins_with("mega"))
		var finals := sp.filter(func(x): return x in ["charizard","venusaur","blastoise","typhlosion","meganium","feraligatr","blaziken","sceptile","swampert","infernape","torterra","empoleon","serperior","emboar","samurott","chesnaught","delphox","greninja","decidueye","incineroar","primarina","rillaboom","cinderace","inteleon","meowscarada","skeledirge","quaquaval"])
		print("BIOME ", b, " size ", sp.size(), " megas ", megas, " final starters ", finals)
	quit()
