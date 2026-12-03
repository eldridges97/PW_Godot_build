extends RefCounted

# Rare legendaries roaming their home biomes. Each one has a small chance per
# step to appear nearby (as a visible wild Pokemon) while you are in one of its
# biomes and its conditions hold; once caught it never returns.
# Creature Game: extended from 8 to the full set of legendaries and mythicals,
# with weather, time of day and season conditions.

const HABITATS := {
    # Original PokeWilds set (no extra conditions).
    "articuno":"SNOW", "moltres":"VOLCANO", "zapdos":"OASIS",
    "entei":"MOUNTAIN", "suicune":"SNOW", "raikou":"OASIS",
    "arceus":"ANYWHERE", "celebi":"DEEP_FOREST",
    # Creature Game: Mew's islet (legend_faraway); also the deep-forest Mew.
    "mew":["DEEP_FOREST"],
    # Creature Game additions.
    "lugia":["BEACH"], "ho_oh":["MOUNTAIN"],
    "latias":["RIVER", "WOODED_LAKE"], "latios":["RIVER", "WOODED_LAKE"],
    "kyogre":["BEACH"], "groudon":["DESERT", "VOLCANO"], "rayquaza":["MOUNTAIN"],
    "jirachi":["OASIS"], "deoxys_normal":["RUINS"],
    "uxie":["WOODED_LAKE"], "mesprit":["WOODED_LAKE"], "azelf":["WOODED_LAKE"],
    "dialga":["RUINS"], "palkia":["BEACH"], "giratina":["GRAVEYARD"],
    "heatran":["VOLCANO"], "cresselia":["FOREST"], "darkrai":["GRAVEYARD"],
    "phione":["BEACH"], "manaphy":["BEACH"], "shaymin":["FOREST"],
    "victini":["SAVANNA"],
    "cobalion":["MOUNTAIN"], "terrakion":["DESERT"], "virizion":["FOREST"],
    "tornadus":["SAVANNA"], "thundurus":["FOREST"], "landorus":["SAVANNA"],
    "reshiram":["DESERT"], "zekrom":["RUINS"], "kyurem":["SNOW"],
    "keldeo":["RIVER"], "meloetta":["OASIS"], "genesect":["RUINS"],
    "xerneas":["DEEP_FOREST"], "yveltal":["GRAVEYARD"], "zygarde":["DEEP_FOREST"],
    "diancie":["MOUNTAIN"], "hoopa":["DESERT"], "volcanion":["VOLCANO"],
    "tapu_koko":["BEACH"], "tapu_lele":["OASIS"], "tapu_bulu":["SAVANNA"], "tapu_fini":["BEACH"],
    "cosmog":["RUINS"], "solgaleo":["MOUNTAIN"], "lunala":["MOUNTAIN"], "necrozma":["RUINS"],
    "magearna":["RUINS"], "marshadow":["GRAVEYARD"], "zeraora":["SAVANNA"], "meltan":["RUINS"],
    "zacian":["DEEP_FOREST"], "zamazenta":["DEEP_FOREST"], "eternatus":["VOLCANO"],
    "kubfu":["MOUNTAIN"], "zarude":["DEEP_FOREST"],
    "glastrier":["SNOW"], "spectrier":["GRAVEYARD"], "calyrex":["SNOW"],
    "enamorus":["FOREST"],
    "wo_chien":["FOREST"], "chien_pao":["SNOW"], "ting_lu":["DESERT"], "chi_yu":["VOLCANO"],
    "koraidon":["DESERT"], "miraidon":["RUINS"],
    "ogerpon":["MOUNTAIN"], "terapagos":["OASIS"],
    "okidogi":["MOUNTAIN"], "munkidori":["FOREST"], "fezandipiti":["FOREST"], "pecharunt":["GRAVEYARD"]}

