class_name SourceTile
extends RefCounted

static var resident_changed_cells: Dictionary = {}
var resident_revision := 0

## Creature Game: the island generator builds ~850k tiles that are not in the
## world yet; on its own thread their changes are not recorded (the cells
## table grew by every generated tile when generating on the main thread).
static var quiet_thread_id := -1

## Creature Game: a background island generator thread inside the game (on
## phones) rests throttle_rest_msec after every throttle_work_usec of tile
## work, so it does not crowd the game out of Godot's shared locks and cores.
## Every tile change passes through here, which makes it a cheap checkpoint.
static var throttle_thread_id := -1
static var throttle_work_usec := 4000
static var throttle_rest_msec := 0
static var _throttle_since := 0
## Creature Game: a crossing that needs another island than the one the
## background thread is making asks that thread to stop (the generators check
## aborted() between their stages) rather than waiting minutes for it.
static var abort_thread_id := -1

static func aborted() -> bool:
    return abort_thread_id != -1 and OS.get_thread_caller_id() == abort_thread_id

static func throttle_tick() -> void:
    var now := Time.get_ticks_usec()
    if now - _throttle_since >= throttle_work_usec:
        if throttle_rest_msec > 0:
            OS.delay_msec(throttle_rest_msec)
        _throttle_since = Time.get_ticks_usec()

func _mark_resident_change() -> void:
    resident_revision += 1
    var caller := OS.get_thread_caller_id()
    if caller == throttle_thread_id:
        throttle_tick()
    if caller == OS.get_main_thread_id() and caller != quiet_thread_id:
        resident_changed_cells[position] = true

var name: String:
    set(value):
        if name != value:
            name = value
            _mark_resident_change()
var name_upper: String:
    set(value):
        if name_upper != value:
            name_upper = value
            _mark_resident_change()
var position: Vector2i:
    set(value):
        if position != value:
            var caller := OS.get_thread_caller_id()
            if caller == OS.get_main_thread_id() and caller != quiet_thread_id:
                resident_changed_cells[position] = true
            position = value
            _mark_resident_change()
var color: bool:
    set(value):
        if color != value:
            color = value
            _mark_resident_change()
var route_belongs_to: SourceRoute
var biome := "":
    set(value):
        if biome != value:
            biome = value
            _mark_resident_change()
var is_solid := false:
    set(value):
        if is_solid != value:
            is_solid = value
            _mark_resident_change()
var is_ledge := false:
    set(value):
        if is_ledge != value:
            is_ledge = value
            _mark_resident_change()
var is_water := false:
    set(value):
        if is_water != value:
            is_water = value
            _mark_resident_change()
var is_grass := false:
    set(value):
        if is_grass != value:
            is_grass = value
            _mark_resident_change()
var is_cuttable := false
var is_headbuttable := false
var is_tidal := false
var is_lava := false
var ledge_dir := ""
var is_bottom_mtn_layer := false
var shore_ocean := "":
    set(value):
        if shore_ocean != value:
            shore_ocean = value
            _mark_resident_change()
var shore_tidal := "":
    set(value):
        if shore_tidal != value:
            shore_tidal = value
            _mark_resident_change()
var has_item := "":
    set(value):
        if has_item != value:
            has_item = value
            _mark_resident_change()
var has_item_amount := 0
# Most terrain tiles never own rewards or switch targets. Allocate these
# mutable containers only when a caller actually needs them.
var _items: Variant = null
var _door_tiles: Variant = null
var items: Variant:
    get:
        if _items == null: _items = {}
        return _items
    set(value): _items = value
var door_tiles: Variant:
    get:
        if _door_tiles == null:
            var empty: Array[Vector2i] = []
            _door_tiles = empty
        return _door_tiles
    set(value): _door_tiles = value

const EMPTY_ITEMS: Dictionary = {}
const EMPTY_DOORS: Array[Vector2i] = []
func item_snapshot() -> Dictionary:
    return EMPTY_ITEMS if _items == null else _items
func door_snapshot() -> Array[Vector2i]:
    return EMPTY_DOORS if _door_tiles == null else _door_tiles

func _init(
        tile_name: String,
        pixel_position: Vector2i,
        upper_name: String = "",
        use_color: bool = false,
        route: SourceRoute = null,
        refresh_flags: bool = true
    ) -> void:
    name = tile_name
    name_upper = upper_name
    position = pixel_position
    color = use_color
    route_belongs_to = route
    _apply_constructor_name_rewrites(tile_name, upper_name)
    if refresh_flags:
        _refresh_flags(tile_name)

func copy_at(pixel_position: Vector2i = Vector2i(2147483647, 2147483647)) -> SourceTile:
    var target := position if pixel_position == Vector2i(2147483647, 2147483647) else pixel_position
    var result := SourceTile.new(name, target, name_upper, color, route_belongs_to)
    result.biome = biome
    result.is_bottom_mtn_layer = is_bottom_mtn_layer
    result.shore_ocean = shore_ocean
    result.shore_tidal = shore_tidal
    result.has_item = has_item
    result.has_item_amount = has_item_amount
    if _items != null: result.items = items.duplicate(true)
    if _door_tiles != null: result.door_tiles = door_tiles.duplicate()
    return result

func flip_door_tile() -> void:
    var tokens := name.split("__")
    if tokens.size() < 2:
        return
    if tokens[1] == "on":
        name = String(tokens[0]) + "__off"
        is_solid = false
    else:
        name = String(tokens[0]) + "__on"
        is_solid = true

