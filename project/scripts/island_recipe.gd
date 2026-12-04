extends RefCounted

## Creature Game: what kind of island a seed makes. Every island used to get
## the same recipe (a volcano under a snow cap, one desert, the mansion, a Regi
## cave, ruins and an oasis). Now each seed picks an island type, and the type
## decides which biomes, landmarks, side islets and sea channels it gets.
##
## The choice uses its own random stream (from the seed), never the
## generator's, and is stored with the cached island. Islands cached before
## this existed have no recipe and load as they were ("classic", all biomes).

const VERSION := 1

## type: [weight, label]
const TYPES := {
	"classic": [20, "MIXED ISLAND"],
	"volcanic": [12, "VOLCANIC ISLAND"],
	"frozen": [12, "FROZEN ISLAND"],
	"desert": [10, "DESERT ISLAND"],
	"jungle": [12, "JUNGLE ISLAND"],
	"lakeland": [10, "LAKE ISLAND"],
	"archipelago": [16, "ARCHIPELAGO"],
	# Several separate islands with open ocean between them (noise generator
	# only). Weight 0: never drawn by the type roll; ISLES_PERCENT picks it.
	"isles": [0, "ISLAND CHAIN"],
}

## Chance (percent) of each optional landmark per island type.
const LANDMARK_ODDS := {
	"classic": {"mansion": 50, "regi": 50, "ruins": 70, "oasis": 70},
	"volcanic": {"mansion": 35, "regi": 55, "ruins": 60, "oasis": 40},
	"frozen": {"mansion": 40, "regi": 60, "ruins": 0, "oasis": 0},
	"desert": {"mansion": 35, "regi": 45, "ruins": 100, "oasis": 100},
	"jungle": {"mansion": 50, "regi": 40, "ruins": 0, "oasis": 0},
	"lakeland": {"mansion": 50, "regi": 40, "ruins": 0, "oasis": 0},
	"archipelago": {"mansion": 40, "regi": 45, "ruins": 60, "oasis": 60},
	"isles": {"mansion": 50, "regi": 55, "ruins": 60, "oasis": 60},
}

## Chance (percent) of each painted region per type: swamp, haunted forest,
## fairy forest, flower meadow, ruined city (island_features.gd REGIONS).
## Desert islands also turn their savanna into dunes.
const REGION_ODDS := {
	"classic": [25, 25, 15, 25, 15], "volcanic": [0, 20, 0, 10, 20],
	"frozen": [0, 15, 0, 0, 15], "desert": [10, 10, 0, 10, 35],
	"jungle": [70, 15, 30, 30, 10], "lakeland": [60, 25, 25, 40, 10],
	"archipelago": [25, 20, 15, 25, 15],
	"isles": [25, 20, 20, 25, 15],
}
const REGION_KINDS := ["swamp", "haunted", "fairy", "meadow", "city"]