## Extra conditions. "weather": any of these (at some strength); "time": "day"
## or "night"; "season": any of these.
const CONDITIONS := {
    "lugia": {"weather": ["storm"], "time": "night"},
    "ho_oh": {"weather": ["clear"], "time": "day"},
    "latias": {"time": "day"}, "latios": {"time": "night"},
    "kyogre": {"weather": ["rain", "storm"]},
    "groudon": {"weather": ["clear"], "time": "day", "season": ["summer"]},
    "rayquaza": {"weather": ["storm"]},
    "jirachi": {"weather": ["clear"], "time": "night"},
    "deoxys_normal": {"time": "night"},
    "uxie": {"season": ["winter"]}, "mesprit": {"season": ["spring"]}, "azelf": {"season": ["autumn"]},
    "dialga": {"time": "day"}, "palkia": {"time": "night", "weather": ["clear"]},
    "giratina": {"time": "night", "weather": ["fog"]},
    "cresselia": {"time": "night", "weather": ["clear"]}, "darkrai": {"time": "night"},
    "phione": {"weather": ["rain"]}, "manaphy": {"weather": ["rain", "storm"]},
    "shaymin": {"time": "day", "season": ["spring"]},
    "victini": {"time": "day", "season": ["summer"]},
    "tornadus": {"weather": ["storm", "sandstorm"]}, "thundurus": {"weather": ["storm"]},
    "landorus": {"weather": ["clear"], "time": "day"},
    "reshiram": {"time": "day", "weather": ["clear"]}, "zekrom": {"weather": ["storm"]},
    "kyurem": {"weather": ["blizzard"]},
    "keldeo": {"weather": ["rain"]}, "meloetta": {"time": "day"},
    "xerneas": {"time": "day", "season": ["spring", "summer"]},
    "yveltal": {"time": "night", "season": ["autumn", "winter"]},
    "zygarde": {"weather": ["fog"]},
    "hoopa": {"time": "night"}, "volcanion": {"weather": ["rain"]},
    "tapu_koko": {"weather": ["storm"]}, "tapu_lele": {"weather": ["fog"]},
    "tapu_bulu": {"weather": ["clear"], "time": "day"}, "tapu_fini": {"weather": ["fog", "rain"]},
    "cosmog": {"time": "night", "weather": ["clear"]},
    "solgaleo": {"time": "day", "weather": ["clear"]}, "lunala": {"time": "night", "weather": ["clear"]},
    "necrozma": {"time": "night"}, "marshadow": {"time": "night"},
    "zeraora": {"weather": ["storm"]},
    "zacian": {"weather": ["fog"]}, "zamazenta": {"weather": ["fog"]},
    "eternatus": {"time": "night"},
    "glastrier": {"weather": ["snow", "blizzard"]}, "spectrier": {"time": "night"},
    "calyrex": {"weather": ["snow", "blizzard"], "season": ["winter"]},
    "enamorus": {"season": ["spring"]},
    "wo_chien": {"season": ["autumn"]}, "chien_pao": {"weather": ["snow", "blizzard"]},
    "ting_lu": {"weather": ["sandstorm"]}, "chi_yu": {"time": "night"},
    "koraidon": {"time": "day", "season": ["summer"]}, "miraidon": {"weather": ["storm"]},
    "ogerpon": {"season": ["autumn"]}, "terapagos": {"time": "night", "weather": ["clear"]},
    "okidogi": {"time": "night"}, "munkidori": {"time": "night"},
    "fezandipiti": {"time": "day"}, "pecharunt": {"time": "night", "weather": ["fog"]}}

## Younger or smaller ones appear at a lower level.
const LEVELS := {"phione": 40, "manaphy": 50, "cosmog": 25, "meltan": 30, "kubfu": 35}
const SAVE_KEY := "rare_legendaries_captured"
const DEFAULT_LEVEL := 70

static func odds(species: String) -> int:
    if species == "arceus": return 10000
    # The original eight keep their odds; the newer ones need their conditions
    # too, so they are a little more likely once those line up.
    return 12500 if HABITATS[species] is String else 9000

