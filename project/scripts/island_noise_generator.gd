extends "res://scripts/source_island_generator.gd"

## Creature Game (experimental): noise-shaped islands.
##
## The original generator grows an island from a random mountain skeleton and
## recursive blotches. This one decides the layout from noise instead:
##   * a fractal heightmap (FastNoiseLite, domain-warped) minus a radial
##     falloff gives the coastline; only the main landmass is kept (the
##     archipelago also keeps its large side islands),
##   * the highest inland ground becomes the mountain, with terrace levels from
##     the height and its distance to the mountain's edge,
##   * moisture and temperature noise pick the lowland biomes (desert, savanna,
##     wooded lake, tundra, forest / deep forest, beaches),
##   * ridged noise draws rivers.
## Every tile is still made by the original tile makers (_make_island_tile,
## _make_desert_tile, ...), so decorations, routes, spawns, the forest maze and
## everything after generate_surface (landmarks, shores, regions, islets,
## validation) work unchanged. Landmarks get placement rules that suit the
## noise terrain (deep inside the desert / deep forest).
##
## Selected by the recipe key "shape" ("noise" or "blotch", island_recipe.gd).

const IslandNoiseFeatures = preload("res://scripts/island_features.gd")

const STEPS4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## Per island type: [noise amplitude, frequency scale, falloff, mountain share,
## desert share, savanna share, wooded-lake share, river half-width (cells), centre bump]
const SHAPES := {
	"classic": [0.50, 1.00, 1.00, 0.10, 0.16, 0.14, 0.07, 1.6, 0.10],
	"volcanic": [0.45, 1.10, 1.05, 0.17, 0.12, 0.12, 0.04, 1.2, 0.30],
	"frozen": [0.50, 1.00, 1.00, 0.14, 0.00, 0.06, 0.05, 1.3, 0.10],
	"desert": [0.45, 0.90, 1.00, 0.08, 0.42, 0.18, 0.03, 1.0, 0.10],
	"jungle": [0.55, 1.20, 0.95, 0.09, 0.00, 0.06, 0.12, 2.0, 0.10],
	"lakeland": [0.50, 1.00, 1.00, 0.08, 0.00, 0.08, 0.20, 2.2, 0.10],
	"archipelago": [0.80, 1.60, 0.85, 0.09, 0.12, 0.12, 0.07, 1.4, 0.05],
	# Dec 8 types (island_recipe.gd NEW_TYPES).
	"hotspot": [0.40, 1.30, 1.00, 0.16, 0.10, 0.10, 0.05, 1.2, 0.35],
	"arc": [0.40, 1.40, 1.00, 0.30, 0.00, 0.06, 0.04, 1.0, 0.40],
	"atoll": [0.25, 2.00, 1.00, 0.00, 0.00, 0.10, 0.00, 0.0, 0.00],
	"caldera": [0.40, 1.10, 1.00, 0.16, 0.10, 0.12, 0.04, 1.2, 0.10],
	"fjordland": [0.55, 1.10, 0.95, 0.30, 0.00, 0.04, 0.10, 1.8, 0.15],
	"barrier": [0.45, 0.90, 1.00, 0.06, 0.12, 0.14, 0.12, 2.2, 0.05],
	"karst": [0.50, 1.20, 1.00, 0.10, 0.00, 0.08, 0.08, 1.6, 0.10],
	"twin": [0.50, 1.00, 1.00, 0.10, 0.16, 0.14, 0.07, 1.6, 0.12],
}

# Grid: cell (i, j) is the tile at ((i - _g) * 16, (j - _g) * 16).
var _g := 0
var _n := 0
var _r := 0.0
var _height := PackedFloat32Array()
var _moist := PackedFloat32Array()
var _temp := PackedFloat32Array()
var _land := PackedByteArray()
var _coast := PackedInt32Array()
var _mountain := PackedByteArray()
var _kind := PackedByteArray()
var _params: Array = []
var _base_seed := 0
## Landmass centres (cells) and radii; one for an ordinary island.
var _centers: Array[Vector2] = []
var _radii: Array[float] = []
## Island chains: open ocean (cells) kept between landmasses.
var _gap := 0.0
## Dec 8 types: per-landmass age (hotspot chains: 0 young .. 1 old; lowers
## the central peak), the landmass drawn as an atoll ring (-1 none), cells
## that must carry a volcano (the caldera's cone), the caldera's breach
## angle, and the twin islands' axis (warm, dry end first).
var _ages: Array[float] = []
var _ring_landmass := -1
var _volcano_sites: Array[Vector2i] = []
var _breach_angle := 0.0
var _twin_axis := Vector2.ZERO
## Desert / deep forest interior depth (cells to the biome's edge), for the
## landmark placement rules.
var _desert_depth: Dictionary = {}
var _deep_depth: Dictionary = {}
## River water cells (positions), the only water bridges may cross.
var _river: Dictionary = {}
## Mountain terrace level by tile position (0 at the rim).
var _mountain_level: Dictionary = {}
## The island's wet side (unit vector); the prevailing wind blows from it.
var _wet_dir := Vector2.RIGHT
# Big landmass piece (recipe.landmass): sides where the land runs on across a
# strait into the next grid cell.
var _join: Array[Vector2i] = []
const JOIN_DIRS := {"L": Vector2i.LEFT, "R": Vector2i.RIGHT, "U": Vector2i.UP, "D": Vector2i.DOWN}
## Sea between the grid edge and the coast on a joined side (cells): the map
## ends STRAIT_MARGIN cells past the grid, the coast wobbles STRAIT_SHORE
## cells inside it, so the strait is 2 * (margin + shore) cells wide.
const STRAIT_MARGIN := 3
const STRAIT_SHORE := Vector2(2.0, 11.0)

## Rain shadow: how fast a mountain's shadow fades per cell downwind, how
## much moisture full shadow removes, and the windward boost.
const SHADOW_DECAY := 0.965
const SHADOW_FULL := 10.0
const SHADOW_DRY := 0.45
const WINDWARD_DECAY := 0.92
const WINDWARD_FULL := 6.0
const WINDWARD_WET := 0.20

## River deltas: within DELTA_REACH cells of the sea a river widens up to
## (1 + DELTA_FAN) times.
## River half-width (cells) = type value * RIVER_WIDTH_SCALE + RIVER_WIDTH_ADD,
## varying by +-RIVER_WOBBLE.
const RIVER_WIDTH_SCALE := 1.4
const RIVER_WIDTH_ADD := 1.0
const RIVER_WOBBLE := 0.3
const DELTA_REACH := 14
const DELTA_FAN := 1.5
## Lakes: lake noise above LAKE_LOW is water, above LAKE_ISLE an island.
const LAKE_LOW := 0.28
const LAKE_ISLE := 0.50
const LAKE_MIN_CELLS := 120
const LAKE_FOREST_PENALTY := 0.12
## Mountain streams: at most STREAMS_MAX per island, STREAM_SPACING tiles
## apart, up to STREAM_MAX_LENGTH tiles long, ending STREAM_POOL tiles past
## the top waterfall.
const STREAMS_MAX := 6
const STREAM_SPACING := 30
const STREAM_MAX_LENGTH := 40
## Cells from one mountain cliff to the next (was 2 before Dec 9).
const TERRACE_STEP := 5
const STREAM_POOL := 3
const STREAM_TURNS := 3
## Sea distance field reach (tiles from land); ocean further out counts as
## open sea (distance 0) for atolls.
const SEA_DISTANCE_MAX := 28
## Sandbars: drawn 2 tiles wide, ending this many tiles off the coast, where
## their noise is high.
const SANDBAR_DISTANCE := 7
const SANDBAR_NOISE := 0.45
const SANDBAR_MIN_CELLS := 20
## Atolls per island type.
const ATOLLS := {"archipelago": 3, "isles": 2, "classic": 1, "lakeland": 1}
## Tide pools per island (rock-rimmed puddles on beach sand near the sea).
const TIDE_POOLS := {"frozen": 3, "volcanic": 4, "archipelago": 10, "isles": 10}
const TIDE_POOLS_DEFAULT := 7
const TIDE_POOL_SPACING := 14
## Hot springs (hot_spring1, 5x4 tiles) on flat upper terraces, HOT_SPRING_SPACING
## tiles apart.
const HOT_SPRING_SIZE := Vector2i(5, 4)
const HOT_SPRING_SPACING := 40

enum { K_WATER, K_SHORE, K_BEACH, K_FOREST, K_DEEP, K_DESERT, K_SAVANNA, K_LAKE, K_TUNDRA, K_MOUNTAIN }

func _idx(i: int, j: int) -> int:
	return j * _n + i

func _pos(i: int, j: int) -> Vector2i:
	return Vector2i((i - _g) * 16, (j - _g) * 16)

func _cell(position: Vector2i) -> Vector2i:
	return Vector2i(position.x / 16 + _g, position.y / 16 + _g)

func _inside(i: int, j: int) -> bool:
	return i >= 0 and j >= 0 and i < _n and j < _n

