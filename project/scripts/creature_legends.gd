extends Node

# Creature Game: legendary and mythical encounters.
#
# Sites: every island has a small chance to hold each legendary's site (a sea
# cape, a volcano crater, a mountain peak, a lake shore, a hidden grove, a
# meadow of Gracidea, a moonless islet...). Sites are found in the island's own
# terrain, the same way every time the island is built, so new islands keep
# producing them as the world grows.
#
# Events: now and then (rarely) a site's own event happens: an extreme storm for
# Kyogre, a hurricane for Lugia, an ash storm or blazing drought at a crater for
# Groudon and Heatran, a moonless night for Darkrai, a bloom for Shaymin... The
# day before, signs appear near the site. During the event the weather around
# the site changes and the legendary appears at the site.
#
# Caught: gone for good. Failed (it fainted, or you blacked out): it returns at
# its next event, at least RETRY_DAYS later, or sooner if an offering of its
# item is left at the site (drop OFFER_COUNT of it there).
#
# Dialga, Palkia, Giratina and Arceus are held back for their own encounter.
#
# Cave legendaries (site sea_cave / deep_cave / crystal_cave) have no weather
# event: island_caves.gd may seat one at the far end of a cave, where it
# waits to be battled (SPECIAL:legend_<species>). CAVE_SITES lists them.

const DAY_SECONDS := 1440.0
## Chance (per thousand) that an island holds a given legendary's site.
const SITE_PERMILLE := 55
## A site's event happens on average once every EVENT_DAYS in-game days.
const EVENT_DAYS := 45
const RETRY_DAYS := 7
const OFFER_COUNT := 3
## Distances in cells.
const EVENT_RADIUS := 48
const OMEN_RADIUS := 80
const APPEAR_RADIUS := 18
const MIN_SITE_GAP := 24
const SAVE_KEY := "creature_legends"
const HELD_BACK := ["dialga", "palkia", "giratina", "arceus"]