static func level(species: String) -> int:
    return int(LEVELS.get(species, DEFAULT_LEVEL))

static func biomes(species: String) -> Array:
    var value = HABITATS.get(species, [])
    return [value] if value is String else value

static func home_biome(species: String) -> String:
    var list := biomes(species)
    return "ANYWHERE" if list.is_empty() else String(list[0])

static func habitat(world: Node, species: String, cell: Vector2i) -> bool:
    if world.exact_world == null or not world._in_bounds(cell): return false
    if not HABITATS.has(species): return false
    var list := biomes(species)
    return "ANYWHERE" in list or world.biome_at(cell) in list

static func conditions_met(world: Node, species: String) -> bool:
    var rules: Dictionary = CONDITIONS.get(species, {})
    if rules.is_empty(): return true
    if rules.has("time"):
        var night := bool(world.call("_is_night_time"))
        if (rules.time == "night") != night: return false
    if rules.has("season"):
        if not (preload("res://scripts/creature_seasons.gd").current in rules.season): return false
    if rules.has("weather"):
        var weather = world.get_node_or_null("WorldEnvironmentSystem/RandomWorldWeather")
        var kind := "clear"
        var strength := 0.0
        if weather != null and weather.get("kind") != null:
            kind = String(weather.kind)
            strength = float(weather.strength)
        if kind != "clear" and strength < 0.3:
            kind = "clear"
        if not (kind in rules.weather): return false
    return true

static func captured(world: Node, species: String) -> void:
    if not HABITATS.has(species): return
    var history: Dictionary = world.event_progress.get(SAVE_KEY, {})
    history[species] = true
    world.event_progress[SAVE_KEY] = history

static func eligible(world: Node, species: String, cell: Vector2i) -> bool:
    if not world.generated or not world.gameplay_enabled or world.active_area_id != "OVERWORLD" or world.active_field_move == "FLY": return false
    if world.event_progress.get(SAVE_KEY, {}).get(species, false) or not habitat(world, species, cell): return false
    if not conditions_met(world, species): return false
    for record in world.wild_pokemon.values():
        if String(record.get("species", "")) == species: return false
    return true

static func on_step(world: Node, cell: Vector2i) -> void:
    # Creature Game: legendaries now come only through their own sites and
    # events (creature_legends.gd). This table is still used for the Pokedex,
    # ANCIENTPOWDER and the caught list.
    _legend_islet_step(world, cell)
    return
    for species: String in HABITATS:
        if world.rng.randi_range(1, odds(species)) != 1: continue
        if eligible(world, species, cell):
            spawn_near(world, species, cell)

## Creature Game: legendary islets (island_features.gd). Walking on one, its
## legendary shows up somewhere on the islet now and then until it is caught.
const LEGEND_ROUTES := {"legend_faraway": ["mew"], "legend_spear": ["dialga", "palkia"],
    "legend_distortion": ["giratina"], "legend_origin": ["arceus"],
    "legend_sky": ["rayquaza"], "legend_abyss": ["kyogre"], "legend_magma": ["groudon"],
    "legend_frost": ["articuno"], "legend_storm": ["zapdos"], "legend_ember": ["moltres"],
    "legend_bell": ["ho_oh"], "legend_whirl": ["lugia"], "legend_lunar": ["cresselia"],
    "legend_nightmare": ["darkrai"], "legend_triangle": ["deoxys_normal"]}
const ISLET_STEP_ODDS := 30