func _noise(seed_offset: int, frequency: float, octaves: int, kind := FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = _base_seed + seed_offset
	noise.noise_type = kind
	noise.frequency = frequency
	if octaves > 1:
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = octaves
	else:
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	return noise

## Dec 10: a cliff wall is drawn two cells tall below its edge (3/4 view),
## so nothing stands in those two cells: rocks, bushes and small trees
## there are cleared (big trees and ledges stay).
func _clear_below_cliffs() -> void:
	var cleared := 0
	for raw_tile in tiles_to_add.values():
		var tile := raw_tile as SourceTile
		var up := tile.name_upper.to_lower()
		if not up.begins_with("ledges3"): continue
		if not "s" in CliffFaces.exposure_of(up): continue
		for k in range(1, 3):
			var below := tiles_to_add.get(tile.position + Vector2i(0, 16 * k)) as SourceTile
			if below == null: continue
			var bu := below.name_upper.to_lower()
			if bu.is_empty() or bu.begins_with("ledges3") or bu.begins_with("grass") or bu.begins_with("flower") or bu == "soot1": continue
			below.set_names(below.name, "")
			pokemon_to_add.erase(below.position)
			cleared += 1
	print("Creature: cleared %d objects below cliff walls" % cleared)

func generate_surface() -> Dictionary:
	var t0 := Time.get_ticks_msec()
	tiles_to_add.clear()
	pokemon_to_add.clear()
	edges.clear()
	keystone_spawns.clear()
	trapinch_spawns.clear()
	bottom_mountain_layer.clear()
	mountain_tiles.clear()
	no_ice_here.clear()
	# Desert tiles are placed directly, never by the endpoint recursion.
	done_desert = 2
	num_sand_pits = 0
	var type := String(recipe.get("type", "classic"))
	_params = SHAPES.get(type, SHAPES.classic)
	_base_seed = random.next_int(1 << 30)
	_build_fields(type)
	if type == "fjordland":
		_cut_fjord_inlets()
	print("Creature timing:     noise fields %d ms" % (Time.get_ticks_msec() - t0)); t0 = Time.get_ticks_msec()
	if SourceTile.aborted(): return {}
	_classify(type)
	print("Creature timing:     classify %d ms" % (Time.get_ticks_msec() - t0)); t0 = Time.get_ticks_msec()
	if SourceTile.aborted(): return {}
	var lists := _paint_lowlands(type)
	print("Creature timing:     lowlands %d ms" % (Time.get_ticks_msec() - t0)); t0 = Time.get_ticks_msec()
	if SourceTile.aborted(): return {}
	if _wants("mountains"):
		_build_mountain()
		for position in mountain_tiles:
			pokemon_to_add.erase(position)
	print("Creature timing:     mountain %d ms" % (Time.get_ticks_msec() - t0)); t0 = Time.get_ticks_msec()
	if SourceTile.aborted(): return {}
	_add_beaches_below_mountain_cliffs()
	var desert_tiles: Array[SourceTile] = []
	var deep_forest_tiles: Array[SourceTile] = []
	var forest_tiles: Array[SourceTile] = []
	var maximum_position := origin
	var minimum_position := origin
	for raw_tile in tiles_to_add.values():
		var tile := raw_tile as SourceTile
		maximum_position.x = maxi(maximum_position.x, tile.position.x)
		maximum_position.y = maxi(maximum_position.y, tile.position.y)
		minimum_position.x = mini(minimum_position.x, tile.position.x)
		minimum_position.y = mini(minimum_position.y, tile.position.y)
		if mountain_tiles.has(tile.position):
			continue
		if "desert" in tile.name:
			desert_tiles.append(tile)
		elif tile.biome == "deep_forest":
			deep_forest_tiles.append(tile)
		elif tile.route_belongs_to != null and tile.route_belongs_to.name == "forest1":
			forest_tiles.append(tile)
	_measure_depths(desert_tiles, deep_forest_tiles)
	_place_graveyards(deep_forest_tiles)
	if not keystone_spawns.is_empty():
		var position := keystone_spawns[random.next_int(keystone_spawns.size())]
		var old_tile := tiles_to_add.get(position) as SourceTile
		var keystone := SourceTile.new("green12", position, "odd_keystone2", true, old_tile.route_belongs_to if old_tile != null else null)
		keystone.biome = "graveyard"
		tiles_to_add[position] = keystone
	_carve_rivers()
	_build_lakes()
	_build_mountain_streams()
	_build_hot_springs(type)
	_build_geysers()
	print("Creature timing:     graveyard + rivers %d ms" % (Time.get_ticks_msec() - t0)); t0 = Time.get_ticks_msec()
	if SourceTile.aborted(): return {}
	if not recipe.is_empty():
		IslandNoiseFeatures.apply(self, desert_tiles, deep_forest_tiles, forest_tiles, minimum_position, maximum_position)
	_build_mesas()
	_build_calderas(type)
	_bridge_rivers()
	var tq := Time.get_ticks_msec()
	var before_ocean := tiles_to_add.size()
	if _join.is_empty():
		_fill_source_ocean(minimum_position, maximum_position)
	else:
		_fill_landmass_ocean()
	_build_sea_features(before_ocean, type)
	_build_tide_pools(type)
	_build_fjords(type)
	print("Creature timing:       ocean fill %d ms" % (Time.get_ticks_msec() - tq)); tq = Time.get_ticks_msec()
	if SourceTile.aborted(): return {}
	_ledgify_only("mountain4", "sand4", "beach")
	for raw_tile in tiles_to_add.values():
		var tile := raw_tile as SourceTile
		if tile.name_upper != "stalagmite1":
			continue
		tile.set_names("stalagmite1")
		if random.next_int(10) == 0:
			tile.set_names(tile.name, "tree6")
		elif random.next_int(10) == 0:
			tile.set_names(tile.name, "rock1")
		elif random.next_int(10) == 0:
			tile.set_names(tile.name, "rock1_color")
	_ledgify_only("stalagmite1", "mountain4", "beach")
	_clear_below_cliffs()
	for tile in desert_tiles:
		pokemon_to_add.erase(tile.position)
	for fence_rect in graveyard_fence_bounds:
		_style_graveyard_fence_group(tiles_to_add, fence_rect.position, fence_rect.position + fence_rect.size)
	print("Creature timing:     features + ocean %d ms" % (Time.get_ticks_msec() - t0))
	return {
		"tiles": tiles_to_add,
		"mountains": mountain_tiles,
		"pokemon": pokemon_to_add,
		"desert_tiles": desert_tiles,
		"deep_forest_tiles": deep_forest_tiles,
		"forest_tiles": forest_tiles,
		"bottom_left": bottom_left,
		"top_right": top_right,
		"endpoints": []
	}

## Ocean around a landmass piece. Its map covers the whole noise grid (not
## just the land), so every piece of the same size has the same map size and
## a crossing arrives at the matching point of the next piece; joined sides
## end STRAIT_MARGIN cells past the grid instead of the usual open sea.
func _fill_landmass_ocean() -> void:
	var low := Vector2i(-_g * 16, -_g * 16)
	var high := Vector2i((_n - 1 - _g) * 16, (_n - 1 - _g) * 16)
	var strait := STRAIT_MARGIN * 16
	var fill_minimum := low - Vector2i(strait if _join.has(Vector2i.LEFT) else 896, strait if _join.has(Vector2i.UP) else 896)
	var fill_maximum := high + Vector2i(strait if _join.has(Vector2i.RIGHT) else 896, strait if _join.has(Vector2i.DOWN) else 448)
	var boundary_min := low - Vector2i(strait if _join.has(Vector2i.LEFT) else 672, strait if _join.has(Vector2i.UP) else 672)
	var boundary_max := high + Vector2i(strait if _join.has(Vector2i.RIGHT) else 672, strait if _join.has(Vector2i.DOWN) else 336)
	var ocean_route := SourceRoute.new("ocean1", 40)
	for x in range(fill_minimum.x, fill_maximum.x + 1, 16):
		for y in range(fill_minimum.y, fill_maximum.y + 1, 16):
			var position := Vector2i(x, y)
			if tiles_to_add.has(position):
				continue
			var inside := position.x >= boundary_min.x and position.x <= boundary_max.x and position.y >= boundary_min.y and position.y <= boundary_max.y
			tiles_to_add[position] = SourceTile.new("water2_edge1" if y == fill_maximum.y and not _join.has(Vector2i.DOWN) else "water2", position, "", true, null if inside else ocean_route)
	bottom_left = fill_minimum
	top_right = fill_maximum

# --- Fields -----------------------------------------------------------------

func _build_fields(type: String) -> void:
	# Island radius in cells: about the size of the blotch islands.
	_r = float(radius) / 210.0
	_plan_landmasses()
	var landmass: Dictionary = recipe.get("landmass", {})
	_join.clear()
	for side in landmass.get("join", []):
		if JOIN_DIRS.has(side): _join.append(JOIN_DIRS[side])
	var reach := 0.0
	for index in _centers.size():
		reach = maxf(reach, _centers[index].length() + _radii[index] * 1.45)
	_g = int(ceil(reach))
	_n = 2 * _g + 1
	var count := _n * _n
	_height.resize(count)
	_moist.resize(count)
	_temp.resize(count)
	var amplitude: float = _params[0]
	var frequency: float = float(_params[1]) / (_r * 0.55)
	var falloff: float = _params[2]
	var bump: float = _params[8]
	var height_noise := _noise(1, frequency, 5)
	var warp_x := _noise(2, 1.0 / (_r * 0.9), 2)
	var warp_y := _noise(3, 1.0 / (_r * 0.9), 2)
	var moist_noise := _noise(4, 1.0 / (_r * 0.9), 3)
	var temp_noise := _noise(5, 1.0 / (_r * 1.0), 2)
	var multi := _centers.size() > 1
	var warp := _r * (0.18 if multi else 0.30)
	# Climate gradients: one side of the island is drier (the desert grows
	# there in one or two big areas), one side warmer.
	var dry_dir := Vector2.from_angle(float(random.next_int(360)) * PI / 180.0)
	var warm_dir := Vector2.from_angle(float(random.next_int(360)) * PI / 180.0)
	# Moisture grows along dry_dir (the name is historical), so that side is
	# the wet one; the wind for the rain shadow comes from it.
	_wet_dir = dry_dir
	# A landmass piece shares its climate with the rest of the landmass: the
	# gradients run across the whole landmass (one end wet, the other dry;
	# the north colder), so each piece has its own mix of biomes.
	var piece_offset := Vector2.ZERO
	var climate_reach := _r
	var edge_noise := {}
	if not landmass.is_empty():
		dry_dir = Vector2.from_angle(float(landmass.get("dry", 0.0)))
		_wet_dir = dry_dir
		warm_dir = Vector2.DOWN
		var offset: Array = landmass.get("offset", [0.0, 0.0])
		var piece := float(_n + 2 * STRAIT_MARGIN)
		piece_offset = Vector2(float(offset[0]), float(offset[1])) * piece
		climate_reach = maxf(_r, float(landmass.get("span", 1)) * piece * 0.45)
		var edges: Dictionary = landmass.get("edges", {})
		for side in edges:
			var n := FastNoiseLite.new()
			n.seed = int(edges[side])
			n.frequency = 0.022
			n.fractal_type = FastNoiseLite.FRACTAL_FBM
			n.fractal_octaves = 3
			edge_noise[side] = n
	# Temperature bias per type (0 cold .. 1 hot); moisture bias.
	var temp_bias := {"frozen": -0.35, "desert": 0.20, "jungle": 0.15, "volcanic": 0.10,
		"hotspot": 0.12, "arc": -0.22, "atoll": 0.20, "fjordland": -0.12, "karst": 0.15}.get(type, 0.0) as float
	var moist_bias := {"desert": -0.15, "jungle": 0.20, "lakeland": 0.15, "volcanic": -0.05,
		"hotspot": 0.10, "atoll": 0.10, "fjordland": 0.30, "karst": 0.20, "barrier": 0.15}.get(type, 0.0) as float
	# Twin islands: one warm and dry, the other cool and wet.
	var climate_pull := 0.15
	if _twin_axis != Vector2.ZERO:
		warm_dir = _twin_axis
		dry_dir = -_twin_axis
		_wet_dir = dry_dir
		climate_pull = 0.40
	var gap_noise := _noise(18, 1.0, 2)
	for j in _n:
		var y := float(j - _g)
		for i in _n:
			var x := float(i - _g)
			var wx := x + warp_x.get_noise_2d(x, y) * warp
			var wy := y + warp_y.get_noise_2d(x, y) * warp
			# Falloff from the nearest landmass (by distance past its edge).
			var nearest := 0
			var near_edge := INF
			var second_edge := INF
			for index in _centers.size():
				var centre: Vector2 = _centers[index]
				var edge_distance := Vector2(wx, wy).distance_to(centre) - _radii[index]
				if edge_distance < near_edge:
					second_edge = near_edge
					near_edge = edge_distance
					nearest = index
				elif edge_distance < second_edge:
					second_edge = edge_distance
			var own_radius: float = _radii[nearest]
			var spine := 0.0
			# Landmass arms: the land reaches out to each joined side as a
			# broad band with a mountain spine along it.
			for dir in _join:
				var tip := Vector2(dir) * float(_g + 4)
				var along := clampf(Vector2(wx, wy).dot(tip) / tip.length_squared(), 0.0, 1.0)
				var arm_distance := Vector2(wx, wy).distance_to(tip * along)
				near_edge = minf(near_edge, arm_distance - own_radius * 0.65)
				spine = maxf(spine, 1.0 - Vector2(x, y).distance_to(tip * along) / (own_radius * 0.30))
			var d := (near_edge + own_radius) / own_radius
			var shape := 1.0 - pow(d, 2.0) * falloff
			var core := maxf(0.0, 1.0 - Vector2(x, y).distance_to(_centers[nearest]) / (own_radius * 0.45))
			core = maxf(core, spine * 0.75)
			var e := height_noise.get_noise_2d(wx, wy)
			var k := j * _n + i
			var own_bump := bump * (1.0 - 0.7 * _ages[nearest] if nearest < _ages.size() else 1.0)
			_height[k] = 0.6 * shape + amplitude * e - 0.15 + own_bump * core * core
			if nearest == _ring_landmass:
				_height[k] = _ring_height(Vector2(wx, wy) - _centers[nearest], own_radius, e, gap_noise)
			elif type == "caldera":
				_height[k] = _caldera_height(Vector2(wx, wy), own_radius, e, _height[k])
			# Island chains: open ocean at least _gap cells wide between
			# landmasses (the band around the line halfway between them).
			if multi and (second_edge - near_edge) * 0.5 < _gap * 0.5:
				_height[k] = minf(_height[k], -0.2)
			# The strait on a joined side: sea within a wobbling line of the
			# grid edge. Both pieces use the same line (the edge seed, along
			# the same coordinate), so the two coasts run side by side.
			for side in edge_noise:
				var dir: Vector2i = JOIN_DIRS[side]
				var inward: int
				var along_edge: float
				match dir:
					Vector2i.LEFT: inward = i; along_edge = y
					Vector2i.RIGHT: inward = _n - 1 - i; along_edge = y
					Vector2i.UP: inward = j; along_edge = x
					_: inward = _n - 1 - j; along_edge = x
				var shore := lerpf(STRAIT_SHORE.x, STRAIT_SHORE.y, (edge_noise[side] as FastNoiseLite).get_noise_1d(along_edge) * 0.5 + 0.5)
				if float(inward) < shore:
					_height[k] = minf(_height[k], -0.2)
			var cx := x + piece_offset.x
			var cy := y + piece_offset.y
			_moist[k] = clampf(0.5 + 0.55 * moist_noise.get_noise_2d(x, y) + 0.22 * (cx * dry_dir.x + cy * dry_dir.y) / climate_reach + moist_bias, 0.0, 1.0)
			_temp[k] = clampf(0.5 + 0.45 * temp_noise.get_noise_2d(x, y) + climate_pull * (cx * warm_dir.x + cy * warm_dir.y) / climate_reach + temp_bias, 0.0, 1.0)

## Fjord coast (Dec 8): long, narrow sea inlets cut into the height field
## from all round the coast, winding inland towards the centre, so the
## mountains (painted later) rise straight from the water on both sides.
const FJORD_INLETS := Vector2i(7, 10)
func _cut_fjord_inlets() -> void:
	var count := FJORD_INLETS.x + random.next_int(FJORD_INLETS.y - FJORD_INLETS.x + 1)
	var bend := _noise(21, 1.0 / (_r * 0.10), 2)
	var start_angle := float(random.next_int(360)) * PI / 180.0
	var cut := 0
	for index in count:
		var angle := start_angle + TAU * (float(index) + 0.3 * float(random.next_int(100)) / 100.0) / float(count)
		var point := Vector2.from_angle(angle) * _r * 1.25
		var heading := angle + PI + (float(random.next_int(60)) - 30.0) * PI / 180.0
		var length := _r * (0.65 + 0.35 * float(random.next_int(100)) / 100.0)
		var travelled := 0.0
		while travelled < length:
			var left := 1.0 - travelled / length
			var half := 1.6 + 3.0 * left * left
			var reach := ceili(half) + 1
			for dj in range(-reach, reach + 1):
				for di in range(-reach, reach + 1):
					var i := roundi(point.x) + _g + di
					var j := roundi(point.y) + _g + dj
					if not _inside(i, j):
						continue
					var d := Vector2(i - _g, j - _g).distance_to(point)
					if d <= half:
						var k := _idx(i, j)
						if _height[k] > 0.0:
							cut += 1
						_height[k] = minf(_height[k], -0.3)
			# Wind about the inward course (bending it, not turning it round).
			point += Vector2.from_angle(heading + bend.get_noise_2d(point.x, point.y) * 0.9)
			travelled += 1.0
	print("Creature: %d fjord inlets, %d land cells cut (r %.0f, g %d)" % [count, cut, _r, _g])

func _classify(type: String) -> void:
	var count := _n * _n
	_land.resize(count)
	_land.fill(0)
	for k in count:
		if _height[k] > 0.0:
			_land[k] = 1
	# Keep the main landmass (the component nearest the centre); the
	# archipelago also keeps big side islands.
	var component := PackedInt32Array()
	component.resize(count)
	component.fill(-1)
	var sizes: Array[int] = []
	for start in count:
		if _land[start] == 0 or component[start] >= 0:
			continue
		var id := sizes.size()
		var queue := PackedInt32Array([start])
		component[start] = id
		var head := 0
		while head < queue.size():
			var k := queue[head]
			head += 1
			var i := k % _n
			var j := k / _n
			for step in STEPS4:
				var ni := i + step.x
				var nj := j + step.y
				if not _inside(ni, nj):
					continue
				var nk := _idx(ni, nj)
				if _land[nk] == 1 and component[nk] < 0:
					component[nk] = id
					queue.append(nk)
		sizes.append(queue.size())
	var main := -1
	var best := INF
	for k in count:
		if component[k] < 0:
			continue
		var i := k % _n - _g
		var j := k / _n - _g
		var score := float(i * i + j * j) - float(sizes[component[k]]) * 4.0
		if score < best:
			best = score
			main = component[k]
	var keep_size := 900 if type == "archipelago" else (600 if _centers.size() > 1 else 1 << 30)
	if type == "atoll" or _ring_landmass >= 0:
		keep_size = 30
	elif type in ["hotspot", "arc", "twin"]:
		keep_size = 150
	elif type == "caldera":
		keep_size = 200
	for k in count:
		if _land[k] == 1 and component[k] != main and sizes[component[k]] < keep_size:
			_land[k] = 0
	# Distance to the sea (cells, 4-neighbour), capped.
	_coast.resize(count)
	_coast.fill(1 << 20)
	var queue := PackedInt32Array()
	for k in count:
		if _land[k] == 0:
			_coast[k] = 0
			queue.append(k)
	var head := 0
	while head < queue.size():
		var k := queue[head]
		head += 1
		var c := _coast[k]
		if c >= 80:
			continue
		var i := k % _n
		var j := k / _n
		for step in STEPS4:
			var ni := i + step.x
			var nj := j + step.y
			if not _inside(ni, nj):
				continue
			var nk := _idx(ni, nj)
			if _coast[nk] > c + 1:
				_coast[nk] = c + 1
				queue.append(nk)

## Threshold that the top `share` of `values` reaches.
static func _top_threshold(values: PackedFloat32Array, share: float) -> float:
	if values.is_empty():
		return INF
	if share <= 0.0:
		return INF
	var sorted := values.duplicate()
	sorted.sort()
	var index := clampi(int(float(sorted.size()) * (1.0 - share)), 0, sorted.size() - 1)
	return sorted[index]

func _shore_width(i: int, j: int) -> int:
	var p := Vector2(i, j)
	return 2 + int(1.5 + 1.5 * sin(p.x / 9.0 + p.y / 5.3) * cos(p.y / 7.1 - p.x / 11.0))

# --- Lowlands ---------------------------------------------------------------

func _paint_lowlands(type: String) -> Dictionary:
	var count := _n * _n
	_kind.resize(count)
	_kind.fill(K_WATER)
	_mountain.resize(count)
	_mountain.fill(0)
	var mountain_share: float = _params[3]
	var desert_share: float = _params[4] * float(recipe.get("desert_scale", 1.0)) / (2.0 if type == "desert" else 1.0) if _wants("desert") else 0.0
	var savanna_share: float = _params[5]
	var lake_share: float = _params[6]
	# Mountain: the highest inland ground (a ridge term breaks up domes).
	var mountain_score := PackedFloat32Array()
	mountain_score.resize(count)
	var inland := PackedFloat32Array()
	if _wants("mountains"):
		var ridge := _noise(6, 1.0 / _r, 2)
		for k in count:
			if _land[k] == 0 or _coast[k] < (3 if type in ["hotspot", "arc", "fjordland"] else 5):
				mountain_score[k] = -INF
				continue
			var i := k % _n - _g
			var j := k / _n - _g
			mountain_score[k] = _height[k] + 0.10 * (1.0 - absf(ridge.get_noise_2d(float(i), float(j)))) + 0.004 * minf(float(_coast[k]), 30.0)
			inland.append(mountain_score[k])
		var threshold := _top_threshold(inland, mountain_share * float(_count_land()) / maxf(1.0, float(inland.size())))
		for k in count:
			if mountain_score[k] >= threshold:
				_mountain[k] = 1
		_open_mountains(2)
		_drop_small_mountains(40 if type in ["hotspot", "arc", "caldera"] else 80)
		_apply_rain_shadow()
	# Lowland scores.
	var lowland: Array[int] = []
	var dryness := PackedFloat32Array()
	for k in count:
		if _land[k] == 0 or _mountain[k] == 1:
			continue
		var i := k % _n
		var j := k / _n
		if _coast[k] <= _shore_width(i, j):
			_kind[k] = K_SHORE
			continue
		lowland.append(k)
		dryness.append((1.0 - _moist[k]) + 0.35 * _temp[k])
	var desert_threshold := _top_threshold(dryness, desert_share)
	var moist_values := PackedFloat32Array()
	var rest: Array[int] = []
	for n in lowland.size():
		var k: int = lowland[n]
		if dryness[n] >= desert_threshold:
			_kind[k] = K_DESERT
			continue
		rest.append(k)
		moist_values.append(_moist[k])
	var lake_threshold := _top_threshold(moist_values, lake_share)
	var dry_threshold := -_top_threshold(_negated(moist_values), savanna_share)
	# Frozen islands: the coldest 45% of the lowland is tundra.
	var cold_threshold := -INF
	if type == "frozen":
		var warmth := PackedFloat32Array()
		for k in rest:
			warmth.append(-(_temp[k] - 0.25 * maxf(0.0, _height[k] - 0.3)))
		cold_threshold = -_top_threshold(warmth, 0.45)
	var deep_scores := PackedFloat32Array()
	var forest: Array[int] = []
	for k in rest:
		var cold := _temp[k] - 0.25 * maxf(0.0, _height[k] - 0.3)
		if type == "frozen" and cold <= cold_threshold:
			_kind[k] = K_TUNDRA
		elif _moist[k] >= lake_threshold and _coast[k] > 6:
			_kind[k] = K_LAKE
		elif _moist[k] <= dry_threshold:
			_kind[k] = K_SAVANNA
		else:
			_kind[k] = K_FOREST
			forest.append(k)
			deep_scores.append(minf(float(_coast[k]), 40.0) / 40.0 * 0.6 + _moist[k] * 0.4)
	var deep_threshold := _top_threshold(deep_scores, 0.42)
	for n in forest.size():
		if deep_scores[n] >= deep_threshold:
			_kind[forest[n]] = K_DEEP
	# Rocky tidal beaches on stretches of the shore.
	var beach_noise := _noise(7, 1.0 / (_r * 0.12), 2)
	var shore_cells: Array[int] = []
	var shore_scores := PackedFloat32Array()
	for k in count:
		if _kind[k] == K_SHORE:
			shore_cells.append(k)
			shore_scores.append(beach_noise.get_noise_2d(float(k % _n), float(k / _n)))
	var beach_threshold := _top_threshold(shore_scores, 0.35)
	for n in shore_cells.size():
		if shore_scores[n] >= beach_threshold:
			_kind[shore_cells[n]] = K_BEACH
	return _make_lowland_tiles(deep_threshold)

## Rain shadow. The wind blows from the wet side (_wet_dir, rounded to one of
## 8 directions). Land downwind of mountains dries out (the shadow fades with
## distance); land just upwind of them, where the air climbs, gets wetter.
## Biomes are chosen by share of the lowland (driest N% desert, ...), so this
## moves deserts and savannas behind the mountains and lakes and deep forest
## in front of them without changing how much of each an island has.
func _apply_rain_shadow() -> void:
	var up := Vector2i(roundi(_wet_dir.x), roundi(_wet_dir.y))
	if up == Vector2i.ZERO:
		up = Vector2i.RIGHT
	var length := Vector2(up).length()
	var count := _n * _n
	# shadow: mountain upwind of the cell (sweep with the wind).
	# Blurred so the 8-direction wind doesn't leave straight-edged stripes.
	var shadow := _blur(_sweep(up, pow(SHADOW_DECAY, length)), 5)
	# windward: mountain downwind of the cell (sweep against the wind).
	var ahead := _blur(_sweep(-up, pow(WINDWARD_DECAY, length)), 3)
	for k in count:
		if _land[k] == 0 or _mountain[k] == 1:
			continue
		var s := clampf(shadow[k] / SHADOW_FULL, 0.0, 1.0)
		var w := clampf(ahead[k] / WINDWARD_FULL, 0.0, 1.0)
		_moist[k] = clampf(_moist[k] - SHADOW_DRY * s + WINDWARD_WET * w * (1.0 - s), 0.0, 1.0)

## value[c] = value[c + from] * decay + mountain[c], cells visited so that
## c + from is always done before c.
func _sweep(from: Vector2i, decay: float) -> PackedFloat32Array:
	var value := PackedFloat32Array()
	value.resize(_n * _n)
	var i_range := range(_n - 1, -1, -1) if from.x > 0 else range(_n)
	var j_range := range(_n - 1, -1, -1) if from.y > 0 else range(_n)
	for j: int in j_range:
		for i: int in i_range:
			var k: int = j * _n + i
			var v := float(_mountain[k])
			var pi: int = i + from.x
			var pj: int = j + from.y
			if pi >= 0 and pj >= 0 and pi < _n and pj < _n:
				v += value[pj * _n + pi] * decay
			value[k] = v
	return value

# --- Mesas ------------------------------------------------------------------

## Mesa noise thresholds (one level, two levels) and the smallest mesa kept.
const MESA_LOW := 0.30
const MESA_HIGH := 0.55
const MESA_MIN_CELLS := 24
## Low grassy plateaus in the wooded-lake country (grey rock), same levels.
const PLATEAU_LOW := 0.05
const PLATEAU_HIGH := 0.40
## Canyons: floor half-width, rim width (cells), path length range.
const CANYON_FLOOR := 1.6
const CANYON_RIM := 6.0
const CANYON_MIN_LENGTH := 30
const CANYON_MAX_LENGTH := 90
## Fjords (frozen islands): count, water half-width, cliff rim width, length.
const FJORDS := 3
const FJORD_WATER := 3.3
const FJORD_RIM := 5.0
const FJORD_MIN_LENGTH := 25
const FJORD_MAX_LENGTH := 60
const FJORD_MOUTH := 10
## Fjord coast islands (Dec 8): this many fjords, twice as long.
const FJORDS_MANY := 3

## Mesas: raised plateaus of one or two levels in the desert (red rock) and
## the savanna (olive rock), with cliff edges from the mountain terrace
## ledges. Built after the landmarks and regions, only on plain desert /
## savanna ground with a clear margin, so nothing cuts their edges and no
## landmark ends up on top. Like mountain terraces, they are climbed with RIDE.
## The same pass raises low grassy plateaus (grey rock) in the wooded-lake
## country, on their own noise.
func _build_mesas() -> void:
	if not _wants("mesas"):
		return
	var count := _n * _n
	var eligible := PackedByteArray()
	eligible.resize(count)
	var any := false
	# 1 = plain dry ground (mesas, canyons), 2 = plain green wooded-lake
	# country (low grassy plateaus, grey rock).
	for k in count:
		var tile := tiles_to_add.get(_pos(k % _n, k / _n)) as SourceTile
		if tile == null:
			continue
		if (_kind[k] == K_DESERT or _kind[k] == K_SAVANNA) and _is_plain_dry_ground(tile):
			eligible[k] = 1
			any = true
		elif _kind[k] == K_LAKE and _wants("plateaus") and _is_plain_green_ground(tile):
			eligible[k] = 2
			any = true
	if not any:
		return
	# A cell may be raised only if its whole 5x5 (3x3 in green country)
	# neighbourhood is the same
	# kind of plain ground.
	var clear := PackedByteArray()
	clear.resize(count)
	for j in range(2, _n - 2):
		for i in range(2, _n - 2):
			var kind := eligible[j * _n + i]
			var ok := kind != 0
			# Green country is broken up by lakes: a 3x3 margin there.
			var margin := 1 if kind == 2 else 2
			for dj in range(-margin, margin + 1):
				if not ok:
					break
				for di in range(-margin, margin + 1):
					if eligible[(j + dj) * _n + i + di] != kind:
						ok = false
						break
			if ok:
				clear[j * _n + i] = kind
	var mesa_noise := _noise(11, 1.0 / (_r * 0.17), 3)
	var plateau_noise := _noise(17, 1.0 / (_r * 0.12), 3)
	var level := PackedByteArray()
	level.resize(count)
	for k in count:
		if clear[k] == 0:
			continue
		var green := clear[k] == 2
		var m := (plateau_noise if green else mesa_noise).get_noise_2d(float(k % _n), float(k / _n))
		if m > (PLATEAU_HIGH if green else MESA_HIGH):
			level[k] = 2
		elif m > (PLATEAU_LOW if green else MESA_LOW):
			level[k] = 1
	_carve_canyons(level, clear)
	_tidy_mesa_levels(level)
	# Tiles and levels for the ledge pass: the mesa tiles themselves, and
	# stand-in copies of the ground around them at level 0.
	var all_tiles: Dictionary = {}
	var tile_levels: Dictionary = {}
	var mesa_tiles: Array[SourceTile] = []
	for k in count:
		if level[k] == 0:
			continue
		var i := k % _n
		var j := k / _n
		var tile := tiles_to_add[_pos(i, j)] as SourceTile
		all_tiles[tile.position] = tile
		tile_levels[tile] = int(level[k])
		mesa_tiles.append(tile)
		for dj in range(-1, 2):
			for di in range(-1, 2):
				var position := _pos(i + di, j + dj)
				if all_tiles.has(position) or level[_idx(i + di, j + dj)] != 0:
					continue
				var ground := tiles_to_add[position] as SourceTile
				# Trees right below a green plateau's cliff would hide it.
				if clear[k] == 2 and ground.name_upper == "tree2":
					ground.set_names(ground.name, "")
				var stand_in := ground.copy_at(position)
				all_tiles[position] = stand_in
				tile_levels[stand_in] = 0
	_assign_mountain_ledges(all_tiles, tile_levels)
	for tile in mesa_tiles:
		if not tile.name_upper.begins_with("ledges3_"):
			continue
		var cell := _cell(tile.position)
		var kind := _kind[_idx(cell.x, cell.y)]
		if kind == K_DESERT or kind == K_SAVANNA:
			var rock := "ledges3red" if kind == K_DESERT else "ledges3olive"
			tile.set_names(tile.name, tile.name_upper.replace("ledges3", rock))
		pokemon_to_add.erase(tile.position)

# --- Calderas ---------------------------------------------------------------

## Calderas per island type: an old volcano's collapsed cone, a ring of raised
## rock (one terrace level, climbed with RIDE) around a crater lake.
const CALDERAS := {"volcanic": 1, "classic": 1, "lakeland": 1, "jungle": 1, "desert": 1}
## Lake radius range and ring width (cells).
const CALDERA_LAKE := Vector2(4.5, 6.0)
const CALDERA_RING := 4.0

## Built after the mesas on plain open ground with room for the whole ring,
## so nothing cuts it. The lake is mountain-lake water (route
## mountain1_water1); the ring's cliffs come from the same ledge pass as the
## mesas, in red rock on dry islands and grey elsewhere.
func _build_calderas(type: String) -> void:
	var wanted: int = CALDERAS.get(type, 0)
	if wanted <= 0 or not _wants("calderas"):
		return
	var reach := int(CALDERA_LAKE.y + CALDERA_RING) + 2
	var candidates: Array[Vector2i] = []
	for raw_position in tiles_to_add.keys():
		var position: Vector2i = raw_position
		if posmod(position.x / 16, 3) != 0 or posmod(position.y / 16, 3) != 0:
			continue
		if _caldera_ground(tiles_to_add[position] as SourceTile):
			candidates.append(position)
	candidates.sort_custom(func(a, b): return _roll2(a) < _roll2(b))
	var built: Array[Vector2i] = []
	for centre in candidates:
		if built.size() >= wanted:
			break
		var clear := true
		for dy in range(-reach, reach + 1):
			if not clear: break
			for dx in range(-reach, reach + 1):
				if Vector2(dx, dy).length() > reach:
					continue
				if not _caldera_ground(tiles_to_add.get(centre + Vector2i(dx, dy) * 16) as SourceTile):
					clear = false
					break
		if not clear:
			continue
		built.append(centre)
		_stamp_caldera(centre, type)

## Open natural ground a caldera may cover.
func _caldera_ground(tile: SourceTile) -> bool:
	if tile == null or tile.is_water or _river.has(tile.position) or mountain_tiles.has(tile.position):
		return false
	if not tile.has_item.is_empty() or "ledges" in tile.name_upper:
		return false
	if not (tile.biome in ["forest", "savanna", "desert", "wooded_lake", "deep_forest", ""]):
		return false
	if not (tile.name.begins_with("green") or tile.name.begins_with("desert") or tile.name.begins_with("grass") 			or tile.name.begins_with("flower") or tile.name == "sand1"):
		return false
	var upper := tile.name_upper
	return upper.is_empty() or upper in ["tree1", "tree2", "tree4", "tree7", "tree_small1", "desert4_cracked"] 		or upper.begins_with("bush") or upper.begins_with("grass") or upper.begins_with("cactus")

func _stamp_caldera(centre: Vector2i, type: String) -> void:
	var roll := float(_roll(centre)) / 100.0
	var lake_radius := lerpf(CALDERA_LAKE.x, CALDERA_LAKE.y, roll)
	var phase := float(_roll2(centre)) / 100.0 * TAU
	var outer := lake_radius + CALDERA_RING
	var reach := int(outer) + 2
	caldera_boxes.append(Rect2i(centre - Vector2i(reach, reach) * 16, Vector2i(reach * 2 + 1, reach * 2 + 1) * 16))
	var water_route: SourceRoute = null
	var all_tiles: Dictionary = {}
	var tile_levels: Dictionary = {}
	var ring: Array[SourceTile] = []
	var lake := 0
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var position := centre + Vector2i(dx, dy) * 16
			var tile := tiles_to_add[position] as SourceTile
			var offset := Vector2(dx, dy)
			# A slightly uneven rim.
			var wobble := 0.35 * sin(offset.angle() * 3.0 + phase)
			var d := offset.length()
			if d <= lake_radius + wobble:
				if water_route == null:
					var level := tile.route_belongs_to.level if tile.route_belongs_to != null else 20
					water_route = SourceRoute.new("mountain1_water1", level)
				tile.set_names("water2", "")
				tile.route_belongs_to = water_route
				pokemon_to_add.erase(position)
				lake += 1
				var stand_in := tile.copy_at(position)
				all_tiles[position] = stand_in
				tile_levels[stand_in] = 0
			elif d <= outer + wobble:
				# The ring top: bare ground, no trees to hide the cliffs.
				if not tile.name_upper.begins_with("grass"):
					tile.set_names(tile.name, "")
				pokemon_to_add.erase(position)
				all_tiles[position] = tile
				tile_levels[tile] = 1
				ring.append(tile)
			else:
				var ground := tile.copy_at(position)
				if d <= outer + 2.0 and tile.name_upper in ["tree1", "tree2", "tree4", "tree7"]:
					# Trees right below the cliff would hide it.
					tile.set_names(tile.name, "")
					ground = tile.copy_at(position)
				all_tiles[position] = ground
				tile_levels[ground] = 0
	_assign_mountain_ledges(all_tiles, tile_levels)
	var red := type in ["desert", "volcanic"]
	for tile in ring:
		if red and tile.name_upper.begins_with("ledges3_"):
			tile.set_names(tile.name, tile.name_upper.replace("ledges3", "ledges3red"))
	print("Creature: caldera at cell %s (%d lake cells, %d ring cells)" % [SourceWorldData.pixel_to_cell(centre), lake, ring.size()])

## Plain green ground in the wooded-lake country: grass, bare or with a tree.
func _is_plain_green_ground(tile: SourceTile) -> bool:
	if tile.is_water or _river.has(tile.position) or mountain_tiles.has(tile.position):
		return false
	if tile.biome != "wooded_lake" or not (tile.name in ["green1", "grass4"]):
		return false
	return tile.name_upper in ["", "tree2"]

## Sea stacks (sea_rock1 over the water; the collision layer keeps them
## solid while surfing) and reefs (coral / seaweed, surfable) in the open
## ocean near the coast. Only tiles the ocean fill added count, so rivers
## and lakes are left alone. Stacks stay 4+ tiles off the shore (the shore
## pass turns the first ring into sand, the next draws shallows) and 2+
## apart, so there is always water around them. Rolls hash the position,
## leaving the generator's random sequence alone.
func _build_sea_features(first_ocean_index: int, type: String) -> void:
	if not _wants("sea_features"):
		return
	var keys := tiles_to_add.keys()
	var ocean := {}
	for index in range(first_ocean_index, keys.size()):
		ocean[keys[index]] = 0
	var sides: Array[Vector2i] = [Vector2i(16, 0), Vector2i(-16, 0), Vector2i(0, 16), Vector2i(0, -16)]
	var frontier: Array[Vector2i] = []
	for position: Vector2i in ocean:
		for side in sides:
			var next := position + side
			if tiles_to_add.has(next) and not ocean.has(next):
				ocean[position] = 1
				frontier.append(position)
				break
	for step in range(2, SEA_DISTANCE_MAX):
		var next_frontier: Array[Vector2i] = []
		for position in frontier:
			for side in sides:
				var next := position + side
				if ocean.get(next, -1) == 0:
					ocean[next] = step
					next_frontier.append(next)
		frontier = next_frontier
	var raised := _build_sandbars(ocean, type)
	_build_atolls(ocean, type, raised)
	if type == "barrier":
		_build_barriers(ocean, raised)
	elif type == "karst":
		_build_karst_towers(ocean, raised)
	_build_shoals(ocean, type)
	var stack_noise := _noise(12, 1.0 / (_r * 0.10), 2)
	var reef_noise := _noise(13, 1.0 / (_r * 0.07), 2)
	var stack_share: int = {"volcanic": 6, "frozen": 5, "archipelago": 4}.get(type, 3)
	var reefs := type != "frozen" and type != "volcanic"
	var stacks := {}
	for position: Vector2i in ocean:
		var distance: int = ocean[position]
		if distance < 2:
			continue
		var tile := tiles_to_add[position] as SourceTile
		# Reefs grow in the Surf shallows too (shoal1-3, not the tidal bars):
		# dark coral heads in the light lagoon, a little thicker there.
		var shallow := tile.name_upper.begins_with("shoal") and not tile.name_upper.begins_with("shoalbar")
		if tile.name != "water2" or not (tile.name_upper.is_empty() or shallow):
			continue
		if not shallow and _near(raised, position, 3):
			continue
		var cell := _cell(position)
		var roll := _roll(position)
		if shallow:
			if reefs and not tile.name_upper.begins_with("shoal1") and reef_noise.get_noise_2d(cell.x, cell.y) > 0.15 and roll >= 50:
				var plant := SourceWorldData.reef_coral(cell) if roll < 88 else SourceWorldData.reef_weed(cell, false)
				tile.set_names("water2", plant + "~" + tile.name_upper)
				pokemon_to_add.erase(position)
			continue
		if distance >= 4 and distance <= 7 and stack_noise.get_noise_2d(cell.x, cell.y) > 0.30 and roll < stack_share:
			var crowded := false
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					if stacks.has(position + Vector2i(dx, dy) * 16):
						crowded = true
			if not crowded:
				stacks[position] = true
				tile.set_names("water2", "sea_rock1")
				pokemon_to_add.erase(position)
				continue
		if distance <= 6 and reef_noise.get_noise_2d(cell.x, cell.y) > 0.25 and roll >= 62:
			if reefs:
				tile.set_names("water2", SourceWorldData.reef_coral(cell) if roll < 90 else SourceWorldData.reef_weed(cell, false))
			elif roll >= 92:
				tile.set_names("water2", SourceWorldData.reef_weed(cell, true))

## Barrier islands (Dec 8): long strips of sand BARRIER_BAND tiles off the
## coast, cut by inlets where a slow noise dips; pieces under
## BARRIER_MIN_CELLS stay water. Palms and rocks here and there. The water
## behind them is a shallow lagoon (SHOALS).
const BARRIER_BAND := Vector2i(19, 22)
const BARRIER_MIN_CELLS := 40
func _build_barriers(ocean: Dictionary, raised: Dictionary) -> void:
	var noise := _noise(20, 1.0 / (_r * 0.18), 2)
	# Dec 9: the strip wanders in and out (so it does not trace the coast like
	# a second shoreline) and is 2-4 tiles thick.
	var drift := _noise(24, 1.0 / (_r * 0.30), 2)
	var girth := _noise(25, 1.0 / (_r * 0.08), 1)
	var band := {}
	for position: Vector2i in ocean:
		var distance: int = ocean[position]
		var cell := _cell(position)
		var inner: int = BARRIER_BAND.x + roundi(drift.get_noise_2d(cell.x, cell.y) * 9.0)
		var thick: int = 2 + roundi((girth.get_noise_2d(cell.x, cell.y) + 1.0) * 1.0)
		if distance < inner or distance >= inner + thick:
			continue
		if noise.get_noise_2d(cell.x, cell.y) < 0.02:
			continue
		var tile := tiles_to_add[position] as SourceTile
		if tile.name == "water2" and tile.name_upper.is_empty():
			band[position] = true
	var seen := {}
	var strips := 0
	for start: Vector2i in band:
		if seen.has(start):
			continue
		var piece: Array[Vector2i] = [start]
		seen[start] = true
		var index := 0
		while index < piece.size():
			var here := piece[index]
			index += 1
			for step in STEPS4:
				var next := here + step * 16
				if band.has(next) and not seen.has(next):
					seen[next] = true
					piece.append(next)
		if piece.size() < BARRIER_MIN_CELLS:
			continue
		strips += 1
		for position in piece:
			var roll := _roll2(position)
			var middle: bool = roll2_middle(position, ocean)
			_raise_sand(tiles_to_add[position] as SourceTile, "rock1" if roll < 2 else "")
			if middle and roll >= 90:
				(tiles_to_add[position] as SourceTile).set_names("tree5", "")
			raised[position] = true
	print("Creature: %d barrier islands" % strips)

## A barrier tile with sand on both sides along the coast, for palms.
func roll2_middle(position: Vector2i, ocean: Dictionary) -> bool:
	var tile_in := tiles_to_add.get(position + Vector2i(0, 16)) as SourceTile
	var tile_out := tiles_to_add.get(position - Vector2i(0, 16)) as SourceTile
	return tile_in != null and tile_out != null and not tile_in.is_water and not tile_out.is_water

## Karst towers (Dec 8): small steep limestone islets out in the bay, cliffs
## all round (the mountain ledge pass) and a green, wooded top.
const KARST_TOWERS := 45
func _build_karst_towers(ocean: Dictionary, raised: Dictionary) -> void:
	var spots: Array = []
	for position: Vector2i in ocean:
		var distance: int = ocean[position]
		if distance >= 3 and distance <= 15:
			spots.append(position)
	spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _roll2(a) * 100 + _roll(a) < _roll2(b) * 100 + _roll(b))
	var towers: Array[Vector2i] = []
	var all_tiles := {}
	var tile_levels := {}
	var wanted := int(KARST_TOWERS * clampf(_r / 60.0, 0.6, 2.5))
	# Towers crowd together in a few bays, not evenly round the coast.
	var cluster := _noise(22, 1.0 / (_r * 0.20), 2)
	for centre: Vector2i in spots:
		if towers.size() >= wanted:
			break
		var at := _cell(centre)
		if cluster.get_noise_2d(at.x, at.y) < 0.15:
			continue
		var clear := true
		for other in towers:
			if Vector2(other - centre).length() < 5.0 * 16.0:
				clear = false
				break
		if not clear:
			continue
		var size := 1.6 + pow(float(_roll(centre)) / 100.0, 2.0) * 3.4
		var reach := ceili(size) + 1
		var cells: Array[Vector2i] = []
		var ok := true
		for dy in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var angle := atan2(float(dy), float(dx))
				var lobed := size * (1.0 + 0.18 * sin(angle * 3.0 + float(_roll2(centre))))
				if Vector2(dx, dy).length() > lobed:
					continue
				var position := centre + Vector2i(dx, dy) * 16
				var tile := tiles_to_add.get(position) as SourceTile
				if tile == null or tile.name != "water2" or not tile.name_upper.is_empty() or not ocean.has(position) or int(ocean[position]) < 2:
					ok = false
					break
				cells.append(position)
			if not ok:
				break
		# No one-tile knobs: each cell needs two neighbours in the tower.
		var whole := {}
		for position in cells:
			whole[position] = true
		var trimmed: Array[Vector2i] = []
		for position in cells:
			var sides := 0
			for step in STEPS4:
				if whole.has(position + step * 16):
					sides += 1
			if sides >= 2:
				trimmed.append(position)
		cells = trimmed
		if not ok or cells.size() < 9:
			continue
		towers.append(centre)
		for position in cells:
			var tile := tiles_to_add[position] as SourceTile
			var inside := Vector2(position - centre).length() < (size - 1.0) * 16.0
			tile.set_names("green1", "tree2" if inside and _roll(position) < 45 else "")
			tile.biome = "mountain"
			pokemon_to_add.erase(position)
			raised[position] = true
			all_tiles[position] = tile
			tile_levels[tile] = 1
	for position in all_tiles.keys():
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var next: Vector2i = position + Vector2i(dx, dy) * 16
				if all_tiles.has(next) or not tiles_to_add.has(next):
					continue
				var stand_in := (tiles_to_add[next] as SourceTile).copy_at(next)
				all_tiles[next] = stand_in
				tile_levels[stand_in] = 0
	_assign_mountain_ledges(all_tiles, tile_levels)
	# Pale limestone cliffs.
	for position: Vector2i in all_tiles:
		var rim := all_tiles[position] as SourceTile
		if int(tile_levels[rim]) == 1 and rim.name_upper.begins_with("ledges3_"):
			rim.set_names(rim.name, rim.name_upper.replace("ledges3", "ledges3pale"))
	# Sheer from the water: the shore pass must not ring them with beach.
	for position: Vector2i in all_tiles:
		if int(tile_levels[all_tiles[position]]) == 0:
			var water := tiles_to_add.get(position) as SourceTile
			if water != null and water.is_water:
				protected_water[position] = true
	print("Creature: %d karst towers%s" % [towers.size(), (" (first at cell %s)" % SourceWorldData.pixel_to_cell(towers[0])) if not towers.is_empty() else ""])