## species: [site, events (one is picked per occurrence), offering, level]
const LEGENDS := {
	"articuno": ["snowfield", ["whiteout"], "NEVERMELTICE", 70],
	"zapdos": ["peak", ["thunderfront"], "MAGNET", 70],
	"moltres": ["crater", ["ashstorm"], "CHARCOAL", 70],
	"raikou": ["savanna", ["thunderfront"], "MAGNET", 70],
	"entei": ["crater", ["drought"], "CHARCOAL", 70],
	"suicune": ["lake", ["aurora"], "MYSTIC WATER", 70],
	"lugia": ["sea_cave", ["hurricane"], "BIG PEARL", 70],
	"ho_oh": ["peak", ["rainbow"], "STAR PIECE", 70],
	"celebi": ["grove", ["bloom"], "MIRACLE SEED", 70],
	"latias": ["lake", ["rainbow"], "DRAGON SCALE", 70],
	"latios": ["lake", ["starfall"], "DRAGON FANG", 70],
	"kyogre": ["sea_cape", ["maelstrom"], "MYSTIC WATER", 70],
	"groudon": ["crater", ["ashstorm", "drought"], "CHARCOAL", 70],
	"rayquaza": ["peak", ["jetstream"], "DRAGON SCALE", 70],
	"jirachi": ["oasis", ["starfall"], "STAR PIECE", 70],
	"deoxys_normal": ["ruins", ["starfall"], "STARDUST", 70],
	"uxie": ["lake", ["mist"], "PSI ENERGY", 70],
	"mesprit": ["lake", ["mist"], "PSI ENERGY", 70],
	"azelf": ["lake", ["mist"], "PSI ENERGY", 70],
	"heatran": ["crater", ["ashstorm", "drought"], "HARD STONE", 70],
	"cresselia": ["moon_isle", ["full_moon"], "PSI ENERGY", 70],
	"phione": ["sea_cape", ["rainbow"], "MYSTIC WATER", 40],
	"manaphy": ["sea_cape", ["mist"], "BIG PEARL", 50],
	"darkrai": ["dark_isle", ["new_moon"], "DARK ENERGY", 70],
	"shaymin": ["gracidea", ["bloom"], "HONEY", 70],
	"victini": ["savanna", ["drought"], "CHARCOAL", 70],
	"cobalion": ["peak", ["gale"], "METAL COAT", 70],
	"terrakion": ["dune", ["duststorm"], "HARD STONE", 70],
	"virizion": ["grove", ["gale"], "MIRACLE SEED", 70],
	"tornadus": ["savanna", ["gale"], "SOFT FEATHER", 70],
	"thundurus": ["savanna", ["thunderfront"], "MAGNET", 70],
	"landorus": ["meadow", ["rainbow"], "MYSTIC SOIL", 70],
	"reshiram": ["dune", ["drought"], "CHARCOAL", 70],
	"zekrom": ["ruins", ["thunderfront"], "MAGNET", 70],
	"kyurem": ["snowfield", ["whiteout"], "NEVERMELTICE", 70],
	"keldeo": ["river", ["mist"], "MYSTIC WATER", 70],
	"meloetta": ["oasis", ["full_moon"], "STAR PIECE", 70],
	"genesect": ["ruins", ["eclipse"], "SCRAP METAL", 70],
	"xerneas": ["grove", ["bloom"], "LIFE FORCE", 70],
	"yveltal": ["graveyard", ["eclipse"], "DARK ENERGY", 70],
	"zygarde": ["deep_cave", ["mist"], "MYSTIC SOIL", 70],
	"diancie": ["crystal_cave", ["starfall"], "STAR PIECE", 70],
	"hoopa": ["dune", ["eclipse"], "PSI ENERGY", 70],
	"volcanion": ["crater", ["mist"], "MYSTIC WATER", 70],
	"tapu_koko": ["sea_cape", ["thunderfront"], "MAGNET", 70],
	"tapu_lele": ["oasis", ["mist"], "PSI ENERGY", 70],
	"tapu_bulu": ["savanna", ["gale"], "MIRACLE SEED", 70],
	"tapu_fini": ["sea_cape", ["mist"], "MYSTIC WATER", 70],
	"cosmog": ["ruins", ["starfall"], "STARDUST", 25],
	"solgaleo": ["peak", ["drought"], "STAR PIECE", 70],
	"lunala": ["peak", ["full_moon"], "STARDUST", 70],
	"necrozma": ["ruins", ["eclipse"], "PSI ENERGY", 70],
	"magearna": ["ruins", ["mist"], "SCRAP METAL", 70],
	"marshadow": ["graveyard", ["new_moon"], "SPELL TAG", 70],
	"zeraora": ["savanna", ["thunderfront"], "MAGNET", 70],
	"meltan": ["ruins", ["starfall"], "SCRAP METAL", 30],
	"zacian": ["grove", ["mist"], "METAL COAT", 70],
	"zamazenta": ["grove", ["mist"], "METAL COAT", 70],
	"eternatus": ["crater", ["eclipse"], "DRAGON FANG", 70],
	"kubfu": ["peak", ["gale"], "HARD STONE", 35],
	"zarude": ["grove", ["gale"], "MIRACLE SEED", 70],
	"glastrier": ["snowfield", ["whiteout"], "NEVERMELTICE", 70],
	"spectrier": ["graveyard", ["new_moon"], "SPELL TAG", 70],
	"calyrex": ["snowfield", ["aurora"], "LIFE FORCE", 70],
	"enamorus": ["meadow", ["bloom"], "HONEY", 70],
	"wo_chien": ["grove", ["gale"], "MIRACLE SEED", 70],
	"chien_pao": ["snowfield", ["whiteout"], "NEVERMELTICE", 70],
	"ting_lu": ["dune", ["duststorm"], "SOFT SAND", 70],
	"chi_yu": ["crater", ["ashstorm"], "CHARCOAL", 70],
	"koraidon": ["dune", ["drought"], "DRAGON SCALE", 70],
	"miraidon": ["ruins", ["thunderfront"], "MAGNET", 70],
	"ogerpon": ["grove", ["rainbow"], "MIRACLE SEED", 70],
	"terapagos": ["oasis", ["starfall"], "STAR PIECE", 70],
	"okidogi": ["peak", ["mist"], "POISON BARB", 70],
	"munkidori": ["grove", ["new_moon"], "POISON BARB", 70],
	"fezandipiti": ["meadow", ["full_moon"], "POISON BARB", 70],
	"pecharunt": ["graveyard", ["mist"], "POISON BARB", 70]}