static func _legend_islet_step(world: Node, cell: Vector2i) -> void:
    if world.exact_world == null: return
    var tile: SourceTile = world.exact_world.tile_at(cell)
    if tile == null or tile.route_belongs_to == null: return
    var route := tile.route_belongs_to.name
    if not LEGEND_ROUTES.has(route) or world.rng.randi_range(1, ISLET_STEP_ODDS) != 1: return
    var night := bool(world.call("_is_night_time"))
    for species: String in LEGEND_ROUTES[route]:
        # Dialga rules the islet by day, Palkia by night.
        if (species == "dialga" and night) or (species == "palkia" and not night): continue
        # Darkrai only comes out at night.
        if species == "darkrai" and not night: continue
        if spawn_on_islet(world, species, cell, route): return

static func spawn_on_islet(world: Node, species: String, cell: Vector2i, route: String) -> bool:
    if not world.generated or not world.gameplay_enabled or world.active_area_id != "OVERWORLD" or world.active_field_move == "FLY": return false
    if world.event_progress.get(SAVE_KEY, {}).get(species, false): return false
    for record in world.wild_pokemon.values():
        if String(record.get("species", "")) == species: return false
    var candidates: Array[Vector2i] = []
    for y in range(-8, 9):
        for x in range(-8, 9):
            if maxi(absi(x), absi(y)) < 3: continue
            var target := cell + Vector2i(x, y)
            var tile: SourceTile = world.exact_world.tile_at(target)
            if tile == null or tile.route_belongs_to == null or tile.route_belongs_to.name != route: continue
            if not world._pokemon_can_enter(species, target): continue
            if world.built_structures.has(target) or world.resource_objects.has(target) or world.interior_interactables.has(target) or world.wild_eggs.has(target) or world.deployed_pokemon.has(target) or world._wild_id_at_cell(target) >= 0 or target == world.field_helper_cell or target == world.follower_cell: continue
            candidates.append(target)
    # Kyogre and Lugia rise from the islet's pool when they can.
    if species in ["kyogre", "lugia"]:
        var wet: Array[Vector2i] = []
        for target in candidates:
            var tile: SourceTile = world.exact_world.tile_at(target)
            if tile != null and tile.is_water: wet.append(target)
        if not wet.is_empty(): candidates = wet
    if candidates.is_empty(): return false
    var target := candidates[world.rng.randi_range(0, candidates.size() - 1)]
    world._add_wild_pokemon(species, level(species), target, home_biome(species), 0, {"rare_legendary":species})
    var appeared: bool = world._wild_id_at_cell(target) >= 0
    if appeared and world.has_signal("world_message"):
        world.emit_signal("world_message", "You sense a powerful presence nearby...")
    return appeared

static func spawn_near(world: Node, species: String, cell: Vector2i) -> bool:
    if not eligible(world, species, cell): return false
    var candidates: Array[Vector2i] = []
    for y in range(-8, 9):
        for x in range(-8, 9):
            if maxi(absi(x), absi(y)) < 3: continue
            var target := cell + Vector2i(x, y)
            if not habitat(world, species, target) or not world._pokemon_can_enter(species, target): continue
            if world.built_structures.has(target) or world.resource_objects.has(target) or world.interior_interactables.has(target) or world.wild_eggs.has(target) or world.deployed_pokemon.has(target) or world._wild_id_at_cell(target) >= 0 or target == world.field_helper_cell or target == world.follower_cell: continue
            candidates.append(target)
    if candidates.is_empty(): return false
    var target := candidates[world.rng.randi_range(0, candidates.size() - 1)]
    world._add_wild_pokemon(species, level(species), target, home_biome(species), 0, {"rare_legendary":species})
    var appeared: bool = world._wild_id_at_cell(target) >= 0
    if appeared and HABITATS[species] is Array and world.has_signal("world_message"):
        world.emit_signal("world_message", "You sense a powerful presence nearby...")
    return appeared

static func context(species: String, record: Dictionary) -> Dictionary:
    return {"id":"rare_" + species, "rare_legendary":species, "kind":"wild",
        "fixed_level":true, "can_run":true, "can_catch":true,
        "overworld_record":record.duplicate(true), "party":[{"species":species, "level":level(species)}]}