## Shallow sea (Dec 8, layered Dec 9). Out from the coast, by sea distance
## (with ragged noise): wading water (wade1_<piece>, walkable but slow, its
## own encounters; only off sandy or marshy shores), then the Surf shallows
## shoal1 / shoal2 / shoal3 (overlays on water2; lighter, reefs and calm
## Pokemon, route shallows1), then open sea. SHOALS[type] = the last
## distance of [wade, shoal1, shoal2, shoal3]; an atoll's whole lagoon is
## shallow, and one in SHALLOW_ATOLL_ODDS is shallow enough to wade far into
## at low tide. Tidal bars join nearby islands (_build_tidal_bars). The
## overlay names the cell's piece of the 4x4-tile caustic net (make_shoals.gd).
const SHOALS := {
	"classic": [1, 2, 3, 5], "desert": [1, 2, 3, 5], "lakeland": [1, 2, 3, 5], "caldera": [1, 2, 3, 5],
	"jungle": [1, 3, 4, 6], "archipelago": [1, 3, 4, 6], "isles": [1, 3, 4, 6], "twin": [1, 2, 4, 6],
	"volcanic": [1, 1, 2, 3], "fjordland": [0, 1, 2, 3], "arc": [0, 1, 2, 3],
	"hotspot": [1, 2, 4, 6], "karst": [1, 3, 5, 7], "atoll": [2, 4, 7, 11], "barrier": [2, 6, 12, 18],
}
const SHALLOW_ATOLL_ODDS := 15
const WADE_SHORES := ["beach", "beach_blacksand", "mudflat", "swamp", "mangrove"]
func _build_shoals(ocean: Dictionary, type: String) -> void:
	if not SHOALS.has(type):
		return
	var bands: Array = SHOALS[type]
	var lagoon_centre := Vector2.INF
	var lagoon_radius := 0.0
	if _ring_landmass >= 0:
		lagoon_centre = _centers[_ring_landmass]
		lagoon_radius = _radii[_ring_landmass] * 0.78
	var shallow_atoll := type == "atoll" and posmod(_base_seed, 100) < SHALLOW_ATOLL_ODDS
	var ragged := _noise(19, 1.0 / (_r * 0.04), 2)
	var lagoon_noise := _noise(23, 1.0 / (_r * 0.10), 2)
	var wade_routes := {}
	var shallow_routes := {}
	var counts := [0, 0, 0, 0, 0]
	for position: Vector2i in ocean:
		var tile := tiles_to_add[position] as SourceTile
		if tile.name != "water2" or not tile.name_upper.is_empty() or protected_water.has(position):
			continue
		var distance: int = ocean[position]
		if distance == 0:
			distance = SEA_DISTANCE_MAX
		var cell := _cell(position)
		var jitter := ragged.get_noise_2d(cell.x, cell.y)
		var shifted := distance + roundi(jitter * 2.2)
		var in_lagoon := lagoon_radius > 0.0 and Vector2(cell.x - _g, cell.y - _g).distance_to(lagoon_centre) < lagoon_radius
		# 0 wade, 1-3 shoal, 4 open sea.
		var depth := 4
		for index in 4:
			if shifted <= int(bands[index]):
				depth = index
				break
		if in_lagoon:
			# Mostly turquoise, deeper blue holes here and there (Dec 9).
			depth = mini(depth, 3 if lagoon_noise.get_noise_2d(cell.x, cell.y) < -0.2 else 2)
			if shallow_atoll:
				var lagoon_floor := lagoon_noise.get_noise_2d(cell.x, cell.y)
				depth = mini(depth, 0 if lagoon_floor > 0.15 else 1)
		# Wading needs a gentle shore: sand or marsh close by, not cliffs.
		if depth == 0 and not (in_lagoon and shallow_atoll) and not _gentle_shore_near(position, int(bands[0]) + 1):
			depth = 1
		var level := tile.route_belongs_to.level if tile.route_belongs_to != null else 20
		var piece := _shoal_piece(position)
		if depth == 0:
			tile.set_names("wade1_%d" % piece, "")
			tile.biome = "beach"
			if not wade_routes.has(level):
				wade_routes[level] = SourceRoute.new("wade1", level)
			tile.route_belongs_to = wade_routes[level]
			pokemon_to_add.erase(position)
		elif depth <= 3:
			tile.set_names("water2", "shoal%d_%d" % [depth, piece])
			if not shallow_routes.has(level):
				shallow_routes[level] = SourceRoute.new("shallows1", level)
			tile.route_belongs_to = shallow_routes[level]
		counts[depth] += 1
	# Grass, flowers and bare ground right beside wading water become sand
	# (marsh ground stays): a walk-in shore, not a lawn ending in water.
	var sanded := 0
	for position: Vector2i in tiles_to_add:
		var wade := tiles_to_add[position] as SourceTile
		if not wade.name.begins_with("wade"):
			continue
		for step in STEPS4:
			var land := tiles_to_add.get(position + step * 16) as SourceTile
			if land == null or land.is_water or land.name.begins_with("wade") or land.name.begins_with("sand"):
				continue
			if land.biome in ["swamp", "mudflat", "mangrove"] or not (land.name.begins_with("green") or land.name.begins_with("grass") or land.name.begins_with("flower")):
				continue
			if not (land.name_upper.is_empty() or land.name_upper.begins_with("bush") or land.name_upper.begins_with("flower")):
				continue
			land.set_names("sand1", "")
			sanded += 1
	print("Creature: shallow sea, wade %d, shoal %d / %d / %d%s, %d shore tiles sanded" % [counts[0], counts[1], counts[2], counts[3], " (shallow atoll)" if shallow_atoll else "", sanded])
	if type in ["atoll", "barrier", "hotspot", "arc", "twin", "archipelago", "isles", "karst"] or shallow_atoll:
		_build_tidal_bars(ocean)