## Site types that live inside caves (placed by island_caves.gd, never here).
const CAVE_SITES := ["sea_cave", "deep_cave", "crystal_cave"]

## Biomes each site type is looked for in.
const SITE_BIOMES := {
	"sea_cape": ["BEACH", "FOREST", "SAVANNA"], "dark_isle": ["BEACH", "FOREST", "SAVANNA"],
	"moon_isle": ["BEACH", "FOREST", "SAVANNA"],
	"crater": ["VOLCANO"], "peak": ["MOUNTAIN"], "lake": ["WOODED_LAKE", "RIVER"],
	"river": ["RIVER", "WOODED_LAKE"], "grove": ["DEEP_FOREST", "FOREST"],
	"gracidea": ["FOREST", "SAVANNA"], "meadow": ["FOREST", "SAVANNA", "OASIS"],
	"dune": ["DESERT"], "snowfield": ["SNOW"], "ruins": ["RUINS"], "graveyard": ["GRAVEYARD"],
	"oasis": ["OASIS"], "savanna": ["SAVANNA"]}

## Site names for the Pokedex.
const SITE_NAMES := {
	"sea_cape": "REMOTE SEA CAPE", "dark_isle": "NEW MOON ISLET", "moon_isle": "FULL MOON CAPE",
	"crater": "VOLCANO CRATER", "peak": "MOUNTAIN PEAK", "lake": "LAKESHORE",
	"river": "RIVERBANK", "grove": "HIDDEN GROVE", "gracidea": "GRACIDEA MEADOW",
	"meadow": "OPEN MEADOW", "dune": "DEEP DESERT", "snowfield": "SNOWFIELD",
	"ruins": "ANCIENT RUINS", "graveyard": "OLD GRAVEYARD", "oasis": "OASIS", "savanna": "SAVANNA PLAIN",
	"sea_cave": "SEA CAVE", "deep_cave": "DEEP CAVE", "crystal_cave": "CRYSTAL CAVERN"}