func set_names(tile_name: String, upper_name: String = "") -> void:
    name = tile_name
    name_upper = upper_name
    _apply_constructor_name_rewrites(tile_name, upper_name)
    _refresh_flags(tile_name)

func to_world_dictionary() -> Dictionary:
    return SourceWorldData.make_tile(
        name,
        name_upper,
        route_belongs_to.name if route_belongs_to != null else "",
        route_belongs_to.level if route_belongs_to != null else 0,
        biome
    )

func _apply_constructor_name_rewrites(
        tile_name: String,
        upper_name: String
    ) -> void:
    if not upper_name.is_empty():
        return
    if tile_name == "rock1":
        name = "sand1"
        name_upper = "rock1"
    elif tile_name == "rock5":
        name = "sand1"
        name_upper = "rock5"
    elif tile_name == "tree2":
        name = "green1"
        name_upper = "tree2"
    elif tile_name == "tree4":
        name = "snow1"
        name_upper = "tree4"
    elif tile_name == "bush1":
        name = "green1"
        if color:
            name_upper = "bush2_color"
    elif tile_name.begins_with("cactus") and tile_name not in [
            "cactus7", "cactus8", "cactus9", "cactus10"]:
        name = "desert6"
        name_upper = tile_name
    elif tile_name in [
            "pedistal1", "building1_fossilreviver1",
            "interiorwall1"] or "gravestone" in tile_name or "sign_" in tile_name:
        name_upper = tile_name

func _refresh_flags(source_base_name: String = "") -> void:
    if source_base_name.is_empty():
        source_base_name = name
    # A non-color bush1 is rewritten to plain green ground with no visible
    # upper sprite.  Its collision must follow that visible ground, otherwise
    # the player hits an invisible bush in walkable grass.
    if source_base_name == "bush1" and name == "green1" and \
            name_upper.is_empty():
        source_base_name = name
    # Creature Game: the flags depend only on the three names, and working
    # them out was ~10 us per tile (about 12 s of a 27 s island build, which
    # makes ~850k tiles). Cache them per name combination.
    var flag_key := source_base_name + "\n" + name + "\n" + name_upper
    _flag_cache_mutex.lock()
    var cached: Array = _flag_cache.get(flag_key, [])
    _flag_cache_mutex.unlock()
    if cached.is_empty():
        cached = _compute_flags(source_base_name)
        _flag_cache_mutex.lock()
        _flag_cache[flag_key] = cached
        _flag_cache_mutex.unlock()
    is_water = cached[0]
    is_solid = cached[1]
    is_grass = cached[2]
    is_cuttable = cached[3]
    is_headbuttable = cached[4]
    is_tidal = cached[5]
    is_lava = cached[6]
    is_ledge = cached[7]
    ledge_dir = cached[8]
    _refresh_items()

static var _flag_cache: Dictionary = {}
static var _flag_cache_mutex := Mutex.new()

## [is_water, is_solid, is_grass, is_cuttable, is_headbuttable, is_tidal,
## is_lava, is_ledge, ledge_dir] for this tile's names.
func _compute_flags(source_base_name: String) -> Array:
    var f_water := SourceWorldData.is_water(name) or SourceWorldData.is_water(name_upper)
    var f_solid := (
        SourceWorldData.is_base_solid(source_base_name)
        or SourceWorldData.is_upper_solid(name_upper)
    )
    # Savanna and several authored habitat grasses live in name_upper rather
    # than the base tile. Encounter habitat must follow either visible layer.
    var f_grass := (
        SourceWorldData.is_grass(source_base_name)
        or SourceWorldData.is_grass(name_upper)
    )
    var f_cuttable := SourceWorldData.is_cuttable(source_base_name, name_upper)
    var f_headbuttable := SourceWorldData.is_headbuttable(source_base_name, name_upper)
    var f_tidal := "_tidalwater" in source_base_name
    var f_lava := source_base_name.begins_with("lava")
    var ledge := SourceWorldData.ledge_direction(source_base_name)
    if ledge == Vector2i.ZERO:
        ledge = SourceWorldData.ledge_direction(name_upper)
    var f_ledge := ledge != Vector2i.ZERO or "ledges3" in name_upper
    var f_dir := ""
    if name_upper in ["fence1", "fence2"]:
        f_ledge = true
        f_dir = "down"
    elif name_upper in ["fence1_NS", "fence2_NS"]:
        f_ledge = true
        f_dir = "left"
    elif ledge == Vector2i.UP:
        f_dir = "up"
    elif ledge == Vector2i.DOWN:
        f_dir = "down"
    elif ledge == Vector2i.LEFT:
        f_dir = "left"
    elif ledge == Vector2i.RIGHT:
        f_dir = "right"
    return [f_water, f_solid, f_grass, f_cuttable, f_headbuttable, f_tidal, f_lava, f_ledge, f_dir]

func _refresh_items() -> void:
    if name_upper == "pokeball1" and has_item.is_empty():
        has_item = "POKE BALL"
        has_item_amount = 1
    elif name_upper == "ultraball1" and has_item.is_empty():
        has_item = "ultra ball"
        has_item_amount = 1
    elif name_upper == "pokemon_mansion_key" and has_item.is_empty():
        has_item = "secret key"
        has_item_amount = 1