## This cell's piece of the 4x4-tile caustic net (make_shoals.gd).
func _shoal_piece(position: Vector2i) -> int:
	return posmod(position.x / 16, 4) + 4 * posmod(-position.y / 16, 4)

## Sand, beach or marsh ground within `reach` tiles of `position`.
func _gentle_shore_near(position: Vector2i, reach: int) -> bool:
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var tile := tiles_to_add.get(position + Vector2i(dx, dy) * 16) as SourceTile
			if tile == null or tile.is_water or tile.name.begins_with("wade"):
				continue
			if tile.biome in WADE_SHORES or tile.name.begins_with("sand") or tile.name.begins_with("mud"):
				return true
	return false

## Tidal bars (Dec 9): where two pieces of land (islands, islets of an atoll
## ring, a barrier island and the coast) face each other across at most
## TIDAL_BAR_MAX tiles of sea, the shortest way across becomes a bar 3 tiles
## wide: Surf shallows at high tide (shoalbar_<piece>), wading water at low
## tide (wadebar_<piece>; world_base swaps them with the tide). About
## TIDAL_BAR_ODDS percent of such crossings get one. Debug: "tidal bar".
const TIDAL_BAR_MAX := 20
const TIDAL_BAR_ODDS := 55
const TIDAL_BAR_MIN_LAND := 40
func _build_tidal_bars(ocean: Dictionary) -> void:
	# Pieces of land (anything that is not sea; rivers and lakes join them).
	var piece_of := {}
	var piece_sizes: Array[int] = []
	for start: Vector2i in tiles_to_add:
		if ocean.has(start) or piece_of.has(start):
			continue
		var id := piece_sizes.size()
		var stack: Array[Vector2i] = [start]
		piece_of[start] = id
		var size := 0
		while not stack.is_empty():
			var here: Vector2i = stack.pop_back()
			size += 1
			for step in STEPS4:
				var next: Vector2i = here + step * 16
				if tiles_to_add.has(next) and not ocean.has(next) and not piece_of.has(next):
					piece_of[next] = id
					stack.append(next)
		piece_sizes.append(size)
	# Spread over the sea from every coast at once, remembering whose coast
	# each sea cell is nearest and the way back to it.
	var owner := {}
	var steps := {}
	var parent := {}
	var frontier: Array[Vector2i] = []
	for position: Vector2i in ocean:
		for step in STEPS4:
			var land: Vector2i = position + step * 16
			if piece_of.has(land) and piece_sizes[int(piece_of[land])] >= TIDAL_BAR_MIN_LAND:
				owner[position] = piece_of[land]
				steps[position] = 1
				parent[position] = land
				frontier.append(position)
				break
	var best := {}
	var head := 0
	while head < frontier.size():
		var here: Vector2i = frontier[head]
		head += 1
		for step in STEPS4:
			var next: Vector2i = here + step * 16
			if not ocean.has(next):
				continue
			if owner.has(next):
				var a: int = owner[here]
				var b: int = owner[next]
				if a != b:
					var total: int = int(steps[here]) + int(steps[next])
					var key := Vector2i(mini(a, b), maxi(a, b))
					if total <= TIDAL_BAR_MAX and (not best.has(key) or total < int(best[key][0])):
						best[key] = [total, here, next]
				continue
			if int(steps[here]) >= TIDAL_BAR_MAX:
				continue
			owner[next] = owner[here]
			steps[next] = int(steps[here]) + 1
			parent[next] = here
			frontier.append(next)
	var bars := 0
	var bar_cells := 0
	var bar_routes := {}
	for key: Vector2i in best:
		var meet: Array = best[key]
		if _roll2(meet[1]) >= TIDAL_BAR_ODDS:
			continue
		var path: Array[Vector2i] = []
		for end: Vector2i in [meet[1], meet[2]]:
			var walk := end
			while ocean.has(walk):
				path.append(walk)
				walk = parent[walk]
		bars += 1
		for centre in path:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var position: Vector2i = centre + Vector2i(dx, dy) * 16
					var tile := tiles_to_add.get(position) as SourceTile
					if tile == null or not ocean.has(position) or tile.name != "water2":
						continue
					if not (tile.name_upper.is_empty() or tile.name_upper.begins_with("shoal")):
						continue
					tile.set_names("water2", "shoalbar_%d" % _shoal_piece(position))
					var level := tile.route_belongs_to.level if tile.route_belongs_to != null else 20
					if not bar_routes.has(level):
						bar_routes[level] = SourceRoute.new("shallows1", level)
					tile.route_belongs_to = bar_routes[level]
					pokemon_to_add.erase(position)
					bar_cells += 1
		print("Creature: tidal bar of %d tiles at cell %s" % [path.size(), SourceWorldData.pixel_to_cell(meet[1])])
	print("Creature: %d tidal bars, %d tiles" % [bars, bar_cells])

## 0-99 from a position and the seed, well mixed (Godot's hash of a vector
## left diagonal stripes).
func _roll(position: Vector2i) -> int:
	var h := (position.x * 73856093) ^ (position.y * 19349663) ^ (_base_seed * 83492791)
	h = (h ^ (h >> 15)) * 2246822519
	h = (h ^ (h >> 13)) * 3266489917
	h ^= h >> 16
	return posmod(h, 100)

## Sandbars: strips of sand along the coast, SANDBAR_DISTANCE-1 to
## SANDBAR_DISTANCE tiles out, where a slow noise is high; pieces shorter than
## SANDBAR_MIN_CELLS are dropped. The shore pass rings each with sand (4 wide)
## and leaves open water between it and the beach. Not on volcanic or frozen
## islands. Returns the raised positions (sandbars, then atolls), so stacks
## and reefs keep clear.
func _build_sandbars(ocean: Dictionary, type: String) -> Dictionary:
	var raised := {}
	if type == "volcanic" or type == "frozen":
		return raised
	var noise := _noise(14, 1.0 / (_r * 0.22), 2)
	var band := {}
	for position: Vector2i in ocean:
		if ocean[position] < SANDBAR_DISTANCE - 1 or ocean[position] > SANDBAR_DISTANCE:
			continue
		var cell := _cell(position)
		if noise.get_noise_2d(cell.x, cell.y) < SANDBAR_NOISE:
			continue
		var tile := tiles_to_add[position] as SourceTile
		if tile.name == "water2" and tile.name_upper.is_empty():
			band[position] = true
	# Only whole bars: pieces under SANDBAR_MIN_CELLS stay water.
	var seen := {}
	for start: Vector2i in band:
		if seen.has(start):
			continue
		var piece: Array[Vector2i] = [start]
		seen[start] = true
		var index := 0
		while index < piece.size():
			var here := piece[index]
			index += 1
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var next := here + Vector2i(dx, dy) * 16
					if band.has(next) and not seen.has(next):
						seen[next] = true
						piece.append(next)
		if piece.size() >= SANDBAR_MIN_CELLS:
			print("Creature: sandbar of %d tiles at cell %s" % [piece.size(), SourceWorldData.pixel_to_cell(piece[piece.size() / 2])])
		if piece.size() < SANDBAR_MIN_CELLS:
			continue
		for position in piece:
			_raise_sand(tiles_to_add[position] as SourceTile, "rock1" if _roll(position) < 3 else "")
			raised[position] = true
	return raised

## Atolls: rings of sand with palms around a lagoon, far out at sea (over
## SEA_DISTANCE_MAX tiles from land) on archipelago / isles islands, with one
## gap in the ring. The ring is drawn one tile wide at radius 7-9; the shore
## pass widens it to 3 and the lagoon keeps radius 6+. Coral in the lagoon.
func _build_atolls(ocean: Dictionary, type: String, raised: Dictionary) -> void:
	var wanted: int = ATOLLS.get(type, 0)
	if wanted <= 0:
		return
	# Candidates in a hashed order (the generator's random sequence is left alone).
	var candidates: Array = []
	for position: Vector2i in ocean:
		if ocean[position] == 0 and posmod(position.x / 16, 4) == 0 and posmod(position.y / 16, 4) == 0:
			candidates.append(position)
	candidates.sort_custom(func(a, b): return _roll2(a) < _roll2(b))
	var centres: Array[Vector2i] = []
	for centre: Vector2i in candidates:
		if centres.size() >= wanted:
			break
		var radius := 7 + posmod(_roll2(centre), 3)
		var reach := radius + 4
		var clear := true
		for other in centres:
			if (other - centre).length() < float(reach * 16 * 3):
				clear = false
		for dy in range(-reach, reach + 1):
			if not clear: break
			for dx in range(-reach, reach + 1):
				if ocean.get(centre + Vector2i(dx, dy) * 16, -1) != 0:
					clear = false
					break
		if not clear:
			continue
		centres.append(centre)
		print("Creature: atoll at cell ", SourceWorldData.pixel_to_cell(centre))
		var gap := float(_roll(centre)) / 100.0 * TAU
		for dy in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var position := centre + Vector2i(dx, dy) * 16
				var tile := tiles_to_add[position] as SourceTile
				var offset := Vector2(dx, dy)
				var length := offset.length()
				# A little wobble so the ring is not a perfect circle.
				var r := float(radius) + (float(_roll(position) % 3) - 1.0) * 0.25
				if absf(length - r) < 0.55:
					if absf(angle_difference(offset.angle(), gap)) < 0.45:
						continue
					var roll := _roll2(position)
					_raise_sand(tile, "tree6" if roll < 22 else "rock1" if roll < 25 else "")
					raised[position] = true
				elif length < r - 2.5 and _roll2(position) < 7:
					tile.set_names("water2", SourceWorldData.reef_coral(position / 16))

## A water tile turned into beach sand (with an optional upper).
func _raise_sand(tile: SourceTile, upper: String) -> void:
	tile.set_names("sand1", upper)
	tile.biome = "beach"
	pokemon_to_add.erase(tile.position)

func _near(positions: Dictionary, position: Vector2i, radius: int) -> bool:
	if positions.is_empty():
		return false
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if positions.has(position + Vector2i(dx, dy) * 16):
				return true
	return false

## A second, independent 0-99 roll for the same position.
func _roll2(position: Vector2i) -> int:
	return _roll(position + Vector2i(7919 * 16, 104729 * 16))

## Tide pools: small clusters of shallow, walkable pool tiles (the puddle
## autotile) inside plain beach sand 2-10 tiles from the sea, rimmed here and there
## with brown rocks, with coral or seaweed in some (seaweed only on cold or volcanic
## islands). They are land, so the shore pass leaves them alone. Centres are
## picked in a hashed order, TIDE_POOL_SPACING apart.
func _build_tide_pools(type: String) -> void:
	if not _wants("tide_pools"):
		return
	var wanted: int = TIDE_POOLS.get(type, TIDE_POOLS_DEFAULT)
	var candidates: Array = []
	for position: Vector2i in tiles_to_add:
		if _pool_ground(position, 2, 8):
			candidates.append(position)
	candidates.sort_custom(func(a, b): return _roll2(a) < _roll2(b))
	var centres: Array[Vector2i] = []
	var spacing := float(TIDE_POOL_SPACING * 16)
	for centre: Vector2i in candidates:
		if centres.size() >= wanted:
			break
		var crowded := false
		for other in centres:
			if (other - centre).length() < spacing:
				crowded = true
				break
		if crowded:
			continue
		var rx := 1.9 + float(_roll(centre) % 3) * 0.5
		var ry := 1.4 + float(_roll2(centre) % 3) * 0.4
		var shape: Array[Vector2i] = []
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var position := centre + Vector2i(dx, dy) * 16
				var wobble := float(_roll(position) % 3) * 0.12
				if pow(dx / rx, 2) + pow(dy / ry, 2) <= 1.0 + wobble:
					shape.append(position)
		var fitting := {}
		for position in shape:
			if _pool_ground(position, 2, 10) and _all_sand_around(position):
				fitting[position] = true
		# Most of the shape must fit (no thin strands); lone cells are dropped.
		if fitting.size() * 10 < shape.size() * 7:
			continue
		var pool: Array[Vector2i] = []
		for position: Vector2i in fitting:
			for side: Vector2i in STEPS4:
				if fitting.has(position + side * 16):
					pool.append(position)
					break
		if pool.size() < 5:
			continue
		centres.append(centre)
		print("Creature: tide pool of %d tiles at cell %s" % [pool.size(), SourceWorldData.pixel_to_cell(centre)])
		var in_pool := {}
		for position in pool:
			in_pool[position] = true
		var cold := type == "frozen" or type == "volcanic"
		for position in pool:
			var tile := tiles_to_add[position] as SourceTile
			var roll := _roll2(position)
			var upper := ""
			if roll < 10:
				upper = SourceWorldData.reef_weed(position / 16, cold) if cold or roll < 4 else SourceWorldData.reef_coral(position / 16)
			# The shallowest step of the sea (Dec 9): pool1, the same rippling
			# shallow-water art as wading water, a shade lighter; a plant in
			# it is drawn sunk in that water (plant~pool1_<piece>).
			var piece := _shoal_piece(position)
			tile.set_names("pool1_%d" % piece, upper + "~pool1_%d" % piece if not upper.is_empty() else "")
			pokemon_to_add.erase(position)
		# Rocks on part of the rim, never all the way round.
		for position in pool:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var next := position + Vector2i(dx, dy) * 16
					if in_pool.has(next) or not _pool_ground(next, 1, 9):
						continue
					if _roll(next) < 18:
						(tiles_to_add[next] as SourceTile).set_names((tiles_to_add[next] as SourceTile).name, "rock1_color")
						pokemon_to_add.erase(next)