## Event looks. kind/strength drive the weather; the rest are extras the
## weather draws (see random_world_weather.gd `special`).
const EVENTS := {
	"maelstrom": {"kind": "storm", "strength": 1.6, "wind": 0.8, "lightning": 3.0,
		"overlay": Color(0.04, 0.07, 0.2, 0.3), "window": "any",
		"omen": "The sea is churning strangely %s...", "arrive": "A titanic storm is raging over the sea!"},
	"hurricane": {"kind": "storm", "strength": 1.5, "wind": 2.4, "lightning": 1.5,
		"overlay": Color(0.2, 0.22, 0.25, 0.25), "window": "any",
		"omen": "Gale-force winds are building out at sea %s...", "arrive": "A hurricane is sweeping in from the ocean!"},
	"thunderfront": {"kind": "storm", "strength": 0.9, "wind": 0.3, "lightning": 5.0,
		"overlay": Color(0.25, 0.22, 0.05, 0.12), "window": "any",
		"omen": "The air crackles with static %s...", "arrive": "Lightning splits the sky again and again!"},
	"ashstorm": {"kind": "ashfall", "strength": 1.7, "sun": 0.6,
		"overlay": Color(0.35, 0.08, 0.02, 0.25), "window": "any",
		"omen": "The ground rumbles and smoke rises %s...", "arrive": "An ash storm is pouring from the volcano!"},
	"drought": {"kind": "clear", "strength": 0.0, "sun": 1.0,
		"overlay": Color(1.0, 0.85, 0.4, 0.14), "window": "day",
		"omen": "The sun feels unusually fierce %s...", "arrive": "The sunlight is blazing!"},
	"rainbow": {"kind": "rain", "strength": 0.35, "rainbow": true, "window": "day",
		"omen": "A gentle rain falls with the sun out %s...", "arrive": "A brilliant rainbow arcs across the sky!"},
	"whiteout": {"kind": "blizzard", "strength": 1.6, "overlay": Color(0.9, 0.95, 1.0, 0.22), "window": "any",
		"omen": "The temperature is plummeting %s...", "arrive": "A whiteout blizzard has struck!"},
	"aurora": {"kind": "snow", "strength": 0.25, "aurora": true, "window": "night",
		"omen": "The sky glows faintly %s...", "arrive": "A dazzling aurora fills the sky!"},
	"new_moon": {"kind": "clear", "strength": 0.0, "darkness": 0.4, "window": "night",
		"omen": "Tonight there will be no moon %s...", "arrive": "A moonless darkness swallows the night..."},
	"full_moon": {"kind": "clear", "strength": 0.0, "moon": true, "overlay": Color(0.8, 0.85, 1.0, 0.08),
		"window": "night", "omen": "The moon is rising full and bright %s...", "arrive": "The full moon shines brilliantly!"},
	"starfall": {"kind": "clear", "strength": 0.0, "meteors": 25.0, "window": "night",
		"omen": "Shooting stars streak across the sky %s...", "arrive": "A meteor shower is raining down!"},
	"mist": {"kind": "fog", "strength": 1.6, "window": "any",
		"omen": "A strange mist is gathering %s...", "arrive": "A thick, eerie mist has rolled in!"},
	"bloom": {"kind": "petals", "strength": 1.6, "overlay": Color(1.0, 0.8, 0.9, 0.08), "window": "day",
		"omen": "Flowers are budding everywhere %s...", "arrive": "Petals fill the air in a sudden bloom!"},
	"duststorm": {"kind": "sandstorm", "strength": 1.6, "window": "any",
		"omen": "The desert wind is rising %s...", "arrive": "A great sandstorm is howling!"},
	"gale": {"kind": "leaves", "strength": 1.6, "wind": 1.6, "window": "any",
		"omen": "The wind is picking up strangely %s...", "arrive": "A fierce gale is tearing through the land!"},
	"eclipse": {"kind": "clear", "strength": 0.0, "darkness": 0.45, "overlay": Color(0.25, 0.1, 0.35, 0.15),
		"window": "day", "omen": "The sun seems to be dimming %s...", "arrive": "The sun has been eclipsed!"},
	"jetstream": {"kind": "storm", "strength": 0.6, "wind": 2.8, "lightning": 2.0,
		"overlay": Color(0.1, 0.4, 0.3, 0.1), "window": "any",
		"omen": "Thunder rolls high above the clouds %s...", "arrive": "A tempest roars across the sky!"}}

const AROUND := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
	Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]

var world: Node
var omen_shown := {}
var arrive_shown := {}
var check_timer := 0.0

func configure(owner_world: Node) -> void:
	world = owner_world

# ---------- Sites (worked out before the island's tiles are drawn) ----------

static func _roll(seed_text: String) -> int:
	return absi(hash(seed_text))