static func _rng(seed_value: int, salt: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([absi(seed_value), salt, VERSION])
	return rng

## Island shape generator for new islands: "noise" (island_noise_generator.gd)
## or "blotch" (the original source_island_generator.gd). Cached islands are
## never regenerated, so switching only affects islands not built yet. The
## POKEWILDS_ISLAND_SHAPE environment variable or force_shape overrides it.
const DEFAULT_SHAPE := "noise"
## Percent of noise islands that are island chains ("isles").
const ISLES_PERCENT := 10
static var force_shape := ""

static func shape() -> String:
	if force_shape in ["noise", "blotch"]: return force_shape
	var from_env := OS.get_environment("POKEWILDS_ISLAND_SHAPE")
	if from_env in ["noise", "blotch"]: return from_env
	return DEFAULT_SHAPE

## Test tools: every new island gets this type when set.
static var force_type := ""
## Test tools: island chains get this many landmasses when set (2-7).
static var force_landmasses := 0
## Test tools: every new island gets a swamp and a haunted forest.
static var force_regions := false
## Test tools: these islets are added to every new island.
static var force_islets: Array = []

## Landmarks an island must have (seed -> ["mansion", ...]): the grid
## rotation in creature_archipelago.gd fills this in when it works out an
## island's seed. Desert landmarks only apply to islands with a desert.
static var landmark_hints := {}

## Big landmasses (creature_archipelago.gd): seed -> {type, join, edges,
## offset, span}. join lists the sides ("L", "R", "U", "D") where the land runs
## on into the next grid cell across a narrow strait; edges holds a seed per
## shared side so both coasts of the strait follow the same line; offset and
## span place this piece within the whole landmass (climate gradients).
static var landmass_hints := {}

static func for_seed(seed_value: int, _size_index: int = 1) -> Dictionary:
	var recipe := _for_seed(seed_value)
	var landmass: Dictionary = landmass_hints.get(seed_value, {})
	if not landmass.is_empty():
		recipe = make(String(landmass.get("type", "classic")), seed_value)
		recipe.landmass = landmass.duplicate(true)
		recipe.label = String(recipe.label).replace(" ISLAND", "") + " MAINLAND"
		# The strait sides are open water the islets would block.
		recipe.islets = recipe.islets.filter(func(kind): return kind not in ["sandbar", "rock", "iceberg", "volcano"])
	for landmark in landmark_hints.get(seed_value, []):
		if landmark in ["ruins", "oasis"] and not bool(recipe.desert):
			continue
		if recipe.has(landmark):
			recipe[landmark] = true
	return recipe

static func _for_seed(seed_value: int) -> Dictionary:
	if not force_type.is_empty() and TYPES.has(force_type):
		return make(force_type, seed_value)
	var rng := _rng(seed_value, "recipe")
	var total := 0
	for type in TYPES: total += int(TYPES[type][0])
	var roll := rng.randi_range(0, total - 1)
	var type := "classic"
	for candidate in TYPES:
		roll -= int(TYPES[candidate][0])
		if roll < 0:
			type = candidate
			break
	# Island chains come from their own roll, so every other type keeps the
	# recipe it had for its seed (and blotch islands never get one).
	if shape() == "noise" and _rng(seed_value, "isles").randi_range(0, 99) < ISLES_PERCENT:
		type = "isles"
	return make(type, seed_value, rng)

## Recipe for a given type (tests and the debug menu use this directly).
static func make(type: String, seed_value: int, rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null: rng = _rng(seed_value, "recipe:" + type)
	var recipe := {
		"version": VERSION, "type": type, "label": String(TYPES.get(type, [0, "ISLAND"])[1]),
		"seed": absi(seed_value),
		"shape": shape(),
		"desert": true, "desert_scale": 1.0,
		"volcano": true, "volcano_scale": 1.0,
		# cap: snow around the peak; wide: a big snowfield; none: green
		# mountain top; ash: volcanic ash instead of snow.
		"snow": "cap", "snow_scale": 1.0,
		"lake_odds": 5,
		"mountains": true,
		"channels": 0,
		# Separate landmasses on the map (noise generator; "isles" has 2-7).
		"landmasses": 1,
		"islets": [],
		"climate": "",
	}
	match type:
		"volcanic":
			recipe.desert = rng.randf() < 0.5
			recipe.volcano_scale = 1.5
			recipe.snow = "ash"
			recipe.lake_odds = 7
			recipe.islets = _islets(rng, ["volcano", "volcano", "rock", "sandbar"], 2, 4)
		"frozen":
			recipe.desert = false
			recipe.volcano = false
			recipe.snow = "wide"
			recipe.snow_scale = 1.6
			recipe.climate = "frozen"
			recipe.islets = _islets(rng, ["iceberg", "iceberg", "iceberg", "rock"], 4, 8)
		"desert":
			recipe.desert_scale = 2.0
			recipe.mountains = rng.randf() < 0.6
			recipe.volcano = rng.randf() < 0.5
			recipe.snow = "none"
			recipe.lake_odds = 9
			recipe.islets = _islets(rng, ["sandbar", "sandbar", "rock", "volcano"], 1, 3)
		"jungle":
			recipe.desert = false
			recipe.mountains = rng.randf() < 0.5
			recipe.volcano = rng.randf() < 0.4
			recipe.snow = "none"
			recipe.lake_odds = 3
			recipe.climate = "tropical"
			recipe.islets = _islets(rng, ["sandbar", "sandbar", "rock", "volcano"], 2, 4)
		"lakeland":
			recipe.desert = false
			recipe.volcano = rng.randf() < 0.3
			recipe.mountains = rng.randf() < 0.6
			recipe.snow = "cap" if rng.randf() < 0.3 else "none"
			recipe.lake_odds = 2
			recipe.islets = _islets(rng, ["sandbar", "rock"], 1, 3)
		"archipelago":
			recipe.desert = rng.randf() < 0.5
			recipe.volcano = rng.randf() < 0.6
			recipe.snow = "cap" if rng.randf() < 0.35 else "none"
			recipe.mountains = rng.randf() < 0.55
			recipe.channels = rng.randi_range(2, 4)
			recipe.islets = _islets(rng, ["sandbar", "rock", "volcano", "iceberg", "sandbar"], 3, 6)
		"isles":
			recipe.landmasses = rng.randi_range(2, 7)
			if force_landmasses >= 2: recipe.landmasses = clampi(force_landmasses, 2, 7)
			recipe.desert = rng.randf() < 0.6
			recipe.volcano = rng.randf() < 0.5
			recipe.mountains = rng.randf() < 0.7
			recipe.snow = "cap" if rng.randf() < 0.35 else "none"
			recipe.islets = _islets(rng, ["sandbar", "rock", "volcano", "iceberg", "sandbar"], 2, 5)
		_:
			recipe.mountains = rng.randf() < 0.65
			recipe.snow = "cap" if rng.randf() < 0.5 else "none"
			recipe.islets = _islets(rng, ["sandbar", "rock", "volcano", "iceberg"], 0, 3)
	# Legendary islets (per mille per island). Rare: about one island in four
	# has one, and the type makes some likelier (Mew in jungles, Kyogre and
	# Lugia round archipelagos, Groudon and Moltres on volcanoes, Articuno on
	# frozen islands).
	var legend_odds := {
		"faraway": 100 if type == "jungle" else 35, "spear": 22,
		"distortion": 45 if type == "frozen" else 22, "origin": 8,
		"sky": 18, "abyss": 30 if type in ["archipelago", "isles"] else 12,
		"magma": 40 if type == "volcanic" else 12, "frost": 40 if type == "frozen" else 10,
		"storm": 14, "ember": 30 if type == "volcanic" else 10, "bell": 12,
		"whirl": 30 if type in ["archipelago", "isles"] else 12, "lunar": 12,
		"nightmare": 12, "triangle": 8,
	}
	for kind in legend_odds:
		if rng.randi_range(0, 999) < int(legend_odds[kind]):
			recipe.islets.append(kind)
	var odds: Dictionary = LANDMARK_ODDS.get(type, LANDMARK_ODDS.classic)
	for landmark in ["mansion", "regi", "ruins", "oasis"]:
		recipe[landmark] = rng.randi_range(0, 99) < int(odds[landmark])
	# New regions: a swamp around a wooded lake, a haunted forest in the deep
	# forest (island_features.gd apply_regions).
	var region_odds: Array = REGION_ODDS.get(type, REGION_ODDS.classic)
	for i in REGION_KINDS.size():
		recipe[REGION_KINDS[i]] = rng.randi_range(0, 99) < int(region_odds[i])
	recipe["dunes"] = type == "desert"
	recipe.islets.append_array(force_islets)
	if force_regions:
		for kind in REGION_KINDS: recipe[kind] = true
	if not recipe.desert:
		recipe.ruins = false
		recipe.oasis = false
	# The volcano and the snow cap sit on the mountain.
	if not recipe.mountains:
		recipe.volcano = false
		recipe.snow = "none"
	return recipe

static func _islets(rng: RandomNumberGenerator, kinds: Array, low: int, high: int) -> Array:
	var out := []
	for i in rng.randi_range(low, high):
		out.append(kinds[rng.randi_range(0, kinds.size() - 1)])
	return out

## Biomes the validator can expect from this recipe. Classic keeps the full
## list; the others only what every island has.
static func required_biomes(recipe: Dictionary) -> Array:
	if recipe.is_empty():
		return ["forest", "deep_forest", "wooded_lake", "savanna", "desert", "graveyard", "mountain", "tundra", "volcano", "beach", "oasis"]
	var mountains := bool(recipe.get("mountains", true))
	if recipe.get("type", "classic") == "classic":
		var full := ["forest", "deep_forest", "wooded_lake", "savanna", "desert", "graveyard", "beach"]
		if mountains: full.append("mountain")
		if mountains and String(recipe.get("snow", "cap")) != "none": full.append("tundra")
		if bool(recipe.get("oasis", true)): full.append("oasis")
		if bool(recipe.get("volcano", true)): full.append("volcano")
		return full
	var out := ["forest", "beach"]
	if mountains: out.append("mountain")
	if bool(recipe.get("desert", true)): out.append("desert")
	if bool(recipe.get("volcano", true)): out.append("volcano")
	return out

## Landmark counts the validator expects (mine = desert ruins, fossil_lab = oasis).
static func expected_landmarks(recipe: Dictionary) -> Dictionary:
	if recipe.is_empty():
		return {"mansion": 1, "regi": 1, "mine": 1, "fossil_lab": 1}
	return {
		"mansion": 1 if bool(recipe.get("mansion", true)) else 0,
		"regi": 1 if bool(recipe.get("regi", true)) else 0,
		"mine": 1 if bool(recipe.get("ruins", true)) else 0,
		"fossil_lab": 1 if bool(recipe.get("oasis", true)) else 0,
	}