## Fjords: on frozen islands, sea inlets about 5 tiles wide that wind inland
## from the coast between snow-cliff rims (FJORD_RIM wide, mesa levels, so
## the ledge pass draws the cliffs). The rims stop short of the head, which
## opens onto land. They cut only plain tundra (snow / ice, bare or with
## trees), so mountains, rivers and landmarks are left whole. Built after the
## ocean fill; the shore pass later lines the water with a strip of sand.
## Debug: "Creature: fjord".
func _build_fjords(type: String) -> void:
	if not type in ["frozen", "fjordland"] or not _wants("fjords"):
		return
	# Fjord coast (Dec 8): many long inlets through forest, rims left green.
	var many := type == "fjordland"
	var wanted := FJORDS_MANY if many else FJORDS
	var max_length := FJORD_MAX_LENGTH * 2 if many else FJORD_MAX_LENGTH
	var count := _n * _n
	var plain := PackedByteArray()
	plain.resize(count)
	var starts: Array = []
	# The mouth may cross the beach (soft = beach sand or tundra); past
	# FJORD_MOUTH cells the fjord keeps to plain tundra.
	var soft := PackedByteArray()
	soft.resize(count)
	for k in count:
		var tile := tiles_to_add.get(_pos(k % _n, k / _n)) as SourceTile
		if tile == null:
			continue
		if _fjord_ground(tile) or (many and _fjord_forest(tile)):
			plain[k] = 1
			soft[k] = 1
		elif tile.biome == "beach" and tile.name.begins_with("sand") and tile.name_upper.is_empty() \
				and not _river.has(tile.position):
			soft[k] = 1
		if soft[k] == 1 and _coast[k] == 1:
			starts.append(k)
	starts.sort_custom(func(a, b): return _roll2(_pos(a % _n, a / _n)) < _roll2(_pos(b % _n, b / _n)))
	var bend := _noise(16, 1.0 / (_r * 0.12), 2)
	var level := PackedByteArray()
	level.resize(count)
	var water := {}
	var mouths: Array[Vector2] = []
	for start in starts:
		if mouths.size() >= wanted:
			break
		var i0: int = start % _n
		var j0: int = start / _n
		var crowded := false
		for mouth in mouths:
			if mouth.distance_to(Vector2(i0, j0)) < (22.0 if many else 30.0):
				crowded = true
		if crowded:
			continue
		# Head inland: towards the neighbour furthest from the sea.
		var heading := 0.0
		var best := -1
		for step in STEPS4:
			if _inside(i0 + step.x, j0 + step.y) and _coast[_idx(i0 + step.x, j0 + step.y)] > best:
				best = _coast[_idx(i0 + step.x, j0 + step.y)]
				heading = Vector2(step).angle()
		var point := Vector2(i0, j0)
		var path: Array[Vector2] = []
		for step in max_length:
			var i := roundi(point.x)
			var j := roundi(point.y)
			if not _inside(i, j) or (plain if step >= FJORD_MOUTH else soft)[_idx(i, j)] == 0:
				break
			path.append(point)
			point += Vector2.from_angle(heading + bend.get_noise_2d(point.x, point.y) * 0.9)
		if path.size() < FJORD_MIN_LENGTH:
			continue
		mouths.append(Vector2(i0, j0))
		var reach := ceili(FJORD_WATER + FJORD_RIM) + 1
		var nearest := {}
		for index in path.size():
			var p := path[index]
			for dj in range(-reach, reach + 1):
				for di in range(-reach, reach + 1):
					var i := roundi(p.x) + di
					var j := roundi(p.y) + dj
					if not _inside(i, j):
						continue
					var d := Vector2(i, j).distance_to(p)
					var k := _idx(i, j)
					if d <= FJORD_WATER + FJORD_RIM and (not nearest.has(k) or d < nearest[k][0]):
						nearest[k] = [d, index]
		for k: int in nearest:
			var d: float = nearest[k][0]
			var index: int = nearest[k][1]
			if d <= FJORD_WATER:
				if soft[k] == 1:
					water[k] = true
					level[k] = 0
			elif plain[k] == 1 and index < path.size() - 4 and not water.has(k):
				level[k] = 1
		var mid := path[path.size() / 2]
		print("Creature: fjord of %d cells at cell %s" % [path.size(), SourceWorldData.pixel_to_cell(_pos(roundi(mid.x), roundi(mid.y)))])
	if water.is_empty():
		return
	var sea_route: SourceRoute = null
	for k: int in water:
		var i := k % _n
		var j := k / _n
		for step in STEPS4:
			var next := tiles_to_add.get(_pos(i + step.x, j + step.y)) as SourceTile
			if next != null and next.name == "water2" and not water.has(_idx(i + step.x, j + step.y)):
				sea_route = next.route_belongs_to
				break
		if sea_route != null:
			break
	for k: int in water:
		var tile := tiles_to_add[_pos(k % _n, k / _n)] as SourceTile
		tile.set_names("water2", "")
		tile.route_belongs_to = sea_route
		pokemon_to_add.erase(tile.position)
	_tidy_mesa_levels(level)
	var all_tiles: Dictionary = {}
	var tile_levels: Dictionary = {}
	var rim_tiles: Array[SourceTile] = []
	for k in count:
		if level[k] == 0:
			continue
		var i := k % _n
		var j := k / _n
		var tile := tiles_to_add[_pos(i, j)] as SourceTile
		all_tiles[tile.position] = tile
		tile_levels[tile] = 1
		rim_tiles.append(tile)
		for dj in range(-1, 2):
			for di in range(-1, 2):
				var position := _pos(i + di, j + dj)
				if all_tiles.has(position) or level[_idx(i + di, j + dj)] != 0 or not tiles_to_add.has(position):
					continue
				var stand_in := (tiles_to_add[position] as SourceTile).copy_at(position)
				all_tiles[position] = stand_in
				tile_levels[stand_in] = 0
	_assign_mountain_ledges(all_tiles, tile_levels)
	for tile in rim_tiles:
		if many:
			continue
		if tile.name_upper.begins_with("ledges3_"):
			tile.set_names("snow2", tile.name_upper.replace("ledges3", "ledges3snow"))
			pokemon_to_add.erase(tile.position)

## Fjord coast: plain forest, grass or tundra ground a fjord may cut (no
## mountains, rivers, water or landmarks).
func _fjord_forest(tile: SourceTile) -> bool:
	if tile.is_water or _river.has(tile.position) or mountain_tiles.has(tile.position):
		return false
	if not tile.biome in ["deep_forest", "forest", "savanna", "tundra", "wooded_lake", "green", ""]:
		return false
	var upper := tile.name_upper
	return upper.is_empty() or upper.begins_with("tree") or upper.begins_with("bush") or upper.begins_with("grass") 			or upper.begins_with("flower") or upper.begins_with("stump") or upper.begins_with("rock")

## Plain tundra a fjord may cut: snow or ice ground, bare or with trees or
## icy boulders.
func _fjord_ground(tile: SourceTile) -> bool:
	if tile.biome != "tundra" or _river.has(tile.position) or mountain_tiles.has(tile.position):
		return false
	if not (tile.name.begins_with("snow") or tile.name == "ice2"):
		return false
	return tile.name_upper.is_empty() or tile.name_upper in ["tree4", "rock_ice2"]
## Plain, bare beach sand between `near` and `far` tiles from the sea.
func _pool_ground(position: Vector2i, near: int, far: int) -> bool:
	var tile := tiles_to_add.get(position) as SourceTile
	if tile == null or not tile.name_upper.is_empty():
		return false
	if not (tile.name in ["sand1", "sand2", "sand4", "sand4_tidalwater"]):
		return false
	var cell := _cell(position)
	if not _inside(cell.x, cell.y):
		return false
	var coast := _coast[_idx(cell.x, cell.y)]
	return coast >= near and coast <= far

## True when the 4 tiles beside `position` are all beach sand (any upper), so a
## pool sits inside the beach instead of against grass.
func _all_sand_around(position: Vector2i) -> bool:
	for side: Vector2i in STEPS4:
		var tile := tiles_to_add.get(position + side * 16) as SourceTile
		if tile == null or not tile.name.begins_with("sand"):
			return false
	return true

func _is_plain_dry_ground(tile: SourceTile) -> bool:
	if tile.is_water or _river.has(tile.position) or mountain_tiles.has(tile.position):
		return false
	if not (tile.name.begins_with("desert") or tile.name.begins_with("green_savanna") or tile.name == "sand1"):
		return false
	if tile.biome != "desert" and tile.biome != "savanna":
		return false
	return tile.name_upper in ["", "grass_savanna1", "grass_savanna2", "desert4_cracked"] \
			or tile.name_upper.begins_with("cactus")


## Canyons: a winding floor (ground level, CANYON_FLOOR half-width) between
## two raised rims CANYON_RIM wide, so the ledge pass draws cliffs facing into
## the gorge. The rims stop short of both ends of the path, leaving the floor
## open at each mouth: it can be walked through end to end, and anyone who
## jumps in can walk out without RIDE. Paths start in a hashed order on clear
## dry ground (`clear`: plain 5x5) and meander by a slow noise; one canyon,
## two when there is a lot of clear ground. Debug: "Creature: canyon".
func _carve_canyons(level: PackedByteArray, clear: PackedByteArray) -> void:
	if not _wants("canyons"):
		return
	var starts: Array = []
	for k in level.size():
		if clear[k] == 1 and posmod(k, 7) == 0:
			starts.append(k)
	if starts.is_empty():
		return
	var wanted := 2 if starts.size() * 7 > 5000 else 1
	starts.sort_custom(func(a, b): return _roll2(_pos(a % _n, a / _n)) < _roll2(_pos(b % _n, b / _n)))
	var bend := _noise(15, 1.0 / (_r * 0.15), 2)
	var made := 0
	var taken := PackedByteArray()
	taken.resize(level.size())
	for start in starts:
		if made >= wanted:
			break
		if taken[start] == 1:
			continue
		# Walk a meandering path while the ground stays clear.
		var heading := float(_roll(_pos(start % _n, start / _n))) / 100.0 * TAU
		var point := Vector2(start % _n, start / _n)
		var path: Array[Vector2] = []
		for step in CANYON_MAX_LENGTH:
			var k := _idx(roundi(point.x), roundi(point.y))
			if not _inside(roundi(point.x), roundi(point.y)) or clear[k] == 0 or taken[k] == 1 or level[k] != 0:
				break
			path.append(point)
			# Bends stay within about 70 degrees of the heading: no loops.
			var angle := heading + bend.get_noise_2d(point.x, point.y) * 1.2
			point += Vector2.from_angle(angle)
		if path.size() < CANYON_MIN_LENGTH:
			continue
		made += 1
		var reach := ceili(CANYON_FLOOR + CANYON_RIM) + 1
		# Nearest path point (distance, index) for each cell near the path.
		var nearest := {}
		for index in path.size():
			var p := path[index]
			for dj in range(-reach, reach + 1):
				for di in range(-reach, reach + 1):
					var i := roundi(p.x) + di
					var j := roundi(p.y) + dj
					if not _inside(i, j):
						continue
					var d := Vector2(i, j).distance_to(p)
					var k := _idx(i, j)
					if d <= CANYON_FLOOR + CANYON_RIM and (not nearest.has(k) or d < nearest[k][0]):
						nearest[k] = [d, index]
		var ends := 4
		for k: int in nearest:
			var d: float = nearest[k][0]
			var index: int = nearest[k][1]
			taken[k] = 1
			if d <= CANYON_FLOOR:
				level[k] = 0
				_canyon_floor(k, d)
			elif clear[k] == 1 and index >= ends and index < path.size() - ends:
				level[k] = maxi(level[k], 1)
		var mid := path[path.size() / 2]
		print("Creature: canyon of %d cells at cell %s" % [path.size(), SourceWorldData.pixel_to_cell(_pos(roundi(mid.x), roundi(mid.y)))])

## A canyon floor tile: a dry sandy wash with the odd boulder off the centre
## line. (Not desert4_cracked: cracked ground marks buried items.)
func _canyon_floor(k: int, d: float) -> void:
	var position := _pos(k % _n, k / _n)
	var tile := tiles_to_add.get(position) as SourceTile
	if tile == null or not _is_plain_dry_ground(tile):
		return
	var upper := "rock1_color" if d > 0.8 and _roll2(position) < 5 else ""
	tile.set_names("sand1", upper)
	pokemon_to_add.erase(position)
## Mesa levels: level 2 only well inside level 1, no thin strands, and no
## mesa smaller than MESA_MIN_CELLS.
func _tidy_mesa_levels(level: PackedByteArray) -> void:
	for target in [2, 1]:
		# Opening: erode twice, grow back twice (within the cells that had it).
		var mask := PackedByteArray()
		mask.resize(level.size())
		for k in level.size():
			mask[k] = 1 if level[k] >= target else 0
		var original := mask.duplicate()
		for pass_index in 4:
			var grow := pass_index >= 2
			var next := mask.duplicate()
			for j in range(1, _n - 1):
				for i in range(1, _n - 1):
					var k := j * _n + i
					var around := mask[k - 1] + mask[k + 1] + mask[k - _n] + mask[k + _n]
					if grow:
						if mask[k] == 0 and around > 0 and original[k] == 1:
							next[k] = 1
					elif mask[k] == 1 and around < 4:
						next[k] = 0
			mask = next
		for k in level.size():
			if level[k] >= target and mask[k] == 0:
				level[k] = target - 1
	# Level 2 at least 2 cells inside level 1 (room for both cliff edges).
	var inner := level.duplicate()
	for j in range(2, _n - 2):
		for i in range(2, _n - 2):
			var k := j * _n + i
			if level[k] != 2:
				continue
			for dj in range(-2, 3):
				for di in range(-2, 3):
					if level[(j + dj) * _n + i + di] == 0:
						inner[k] = 1
	for k in level.size():
		level[k] = inner[k]
	# Drop small mesas.
	var seen := PackedByteArray()
	seen.resize(level.size())
	for start in level.size():
		if level[start] == 0 or seen[start] == 1:
			continue
		var queue := PackedInt32Array([start])
		seen[start] = 1
		var head := 0
		while head < queue.size():
			var k := queue[head]
			head += 1
			for step in STEPS4:
				var ni := k % _n + step.x
				var nj := k / _n + step.y
				if not _inside(ni, nj):
					continue
				var nk := _idx(ni, nj)
				if level[nk] > 0 and seen[nk] == 0:
					seen[nk] = 1
					queue.append(nk)
		if queue.size() < MESA_MIN_CELLS:
			for k in queue:
				level[k] = 0