## Picks this island's sites and dresses them. Same island, same sites.
static func plan_sites(owner_world: Node) -> void:
	var exact = owner_world.get("exact_world")
	if exact == null:
		return
	var seed_text := str(owner_world.get("world_seed")) + "|" + str(exact.spawn_cell)
	var wanted := {}
	for species in LEGENDS:
		if species in HELD_BACK:
			continue
		if _roll(seed_text + "|site|" + species) % 1000 < SITE_PERMILLE:
			wanted[species] = String(LEGENDS[species][0])
	var sites := {}
	if not wanted.is_empty():
		# Walkable cells by biome, gathered once.
		var by_biome := {}
		for tile in exact.tile_list():
			if tile == null or tile.is_water or tile.is_lava or tile.is_solid or tile.is_ledge:
				continue
			if not tile.name_upper.is_empty() or "tidal" in tile.name:
				continue
			var cell: Vector2i = tile.position / 16
			var biome := String(owner_world.biome_at(cell))
			if not by_biome.has(biome):
				by_biome[biome] = []
			by_biome[biome].append(cell)
		var species_list := wanted.keys()
		species_list.sort()
		for species in species_list:
			var site_type := String(wanted[species])
			var pool: Array = []
			for biome in SITE_BIOMES.get(site_type, []):
				pool.append_array(by_biome.get(biome, []))
			if pool.is_empty():
				continue
			var start := _roll(seed_text + "|pick|" + species)
			var best = null
			for attempt in range(mini(400, pool.size())):
				var cell: Vector2i = pool[(start + attempt * 7919) % pool.size()]
				var far := true
				for other in sites.values():
					if (Vector2(other) - Vector2(cell)).length() < MIN_SITE_GAP:
						far = false
						break
				if far and _fits(exact, site_type, cell):
					best = cell
					break
			if best != null:
				sites[species] = best
				_dress(exact, site_type, best)
	owner_world.set_meta("creature_legend_sites", sites)
	if not sites.is_empty():
		print("Creature legends: %d site(s) on this island: %s" % [sites.size(), ", ".join(PackedStringArray(sites.keys()))])

static func _count(exact, cell: Vector2i, radius: int, test: Callable) -> int:
	var n := 0
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			var tile = exact.tile_at(cell + Vector2i(x, y))
			if test.call(tile):
				n += 1
	return n

static func _fits(exact, site_type: String, cell: Vector2i) -> bool:
	var water := func(tile): return tile == null or tile.is_water
	var walkable := func(tile): return tile != null and not tile.is_water and not tile.is_lava and not tile.is_solid and not tile.is_ledge
	match site_type:
		"sea_cape", "dark_isle", "moon_isle":
			# The tip of a headland: water on most sides.
			return _count(exact, cell, 2, water) >= 13 and _count(exact, cell, 1, walkable) >= 4
		"crater":
			return _count(exact, cell, 3, func(tile): return tile != null and tile.is_lava) >= 3
		"lake", "river", "oasis":
			return _count(exact, cell, 2, water) >= 4 and _count(exact, cell, 1, walkable) >= 5
		"peak", "dune", "snowfield", "savanna":
			return _count(exact, cell, 3, walkable) >= 40
		"gracidea", "meadow":
			return _count(exact, cell, 2, func(tile): return tile != null and not tile.is_solid and not tile.is_water and tile.name_upper.is_empty() and (tile.name.begins_with("green") or tile.name.begins_with("flower"))) >= 22
		"grove":
			return _count(exact, cell, 2, func(tile): return tile != null and (tile.is_solid or not tile.name_upper.is_empty())) >= 10 and _count(exact, cell, 1, walkable) >= 5
	return _count(exact, cell, 1, walkable) >= 6

## Gives some sites their look.
static func _dress(exact, site_type: String, cell: Vector2i) -> void:
	var ground := ""
	var radius := 0
	match site_type:
		"gracidea":
			ground = "flower4"
			radius = 3
		"dark_isle":
			ground = "green12"
			radius = 3
		_:
			return
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if Vector2(x, y).length() > float(radius) + 0.4:
				continue
			var tile = exact.tile_at(cell + Vector2i(x, y))
			if tile == null or tile.is_water or tile.is_lava or tile.is_solid or tile.is_ledge:
				continue
			if not tile.name_upper.is_empty() or "tidal" in tile.name:
				continue
			if site_type == "gracidea" and not (tile.name.begins_with("green") or tile.name.begins_with("flower")):
				continue
			tile.set_names(ground, "")

# ---------- Calendar ----------

func _state() -> Dictionary:
	var progress: Dictionary = world.event_progress
	if not progress.has(SAVE_KEY):
		progress[SAVE_KEY] = {}
	return progress[SAVE_KEY]