## Box blur (separable, `radius` cells) of a grid field.
func _blur(values: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var tmp := PackedFloat32Array()
	tmp.resize(values.size())
	var out := PackedFloat32Array()
	out.resize(values.size())
	var width := float(2 * radius + 1)
	for j in _n:
		var sum := 0.0
		for i in range(-radius, radius + 1):
			sum += values[j * _n + clampi(i, 0, _n - 1)]
		for i in _n:
			tmp[j * _n + i] = sum / width
			sum += values[j * _n + mini(i + radius + 1, _n - 1)] - values[j * _n + maxi(i - radius, 0)]
	for i in _n:
		var sum := 0.0
		for j in range(-radius, radius + 1):
			sum += tmp[clampi(j, 0, _n - 1) * _n + i]
		for j in _n:
			out[j * _n + i] = sum / width
			sum += tmp[mini(j + radius + 1, _n - 1) * _n + i] - tmp[maxi(j - radius, 0) * _n + i]
	return out

func _negated(values: PackedFloat32Array) -> PackedFloat32Array:
	var out := values.duplicate()
	for n in out.size():
		out[n] = -out[n]
	return out

func _count_land() -> int:
	var total := 0
	for k in _land.size():
		total += _land[k]
	return total

func _drop_small_mountains(minimum: int) -> void:
	var seen := PackedByteArray()
	seen.resize(_n * _n)
	for start in _n * _n:
		if _mountain[start] == 0 or seen[start] == 1:
			continue
		var queue := PackedInt32Array([start])
		seen[start] = 1
		var head := 0
		while head < queue.size():
			var k := queue[head]
			head += 1
			for step in STEPS4:
				var ni := k % _n + step.x
				var nj := k / _n + step.y
				if not _inside(ni, nj):
					continue
				var nk := _idx(ni, nj)
				if _mountain[nk] == 1 and seen[nk] == 0:
					seen[nk] = 1
					queue.append(nk)
		if queue.size() < minimum:
			for k in queue:
				_mountain[k] = 0

## Route objects are shared per biome within 48x48-cell blocks, so an island
## has several routes per biome like the blotch islands had.
func _route(cache: Dictionary, key: String, i: int, j: int, route_name: String, level: int) -> SourceRoute:
	var block := "%s:%d:%d" % [key, i / 48, j / 48]
	var route := cache.get(block) as SourceRoute
	if route == null:
		route = SourceRoute.new(route_name, level)
		cache[block] = route
	return route

func _blotch_state(kind: String) -> Dictionary:
	var state := {
		"done_oasis": 0, "num_darms": 10, "grass_tiles": {}, "forest_maze_tiles": {},
		"deep_forest_maze_tiles": [], "fence_spawns": [], "beach_route": null,
		"beach_plateau_route": null, "beach_water_route": null,
		"deep_forest_route": null, "is_maze": 1,
	}
	match kind:
		"island":
			state.beach_route = SourceRoute.new("", 2)
			state.deep_forest_route = SourceRoute.new("deep_forest", 33)
		"beach1":
			state.is_maze = 0
			state.beach_route = SourceRoute.new("beach2_rocks", 22)
			state.beach_plateau_route = SourceRoute.new("beach2_plateau", 22)
			state.beach_water_route = SourceRoute.new("beach2_water", 22)
		"wooded_lake1":
			state.beach_route = SourceRoute.new("wooded_lake_water1", 30)
	return state

func _make_lowland_tiles(deep_threshold: float) -> Dictionary:
	var routes := {}
	var island_state := _blotch_state("island")
	var beach_state := _blotch_state("beach1")
	var lake_state := _blotch_state("wooded_lake1")
	var desert_state := _blotch_state("desert")
	var island_distance := int(radius / 15)
	var desert_distance := int((radius / 18 + radius / 4) * float(recipe.get("desert_scale", 1.0)))
	var forest_layer: Dictionary = {}
	var pit_tiles: Dictionary = {}
	var order := PackedInt32Array()
	# A fixed scan order: rows from the bottom, so results depend only on the seed.
	for k in _n * _n:
		if _kind[k] != K_WATER and _mountain[k] == 0:
			order.append(k)
	for k in order:
		var i := k % _n
		var j := k / _n
		var edge := _pos(i, j)
		var tile: SourceTile = null
		match _kind[k]:
			K_SHORE:
				var width := _shore_width(i, j)
				var t := 1.0 - float(_coast[k]) / float(width + 1)
				var distance := float(island_distance) * (0.52 + 0.22 * t)
				tile = _make_island_tile(edge, distance, island_distance, _route(routes, "forest", i, j, "forest1", 40), island_state)
				forest_layer[edge] = tile
			K_BEACH:
				var width := _shore_width(i, j)
				var t := 1.0 - float(_coast[k]) / float(width + 1)
				tile = _make_beach_tile(edge, 400.0 * 0.5 * (1.0 - t), 400, _route(routes, "beach", i, j, "beach2", 12), beach_state)
			K_FOREST, K_DEEP:
				var depth := minf(float(_coast[k]), 40.0) / 40.0 * 0.6 + _moist[k] * 0.4
				var distance: float
				if _kind[k] == K_DEEP:
					distance = float(island_distance) * lerpf(0.24, 0.04, clampf((depth - deep_threshold) / 0.25, 0.0, 1.0))
				else:
					distance = float(island_distance) * lerpf(0.49, 0.26, clampf(depth / maxf(deep_threshold, 0.01), 0.0, 1.0))
				tile = _make_island_tile(edge, distance, island_distance, _route(routes, "forest", i, j, "forest1", 40), island_state)
				forest_layer[edge] = tile
			K_DESERT:
				tile = _make_desert_tile(edge, 0.0, desert_distance, _route(routes, "desert", i, j, "desert1", 40), desert_state)
			K_SAVANNA:
				tile = _make_savanna_tile(edge, _route(routes, "savanna", i, j, "savanna2", 22))
			K_LAKE:
				tile = _make_wooded_lake_tile(edge, _route(routes, "lake", i, j, "wooded_lake1", 40), lake_state)
			K_TUNDRA:
				tile = _make_snow_tile(edge, _route(routes, "snow", i, j, "snow1", 44), pit_tiles)
		if tile != null:
			tiles_to_add[edge] = tile
	# Ice pits fill 2x2 cells; their solid parts go in last.
	for position in pit_tiles:
		var cell := _cell(position)
		if _inside(cell.x, cell.y) and _kind[_idx(cell.x, cell.y)] == K_TUNDRA:
			tiles_to_add[position] = pit_tiles[position]
	# Grass patches and cacti the tile makers grew, on walkable ground only.
	for state in [island_state, beach_state, lake_state, desert_state]:
		var grass: Dictionary = state.grass_tiles
		for position in grass:
			var existing := tiles_to_add.get(position) as SourceTile
			if existing == null or existing.is_solid:
				continue
			if mountain_tiles.has(position):
				continue
			var cell := _cell(position)
			if not _inside(cell.x, cell.y) or _kind[_idx(cell.x, cell.y)] == K_WATER:
				continue
			tiles_to_add[position] = grass[position]
	# The forest maze, over the forest and deep forest.
	var maze_tiles: Dictionary = island_state.forest_maze_tiles
	# Creature Game: atoll islets are too narrow for the maze (Dec 9): open
	# ground with palms instead (recipe "forest_maze": false).
	if not _wants("forest_maze"):
		maze_tiles = {}
		island_state.deep_forest_maze_tiles.clear()
		var palms := 0
		for position: Vector2i in tiles_to_add:
			var ground := tiles_to_add[position] as SourceTile
			if not ground.name_upper.is_empty() or ground.is_water:
				continue
			if not (ground.name.begins_with("green") or ground.name.begins_with("grass")):
				continue
			var roll := _roll2(position)
			if roll < 9 and posmod(position.x / 16 + position.y / 16, 2) == 0:
				ground.set_names(ground.name, "tree6")
				palms += 1
			elif roll < 15:
				ground.set_names(ground.name, "bush2_color")
		print("Creature: atoll islets, %d palms" % palms)
	if not maze_tiles.is_empty():
		# Deep-forest marking is done below with a set: the maze's own pass
		# scans a list per tile, far too slow for a whole island.
		# One maze per landmass: a single maze over an island chain's bounding
		# box spent most of its time on the ocean between the islands. Each
		# landmass's maze works on its own tiles and is merged back.
		var groups := {}
		for position in tiles_to_add:
			var index := _landmass_of(_cell(position))
			if not groups.has(index):
				groups[index] = [{}, {}]
			groups[index][0][position] = tiles_to_add[position]
		for position in maze_tiles:
			var index := _landmass_of(_cell(position))
			if groups.has(index):
				groups[index][1][position] = maze_tiles[position]
		var indices := groups.keys()
		indices.sort()
		for index in indices:
			var own_tiles: Dictionary = groups[index][0]
			var own_maze: Dictionary = groups[index][1]
			if own_maze.is_empty():
				continue
			_apply_forest_maze(own_tiles, own_maze, [], island_state)
			tiles_to_add.merge(own_tiles, true)
	var deep_route := island_state.deep_forest_route as SourceRoute
	for position in island_state.deep_forest_maze_tiles:
		var tile := tiles_to_add.get(position) as SourceTile
		if tile == null:
			continue
		tile.route_belongs_to = deep_route
		tile.biome = "deep_forest"
		if tile.name == "grass2":
			tile.set_names("grass4", tile.name_upper)
	return {}

# --- Mountain ---------------------------------------------------------------

## Separate mountain ranges (4-connected). Fills `range_of` (position ->
## range id) and returns [id, cells, peak cell index] per range, biggest
## first; the peak is the cell farthest inside.
func _mountain_ranges(cells: Array[int], edge_distance: PackedInt32Array, range_of: Dictionary) -> Array:
	var seen := {}
	var result: Array = []
	for start in cells:
		if seen.has(start):
			continue
		var id := result.size()
		var queue: Array[int] = [start]
		seen[start] = true
		var top := start
		var head := 0
		while head < queue.size():
			var k := queue[head]
			head += 1
			range_of[_pos(k % _n, k / _n)] = id
			if edge_distance[k] > edge_distance[top] or (edge_distance[k] == edge_distance[top] and _height[k] > _height[top]):
				top = k
			for step in STEPS4:
				var ni := k % _n + step.x
				var nj := k / _n + step.y
				if not _inside(ni, nj):
					continue
				var nk := _idx(ni, nj)
				if _mountain[nk] == 1 and not seen.has(nk):
					seen[nk] = true
					queue.append(nk)
		result.append([id, queue.size(), top])
	result.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	return result

## Distance (cells) from each mountain cell to the mountain's edge: the
## true distance (8-way chamfer) plus a slow wobble so terrace rims wind.
func _soft_edge_distance(cells: Array[int]) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(_n * _n)
	d.fill(1.0e9)
	for k in cells:
		var i := k % _n
		var j := k / _n
		for step in STEPS4:
			var ni := i + step.x
			var nj := j + step.y
			if not _inside(ni, nj) or _mountain[_idx(ni, nj)] == 0:
				d[k] = 1.0
				break
	var fwd: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
	var order: Array[int] = cells.duplicate()
	order.sort()
	for pass_i in 2:
		if pass_i == 1: order.reverse()
		for k in order:
			var i: int = k % _n
			var j: int = k / _n
			for o in fwd:
				var step: Vector2i = o if pass_i == 0 else -o
				var ni := i + step.x
				var nj := j + step.y
				if not _inside(ni, nj): continue
				var nk := _idx(ni, nj)
				if _mountain[nk] == 0: continue
				var nd := d[nk] + (1.0 if step.x == 0 or step.y == 0 else 1.414)
				if nd < d[k]: d[k] = nd
	var wobble := _noise(31, 1.0 / 11.0, 2)
	# Dec 10: a slow swell too, so terraces on long straight ridges wander
	# instead of running parallel to the ridge for dozens of cells.
	var swell := _noise(37, 1.0 / 23.0, 1)
	for k in cells:
		d[k] = maxf(1.0, d[k] + wobble.get_noise_2d(float(k % _n), float(k / _n)) * 2.2 + swell.get_noise_2d(float(k % _n), float(k / _n)) * 8.0)
	return d

## Rounds every terrace: each level's area is smoothed (majority over a
## round 5x5, twice) and kept inside the level below, so rims are curves
## with no one-cell spurs or notches.
func _round_levels(_all_tiles: Dictionary, tile_levels: Dictionary) -> void:
	var top := 0
	var by_pos := {}
	for tile in tile_levels:
		by_pos[(tile as SourceTile).position] = int(tile_levels[tile])
		top = maxi(top, int(tile_levels[tile]))
	var below := {}
	var result := {}
	for position in by_pos:
		below[position] = true
		result[position] = 0
	for level in range(1, top + 1):
		var area := {}
		for position in by_pos:
			if int(by_pos[position]) >= level: area[position] = true
		for pass_i in 2:
			var next := {}
			for position in below:
				var count := 0
				var total := 0
				for dy in range(-2, 3):
					for dx in range(-2, 3):
						if dx * dx + dy * dy > 5: continue
						total += 1
						if area.has(position + Vector2i(dx, dy) * 16): count += 1
				if count * 2 > total: next[position] = true
			area = next
		for position in area: result[position] = level
		below = area
	for tile in tile_levels:
		tile_levels[tile] = int(result[(tile as SourceTile).position])

## Clips a blotch to a smooth, gently wobbling round shape (Dec 10):
## cells outside go, gaps inside are filled with a copy of a neighbour.
## radius in pixels.
func _clip_round(tiles: Dictionary, centre: Vector2i, radius: float, salt: int) -> void:
	if tiles.is_empty(): return
	var wobble := _noise(61 + salt, 1.0, 1)
	var reach := int(radius * 1.3 / 16.0) + 2
	var c := centre / 16
	var keep := {}
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var angle := atan2(float(dy), float(dx))
			var r := radius / 16.0 * (1.0 + 0.16 * wobble.get_noise_2d(cos(angle) * 1.6, sin(angle) * 1.6))
			if float(dx * dx + dy * dy) <= r * r:
				keep[centre + Vector2i(dx, dy) * 16] = true
	for position in tiles.keys():
		if not keep.has(position): tiles.erase(position)
	var added := true
	while added:
		added = false
		for position in keep:
			if tiles.has(position): continue
			for o in [Vector2i(16, 0), Vector2i(-16, 0), Vector2i(0, 16), Vector2i(0, -16)]:
				var like := tiles.get(position + o) as SourceTile
				if like == null: continue
				var tile := SourceTile.new(like.name if like.name_upper.is_empty() else like.name, position, "", like.color, like.route_belongs_to)
				tile.biome = like.biome
				tiles[position] = tile
				added = true
				break

## Rounds a blotch's outline (Dec 10): a cell is in when most of a round
## 5x5 around it is, twice over; new cells copy a neighbour's ground.
func _round_blotch(tiles: Dictionary) -> void:
	for pass_i in 2:
		var candidates := {}
		for position in tiles:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					candidates[position + Vector2i(dx, dy) * 16] = true
		var add: Array = []
		var drop: Array = []
		for position in candidates:
			var count := 0
			var total := 0
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					if dx * dx + dy * dy > 5: continue
					total += 1
					if tiles.has(position + Vector2i(dx, dy) * 16): count += 1
			var inside := count * 2 > total
			if inside and not tiles.has(position): add.append(position)
			elif not inside and tiles.has(position): drop.append(position)
		for position in drop: tiles.erase(position)
		for position in add:
			var like: SourceTile = null
			for o in [Vector2i(16, 0), Vector2i(-16, 0), Vector2i(0, 16), Vector2i(0, -16), Vector2i(16, 16), Vector2i(-16, -16), Vector2i(16, -16), Vector2i(-16, 16)]:
				like = tiles.get(position + o) as SourceTile
				if like != null: break
			if like == null: continue
			var tile := SourceTile.new(like.name, position, "", like.color, like.route_belongs_to)
			tile.biome = like.biome
			tiles[position] = tile

## The crater's lava pool (Dec 10): a few big rounded rock islands from
## slow noise instead of the old diagonal lattice, lava all along the
## pool's rim, no rock bits under 12 cells.
func _shape_lava_pool(pool: Dictionary, salt: int) -> void:
	var blobs := _noise(41 + salt * 7, 1.0 / 9.0, 2)
	var rock := {}
	for position in pool:
		var near_rim := false
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				if not pool.has(position + Vector2i(dx, dy) * 16): near_rim = true
		var cell: Vector2i = position / 16
		if not near_rim and blobs.get_noise_2d(float(cell.x), float(cell.y)) > 0.18:
			rock[position] = true
	for pass_i in 2:
		var next := {}
		for position in pool:
			var count := 0
			var total := 0
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					if dx * dx + dy * dy > 5: continue
					total += 1
					if rock.has(position + Vector2i(dx, dy) * 16): count += 1
			if count * 2 > total: next[position] = true
		rock = next
	var seen := {}
	for start in rock.keys():
		if seen.has(start): continue
		var group: Array = [start]
		seen[start] = true
		var head := 0
		while head < group.size():
			var at: Vector2i = group[head]
			head += 1
			for o in [Vector2i(16, 0), Vector2i(-16, 0), Vector2i(0, 16), Vector2i(0, -16)]:
				var nb: Vector2i = at + o
				if rock.has(nb) and not seen.has(nb):
					seen[nb] = true
					group.append(nb)
		if group.size() < 12:
			for position in group: rock.erase(position)
	for position in pool:
		var tile := pool[position] as SourceTile
		if rock.has(position):
			tile.set_names("volcano2", "")
		elif tile.name == "volcano2" or not "lava" in tile.name:
			tile.set_names("lava1_", "")

func _build_mountain() -> void:
	var cells: Array[int] = []
	for k in _n * _n:
		if _mountain[k] == 1:
			cells.append(k)
	if cells.is_empty():
		return
	# Distance to the mountain's edge (cells), so terraces start at the rim.
	var edge_distance := PackedInt32Array()
	edge_distance.resize(_n * _n)
	edge_distance.fill(1 << 20)
	var queue := PackedInt32Array()
	for k in cells:
		var i := k % _n
		var j := k / _n
		for step in STEPS4:
			var ni := i + step.x
			var nj := j + step.y
			if not _inside(ni, nj) or _mountain[_idx(ni, nj)] == 0:
				edge_distance[k] = 1
				queue.append(k)
				break
	var head := 0
	while head < queue.size():
		var k := queue[head]
		head += 1
		for step in STEPS4:
			var ni := k % _n + step.x
			var nj := k / _n + step.y
			if not _inside(ni, nj):
				continue
			var nk := _idx(ni, nj)
			if _mountain[nk] == 1 and edge_distance[nk] > edge_distance[k] + 1:
				edge_distance[nk] = edge_distance[k] + 1
				queue.append(nk)
	var soft_edge := _soft_edge_distance(cells)
	var low := INF
	var high := -INF
	for k in cells:
		low = minf(low, _height[k])
		high = maxf(high, _height[k])
	var levels := 7
	var peak := cells[0]
	for k in cells:
		if edge_distance[k] > edge_distance[peak] or (edge_distance[k] == edge_distance[peak] and _height[k] > _height[peak]):
			peak = k
	# Caldera: the main volcano is the young cone in the middle.
	if not _volcano_sites.is_empty():
		var site := _volcano_sites[0] + Vector2i(_g, _g)
		var nearest_site := INF
		for k in cells:
			var d := Vector2(k % _n, k / _n).distance_to(Vector2(site))
			if d < nearest_site:
				nearest_site = d
				peak = k
	# Separate ranges (one per island on a chain): each its own peak.
	var range_of := {}
	var ranges := _mountain_ranges(cells, edge_distance, range_of)
	var mountain_route := SourceRoute.new("mountain1", 33)
	var all_tiles: Dictionary = {}
	var tile_levels: Dictionary = {}
	var top := 0
	for k in cells:
		var i := k % _n
		var j := k / _n
		var by_height := int(float(levels) * (_height[k] - low) / maxf(0.0001, high - low))
		# Creature Game (Dec 9): wide plateaus between cliffs, so the 3/4
		# cliff faces (cliff_faces.gd) read as cliffs, not a stack of logs.
		# Dec 10: true (8-way) distance plus a wobble, so terrace edges wind.
		var level := clampi(mini(by_height, int((soft_edge[k] - 1.0) / float(TERRACE_STEP))), 0, levels)
		var tile := SourceTile.new("mountain3", _pos(i, j), "", true, mountain_route)
		tile.biome = "mountain"
		all_tiles[tile.position] = tile
		tile_levels[tile] = level
		top = maxi(top, level)
	# Dec 10: the volcano sits on one flat terrace (no terrace rims
	# running through its crater), at the level found round its foot.
	if _wants("volcano"):
		var foot := float(0.62 * 350.0 * float(recipe.get("volcano_scale", 1.0))) / 16.0 + 3.0
		var rim_level := 1 << 20
		var inside: Array = []
		for tile in tile_levels:
			var d := Vector2(_cell((tile as SourceTile).position)).distance_to(Vector2(_cell(_pos(peak % _n, peak / _n))))
			if d <= foot: inside.append(tile)
			elif d <= foot + 1.5: rim_level = mini(rim_level, int(tile_levels[tile]))
		if rim_level < (1 << 20):
			for tile in inside: tile_levels[tile] = mini(int(tile_levels[tile]), rim_level + 1)
	_round_levels(all_tiles, tile_levels)
	_smooth_mountain_levels(all_tiles, tile_levels)
	top = 0
	_mountain_level.clear()
	for tile in tile_levels:
		top = maxi(top, int(tile_levels[tile]))
		_mountain_level[tile.position] = int(tile_levels[tile])
	_assign_mountain_ledges(all_tiles, tile_levels)
	# Ice and ponds only on the upper terraces (as no_ice_here did).
	for raw_tile in all_tiles.values():
		var tile := raw_tile as SourceTile
		if int(tile_levels[tile]) < top - 2:
			no_ice_here[tile.position] = 1
	# The peak: a volcano, or a snowy / green summit.
	var peak_tile := all_tiles[_pos(peak % _n, peak / _n)] as SourceTile
	var summit: Dictionary = {}
	var volcano_route := SourceRoute.new("volcano1", 22)
	var peak_level := maxi(4, int(30.0 * float(radius) / 50000.0))
	if _wants("volcano"):
		var volcano_scale := float(recipe.get("volcano_scale", 1.0))
		apply_blotch("volcano1", peak_tile, int(350 * volcano_scale), summit, 0, false, volcano_route)
		_clip_round(summit, peak_tile.position, 0.62 * 350.0 * volcano_scale, 3)
		var lava: Dictionary = {}
		apply_blotch("volcano1_lava", peak_tile, int(200 * volcano_scale), lava, 0, false, volcano_route)
		_clip_round(lava, peak_tile.position, 0.62 * 200.0 * volcano_scale, 5)
		_shape_lava_pool(lava, 0)
		ledgify(lava, lava, "volcano2", "lava1_", "volcano")
		summit.merge(lava, true)
		ledgify(summit, summit, "volcano1", "lava1_", "volcano", "volcano1")
		# More volcanoes on the other big ranges (island chains, Dec 8),
		# smaller than the main one.
		var extra := int(recipe.get("extra_volcanoes", 0))
		var main_range: int = range_of.get(_pos(peak % _n, peak / _n), -1)
		for item in ranges:
			if extra <= 0:
				break
			if int(item[0]) == main_range or int(item[1]) < 40:
				continue
			extra -= 1
			var range_peak := all_tiles[_pos(int(item[2]) % _n, int(item[2]) / _n)] as SourceTile
			var scale := clampf(float(item[1]) / 1600.0, 0.22, 0.75) * volcano_scale
			var cone: Dictionary = {}
			apply_blotch("volcano1", range_peak, int(350 * scale), cone, 0, false, volcano_route)
			_clip_round(cone, range_peak.position, 0.62 * 350.0 * scale, 7 + extra)
			var pool: Dictionary = {}
			apply_blotch("volcano1_lava", range_peak, maxi(6, int(200 * scale * 0.7)), pool, 0, false, volcano_route)
			_clip_round(pool, range_peak.position, 0.62 * maxf(96.0, 200.0 * scale * 0.7), 9 + extra)
			_shape_lava_pool(pool, extra + 1)
			ledgify(pool, pool, "volcano2", "lava1_", "volcano")
			cone.merge(pool, true)
			ledgify(cone, cone, "volcano1", "lava1_", "volcano", "volcano1")
			for position in cone:
				if not summit.has(position):
					summit[position] = cone[position]
			print("Creature: extra volcano on a range of %d cells at cell %s" % [int(item[1]), SourceWorldData.pixel_to_cell(range_peak.position)])
		for raw_tile in summit.values():
			var tile := raw_tile as SourceTile
			if tile.name_upper == "soot1":
				tile.set_names(tile.name_upper)
	# Terrace covers: snow high up (by recipe), green slopes, bare rock.
	var snow := String(recipe.get("snow", "cap"))
	var snow_scale := float(recipe.get("snow_scale", 1.0))
	var snow_from := top + 1
	match snow:
		"cap", "ash":
			snow_from = top - int(round(1.5 * snow_scale))
		"wide":
			snow_from = top - int(round(3.0 * snow_scale))
	# Snow on every range's own top (island chains), not only the highest.
	var range_snow := {}
	if bool(recipe.get("snow_each", false)) and snow == "cap":
		var range_top := {}
		for tile in tile_levels:
			var id: int = range_of.get(tile.position, -1)
			range_top[id] = maxi(int(range_top.get(id, 0)), int(tile_levels[tile]))
		for id in range_top:
			if int(range_top[id]) >= 2:
				range_snow[id] = int(range_top[id]) - int(round(1.0 * snow_scale))
	var cover_noise := _noise(8, 1.0 / (_r * 0.08), 2)
	var green_state := _blotch_state("mtn_green1")
	green_state.beach_route = SourceRoute.new("mountain1_water1", 30)
	var routes := {}
	var biome_tiles: Dictionary = {}
	for raw_tile in all_tiles.values():
		var tile := raw_tile as SourceTile
		var position := tile.position
		if summit.has(position):
			biome_tiles[position] = summit[position]
			continue
		var cell := _cell(position)
		var level := int(30.0 * (1.0 - Vector2(position).distance_to(Vector2(origin)) / float(int(radius / 12))))
		level = clampi(level, 4, 30)
		var tile_level := int(tile_levels[tile])
		if tile_level == 0:
			level = 10
		var own_snow_from := snow_from
		if not range_snow.is_empty():
			own_snow_from = int(range_snow.get(range_of.get(position, -1), snow_from))
		if tile_level >= own_snow_from:
			if snow == "ash":
				biome_tiles[position] = _make_volcano_tile(position, volcano_route)
			else:
				biome_tiles[position] = _make_snow_tile(position, _route(routes, "snow", cell.x, cell.y, "snow1", level), biome_tiles)
		elif cover_noise.get_noise_2d(float(cell.x), float(cell.y)) > -0.3:
			biome_tiles[position] = _make_green_mountain_tile(position, _route(routes, "green", cell.x, cell.y, "mountain1", level), green_state)
	# Rock textures and boulders on the bare terraces (as the blotch generator).
	for raw_tile in all_tiles.values():
		var tile := raw_tile as SourceTile
		if not no_ice_here.has(tile.position):
			var rotated := SourceLibGDXMath.rotate_deg(Vector2(tile.position), 45.0)
			var offset_y := float(int(absf(rotated.y / 12.0)) % 14 - 7)
			var offset_x := float(int(absf(rotated.x / 12.0 - rotated.y / 12.0)) % 14 - 7)
			var offset_1 := absf(offset_x) + absf(offset_y)
			offset_y = float(absi(int(absf(rotated.y / 12.0)) % 20 - 10))
			offset_x = float(absi(int(absf(rotated.x / 12.0)) % 20 - 10))
			if offset_1 * ((offset_x + offset_y) / 5.0) > 14.0:
				tile.set_names("mountain4", tile.name_upper)
		if random.next_int(24) == 0 and not biome_tiles.has(tile.position):
			var rock_route: SourceRoute = null
			if random.next_int(2) == 0:
				rock_route = SourceRoute.new("", 22)
				_append_stored(rock_route, ["slugma", "geodude", "shuckle"], rock_route.level, 3)
			biome_tiles[tile.position] = SourceTile.new(tile.name, tile.position, "rock1_color", true, rock_route)
		if tile.name == "mountain3":
			var rotated := SourceLibGDXMath.rotate_deg(Vector2(tile.position), -15.0)
			var offset_y := float(int(absf(rotated.y / 8.0)) % 14 - 7)
			var offset_x := fmod(float(int(absf(rotated.x / 8.0))) - offset_y * 2.0, 14.0) - 7.0
			var offset_1 := absf(offset_x) + absf(offset_y)
			offset_y = float(absi(int(absf(rotated.y / 8.0)) % 20 - 10))
			offset_x = float(absi(int(absf(rotated.x / 8.0)) % 20 - 10))
			if offset_1 * ((offset_x + offset_y) / 5.0) > 16.0:
				tile.set_names("mountain6", tile.name_upper)
	for raw_tile in all_tiles.values():
		var mountain_tile := raw_tile as SourceTile
		if int(tile_levels[mountain_tile]) == 0:
			bottom_mountain_layer[mountain_tile.position] = true
			mountain_tile.is_bottom_mtn_layer = true
			continue
		var biome_tile := biome_tiles.get(mountain_tile.position) as SourceTile
		if biome_tile == null:
			continue
		if mountain_tile.name_upper == "":
			all_tiles[biome_tile.position] = biome_tile
			continue
		# A terrace ledge keeps its ledge; the cover only sets the ground.
		mountain_tile.name = "volcano1" if "lava" in biome_tile.name else biome_tile.name
		mountain_tile.biome = biome_tile.biome
		if "grass3" in mountain_tile.name:
			mountain_tile.name = "snow1"
		elif "grass2" in mountain_tile.name or "water" in mountain_tile.name:
			mountain_tile.name = "green1"
		if "ledges3" in mountain_tile.name_upper and "tundra" in mountain_tile.biome:
			mountain_tile.name_upper = mountain_tile.name_upper.replace("ledges3", "ledges3snow")
		elif "ledges3" in mountain_tile.name_upper and "volcano" in mountain_tile.name:
			mountain_tile.name_upper = mountain_tile.name_upper.replace("ledges3", "ledges3volcano")
		mountain_tile.set_names(mountain_tile.name, mountain_tile.name_upper)
	ledgify(all_tiles, all_tiles, "mountain4", "mountain3", "mountain")
	mountain_tiles = all_tiles
	tiles_to_add.merge(all_tiles, true)

# --- Graveyards, rivers -----------------------------------------------------

func _place_graveyards(deep_forest_tiles: Array[SourceTile]) -> void:
	var place_number := random.next_int(2) + 2
	var tries := 20
	while not deep_forest_tiles.is_empty():
		var patch_origin := deep_forest_tiles[random.next_int(deep_forest_tiles.size())]
		var current := tiles_to_add.get(patch_origin.position) as SourceTile
		if current == null or current.biome == "graveyard" or mountain_tiles.has(patch_origin.position):
			tries -= 1
			if tries > 0:
				continue
			break
		var new_tiles: Dictionary = {}
		apply_blotch("graveyard1", patch_origin, 300, new_tiles, 0, false, SourceRoute.new("graveyard1", 22))
		for position in new_tiles:
			if mountain_tiles.has(position):
				continue
			var cell := _cell(position)
			if not _inside(cell.x, cell.y) or _land[_idx(cell.x, cell.y)] == 0:
				continue
			tiles_to_add[position] = new_tiles[position]
		place_number -= 1
		if place_number <= 0:
			break

## Rivers follow the zero lines of a smooth noise: long meandering curves that
## cross the island and run out to sea.
func _carve_rivers() -> void:
	if float(_params[7]) <= 0.0:
		return
	# Wider than the per-type value: the shore pass turns a tile on each side
	# into bank, which left narrow stretches as a broken trickle.
	var width: float = float(_params[7]) * RIVER_WIDTH_SCALE + RIVER_WIDTH_ADD
	if width <= 0.0:
		return
	var river_noise := _noise(9, 1.0 / (_r * 0.7), 2)
	var wobble := _noise(10, 1.0 / (_r * 0.15), 1)
	var river_route := SourceRoute.new("wooded_lake_water1", 30)
	for k in _n * _n:
		if _land[k] == 0 or _mountain[k] == 1:
			continue
		var i := k % _n
		var j := k / _n
		# Distance (cells) to the noise's zero line = |n| / |gradient n|, so a
		# river keeps its width where the noise flattens out (no lake blobs).
		var value := river_noise.get_noise_2d(float(i), float(j))
		var gx := river_noise.get_noise_2d(float(i) + 1.0, float(j)) - value
		var gy := river_noise.get_noise_2d(float(i), float(j) + 1.0) - value
		var distance := absf(value) / maxf(sqrt(gx * gx + gy * gy), 0.0005)
		var local_width := width * (1.0 + RIVER_WOBBLE * wobble.get_noise_2d(float(i), float(j)))
		# Deltas: the last cells before the sea fan out. (No sandbars inside:
		# the shore pass rings every bit of land in water with sand, which
		# filled the channels.)
		if _coast[k] < DELTA_REACH:
			local_width *= 1.0 + DELTA_FAN * float(DELTA_REACH - _coast[k]) / float(DELTA_REACH)
		if distance >= local_width:
			continue
		var position := _pos(i, j)
		var tile := tiles_to_add.get(position) as SourceTile
		if tile == null or tile.is_tidal:
			continue
		var names := tile.name + " " + tile.name_upper
		if "grave" in names or "fence" in names or "keystone" in names:
			continue
		if _kind[k] == K_DESERT:
			tile.set_names("sand1")
		elif _kind[k] == K_TUNDRA:
			tile.set_names("ice2")
		else:
			tile.route_belongs_to = river_route
			_river[position] = true
			tile.set_names("water2")
		pokemon_to_add.erase(position)

## Lakes in the wooded-lake country (and the forest, less often), with islands where the lake noise peaks
## (a bridge reaches the bigger ones: lake water counts as river for
## _bridge_rivers). Lakes smaller than LAKE_MIN_CELLS are left as land.
func _build_lakes() -> void:
	if not _wants("lakes"):
		return
	var count := _n * _n
	var lake_noise := _noise(15, 1.0 / (_r * 0.26), 2)
	var lake := PackedByteArray()
	lake.resize(count)
	for k in count:
		if (_kind[k] != K_LAKE and _kind[k] != K_FOREST) or _mountain[k] == 1 or _coast[k] <= 10:
			continue
		var value := lake_noise.get_noise_2d(float(k % _n), float(k / _n))
		# Ordinary forest holds only the deepest parts of a lake.
		if _kind[k] == K_FOREST:
			value -= LAKE_FOREST_PENALTY
		if value > LAKE_ISLE:
			lake[k] = 2
		elif value > LAKE_LOW:
			lake[k] = 1
	# Lakes (water and islands together) by component; small ones are dropped.
	var seen := PackedByteArray()
	seen.resize(count)
	var route := SourceRoute.new("wooded_lake_water1", 30)
	for start in count:
		if lake[start] == 0 or seen[start] == 1:
			continue
		var queue := PackedInt32Array([start])
		seen[start] = 1
		var head := 0
		var water := 0
		while head < queue.size():
			var k := queue[head]
			head += 1
			if lake[k] == 1:
				water += 1
			for step in STEPS4:
				var ni := k % _n + step.x
				var nj := k / _n + step.y
				if not _inside(ni, nj):
					continue
				var nk := _idx(ni, nj)
				if lake[nk] != 0 and seen[nk] == 0:
					seen[nk] = 1
					queue.append(nk)
		if water < LAKE_MIN_CELLS:
			continue
		for k in queue:
			if lake[k] != 1:
				continue
			var position := _pos(k % _n, k / _n)
			var tile := tiles_to_add.get(position) as SourceTile
			if tile == null or tile.is_tidal:
				continue
			var names := tile.name + " " + tile.name_upper
			if "grave" in names or "fence" in names or "keystone" in names:
				continue
			tile.route_belongs_to = route
			tile.set_names("water2")
			_river[position] = true
			pokemon_to_add.erase(position)

## Where a river runs into a mountain, it continues straight up the terraces
## as a stream STREAM_WIDTH wide: water on each terrace, waterfalls down each
## terrace ledge (the shore pass turns the stream's outer columns into sandy
## banks, so it must be 3 wide for water to survive). A stream stops at a
## corner ledge, snow, the summit, or a drop, and is kept only if it has a
## waterfall. Stream water counts as river, so the bridge pass can cross it.
func _build_mountain_streams() -> void:
	protected_water.clear()
	if not _wants("waterfalls") or _mountain_level.is_empty() or _river.is_empty():
		return
	var sides: Array[Vector2i] = [Vector2i(16, 0), Vector2i(-16, 0), Vector2i(0, 16), Vector2i(0, -16)]
	var starts: Array = []
	var river_cells: Array = _river.keys()
	river_cells.sort()
	for position: Vector2i in river_cells:
		for side in sides:
			if _mountain_level.get(position + side, -1) != 0:
				continue
			# Only where the river meets the mountain head on: a 3-wide block
			# 4 deep straight in is all mountain.
			var across := Vector2i(side.y, side.x)
			var head_on := true
			for depth in 4:
				for offset in [-1, 0, 1]:
					if not _mountain_level.has(position + side * (depth + 1) + across * offset):
						head_on = false
			if head_on:
				starts.append([position + side, side])
	var route := SourceRoute.new("wooded_lake_water1", 30)
	var made: Array[Vector2i] = []
	for start in starts:
		if made.size() >= STREAMS_MAX:
			break
		var origin_cell: Vector2i = start[0]
		var dir: Vector2i = start[1]
		var too_close := false
		for other in made:
			if Vector2(other - origin_cell).length() < STREAM_SPACING * 16.0:
				too_close = true
		if too_close:
			continue
		var across := Vector2i(dir.y, dir.x)
		var rows: Array = []
		var falls := 0
		var last_fall := -1
		var p := origin_cell
		var level := 0
		var prev := p
		var visited := {}
		var turns := 0
		for step in STREAM_MAX_LENGTH:
			var found := _stream_row(p, dir, across, level)
			# Blocked (a corner, or leaving the mountain): try one tile to
			# either side, then a turn toward higher ground. Not on the first
			# row, which must meet the river.
			if found.is_empty() and step > 0:
				for shift in [across, -across]:
					if visited.has(p + shift):
						continue
					found = _stream_row(p + shift, dir, across, level)
					if not found.is_empty():
						p += shift
						break
				if found.is_empty() and turns < STREAM_TURNS:
					var options: Array = [across, -across]
					options.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _ahead_level(prev, a) > _ahead_level(prev, b))
					for turn: Vector2i in options:
						var q: Vector2i = prev + turn * 2
						if visited.has(q) or visited.has(prev + turn):
							continue
						found = _stream_row(q, turn, Vector2i(turn.y, turn.x), level)
						if not found.is_empty():
							p = q
							dir = turn
							across = Vector2i(turn.y, turn.x)
							turns += 1
							break
			if found.is_empty():
				break
			prev = p
			for offset in [-1, 0, 1]:
				visited[p + across * offset] = true
			found.append(p)
			rows.append(found)
			if found[1] != null:
				falls += 1
				last_fall = rows.size() - 1
			level = int(_mountain_level[p])
			p += dir
		if falls == 0:
			continue
		# End in a short pool above the last waterfall.
		rows.resize(mini(rows.size(), last_fall + 1 + STREAM_POOL))
		for entry in rows:
			var fall := entry[1] as SourceTile
			if fall != null:
				fall.route_belongs_to = route
				fall.set_names("water2", fall.name_upper)
				_waterfallify(fall)
				pokemon_to_add.erase(fall.position)
				# Creature Game: the whole stream goes over the edge (Dec 9):
				# the straight cliff cells either side of the fall fall too.
				for step in [Vector2i(16, 0), Vector2i(-16, 0), Vector2i(0, 16), Vector2i(0, -16)]:
					var side := tiles_to_add.get(fall.position + step) as SourceTile
					if side == null or side.name_upper != fall.name_upper:
						continue
					var names := side.name + " " + side.name_upper
					if "snow" in names or "lava" in names or "ice" in names or "volcano" in names:
						continue
					side.route_belongs_to = route
					side.set_names("water2", side.name_upper)
					_waterfallify(side)
					pokemon_to_add.erase(side.position)
			if fall == null:
				protected_water[entry[2]] = true
			var row: Array[SourceTile] = entry[0]
			for tile in row:
				tile.route_belongs_to = route
				tile.set_names("water2")
				_river[tile.position] = true
				pokemon_to_add.erase(tile.position)
		made.append(origin_cell)