static func caught(owner_world: Node, species: String) -> bool:
	return bool(owner_world.event_progress.get("rare_legendaries_captured", {}).get(species, false))

func _day() -> int:
	return int(floor(float(world.get("world_elapsed_seconds")) / DAY_SECONDS))

func _hours() -> float:
	var day_fraction := fmod(float(world.get("world_elapsed_seconds")), DAY_SECONDS) / DAY_SECONDS
	return fmod(6.0 + day_fraction * 24.0, 24.0)

## Is `day` one of this legendary's event days?
func _event_day(species: String, day: int) -> bool:
	var record: Dictionary = _state().get(species, {})
	if int(record.get("offered_day", -999)) + 1 == day:
		return true
	if int(record.get("forced_day", -999)) == day:
		return true
	var failed := int(record.get("failed_day", -999))
	if day < failed + RETRY_DAYS:
		return false
	var seed_text := str(world.get("world_seed")) + "|" + species
	return _roll(seed_text + "|day|" + str(day)) % EVENT_DAYS == 0

func _event_kind(species: String, day: int) -> String:
	var options: Array = LEGENDS[species][1]
	return String(options[_roll(str(world.get("world_seed")) + species + str(day)) % options.size()])

func _in_window(window: String) -> bool:
	var h := _hours()
	match window:
		"day": return h >= 8.0 and h < 18.0
		"night": return h >= 20.0 or h < 4.0
	return true

static func _direction_word(from: Vector2i, to: Vector2i) -> String:
	var d := Vector2(to - from)
	if d.length() < 6.0:
		return "nearby"
	var angle := rad_to_deg(atan2(d.y, d.x))
	var names := ["to the east", "to the southeast", "to the south", "to the southwest",
		"to the west", "to the northwest", "to the north", "to the northeast"]
	return names[posmod(int(round(angle / 45.0)), 8)]

# ---------- Every frame ----------

func _process(delta: float) -> void:
	if world == null or not is_instance_valid(world) or not bool(world.get("generated")):
		return
	var weather = world.get_node_or_null("WorldEnvironmentSystem/RandomWorldWeather")
	var sites: Dictionary = world.get_meta("creature_legend_sites", {})
	if sites.is_empty() or String(world.get("active_area_id")) != "OVERWORLD" or bool(world.get("restoring_saved_tiles")):
		if weather != null: weather.set("special", {})
		return
	check_timer -= delta
	if check_timer > 0.0:
		return
	check_timer = 0.5
	var player: Vector2i = world.call("_player_cell")
	var day := _day()
	var special := {}
	for species in sites:
		var site: Vector2i = sites[species]
		var distance := (Vector2(site) - Vector2(player)).length()
		var present := _present_id(species)
		if caught(world, species):
			continue
		var event_today := _event_day(species, day)
		var kind := _event_kind(species, day)
		var look: Dictionary = EVENTS[kind]
		var active: bool = event_today and _in_window(String(look.window))
		if active and distance <= EVENT_RADIUS:
			special = look.duplicate()
			special["fade"] = clampf(1.0 - (distance - EVENT_RADIUS * 0.6) / (EVENT_RADIUS * 0.4), 0.0, 1.0)
			var key := "%s@%d" % [species, day]
			if not arrive_shown.has(key):
				arrive_shown[key] = true
				_say(String(look.arrive))
			if distance <= APPEAR_RADIUS and present < 0 and int(_state().get(species, {}).get("appeared_day", -999)) != day:
				_appear(species, site, day)
		elif not active and present >= 0 and _can_leave():
			# The event is over: it is gone again (until its next event).
			world.call("_remove_wild_pokemon", present)
		if not event_today and _event_day(species, day + 1) and distance <= OMEN_RADIUS:
			var omen_kind := _event_kind(species, day + 1)
			var omen_look: Dictionary = EVENTS[omen_kind]
			var key := "%s@%d" % [species, day]
			if not omen_shown.has(key):
				omen_shown[key] = true
				_say(String(omen_look.omen) % _direction_word(player, site))
			if special.is_empty() and distance <= EVENT_RADIUS:
				special = {"kind": String(omen_look.kind), "strength": minf(0.4, float(omen_look.strength)),
					"overlay": omen_look.get("overlay", Color(0, 0, 0, 0)), "fade": 0.5}
		_check_offering(species, site, day)
	if weather != null:
		weather.set("special", special)

func _can_leave() -> bool:
	var main = world.get_parent()
	return bool(world.get("gameplay_enabled")) and not bool(main.get("battle_active"))

func _say(text: String) -> void:
	if world.has_signal("world_message"):
		world.emit_signal("world_message", text)

func _present_id(species: String) -> int:
	for wild_id in world.wild_pokemon:
		var record: Dictionary = world.wild_pokemon[wild_id]
		if String(record.get("species", "")) == species and record.get("source_record", {}).has("legend_site"):
			return int(wild_id)
	return -1

func _appear(species: String, site: Vector2i, day: int) -> void:
	var spot = null
	for radius in range(0, 4):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if spot != null or maxi(absi(x), absi(y)) != radius:
					continue
				var cell := site + Vector2i(x, y)
				if cell == world.call("_player_cell") or not world.call("_pokemon_can_enter", species, cell):
					continue
				if world.built_structures.has(cell) or world.wild_eggs.has(cell) or world.deployed_pokemon.has(cell) or int(world.call("_wild_id_at_cell", cell)) >= 0:
					continue
				spot = cell
	if spot == null:
		return
	var level := int(LEGENDS[species][3])
	world.call("_add_wild_pokemon", species, level, spot, "ANYWHERE", 0,
		{"rare_legendary": species, "legend_site": [site.x, site.y]})
	var record: Dictionary = _state().get(species, {})
	record["appeared_day"] = day
	_state()[species] = record

## A failed encounter (it fainted, or you blacked out).
static func failed(owner_world: Node, species: String) -> void:
	if not LEGENDS.has(species):
		return
	var progress: Dictionary = owner_world.event_progress
	if not progress.has(SAVE_KEY):
		progress[SAVE_KEY] = {}
	var record: Dictionary = progress[SAVE_KEY].get(species, {})
	record["failed_day"] = int(floor(float(owner_world.get("world_elapsed_seconds")) / DAY_SECONDS))
	record.erase("offered_day")
	progress[SAVE_KEY][species] = record

## An offering of the legendary's item dropped at its site after a failure
## brings its event back the next day.
func _check_offering(species: String, site: Vector2i, day: int) -> void:
	var record: Dictionary = _state().get(species, {})
	if not record.has("failed_day") or int(record.get("offered_day", -999)) >= day:
		return
	var items = world.call("dropped_items")
	if items == null:
		return
	var wanted := String(LEGENDS[species][2])
	for key in items.records.keys():
		var drop: Dictionary = items.records[key]
		if String(drop.get("item", "")) != wanted or int(drop.get("amount", 0)) < OFFER_COUNT:
			continue
		var at := Vector2i(int(drop.get("x", 0)), int(drop.get("y", 0)))
		if (Vector2(at) - Vector2(site)).length() > 3.0:
			continue
		items.records.erase(key)
		items.rebuild()
		record["offered_day"] = day
		_state()[species] = record
		_say("The offering vanished... Something will come tomorrow.")
		return

## For the test overlay: start this island's next site event today.
func force_next(index: int) -> String:
	var sites: Dictionary = world.get_meta("creature_legend_sites", {})
	if sites.is_empty():
		return "No legend sites on this island"
	var names := sites.keys()
	names.sort()
	var species := String(names[posmod(index, names.size())])
	var record: Dictionary = _state().get(species, {})
	record["forced_day"] = _day()
	record.erase("appeared_day")
	_state()[species] = record
	arrive_shown.clear()
	return species

static func site_label(species: String) -> String:
	if not LEGENDS.has(species):
		return ""
	return String(SITE_NAMES.get(String(LEGENDS[species][0]), "???"))