## Hot springs on the mountain: a 5x4 pool object on a flat terrace (one
## level, no ledges, water or lava, with a one-tile margin), highest
## terraces and those beside snow or volcanic rock first. Volcanic and
## frozen islands get two. The object is drawn from its top-left tile; the
## rest of its tiles get the invisible "solid" upper.
func _build_hot_springs(type: String) -> void:
	if not _wants("hot_springs") or _mountain_level.is_empty():
		return
	var wanted := 2 if type in ["volcanic", "frozen", "hotspot", "arc", "caldera"] else 1
	var candidates: Array = []
	var positions: Array = _mountain_level.keys()
	positions.sort()
	for anchor: Vector2i in positions:
		var level: int = _mountain_level[anchor]
		if level < 1:
			continue
		var ok := true
		var warm := false
		for dy in range(-1, HOT_SPRING_SIZE.y + 1):
			for dx in range(-1, HOT_SPRING_SIZE.x + 1):
				var q := anchor + Vector2i(dx, dy) * 16
				var tile := tiles_to_add.get(q) as SourceTile
				if tile == null or _mountain_level.get(q, -1) != level or _river.has(q):
					ok = false
					break
				var names := tile.name + " " + tile.name_upper
				if tile.name_upper.begins_with("ledges") or "water" in names or "lava" in names or "ice" in names or "solid" in names:
					ok = false
					break
				if "snow" in names or "volcano" in names:
					warm = true
			if not ok:
				break
		if ok:
			candidates.append([level * 10 + (5 if warm else 0), anchor])
	candidates.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var placed: Array[Vector2i] = []
	for candidate in candidates:
		if placed.size() >= wanted:
			break
		var anchor: Vector2i = candidate[1]
		var too_close := false
		for other in placed:
			if Vector2(other - anchor).length() < HOT_SPRING_SPACING * 16.0:
				too_close = true
		if too_close:
			continue
		for dy in HOT_SPRING_SIZE.y:
			for dx in HOT_SPRING_SIZE.x:
				var q := anchor + Vector2i(dx, dy) * 16
				var tile := tiles_to_add[q] as SourceTile
				tile.set_names(tile.name, "hot_spring1" if q == anchor else "solid")
				pokemon_to_add.erase(q)
		placed.append(anchor)

## Geysers (Dec 8): recipe "geysers" vents on flat terrace ground (a clear
## 3x3 on one level), best a few tiles from a hot spring, then high up and
## near volcanic ground; at least 6 tiles apart. The vent is a one-tile
## solid upper (geyser1) whose plume animates (source_world_data.gd).
func _build_geysers() -> void:
	var wanted := int(recipe.get("geysers", 0))
	if wanted <= 0 or _mountain_level.is_empty():
		return
	var springs: Array[Vector2i] = []
	for position: Vector2i in _mountain_level:
		var tile := tiles_to_add.get(position) as SourceTile
		if tile != null and tile.name_upper == "hot_spring1":
			springs.append(position + Vector2i(2, 1) * 16)
	var candidates: Array = []
	for anchor: Vector2i in _mountain_level:
		var level: int = _mountain_level[anchor]
		if level < 1:
			continue
		var ok := true
		var warm := false
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q := anchor + Vector2i(dx, dy) * 16
				var tile := tiles_to_add.get(q) as SourceTile
				if tile == null or _mountain_level.get(q, -1) != level or _river.has(q):
					ok = false
					break
				var names := tile.name + " " + tile.name_upper
				if tile.name_upper.begins_with("ledges") or "water" in names or "lava" in names or "ice" in names 						or "solid" in names or "hot_spring" in names or "geyser" in names or tile.is_solid:
					ok = false
					break
				if "volcano" in names or "soot" in names:
					warm = true
			if not ok:
				break
		if not ok:
			continue
		var score := level * 10 + (20 if warm else 0) + _roll(anchor) / 10
		for spring in springs:
			var d := Vector2(spring - anchor).length() / 16.0
			if d >= 4.0 and d <= 12.0:
				score += 60
		candidates.append([score, anchor])
	candidates.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var placed: Array[Vector2i] = []
	for candidate in candidates:
		if placed.size() >= wanted:
			break
		var anchor: Vector2i = candidate[1]
		var crowded := false
		for other in placed:
			if Vector2(other - anchor).length() < 6.0 * 16.0:
				crowded = true
		if crowded:
			continue
		var tile := tiles_to_add[anchor] as SourceTile
		tile.set_names(tile.name, "geyser1")
		pokemon_to_add.erase(anchor)
		placed.append(anchor)
		print("Creature: geyser at cell %s" % SourceWorldData.pixel_to_cell(anchor))

## Mean terrace level of the 6 tiles from `p` toward `dir` (off the mountain
## counts as -1).
func _ahead_level(p: Vector2i, dir: Vector2i) -> float:
	var total := 0.0
	for k in range(1, 7):
		total += float(_mountain_level.get(p + dir * k, -1))
	return total / 6.0

## One 3-wide stream row centred on `p`: [tiles to flood, waterfall tile or
## null], or [] if the stream can't go there: off the mountain, snow / lava /
## water, the middle going downhill or on a ledge that isn't straight across
## with its low side downstream. Cliff edges are staircases, so only the
## middle has to be a clean ledge for a waterfall; ledges and lower ground
## beside the stream are left as they are.
func _stream_row(p: Vector2i, dir: Vector2i, across: Vector2i, level: int) -> Array:
	var fall: SourceTile = null
	var row: Array[SourceTile] = []
	for offset in [0, -1, 1]:
		var q: Vector2i = p + across * offset
		var tile := tiles_to_add.get(q) as SourceTile
		if tile == null or not _mountain_level.has(q):
			return []
		var names := tile.name + " " + tile.name_upper
		if "snow" in names or "volcano" in names or "lava" in names or "ice" in names or "water" in names:
			return []
		var ledge := tile.name_upper.begins_with("ledges3")
		if offset == 0:
			if int(_mountain_level[q]) < level:
				return []
			if ledge:
				var suffix := tile.name_upper.get_slice("_", 1)
				var lower: Vector2i = {"N": Vector2i(0, -16), "S": Vector2i(0, 16), "E": Vector2i(-16, 0), "W": Vector2i(16, 0)}.get(suffix, Vector2i.ZERO)
				if tile.name_upper.get_slice_count("_") != 2 or lower != -dir:
					return []
				fall = tile
				continue
		elif fall != null or ledge or int(_mountain_level[q]) < level:
			continue
		row.append(tile)
	return [row, fall]

# --- Landmark placement rules -----------------------------------------------

func _measure_depths(desert_tiles: Array[SourceTile], deep_forest_tiles: Array[SourceTile]) -> void:
	_desert_depth = _region_depth(desert_tiles)
	_deep_depth = _region_depth(deep_forest_tiles)

## Cells from each tile to the edge of its region.
func _region_depth(region: Array[SourceTile]) -> Dictionary:
	var depth: Dictionary = {}
	var member: Dictionary = {}
	for tile in region:
		member[tile.position] = true
	var queue: Array[Vector2i] = []
	for tile in region:
		for step in STEPS4:
			if not member.has(tile.position + step * 16):
				depth[tile.position] = 1
				queue.append(tile.position)
				break
	var head := 0
	while head < queue.size():
		var position := queue[head]
		head += 1
		var d := int(depth[position])
		for step in STEPS4:
			var next: Vector2i = position + step * 16
			if member.has(next) and not depth.has(next):
				depth[next] = d + 1
				queue.append(next)
	return depth

## Tiles of a region, deepest first (ties by a hash of the island and the
## position, never the generator's random stream).
func _deepest_first(region: Array, depth: Dictionary) -> Array:
	var keyed: Array = []
	for raw_tile in region:
		var tile := raw_tile as SourceTile
		if tile == null:
			continue
		keyed.append([int(depth.get(tile.position, 0)), hash([radius, _base_seed, tile.position]), tile])
	keyed.sort_custom(func(a: Array, b: Array) -> bool:
		return int(a[0]) > int(b[0]) if int(a[0]) != int(b[0]) else int(a[1]) < int(b[1]))
	var out: Array = []
	for entry in keyed:
		out.append(entry[2])
	return out

## A box is good ground when every sampled cell is land, not mountain and
## not sea (rivers and ponds are fine: the landmark overwrites them).
func _box_on_land(box: Rect2i, step := 32) -> bool:
	if _hits_caldera(box):
		return false
	var start := Vector2i(box.position.x - posmod(box.position.x, 16), box.position.y - posmod(box.position.y, 16))
	for y in range(start.y, box.end.y + 1, step):
		for x in range(start.x, box.end.x + 1, step):
			var p := Vector2i(x, y)
			if mountain_tiles.has(p):
				return false
			var cell := _cell(p)
			if not _inside(cell.x, cell.y) or _land[_idx(cell.x, cell.y)] == 0:
				return false
	return true

## Ruins go in the heart of the desert, the oasis deep in the desert too but
## clear of the ruins.
func _place_source_landmarks(desert_tiles: Array, deep_forest_tiles: Array) -> Dictionary:
	var hitboxes: Array[Rect2i] = [Rect2i(0, 0, 1056, 1056), Rect2i(0, 0, 640, 640), Rect2i(0, 0, 208, 160)]
	var origins: Array = [null, null, null]
	var mansion_box := Rect2i(-100000, -100000, 0, 0)
	var ordered := _deepest_first(desert_tiles, _desert_depth)
	if ordered.is_empty():
		ordered = _deepest_first(deep_forest_tiles, _deep_depth)
	var chosen: Array[Vector2i] = []
	for landmark_index in [0, 1]:
		if landmark_index == 0 and done_desert_ruins:
			continue
		if landmark_index == 1 and not _wants("oasis"):
			continue
		var fallback := Vector2i.ZERO
		var found := false
		for raw_tile in ordered:
			var tile := raw_tile as SourceTile
			var position := tile.position
			if landmark_index == 0 and (posmod(position.x, 32) != 0 or posmod(position.y, 32) != 16):
				continue
			if fallback == Vector2i.ZERO:
				fallback = position
			var box := _centered_rect(position, hitboxes[landmark_index].size)
			var clash := false
			for other in range(landmark_index):
				if origins[other] != null and box.intersects(hitboxes[other]):
					clash = true
			if clash:
				continue
			var core := _centered_rect(position, Vector2i(320, 320))
			if not _box_on_land(core):
				continue
			origins[landmark_index] = position
			hitboxes[landmark_index] = box
			found = true
			break
		if not found:
			origins[landmark_index] = fallback
			hitboxes[landmark_index] = _centered_rect(fallback, hitboxes[landmark_index].size)
	if not done_desert_ruins and origins[0] != null:
		generate_desert_ruins(Vector2i(origins[0]))
		already_used_dungeons.append("desert_ruins1")
		done_desert_ruins = true
	if _wants("oasis") and origins[1] != null:
		generate_oasis(Vector2i(origins[1]))
	for index in range(3):
		if origins[index] == null:
			origins[index] = Vector2i.ZERO
	return {"hitboxes": hitboxes, "origins": origins, "mansion_box": mansion_box}

## The mansion stands deep in the deep forest on flat dry land; the rest of
## the cleanup (key, trees, rocks) is the original pass.
func _cleanup_and_place_deep_forest_landmarks(deep_forest_tiles: Array, hitboxes: Array, initial_mansion_box: Rect2i) -> void:
	if not done_pkmn_mansion:
		for raw_tile in _deepest_first(deep_forest_tiles, _deep_depth):
			var tile := raw_tile as SourceTile
			var box := _centered_rect(tile.position, Vector2i(528, 496))
			if box.intersects(hitboxes[0]) or box.intersects(hitboxes[1]):
				continue
			# Room for the mansion, its yard and the path in front.
			if not _box_on_land(box.grow(32)):
				continue
			if not already_used_dungeons.has("mansion1"):
				already_used_dungeons.append("mansion1")
			done_pkmn_mansion = true
			generate_mansion(tile.position)
			break
	super._cleanup_and_place_deep_forest_landmarks(deep_forest_tiles, hitboxes, initial_mansion_box)

## The Regi cave: deep in the deep forest, as far from the mansion as it fits.
func _add_required_regi_after_source_world(source_candidates: Array) -> void:
	if not _wants("regi"):
		return
	var far: Array = []
	var near: Array = []
	for raw_tile in _deepest_first(source_candidates, _deep_depth):
		var tile := raw_tile as SourceTile
		var is_far := true
		for mansion in placed_mansion_origins:
			if Vector2(tile.position - mansion).length() < REGI_MANSION_GAP:
				is_far = false
				break
		(far if is_far else near).append(tile)
	for group in [far, near]:
		for raw_tile in group:
			var candidate := raw_tile as SourceTile
			var current := tiles_to_add.get(candidate.position) as SourceTile
			if current == null or current.biome != "deep_forest":
				continue
			var bounds := _centered_rect(candidate.position, Vector2i(208, 160))
			if not _box_on_land(bounds.grow(48), 16):
				continue
			var structure_overlap := false
			for position in _regi_exterior_positions(candidate.position):
				var tile := tiles_to_add.get(position) as SourceTile
				if tile != null and ("pkmnmansion" in tile.name or "pkmnmansion" in tile.name_upper or "building" in tile.name or "building" in tile.name_upper or "ruins" in tile.name or tile.name_upper == "pokemon_mansion_key" or "grave" in tile.name or "fence" in tile.name_upper):
					structure_overlap = true
					break
			if structure_overlap:
				continue
			generate_regi_dungeon(candidate.position)
			for position in pokemon_to_add.keys():
				if bounds.has_point(position):
					var tile := tiles_to_add.get(position) as SourceTile
					if tile != null and (tile.is_solid or "door" in tile.name):
						pokemon_to_add.erase(position)
			if not already_used_dungeons.has("regi1"):
				already_used_dungeons.append("regi1")
			return

## Morphological opening of the mountain mask: erode then grow back, which
## removes thin ridges and strands but keeps solid massifs.
func _open_mountains(steps: int) -> void:
	for pass_index in steps * 2:
		var grow := pass_index >= steps
		var next := _mountain.duplicate()
		for k in _n * _n:
			if _land[k] == 0:
				continue
			var i := k % _n
			var j := k / _n
			if grow:
				if _mountain[k] == 1 or _coast[k] < 5:
					continue
				for step in STEPS4:
					if _inside(i + step.x, j + step.y) and _mountain[_idx(i + step.x, j + step.y)] == 1:
						next[k] = 1
						break
			elif _mountain[k] == 1:
				for step in STEPS4:
					if not _inside(i + step.x, j + step.y) or _mountain[_idx(i + step.x, j + step.y)] == 0:
						next[k] = 0
						break
		_mountain = next

## Where the landmasses go. An ordinary island is one landmass at the centre.
## An island chain (recipe "landmasses" 2-7) has landmasses of varying size:
## one large one (two from five landmasses up), the rest medium and small.
## They are placed biggest first, each at the free spot nearest the centre
## that keeps an open sea crossing (_gap cells) to every other one.
func _plan_landmasses() -> void:
	_centers = [Vector2.ZERO]
	_radii = [_r]
	_gap = 0.0
	_ages = []
	_ring_landmass = -1
	_volcano_sites = []
	_twin_axis = Vector2.ZERO
	if _plan_special():
		return
	var count := clampi(int(recipe.get("landmasses", 1)), 1, 7)
	if count <= 1:
		return
	_gap = float(28 + random.next_int(15))
	var large := 2 if count >= 5 else 1
	var sizes: Array[float] = []
	for index in count:
		if index < large:
			sizes.append(0.50 + float(random.next_int(11)) / 100.0)
		elif index < large + (count - large) / 2:
			sizes.append(0.32 + float(random.next_int(11)) / 100.0)
		else:
			sizes.append(0.20 + float(random.next_int(11)) / 100.0)
	# Total land a little above one island's, growing slowly with the count.
	var area := 0.0
	for size in sizes:
		area += size * size
	var scale := sqrt((0.95 + 0.05 * float(count)) / area)
	_centers = []
	_radii = []
	for size in sizes:
		var own := maxf(0.18, size * scale) * _r
		if _centers.is_empty():
			_centers.append(Vector2.ZERO)
			_radii.append(own)
			continue
		var best := Vector2.ZERO
		var best_distance := INF
		var first_angle := float(random.next_int(360))
		for step in 72:
			var direction := Vector2.from_angle((first_angle + float(step) * 5.0) * PI / 180.0)
			# The nearest distance along this direction that clears all others.
			var distance := 0.0
			for index in _centers.size():
				var need := 1.15 * (own + _radii[index]) + _gap
				var centre: Vector2 = _centers[index]
				# Solve |direction * t - centre| = need for the far root.
				var along := direction.dot(centre)
				var across := centre.length_squared() - along * along
				if across < need * need:
					distance = maxf(distance, along + sqrt(need * need - across))
			var spot := direction * distance
			var clear := true
			for index in _centers.size():
				if spot.distance_to(_centers[index]) < 1.15 * (own + _radii[index]) + _gap - 0.5:
					clear = false
					break
			if clear and distance < best_distance:
				best_distance = distance
				best = spot
		_centers.append(best)
		_radii.append(own)

# --- Dec 8 island types -------------------------------------------------------

## Landmass layouts for the Dec 8 types; false for the others.
##  hotspot: islands in a line, biggest and youngest first, each smaller and
##    older (lower), the last one an atoll ring.
##  arc: many small islands along a curve.
##  twin: two big islands across a narrow strait.
##  atoll: one ring (_ring_height). caldera: one island (_caldera_height).
func _plan_special() -> bool:
	var type := String(recipe.get("type", ""))
	var count := clampi(int(recipe.get("landmasses", 1)), 1, 12)
	match type:
		"atoll":
			_ring_landmass = 0
			return true
		"caldera":
			_breach_angle = float(random.next_int(360)) * PI / 180.0
			_volcano_sites = [Vector2i.ZERO]
			return true
		"hotspot":
			_gap = float(10 + random.next_int(8))
			var sizes: Array[float] = []
			var size := 0.62
			for index in count:
				sizes.append(size * (0.92 + 0.16 * float(random.next_int(100)) / 100.0))
				size *= 0.70
			_line_up(sizes, 0.95, 0.0)
			for index in count:
				_ages.append(float(index) / float(maxi(1, count - 1)))
			if count >= 4:
				_ring_landmass = count - 1
			return true
		"arc":
			_gap = float(8 + random.next_int(6))
			var sizes: Array[float] = []
			for index in count:
				sizes.append(0.16 + float(random.next_int(13)) / 100.0)
			_line_up(sizes, 0.80, float(150 + random.next_int(60)) * PI / 180.0)
			return true
		"twin":
			_gap = float(8 + random.next_int(7))
			_line_up([0.66, 0.60 + float(random.next_int(8)) / 100.0], 1.05, 0.0)
			_twin_axis = (_centers[0] - _centers[1]).normalized()
			return true
	return false

## Places landmasses of relative `sizes` (scaled so their total area is
## `area` islands) one after another, _gap apart, along a line (bend 0) or a
## curve turning `bend` radians over its length; centred on the origin.
func _line_up(sizes: Array, area: float, bend: float) -> void:
	var total := 0.0
	for size in sizes:
		total += float(size) * float(size)
	var scale := sqrt(area / total)
	_centers = []
	_radii = []
	for size in sizes:
		_radii.append(maxf(0.10, float(size) * scale) * _r)
	var length := 0.0
	for index in range(1, sizes.size()):
		length += 1.15 * (_radii[index - 1] + _radii[index]) + _gap
	var heading := float(random.next_int(360)) * PI / 180.0
	var turn := bend / maxf(1.0, length)
	var point := Vector2.ZERO
	for index in sizes.size():
		if index > 0:
			var step := 1.15 * (_radii[index - 1] + _radii[index]) + _gap
			heading += turn * step * 0.5
			point += Vector2.from_angle(heading) * step
			heading += turn * step * 0.5
		var across := Vector2.from_angle(heading).orthogonal() * (float(random.next_int(100)) / 100.0 - 0.5) * _radii[index] * 0.6
		_centers.append(point + across)
	var middle := Vector2.ZERO
	for centre in _centers:
		middle += centre
	middle /= float(_centers.size())
	for index in _centers.size():
		_centers[index] -= middle

## An atoll: a ring of islets (motu) round a lagoon, broken by passes.
func _ring_height(p: Vector2, own_radius: float, e: float, gap_noise: FastNoiseLite) -> float:
	var d := p.length()
	var ring := own_radius * 0.78
	var width := maxf(4.0, own_radius * 0.065)
	var t := (d - ring) / width
	var h := 0.55 * (1.0 - t * t) + 0.30 * e - 0.10
	var around := Vector2.from_angle(p.angle()) * own_radius * 0.05
	var cut := gap_noise.get_noise_2d(around.x, around.y)
	h -= maxf(0.0, cut - 0.10) * 1.8
	return h

## A caldera: a high rim round a flooded crater with a breach to the sea and
## a young cone in the middle.
func _caldera_height(p: Vector2, own_radius: float, e: float, h: float) -> float:
	var d := p.length()
	var rim := own_radius * 0.50
	h += 0.40 * exp(-pow((d - rim) / (own_radius * 0.10), 2.0))
	var cone := own_radius * 0.14
	if d < cone:
		return 0.55 + 0.6 * (1.0 - d / cone) + 0.1 * e
	if d < own_radius * 0.40:
		return minf(h, -0.25)
	if absf(angle_difference(p.angle(), _breach_angle)) < 0.20 and d < own_radius * 1.4:
		return minf(h, -0.25)
	return h

# --- Bridges ----------------------------------------------------------------

## Can the player get here (CUT clears trees and bushes, RIDE crosses
## mountain edges, so both count)?
static func _passable(tile: SourceTile) -> bool:
	if tile == null or tile.is_water or tile.is_lava:
		return false
	var mountain_edge := tile.is_bottom_mtn_layer or "ledges3" in tile.name_upper
	if mountain_edge:
		return true
	return (not tile.is_solid or tile.is_cuttable) and not tile.is_ledge

## Rivers must not cut land off. A 0-1 search spreads from the biggest
## walkable area over land for free and over river water at a cost of one per
## cell; every other walkable area of 40+ cells is then joined along its
## cheapest path, and the river cells on that path become a bridge. Areas the
## search cannot reach over land and river (other landmasses, islets) start
## their own search, so each landmass is joined up by itself.
func _bridge_rivers() -> void:
	if _env("POKEWILDS_QA_NO_BRIDGES") == "1":
		return
	_river_clear_stale()
	if _river.is_empty():
		return
	# Walkable areas.
	var area := {}
	var sizes: Array[int] = []
	for start in tiles_to_add:
		if area.has(start) or not _passable(tiles_to_add[start] as SourceTile):
			continue
		var id := sizes.size()
		var queue: Array[Vector2i] = [start]
		area[start] = id
		var head := 0
		while head < queue.size():
			var p := queue[head]
			head += 1
			for step in [Vector2i(16, 0), Vector2i(-16, 0), Vector2i(0, 16), Vector2i(0, -16)]:
				var next: Vector2i = p + step
				if not area.has(next) and _passable(tiles_to_add.get(next) as SourceTile):
					area[next] = id
					queue.append(next)
		sizes.append(queue.size())
	var order: Array = range(sizes.size())
	order.sort_custom(func(a: int, b: int) -> bool: return sizes[a] > sizes[b])
	var cost := {}
	var parent := {}
	var joined := {}
	var bridges := 0
	for seed_area in order:
		if sizes[seed_area] < 40:
			break
		if joined.has(seed_area):
			continue
		# 0-1 search from this area.
		var front: Array[Vector2i] = []
		var back: Array[Vector2i] = []
		for p in area:
			if area[p] == seed_area:
				cost[p] = 0
				front.append(p)
		joined[seed_area] = true
		var best_entry := {}
		while not front.is_empty() or not back.is_empty():
			var p: Vector2i
			if not front.is_empty():
				p = front.pop_back()
			else:
				front = back
				back = []
				continue
			var c: int = cost[p]
			var here_area: int = area.get(p, -1)
			if here_area >= 0 and here_area != seed_area and not joined.has(here_area):
				if not best_entry.has(here_area) or c < int(cost[best_entry[here_area]]):
					best_entry[here_area] = p
			for step in [Vector2i(16, 0), Vector2i(-16, 0), Vector2i(0, 16), Vector2i(0, -16)]:
				var next: Vector2i = p + step
				var weight := -1
				if area.has(next):
					weight = 0
				elif _river.has(next):
					weight = 1
				if weight < 0 or c + weight > 24:
					continue
				if not cost.has(next) or c + weight < int(cost[next]):
					cost[next] = c + weight
					parent[next] = p
					if weight == 0:
						front.append(next)
					else:
						back.append(next)
		for other in best_entry:
			if sizes[other] < 40:
				continue
			joined[other] = true
			var p: Vector2i = best_entry[other]
			while parent.has(p) and int(cost[p]) > 0:
				if _river.has(p):
					var bridge := SourceTile.new("bridge1", p, "", true, null)
					tiles_to_add[p] = bridge
					_river.erase(p)
					bridges += 1
				p = parent[p]
	print("Creature island: %d bridge cells" % bridges)

## River cells that later passes turned into something else.
func _river_clear_stale() -> void:
	for p in _river.keys():
		var tile := tiles_to_add.get(p) as SourceTile
		if tile == null or not tile.is_water:
			_river.erase(p)

## Which landmass a cell belongs to (nearest by distance past its edge).
func _landmass_of(cell: Vector2i) -> int:
	if _centers.size() <= 1:
		return 0
	var point := Vector2(cell.x - _g, cell.y - _g)
	var best := 0
	var best_edge := INF
	for index in _centers.size():
		var edge := point.distance_to(_centers[index]) - _radii[index]
		if edge < best_edge:
			best_edge = edge
			best = index
	return best

## ledgify over the whole map, but only visiting the tiles it can change
## (those named tile_type), instead of every tile including the ocean.
func _ledgify_only(tile_type: String, replace_with: String, biome_name: String) -> void:
	var candidates := {}
	for position in tiles_to_add:
		var tile := tiles_to_add[position] as SourceTile
		if tile.name == tile_type:
			candidates[position] = tile
	if not candidates.is_empty():
		ledgify(tiles_to_add, candidates, tile_type, replace_with, biome_name)
