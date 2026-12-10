extends "res://scripts/source_chunk_tile_layer.gd"

# All terrain cells are installed before play. Camera movement only changes
# engine culling; it never resolves, loads or removes terrain cells.
const TileSheet = preload("res://scripts/tile_sheet.gd")
var resident_layers: Array = []
var sheet_generation := 0
var resident_tileset: TileSet
## Creature Game: the beach tide's curved edges (slot 9) and the shallow
## water and grass fringes (slot 10) have tile sets of their own. Their
## pictures are made the first time each shape is needed, and adding a picture
## to a tile set makes Godot redo every layer using it: with the one shared set
## that was the whole map (about 0.7 s a frame on a Large world while spring
## floods rose and new shapes kept appearing).
var own_tilesets := {}
var resident_sources: Dictionary = {}
var resident_animations: Array = []
var resident_dirty := false
var resident_build_count := 0
var resident_shader: Shader
var resident_fingerprints: Dictionary = {}
var reward_composites: Dictionary = {}
var resident_animation_clock: Array = []
var pending_tide_near: Dictionary = {}
var pending_tide_far: Dictionary = {}
var far_tide_queued_at := 0
var far_tide_groups: Dictionary = {}
var far_tide_order: Array = []
var far_tide_wait := 0
## Cells per side of one map block: the layers' rendering_quadrant_size.
const TILE_BLOCK := 16
## Creature Game: animated terrain (water, flowers, swaying grass, coral) has
## its own slot. Each animated tile kind has its own material and picture, so
## mixed in with still tiles every change between them broke the batch: the
## zoomed-out ground took 160+ draw calls. Apart, the still tiles batch from
## the shared sheet (Dec 7).
const ANIM_SLOT := 12
const SLOT_COUNT := 13
## Creature Game: each slot is split into areas of AREA x AREA cells, one
## TileMapLayer each, and areas away from the camera are hidden. The renderer
## walked every block of every slot over the whole island each frame (about
## 2 ms of a 4-5 ms frame on PC, several times that on a phone); hidden areas
## are skipped whole (Dec 7).
const AREA := 64
var slot_holders: Array = []
var slot_areas: Array = []
var shown_areas := Rect2i()
var last_source_parts: Array = []
var last_source_id := -1

func queue_tide_refresh(cells: Array):
    var center = Vector2i(tracked_player.global_position/float(tile_size))
    for cell in cells:
        var key = cell*tile_size if source_keys_are_pixels else cell
        if source_tiles.has(key):
            var tile = source_tiles[key]
            resident_fingerprints[key] = [tile.get_instance_id(),tile.resident_revision]
            if _is_beach_high_tide(tile): frame_tidal_cells[cell] = true
            else: frame_tidal_cells.erase(cell)
        # Creature Game: the tide's curved edges reach into the neighbours on
        # both layers now, so both redraw the 3x3 around a change.
        for y in range(-1,2):
            for x in range(-1,2):
                var at = cell+Vector2i(x,y)
                if absi(at.x-center.x)<40 and absi(at.y-center.y)<30: pending_tide_near[at]=true
                else:
                    pending_tide_far[at]=true
                    far_tide_queued_at=Time.get_ticks_msec()

func _flush_tide_budget():
    var deadline = Time.get_ticks_usec()+1500
    # Tiles near the player change at once, so the tide is seen moving.
    while not pending_tide_near.is_empty():
        var batch = {}
        for cell in pending_tide_near:
            batch[cell]=true
            if batch.size()>=8: break
        for cell in batch: pending_tide_near.erase(cell)
        _redraw_cells(batch)
        if Time.get_ticks_usec()>=deadline: return
    # Far tiles are out of sight. Changing a few of them every frame, scattered
    # along every coast, made the engine rebuild many map blocks per frame for
    # the whole fifteen seconds of a tide change - a drop to 20 fps on every
    # device with nothing to see. They now wait until the tide has finished
    # queueing, and are then done one map block at a time, nearest first.
    if far_tide_groups.is_empty():
        if pending_tide_far.is_empty() or Time.get_ticks_msec()-far_tide_queued_at<1500: return
        if not is_instance_valid(tracked_player): return
        var block = TILE_BLOCK
        for cell in pending_tide_far:
            var group = Vector2i(floori(float(cell.x)/block),floori(float(cell.y)/block))
            if not far_tide_groups.has(group): far_tide_groups[group]=[]
            far_tide_groups[group].append(cell)
        pending_tide_far.clear()
        var center = Vector2i(tracked_player.global_position/float(tile_size))/block
        far_tide_order = far_tide_groups.keys()
        far_tide_order.sort_custom(func(a,b): return (a-center).length_squared()<(b-center).length_squared())
        return
    # One block every few frames: these tiles are out of sight, and a block
    # on every frame kept the frame rate down for half a minute afterwards.
    far_tide_wait -= 1
    if far_tide_wait > 0: return
    far_tide_wait = 6
    var group = far_tide_order[0]
    var cells: Array = far_tide_groups[group]
    while not cells.is_empty():
        var batch = {}
        while not cells.is_empty() and batch.size()<16: batch[cells.pop_back()]=true
        _redraw_cells(batch)
        if Time.get_ticks_usec()>=deadline: break
    if cells.is_empty():
        far_tide_groups.erase(group)
        far_tide_order.pop_front()

func _reward_composite(spec):
    var key = str(spec)
    if reward_composites.has(key): return reward_composites[key]
    var reward: Texture2D = _world_data().texture_for("pokeball1")
    var bounds := Rect2(0,0,16,16)
    if not spec.is_empty(): bounds = bounds.merge(Rect2(spec.get("offset",Vector2.ZERO),spec.region.size))
    var image := Image.create(int(bounds.size.x),int(bounds.size.y),false,Image.FORMAT_RGBA8)
    image.fill(Color.TRANSPARENT)
    if not spec.is_empty():
        image.blend_rect(spec.texture.get_image(),Rect2i(spec.region),Vector2i(spec.get("offset",Vector2.ZERO)-bounds.position))
    image.blend_rect(reward.get_image(),Rect2i(0,0,16,16),Vector2i(-bounds.position))
    var combined = {"texture":ImageTexture.create_from_image(image),"region":Rect2(Vector2.ZERO,bounds.size),"offset":bounds.position}
    reward_composites[key] = combined
    return combined

const TIDE_SLOT := 9
const OWN_SET_SLOTS := [9, 10]

func configure(tiles, player_node, upper_layer, source_tile_size = 16, pixel_keys = false, deferred_build = false):
    last_source_parts.clear()
    last_source_id = -1
    source_tiles = tiles
    tracked_player = player_node
    draw_upper = upper_layer
    tile_size = source_tile_size
    source_keys_are_pixels = pixel_keys
    texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    # Creature Game: this layer is built with the art as it is now. Starting at
    # 0 made _process see "art swapped" on its first frame whenever the pack or
    # a season had bumped TileSheet.generation, and rebuild the WHOLE island at
    # once (9-13 s on every sea crossing and right after loading a world).
    sheet_generation = TileSheet.generation
    var setup_usec := Time.get_ticks_usec()
    resident_tileset = TileSet.new()
    resident_tileset.tile_size = Vector2i(tile_size, tile_size)
    resident_shader = Shader.new()
    resident_shader.code = "shader_type canvas_item; uniform highp vec2 uv_shift; uniform highp vec2 sample_min; uniform highp vec2 sample_max; varying vec4 tint; varying highp vec2 source_uv; void vertex(){tint=COLOR; source_uv=UV;} void fragment(){highp vec2 sample_uv=clamp(source_uv+uv_shift,sample_min,sample_max); COLOR=tint*texture(TEXTURE,sample_uv);}"
    # Four ocean quadrants, four tidal quadrants, terrain, tide, reward, canopy.
    for index in range(SLOT_COUNT):
        if index in OWN_SET_SLOTS:
            var own := TileSet.new()
            own.tile_size = Vector2i(tile_size, tile_size)
            own_tilesets[index] = own
        var holder := Node2D.new()
        holder.name = "Slot%d" % index
        # Creature Game: on the ground layer, slot 11 holds tall trees whose
        # crowns rise above their footprint. Y-sort them so a tree further
        # south is drawn over one further north, and draw them after terrain.
        # The holder sorts across areas too.
        holder.y_sort_enabled = index == 11 and not upper_layer
        add_child(holder)
        slot_holders.append(holder)
        slot_areas.append({})
        resident_layers.append(holder)
    # Ground: animated terrain right after still terrain (tiles there do not
    # overlap). Upper: just before it, so a tree crown from the row below
    # still covers swaying grass and flowers.
    var terrain_at: int = (slot_holders[8] as Node).get_index()
    move_child(slot_holders[ANIM_SLOT], terrain_at if upper_layer else terrain_at + 1)
    var t_layers := Time.get_ticks_usec()
    _prepare_tide_sources()
    var t_tide := Time.get_ticks_usec()
    if draw_upper:
        var names: Array = preload("res://scripts/field_move_data.gd").CRACKED_LOOT.keys()
        names.append("cactus2_cacturne")
        for name in names:
            _install(-1,Vector2i.ZERO,_world_data().render_spec({"base":"desert4","upper":name},true))
    var t_loot := Time.get_ticks_usec()
    _prepare_dig_sources()
    var t_dig := Time.get_ticks_usec()
    if draw_upper:
        # Harvesting must reuse atlas sources: adding one during play makes
        # Godot rebuild every populated quadrant in the shared TileSet.
        for berry in ["aspear", "cheri", "chesto", "lum", "pecha", "persim", "rawst"]:
            for state in ["full", "empty"]:
                for colored in [false, true]:
                    _install(-1, Vector2i.ZERO, _cached_render_spec({"base":"green1", "upper":"berrytree_%s_%s" % [berry, state], "color":colored}))
    print("Creature timing:   %s setup: layers %d ms, tide sources %d ms, loot %d ms, dig %d ms, berries %d ms" % [name, (t_layers - setup_usec) / 1000, (t_tide - t_layers) / 1000, (t_loot - t_tide) / 1000, (t_dig - t_loot) / 1000, (Time.get_ticks_usec() - t_dig) / 1000])
    if not deferred_build: refresh_now()

## The tile layer for this slot's area around cell, made on first use.
func _layer_at(slot: int, cell: Vector2i, create := true) -> TileMapLayer:
    var area := Vector2i(floori(cell.x / float(AREA)), floori(cell.y / float(AREA)))
    var areas: Dictionary = slot_areas[slot]
    var layer: TileMapLayer = areas.get(area)
    if layer != null or not create:
        return layer
    layer = TileMapLayer.new()
    layer.name = "Area_%d_%d" % [area.x, area.y]
    layer.tile_set = own_tilesets.get(slot, resident_tileset)
    layer.collision_enabled = false
    layer.navigation_enabled = false
    # A changed tile makes the engine rebuild its whole block. At 32 that
    # was 1,024 tiles per change, and a tide change (many tiles a frame,
    # for fifteen seconds) held every device at 15-30 fps. A block of 16
    # is a quarter of the work; with tiles on a shared sheet the extra
    # blocks cost only a few more draw calls.
    layer.rendering_quadrant_size = TILE_BLOCK
    layer.y_sort_enabled = (slot_holders[slot] as Node2D).y_sort_enabled
    layer.visible = shown_areas.size == Vector2i.ZERO or shown_areas.has_point(area)
    areas[area] = layer
    # Areas in reading order: north before south keeps overhanging art
    # (tree crowns rise into the area above) drawn over its neighbour.
    var holder: Node2D = slot_holders[slot]
    holder.add_child(layer)
    var at := holder.get_child_count() - 1
    while at > 0:
        var before := holder.get_child(at - 1) as TileMapLayer
        var other := Vector2i(int(before.get_meta("area").x), int(before.get_meta("area").y))
        if other.y < area.y or (other.y == area.y and other.x < area.x):
            break
        at -= 1
    layer.set_meta("area", area)
    holder.move_child(layer, at)
    return layer

## Show only the areas the camera can see, plus a margin for art that hangs
## over from a neighbouring area (tall trees, palms).
func _update_area_visibility() -> void:
    var camera := get_viewport().get_camera_2d() if get_viewport() != null else null
    if camera == null:
        return
    var half: Vector2 = get_viewport().get_visible_rect().size / camera.zoom / 2.0
    var center := to_local(camera.get_screen_center_position())
    var margin := float(tile_size * 6)
    var area_px := float(tile_size * AREA)
    var lo := Vector2i(floori((center.x - half.x - margin) / area_px), floori((center.y - half.y - margin) / area_px))
    var hi := Vector2i(floori((center.x + half.x + margin) / area_px), floori((center.y + half.y + margin) / area_px))
    var wanted := Rect2i(lo, hi - lo + Vector2i.ONE)
    if wanted == shown_areas:
        return
    shown_areas = wanted
    for areas: Dictionary in slot_areas:
        for area: Vector2i in areas:
            (areas[area] as CanvasItem).visible = wanted.has_point(area)

## Creature Game: true while the far part of the island is still being placed
## a little per frame after a sea crossing (see build_resident_async focus).
var progressive_pending := false
var last_resume_usec := 0

## Creature Game: with a focus cell (sea crossing), only the cells within
## near_radius are placed before returning; the rest of the island follows in
## small per-frame slices while the player already moves.
func build_resident_async(focus := Vector2i(2147483647, 2147483647), near_radius := 0):
    var keys: Array = source_tiles.keys()
    var rest: Array = []
    if near_radius > 0:
        var near: Array = []
        for key in keys:
            var key_cell: Vector2i = Vector2i(key / tile_size) if source_keys_are_pixels else key
            if maxi(absi(key_cell.x - focus.x), absi(key_cell.y - focus.y)) <= near_radius: near.append(key)
            else: rest.append(key)
        keys = near
    await _build_keys(keys, 40000)
    if rest.is_empty(): return
    progressive_pending = true
    _build_rest(rest)

## Creature Game: cells grouped by map block (TILE_BLOCK x TILE_BLOCK), blocks
## nearest the focus first. The engine rebuilds a whole block whenever one of
## its tiles changes; filling the far cells in dictionary order touched
## hundreds of blocks every frame (3 FPS for a minute after a crossing).
static func block_order(keys: Array, focus: Vector2i, key_size: int, pixel_keys: bool) -> Array:
    var blocks := {}
    for key in keys:
        var key_cell: Vector2i = Vector2i(key / key_size) if pixel_keys else key
        var block := Vector2i(floori(key_cell.x / float(TILE_BLOCK)), floori(key_cell.y / float(TILE_BLOCK)))
        if not blocks.has(block): blocks[block] = []
        blocks[block].append(key)
    var focus_block := Vector2i(floori(focus.x / float(TILE_BLOCK)), floori(focus.y / float(TILE_BLOCK)))
    var order: Array = blocks.keys()
    order.sort_custom(func(a, b): return (a - focus_block).length_squared() < (b - focus_block).length_squared())
    var ordered: Array = []
    for block in order: ordered.append_array(blocks[block])
    return ordered

## Creature Game: the far cells after a crossing, built block by block. Each
## frame the block nearest the camera goes first, so a player flying fast
## never outruns the build into the void. Blocks on screen (plus a margin)
## are built at once; the rest fill in only in frames that have time to spare.
func _build_rest(keys: Array) -> void:
    await get_tree().process_frame
    if not is_inside_tree(): return
    var started := Time.get_ticks_msec()
    var blocks := {}
    for key in keys:
        var key_cell: Vector2i = Vector2i(key / tile_size) if source_keys_are_pixels else key
        var block := Vector2i(floori(key_cell.x / float(TILE_BLOCK)), floori(key_cell.y / float(TILE_BLOCK)))
        if not blocks.has(block): blocks[block] = []
        blocks[block].append(key)
    var world: Node = get_parent().get_parent() if get_parent() != null else null
    var mobile := OS.has_feature("mobile")
    var last_frame := Time.get_ticks_usec()
    while not blocks.is_empty():
        var now := Time.get_ticks_usec()
        var frame_usec := now - last_frame
        last_frame = now
        var view := _view_blocks()
        var center: Vector2i = view[0]
        var reach: Vector2i = view[1]
        var nearest := Vector2i.ZERO
        var nearest_distance := INF
        for block in blocks:
            var distance := float((block - center).length_squared())
            if distance < nearest_distance:
                nearest_distance = distance
                nearest = block
        var visible := absi(nearest.x - center.x) <= reach.x and absi(nearest.y - center.y) <= reach.y
        var busy := is_instance_valid(world) and bool(world.get("arrival_finishing"))
        # Off-screen blocks wait while the arrival is still placing Pokemon
        # and while frames run long; the engine's own block rebuild costs
        # several times the script time, so they get a small slice.
        if visible or (not busy and frame_usec < 20000):
            var slice := (4000 if mobile else 6000) if visible else (1000 if mobile else 2000)
            var deadline := now + slice
            while not blocks.is_empty() and Time.get_ticks_usec() < deadline:
                var cells: Array = blocks[nearest]
                _build_cells(cells.slice(0, 64))
                if cells.size() <= 64: blocks.erase(nearest)
                else: blocks[nearest] = cells.slice(64)
                if not blocks.has(nearest) or not visible: break
        await get_tree().process_frame
        if not is_inside_tree(): return
    progressive_pending = false
    print("Creature timing:   %s: far cells done %d ms after arrival" % [name, Time.get_ticks_msec() - started])

## Camera block and the half-size of the screen in blocks, plus one block of
## margin so the next blocks are ready before they scroll in.
func _view_blocks() -> Array:
    var camera := get_viewport().get_camera_2d() if get_viewport() != null else null
    var center_pos: Vector2 = camera.get_screen_center_position() if camera != null else (tracked_player.global_position if is_instance_valid(tracked_player) else Vector2.ZERO)
    var zoom: Vector2 = camera.zoom if camera != null else Vector2.ONE
    var half: Vector2 = get_viewport().get_visible_rect().size / zoom / 2.0
    var local := to_local(center_pos) / float(tile_size)
    var center := Vector2i(floori(local.x / TILE_BLOCK), floori(local.y / TILE_BLOCK))
    var block_px := float(tile_size * TILE_BLOCK)
    var reach := Vector2i(ceili(half.x / block_px) + 1, ceili(half.y / block_px) + 1)
    return [center, reach]

func _build_cells(keys: Array) -> void:
    var batch := {}
    for key in keys:
        if not source_tiles.has(key): continue
        var tile = source_tiles[key]
        var cell = Vector2i(key / tile_size) if source_keys_are_pixels else key
        resident_fingerprints[key] = [tile.get_instance_id(), tile.resident_revision] if tile is SourceTile else hash(tile)
        if _is_beach_high_tide(tile): frame_tidal_cells[cell] = true
        batch[cell] = true
    if not batch.is_empty(): _redraw_cells(batch, false)

func _build_keys(keys: Array, slice_usec: int, first_build := true):
    # Install the complete world before play, yielding between small batches.
    if first_build: set_process(false)
    resident_build_count += 1
    install_usec = 0
    var build_started := Time.get_ticks_usec()
    var batch := {}
    var deadline := Time.get_ticks_usec() + 2000
    for key in keys:
        if not source_tiles.has(key): continue
        var tile = source_tiles[key]
        var cell = Vector2i(key / tile_size) if source_keys_are_pixels else key
        resident_fingerprints[key] = [tile.get_instance_id(), tile.resident_revision] if tile is SourceTile else hash(tile)
        if _is_beach_high_tide(tile): frame_tidal_cells[cell] = true
        batch[cell] = true
        if batch.size() >= 64 or Time.get_ticks_usec() >= deadline:
            _redraw_cells(batch, false)
            batch.clear()
            if Time.get_ticks_usec() >= deadline:
                await get_tree().process_frame
                if not is_inside_tree(): return
                # Creature Game: the loading screen is showing; work 40 ms per
                # frame instead of 10 (about 40% faster world start). After a
                # crossing the far cells use small slices during play.
                # During play, a frame that already ran long gets only a
                # fifth of the slice, so the far cells never hold the game
                # under 60 FPS for long (they are off screen).
                var resumed := Time.get_ticks_usec()
                var frame_usec := resumed - last_resume_usec
                last_resume_usec = resumed
                var slice := slice_usec if first_build or frame_usec < 18000 else slice_usec / 5
                deadline = resumed + slice
    if not batch.is_empty(): _redraw_cells(batch, false)
    print("Creature timing:   %s: install %d ms of %d ms" % [name, install_usec / 1000, (Time.get_ticks_usec() - build_started) / 1000])
    if not first_build: return
    resident_dirty = false
    set_process(true)
    await get_tree().process_frame

func _prepare_tide_sources():
    # Prepare every shoreline corner once. Tide changes then reuse atlas sources
    # rather than changing the shared TileSet and invalidating the whole map.
    if draw_upper:
        var directions = ["N","S","E","W","NE","NW","SE","SW"]
        for mask in range(256):
            var shore = ""
            for bit in range(8):
                if mask & (1 << bit): shore += "["+directions[bit]+"]"
            if shore.is_empty(): continue
            var quads = _world_data().shoreline_quads(shore,0)
            for quadrant in range(quads.size()):
                var quad = quads[quadrant]
                for tint in [Color.WHITE,Color(1,1,1,0.5)]:
                    _install(-1,Vector2i.ZERO,{"texture":quad.texture,"region":quad.source,"offset":quad.offset},tint,["shore",shore,quadrant])
    else:
        var prepared = {}
        for tile in source_tiles.values():
            var name = str(_field(tile,"name",""))
            if not "_tidal" in name: continue
            for next_name in [name.replace("_tidalwater","_tidaloff"),name.replace("_tidaloff","_tidalwater")]:
                if prepared.has(next_name): continue
                prepared[next_name]=true
                var spec = _world_data().render_spec({"base":next_name,"upper":""},false)
                _install(-1,Vector2i.ZERO,spec)
        _install(-1,Vector2i.ZERO,{"texture":_world_data().texture_for("water2"),"region":Rect2(0,0,16,16)},Color(1,1,1,0.85),["tide","",0])

func _refresh_visible_rect(_force):
    pass

func _draw():
    pass

func invalidate_tiles():
    resident_dirty = true

func refresh_changed_tiles(cells: Array):
    # Creature Game: while the far cells are still being placed after a
    # crossing the counts differ by design; redraw only what changed.
    if source_tiles.size() != resident_fingerprints.size() and not progressive_pending:
        refresh_now()
        return
    var affected = cells.duplicate()
    affected.append_array(open_gate_cells.keys())
    affected.append_array(resident_open_gates.keys())
    if not affected.is_empty(): refresh_now(affected)

func _process(delta):
    super._process(delta)
    if not slot_holders.is_empty():
        _update_area_visibility()
    if sheet_generation != TileSheet.generation:
        # Tile art was swapped (the Gen 3 pack): place every tile again.
        sheet_generation = TileSheet.generation
        resident_fingerprints.clear()
        last_source_parts = []
        last_source_id = -1
        refresh_now()
    TileSheet.flush()
    _flush_tide_budget()
    if resident_dirty:
        resident_dirty = false
        var cells: Array = []
        for key in SourceTile.resident_changed_cells:
            if source_tiles.has(key if source_keys_are_pixels else Vector2i(key / tile_size)):
                cells.append(Vector2i(key / tile_size))
        refresh_changed_tiles(cells)
    var clock = [source_animation_signature,shore_animation_frame,flower_animation_frame,posmod(int(source_animation_tick/19),2)]
    if clock == resident_animation_clock: return
    resident_animation_clock = clock
    for animation in resident_animations:
        var region: Rect2
        if animation[0] == "tile":
            region = _cached_render_spec(animation[1]).get("region", animation[3])
        elif animation[0] == "flowercut":
            region = _world_data().render_spec(animation[1], false, flower_animation_frame, source_animation_tick).get("region", animation[3])
        elif animation[0] == "shore_region":
            region = Rect2(animation[1]+Vector2(shore_animation_frame*animation[2],0),Vector2(8,8))
        else:
            region = Rect2(posmod(int(source_animation_tick / 19), 2) * tile_size, 0, 16, 16)
        if region == animation[6]: continue
        animation[6] = region
        animation[4].set_shader_parameter("uv_shift", (region.position - animation[3].position) / animation[5])
        animation[4].set_shader_parameter("sample_min", (region.position+Vector2(0.5,0.5))/animation[5])
        animation[4].set_shader_parameter("sample_max", (region.end-Vector2(0.5,0.5))/animation[5])

var install_usec := 0

func _install(layer_index, cell, spec, tint = Color.WHITE, animation = []):
    var install_started := Time.get_ticks_usec()
    _install_inner(layer_index, cell, spec, tint, animation)
    install_usec += Time.get_ticks_usec() - install_started

func _install_inner(layer_index, cell, spec, tint = Color.WHITE, animation = []):
    if spec.is_empty() or spec.get("texture") == null:
        return
    var texture: Texture2D = spec["texture"]
    var region: Rect2 = spec["region"]
    var offset: Vector2 = spec.get("offset", Vector2.ZERO)
    # Still tiles are drawn from the shared sheet. Animated ones keep their own
    # image: their shader moves along a strip of frames in it.
    var sheeted := false
    if animation.is_empty():
        var on_sheet: Array = TileSheet.place(texture, region)
        if not on_sheet.is_empty():
            texture = on_sheet[0]
            region = on_sheet[1]
            sheeted = true
    var animation_key = animation
    if not animation.is_empty() and animation[0] == "shore":
        var stride = texture.get_width()/7
        var base = Vector2(fposmod(region.position.x,stride),region.position.y)
        animation = ["shore_region",base,stride]
        animation_key = animation
        region.position = base
    if not animation.is_empty() and animation[0] == "tile":
        animation_key = ["tile", _field(animation[1], "name", ""), _field(animation[1], "name_upper", ""), _field(animation[1], "color", false)]
        # Creature Game: remember what the tile looked like, not the tile itself.
        # The map tile can later change (flowers re-seeding each winter); the
        # animation is shared by every tile of this kind and must keep running.
        animation = ["tile", {"base": animation_key[1], "upper": animation_key[2], "color": animation_key[3]}, animation[2]]
    var parts = [texture.get_instance_id(), region if animation.is_empty() else region.size, offset, tint, animation_key,
        layer_index if own_tilesets.has(layer_index) else -1]
    if last_source_id >= 0 and parts == last_source_parts:
        if layer_index >= 0:
            var cached_layer: TileMapLayer = _layer_at(layer_index, cell)
            if cached_layer.get_cell_source_id(cell) != last_source_id:
                cached_layer.set_cell(cell,last_source_id,Vector2i.ZERO)
        return
    # Creature Game: the parts array is its own key (hashed by value); turning
    # it into text for every tile was a large part of the world's start-up time.
    var key = parts
    var id = resident_sources.get(key, -1)
    if id < 0:
        var atlas := TileSetAtlasSource.new()
        atlas.texture = texture
        # Padding makes a private copy of the whole texture for each source,
        # which would undo the sharing; the sheet has its own gaps instead.
        atlas.use_texture_padding = animation.is_empty() and not sheeted
        atlas.margins = Vector2i(region.position)
        atlas.texture_region_size = Vector2i(region.size)
        atlas.create_tile(Vector2i.ZERO)
        var data := atlas.get_tile_data(Vector2i.ZERO, 0)
        data.texture_origin = Vector2i((Vector2(tile_size, tile_size) - region.size) / 2.0 - offset)
        data.modulate = tint
        if not animation.is_empty():
            var material := ShaderMaterial.new()
            material.shader = resident_shader
            material.set_shader_parameter("sample_min", (region.position+Vector2(0.5,0.5))/texture.get_size())
            material.set_shader_parameter("sample_max", (region.end-Vector2(0.5,0.5))/texture.get_size())
            data.material = material
            resident_animations.append([animation[0], animation[1], animation[2], region, material, texture.get_size(), region])
            resident_animation_clock.clear()
        id = (own_tilesets.get(layer_index, resident_tileset) as TileSet).add_source(atlas)
        resident_sources[key] = id
    last_source_parts = parts
    last_source_id = id
    if layer_index < 0: return
    var layer: TileMapLayer = _layer_at(layer_index, cell)
    if layer.get_cell_source_id(cell) != id:
        layer.set_cell(cell, id, Vector2i.ZERO)

func refresh_now(changed_hint: Array = []):
    if resident_layers.is_empty():
        return
    resident_dirty = false
    resident_build_count += 1
    # Detect authored edits independently of the camera. Resolve only affected
    # cells and their neighbours (shorelines and tree foreground rules).
    var first_build := resident_fingerprints.is_empty()
    var current := {} if changed_hint.is_empty() else resident_fingerprints
    var changed := {}
    var keys = source_tiles.keys() if changed_hint.is_empty() else changed_hint.map(func(cell): return cell * tile_size if source_keys_are_pixels else cell)
    for key in keys:
        if not source_tiles.has(key):
            current.erase(key)
            changed[Vector2i(key / tile_size) if source_keys_are_pixels else key] = true
            continue
        var tile = source_tiles[key]
        var fingerprint = [tile.get_instance_id(),tile.resident_revision] if tile is SourceTile else hash(tile)
        if resident_fingerprints.get(key) != fingerprint:
            changed[Vector2i(key / tile_size) if source_keys_are_pixels else key] = true
        current[key] = fingerprint
    if changed_hint.is_empty():
        for key in resident_fingerprints:
            if not current.has(key): changed[Vector2i(key / tile_size) if source_keys_are_pixels else key] = true
    # Gates can change without altering tile identity.
    for cell in open_gate_cells: changed[cell] = true
    for cell in resident_open_gates: changed[cell] = true
    resident_open_gates = open_gate_cells.duplicate()
    resident_fingerprints = current
    if changed.is_empty(): return
    if not draw_upper: AreaPaintLayer.invalidate(changed.keys())
    var affected := changed.duplicate()
    if not first_build:
        for cell in changed:
            for y in range(-1,2):
                for x in range(-1,2): affected[cell+Vector2i(x,y)] = true
    for cell in changed:
        var key = cell * tile_size if source_keys_are_pixels else cell
        if source_tiles.has(key) and _is_beach_high_tide(source_tiles[key]): frame_tidal_cells[cell] = true
        else: frame_tidal_cells.erase(cell)
    _redraw_cells(affected)

func _redraw_cells(affected: Dictionary, erase_absent: bool = true):
    var desired: Array = []
    if erase_absent:
        for index in range(SLOT_COUNT): desired.append({})
    drawing_tidal_shores = true
    for cell in affected:
        var key = cell * tile_size if source_keys_are_pixels else cell
        if not source_tiles.has(key): continue
        var tile = source_tiles[key]
        # Creature Game: cells the area painter draws skip old ground and
        # tall grass; objects on them still draw (area_paint_layer.gd).
        var painted_cell := AreaPaintLayer.covers(cell)
        if painted_cell:
            if draw_upper:
                var tall_kind := AreaPainter.kind_of(tile)
                var upper_name := str(_field(tile, "name_upper", ""))
                if AreaPainter.is_tall(tall_kind) and (upper_name.is_empty() or upper_name.begins_with("grass")):
                    continue
                var fall_name := str(_field(tile, "name", "")).to_lower()
                if upper_name.to_lower().begins_with("ledges3") and (not fall_name.begins_with("waterfall") or WaterfallOverlay.kind_of(fall_name) == "s"):
                    continue   # the painter draws this cliff
                # Painted shore water: no shallows overlay or depth fade.
                if (tall_kind == AreaPainter.K_WATER or tall_kind == AreaPainter.K_SHALLOW)                         and (upper_name.is_empty() or upper_name.begins_with("shoal")):
                    continue
            else:
                var base_name := str(_field(tile, "name", "")).to_lower()
                if not AreaPainter.draws_over(base_name):
                    continue
        if draw_upper:
            # Creature Game: the beach tide draws its own curved edge (see
            # _tide_spec), so its square foam rim is no longer drawn.
            var shores = [str(_field(tile, "shore_ocean", "")), ""]
            if painted_cell: shores[0] = ""   # the painter draws this shore
            # Creature Game: wading water and tide pools have no coast (older
            # saves still carry one from before Dec 9).
            var shore_base := str(_field(tile, "name", ""))
            if shore_base.begins_with("wade") or shore_base.begins_with("pool"):
                shores[0] = ""
            if not shores[0].is_empty() and _draw_shallow_shore(cell, tile, desired, erase_absent):
                shores[0] = ""
            for kind in range(2):
                if shores[kind].is_empty(): continue
                var quads = _world_data().shoreline_quads(shores[kind], shore_animation_frame)
                for quadrant in range(quads.size()):
                    var quad = quads[quadrant]
                    var layer_index = kind * 4 + quadrant
                    _install(layer_index, cell, {"texture":quad["texture"], "region":quad["source"], "offset":quad["offset"]}, Color.WHITE if kind == 0 else Color(1,1,1,0.5), ["shore",shores[kind],quadrant])
                    if erase_absent: desired[layer_index][cell] = true
            # Creature Game: flowers are ground tiles, so the coast's wave rim
            # drawn here covered them. Draw just the flowers again above the
            # rim, still under trees (Dec 7).
            if not shores[0].is_empty() or not shores[1].is_empty():
                var flower_name := str(_field(tile, "name", ""))
                if flower_name.begins_with("flower") and str(_field(tile, "name_upper", "")).is_empty():
                    var look := {"base": flower_name, "upper": "", "color": bool(_field(tile, "color", false))}
                    var cut := _flower_cutout_spec(look)
                    if not cut.is_empty():
                        _install(ANIM_SLOT, cell, cut, Color.WHITE, ["flowercut", look, 0])
                        if erase_absent: desired[ANIM_SLOT][cell] = true
        var spec = _cached_render_spec(tile)
        # Creature Game: a sea plant over a shallow piece ("coral~shoal") on
        # painted water: just the plant, the painter draws the water.
        var plant_only := false
        if draw_upper and painted_cell and "~" in str(_field(tile, "name_upper", "")):
            spec = _world_data().render_spec({"base": "", "upper": str(_field(tile, "name_upper", "")).get_slice("~", 0)}, true)
            plant_only = true
            spec = _sunken_plant(spec, str(_field(tile, "name_upper", "")).get_slice("~", 0))
        # Creature Game: 3/4 view cliff faces (Dec 9, cliff_faces.gd). A
        # waterfall's ledge is drawn by the waterfall object instead.
        if draw_upper:
            var upper_identity := str(_field(tile, "name_upper", "")).to_lower()
            if upper_identity.begins_with("ledges3"):
                var base_identity := str(_field(tile, "name", "")).to_lower()
                if base_identity.begins_with("waterfall") and WaterfallOverlay.enabled:
                    continue
                if not base_identity.begins_with("lavafall"):
                    var face := CliffFaces.spec_for(upper_identity, cell)
                    if not face.is_empty():
                        spec = face
        if not draw_upper and _tree_on_sand(cell, tile):
            spec = _world_data().render_spec({"base": "sand1", "upper": ""}, false)
        # Creature Game: the new ground art is laid over the world, a piece
        # per cell (ground_art.gd, Dec 9).
        if not draw_upper:
            var ground := GroundArt.spec_for(spec, cell, str(_field(tile, "name", "")).to_lower())
            if not ground.is_empty():
                spec = ground
        var identity = str(_field(tile, "name_upper" if draw_upper else "name", "")).to_lower()
        if "gate" in identity and open_gate_cells.has(cell): continue
        if draw_upper and identity.begins_with("hole1") and not str(_field(tile,"has_item","")).is_empty():
            spec = _reward_composite(spec)
        if not spec.is_empty():
            var animation = []
            if identity.begins_with("water") or identity.begins_with("lava") or identity.begins_with("flower") or identity.begins_with("coral") or identity.begins_with("seaweed") or identity.begins_with("shoal") or identity.begins_with("wade") or identity.begins_with("pool") or identity.begins_with("sea_rock") or identity in ["campfire1", "torch1", "hot_spring1", "geyser1"] or _is_swaying_grass(_field(tile, "name", ""), _field(tile, "name_upper", "")):
                animation = ["tile", tile, 0]
            if plant_only: animation = []
            var terrain_layer := 8
            # Creature Game: flowers sit on the new meadow art, their old
            # grass square cut away; plants on the meadow lose old grass
            # pixels too (ground_art.gd, Dec 9).
            # Big trees and props have old grass baked in too, and the cells
            # they cover (noSprite) draw nothing: the new ground goes under.
            var object_base: bool = not draw_upper and (identity.begins_with("tree_large") or identity.begins_with("prop_"))
            var raw_spec: Dictionary = spec
            if GroundArt.active() and (draw_upper or identity.begins_with("flower") or object_base):
                var cut := GroundArt.cut_old_meadow(spec, identity)
                if object_base and identity.ends_with("nosprite"):
                    _install(8, cell, GroundArt.meadow_spec(cell, _ground_art_near(cell)))
                    if erase_absent: desired[8][cell] = true
                elif not cut.is_empty():
                    if not draw_upper and not painted_cell:
                        _install(8, cell, GroundArt.meadow_spec(cell, _ground_art_near(cell)))
                        if erase_absent: desired[8][cell] = true
                        if not object_base:
                            terrain_layer = ANIM_SLOT
                    spec = cut
            if painted_cell and object_base and identity.begins_with("tree_large") and not identity.ends_with("nosprite"):
                spec = AreaPainter.cut_object(raw_spec)
            elif painted_cell and not draw_upper and AreaPainter.draws_over(identity) and not object_base:
                spec = AreaPainter.cut_baked(raw_spec, identity.begins_with("cave"))
            if terrain_layer == ANIM_SLOT:
                pass
            elif not draw_upper and (identity.begins_with("tree_large1") or identity.begins_with("prop_")) and (spec.get("region", Rect2()) as Rect2).size.y > 32.0:
                terrain_layer = 11
            elif not animation.is_empty():
                terrain_layer = ANIM_SLOT
            if object_base and GroundArt.active() and terrain_layer == 8:
                terrain_layer = ANIM_SLOT  # layer 8 holds the new ground under it
            # Creature Game: single trees and bushes sit a little off the
            # cell grid (drawing only; collision unchanged).
            if painted_cell and _off_grid(identity, spec):
                spec = spec.duplicate()
                spec["offset"] = (spec.get("offset", Vector2.ZERO) as Vector2) + _grid_jitter(cell)
            _install(terrain_layer, cell, spec, Color.WHITE, animation)
            if erase_absent: desired[terrain_layer][cell] = true
            if not draw_upper and identity.begins_with("water") and not identity.begins_with("waterfall") and not WaterfallOverlay.enabled:
                var foam := _waterfall_foam_spec(cell)
                if not foam.is_empty():
                    _install(TIDE_SLOT, cell, foam, Color.WHITE, ["tide", "", 0])
                    if erase_absent: desired[TIDE_SLOT][cell] = true
            if not draw_upper and not bool(_field(tile, "is_water", false)):
                var tide := _tide_spec(cell)
                if not tide.is_empty():
                    _install(TIDE_SLOT, cell, tide, Color.WHITE, ["tide","",0])
                    if erase_absent: desired[TIDE_SLOT][cell] = true
            if not draw_upper and not painted_cell and identity.begins_with("water") and not identity.begins_with("waterfall"):
                var shallow := _shallow_water_spec(cell)
                if not shallow.is_empty():
                    _install(OWN_SET_SLOTS[1], cell, shallow)
                    if erase_absent: desired[10][cell] = true
            if not draw_upper and not painted_cell:
                var fringe := _grass_fringe_spec(cell, tile)
                if not fringe.is_empty():
                    _install(OWN_SET_SLOTS[1], cell, fringe)
                    if erase_absent: desired[10][cell] = true
            var depth_fade := {} if painted_cell else _depth_fade_spec(cell, tile)
            if not depth_fade.is_empty():
                _install(OWN_SET_SLOTS[1], cell, depth_fade)
                if erase_absent: desired[10][cell] = true
            if draw_upper and _mountain_tree_needs_front_redraw(cell,tile,spec):
                _install(11, cell, spec)
                if erase_absent: desired[11][cell] = true
    drawing_tidal_shores = false
    if not erase_absent: return
    for index in range(SLOT_COUNT):
        for cell in affected:
            if desired[index].has(cell): continue
            var layer: TileMapLayer = _layer_at(index, cell, false)
            if layer != null and layer.get_cell_source_id(cell) >= 0: layer.erase_cell(cell)
        # Godot applies changed cells together at the end of this frame.

## Creature Game: beach trees stand on a green square in the source data. Draw
## sand under them when most of their neighbours are sand.
func _tree_on_sand(cell: Vector2i, tile) -> bool:
    var base_name := str(_field(tile, "name", "")).to_lower()
    var upper_name := str(_field(tile, "name_upper", "")).to_lower()
    if not (base_name == "tree5" or (base_name in ["green1", "grass4"] and upper_name.begins_with("tree"))):
        return false
    var sandy := 0
    for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN,
            Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
            Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, -2), Vector2i(0, 2)]:
        var neighbour_cell: Vector2i = cell + step
        var neighbour = source_tiles.get(neighbour_cell * tile_size if source_keys_are_pixels else neighbour_cell)
        if neighbour != null and str(_field(neighbour, "name", "")).begins_with("sand"):
            sandy += 1
    return sandy >= 3

## Creature Game: which new ground art (ground_art.gd) most of a cell's
## neighbours wear, so a flower on dirt or savanna sits on that, not meadow.
func _ground_art_near(cell: Vector2i) -> String:
    var votes := {}
    for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN,
            Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
        var neighbour_cell: Vector2i = cell + step
        var neighbour = source_tiles.get(neighbour_cell * tile_size if source_keys_are_pixels else neighbour_cell)
        if neighbour == null:
            continue
        var art: String = GroundArt.TILE_ART.get(str(_field(neighbour, "name", "")).to_lower(), "")
        if art in ["dirt", "savanna", "sand"]:
            votes[art] = int(votes.get(art, 0)) + 1
    var best := "meadow"
    var best_count := 3
    for art in votes:
        if votes[art] > best_count:
            best = art
            best_count = votes[art]
    return best

var resident_open_gates: Dictionary = {}

## Creature Game: a flower tile's art with its grass ground made see-through
## (pixels matching the season's green1 at the same spot), cached per texture.
var flower_cutouts: Dictionary = {}

func _flower_cutout_spec(look: Dictionary) -> Dictionary:
    var spec: Dictionary = _world_data().render_spec(look, false, flower_animation_frame, source_animation_tick)
    var texture := spec.get("texture") as Texture2D
    if texture == null:
        return {}
    var ground := _world_data().render_spec({"base": "green1", "upper": ""}, false).get("texture") as Texture2D
    var key := [texture.get_instance_id(), ground.get_instance_id() if ground != null else 0, TileSheet.generation]
    if not flower_cutouts.has(key):
        var art := texture.get_image()
        var cutout: Texture2D = null
        if art != null:
            art = art.duplicate()
            art.decompress()
            art.convert(Image.FORMAT_RGBA8)
            var grass: Image = null
            if GroundArt.original_green1 != null and preload("res://scripts/gen3_overhaul.gd").enabled:
                grass = GroundArt.original_green1.duplicate()
                grass.decompress()
                grass.convert(Image.FORMAT_RGBA8)
            elif ground != null:
                grass = ground.get_image().duplicate()
                grass.decompress()
                grass.convert(Image.FORMAT_RGBA8)
            var cleared := 0
            for y in range(art.get_height()):
                for x in range(art.get_width()):
                    var pixel := art.get_pixel(x, y)
                    if grass != null and pixel.is_equal_approx(grass.get_pixel(x % mini(16, grass.get_width()), y % mini(16, grass.get_height()))):
                        art.set_pixel(x, y, Color(0, 0, 0, 0))
                        cleared += 1
            # Nothing matched the grass: the rim would be covered by a square.
            if cleared > 0:
                cutout = ImageTexture.create_from_image(art)
        flower_cutouts[key] = cutout
    var made: Texture2D = flower_cutouts[key]
    if made == null:
        return {}
    var result := spec.duplicate()
    result["texture"] = made
    return result

## Creature Game: soft grass edges. Sand, dirt and path cells next to grass get
## a wavy grass rim (rounded corners, darker outline, faint shadow) drawn over
## them, so grass areas no longer end in hard square steps.
const FRINGE_WAVE := [3, 3, 4, 4, 4, 4, 4, 3, 3, 3, 4, 4, 4, 4, 3, 3]
const GRASS_GROUND := ["green1", "green5", "green6", "green7", "green8"]
const FRINGE_RECEIVERS := ["sand1", "sand2", "sand3", "desert1", "desert2", "desert3", "desert4", "desert6",
    "green9", "green10", "green11", "green12", "path1",
    "mountain1", "mountain2", "mountain3", "mountain6"]
var fringe_masks: Dictionary = {}
var fringe_textures: Dictionary = {}
var fringe_generation := -1

func _is_grass_ground(tile) -> bool:
    if tile == null:
        return false
    var tile_name := str(_field(tile, "name", ""))
    return tile_name in GRASS_GROUND or tile_name.begins_with("flower") or tile_name.begins_with("grass2") \
        or tile_name.begins_with("grass3") or tile_name.begins_with("grass4") or tile_name.begins_with("green_savanna")

func _grass_fringe_spec(cell: Vector2i, tile) -> Dictionary:
    var tile_name := str(_field(tile, "name", ""))
    if not (tile_name in FRINGE_RECEIVERS) or "_tidal" in tile_name:
        return {}
    var steps := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT,
        Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]
    var bits := 0
    var savanna := 0
    for index in range(8):
        var at: Vector2i = cell + steps[index]
        var near = source_tiles.get(at * tile_size if source_keys_are_pixels else at)
        if _is_grass_ground(near) and not (GroundArt.active() and str(_field(near, "name", "")).begins_with("flower")                 and _ground_art_near(at) != "meadow"):
            bits |= 1 << index
            if str(_field(near, "name", "")).begins_with("green_savanna"):
                savanna += 1
            else:
                savanna -= 1
    var cover := 0
    if GroundArt.active() and tile_name.begins_with("sand"):
        # Dirt spreads over sand the same way grass does, with a soft edge.
        var dirt_bits := 0
        for index in range(8):
            var at: Vector2i = cell + steps[index]
            var near_name := str(_field(source_tiles.get(at * tile_size if source_keys_are_pixels else at), "name", ""))
            if near_name in ["green9", "green10", "green11", "green12"]:
                dirt_bits |= 1 << index
        if _bit_count(dirt_bits) > _bit_count(bits):
            bits = dirt_bits
            cover = 1
    if bits == 0:
        return {}
    # A lone patch with cover on all four sides reads as a stray dot: cover it.
    if GroundArt.active() and bits & 15 == 15:
        bits = 255
    if fringe_generation != TileSheet.generation:
        fringe_generation = TileSheet.generation
        fringe_textures.clear()
    var grass_art := "green9" if cover == 1 else ("green_savanna1" if savanna > 0 else "green1")
    if bits == 255:
        return GroundArt.meadow_spec(cell, "dirt" if cover == 1 else ("savanna" if savanna > 0 else "meadow"))
    var key := "%s|%d" % [grass_art, bits]
    if not fringe_textures.has(key):
        var texture := _make_fringe(bits, grass_art)
        fringe_textures[key] = {} if texture == null else {"texture": texture, "region": Rect2(0, 0, 16, 16)}
    return fringe_textures[key]

func _bit_count(bits: int) -> int:
    var n := 0
    while bits != 0:
        n += bits & 1
        bits >>= 1
    return n

func _fringe_mask(bits: int) -> PackedByteArray:
    if bits == 255:
        var full := PackedByteArray()
        full.resize(256)
        full.fill(1)
        return full
    if fringe_masks.has(bits):
        return fringe_masks[bits]
    var n := bits & 1 != 0
    var e := bits & 2 != 0
    var s := bits & 4 != 0
    var w := bits & 8 != 0
    var ne := bits & 16 != 0
    var se := bits & 32 != 0
    var sw := bits & 64 != 0
    var nw := bits & 128 != 0
    var on := PackedByteArray()
    on.resize(256)
    for y in range(16):
        for x in range(16):
            var p := Vector2(x + 0.5, y + 0.5)
            var fill := false
            if n and y < FRINGE_WAVE[x]: fill = true
            if s and 15 - y < FRINGE_WAVE[x]: fill = true
            if w and x < FRINGE_WAVE[y]: fill = true
            if e and 15 - x < FRINGE_WAVE[y]: fill = true
            # Grass only diagonally: a rounded corner.
            if nw and p.length() < 4.3: fill = true
            if ne and Vector2(16.0 - p.x, p.y).length() < 4.3: fill = true
            if se and Vector2(16.0 - p.x, 16.0 - p.y).length() < 4.3: fill = true
            if sw and Vector2(p.x, 16.0 - p.y).length() < 4.3: fill = true
            # Grass on two touching sides: round off the inside corner.
            if n and w and x < 8 and y < 8 and p.distance_to(Vector2(8, 8)) > 4.2: fill = true
            if n and e and x >= 8 and y < 8 and p.distance_to(Vector2(8, 8)) > 4.2: fill = true
            if s and e and x >= 8 and y >= 8 and p.distance_to(Vector2(8, 8)) > 4.2: fill = true
            if s and w and x < 8 and y >= 8 and p.distance_to(Vector2(8, 8)) > 4.2: fill = true
            on[y * 16 + x] = 1 if fill else 0
    fringe_masks[bits] = on
    return on

func _make_fringe(bits: int, grass_art: String) -> Texture2D:
    var grass: Texture2D = _world_data().texture_for(grass_art)
    if grass == null:
        return null
    if grass.has_method("use") and grass.get("current") is Texture2D:
        grass = grass.get("current")
    var source := grass.get_image()
    if source == null:
        return null
    source = source.duplicate()
    if source.is_compressed(): source.decompress()
    source.convert(Image.FORMAT_RGBA8)
    var on := _fringe_mask(bits)
    var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
    image.fill(Color(0, 0, 0, 0))
    for y in range(16):
        for x in range(16):
            var inside := on[y * 16 + x] == 1
            var edge := false
            var shadow := false
            for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
                var q: Vector2i = Vector2i(x, y) + d
                if q.x < 0 or q.y < 0 or q.x > 15 or q.y > 15:
                    continue
                var other := on[q.y * 16 + q.x] == 1
                if inside and not other: edge = true
                if not inside and other: shadow = true
            if inside:
                var color := source.get_pixel(x % source.get_width(), y % source.get_height())
                if edge and bits != 255:
                    color = Color(color.r * 0.7, color.g * 0.78, color.b * 0.72, 1.0) if grass_art != "green9"                         else Color(color.r * 0.8, color.g * 0.78, color.b * 0.76, 1.0)
                image.set_pixel(x, y, color)
            elif shadow:
                image.set_pixel(x, y, Color(0.1, 0.12, 0.05, 0.16))
    return ImageTexture.create_from_image(image)

func _prepare_dig_sources() -> void:
    if not draw_upper:
        for choice in preload("res://scripts/field_move_data.gd").DIG_TERRAIN:
            if choice == "CLIFF": continue
            for colored in [false, true]:
                var tile := SourceTile.new("green1", Vector2i.ZERO)
                preload("res://scripts/field_move_data.gd").apply_dig_terrain(tile, choice)
                tile.color = colored
                var spec: Dictionary = _cached_render_spec(tile)
                var animation := ["tile",tile,0] if tile.name.begins_with("flower") else []
                _install(-1,Vector2i.ZERO,spec,Color.WHITE,animation)
        return
    for prefix in ["ledges3", "ledges3snow", "ledges3volcano"]:
        for suffix in ["none", "N", "NE", "E", "SE", "S", "SW", "W", "NW", "NW_inner", "NE_inner", "SW_inner", "SE_inner"]:
            for colored in [false,true]:
                _install(-1,Vector2i.ZERO,_world_data().render_spec({"base":"green1","upper":prefix+"_"+suffix,"color":colored},true))
    # Adding an atlas after play starts invalidates every populated quadrant.
    # Prepare all legal joined-hole shapes (including corner fills and loot)
    # while the TileSet is still empty of world cells.
    for mask in range(16):
        var suffix := ""
        for i in range(4):
            if mask & (1 << i): suffix += ["N","S","E","W"][i]
        var corners: Array[String] = []
        for corner in ["NE","SE","SW","NW"]:
            if corner[0] in suffix and corner[1] in suffix: corners.append(corner)
        for fill in range(1 << corners.size()):
            var name := "hole1" + ("_"+suffix if not suffix.is_empty() else "")
            for i in range(corners.size()):
                if fill & (1 << i): name += "["+corners[i]+"]"
            var spec: Dictionary = _world_data().render_spec({"base":"green1","upper":name},true)
            _install(-1,Vector2i.ZERO,spec)
            _install(-1,Vector2i.ZERO,_reward_composite(spec))

## Creature Game: white water where a waterfall lands (Dec 9): churning foam
## spreading from the side the fall comes in, two frames on the water's beat.
## A fall's name says which way its cliff faces (waterfall1_W: the chain runs
## east uphill, so it lands to the west).
const FALL_LANDING := {"N": Vector2i(0, 1), "S": Vector2i(0, -1), "E": Vector2i(1, 0), "W": Vector2i(-1, 0)}
var foam_textures: Dictionary = {}

func _waterfall_foam_spec(cell: Vector2i) -> Dictionary:
    var sides := 0
    var steps := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
    for index in range(4):
        var from: Vector2i = cell + steps[index]
        var fall := str(_field(_tile_near(from), "name", ""))
        if not fall.begins_with("waterfall") or not "_" in fall:
            continue
        for token in fall.get_slice("_", 1).to_upper():
            if FALL_LANDING.has(token) and from + FALL_LANDING[token] == cell:
                sides |= 1 << index
    if sides == 0:
        return {}
    if not foam_textures.has(sides):
        foam_textures[sides] = {"texture": _make_waterfall_foam(sides), "region": Rect2(0, 0, 16, 16)}
    return foam_textures[sides]

func _make_waterfall_foam(sides: int) -> Texture2D:
    var image := Image.create(32, 16, false, Image.FORMAT_RGBA8)
    image.fill(Color(0, 0, 0, 0))
    for frame in range(2):
        for y in range(16):
            for x in range(16):
                # Distance from the nearest side a fall comes in on, and the
                # position along that side (for the ragged edge).
                var d := 99.0
                var along := 0.0
                var edges := [[float(y), float(x)], [15.0 - float(x), float(y)], [15.0 - float(y), float(x)], [float(x), float(y)]]
                for index in range(4):
                    if sides & (1 << index) and float(edges[index][0]) < d:
                        d = float(edges[index][0])
                        along = float(edges[index][1])
                var reach := 5.0 + 1.5 * sin(along * 1.3 + float(frame) * 2.1)
                var e := d - reach
                var bubble := posmod(x * 7 + y * 5 + frame * 3, 9)
                var colour := Color(0, 0, 0, 0)
                if e < -2.0:
                    colour = Color(1, 1, 1, 0.95 if bubble > 1 else 0.7)
                elif e < 0.0:
                    colour = Color(0.9, 0.97, 1.0, 0.8 if bubble > 3 else 0.0)
                elif e < 3.0 and bubble == 0:
                    colour = Color(1, 1, 1, 0.75)
                if colour.a > 0.0:
                    image.set_pixel(frame * 16 + x, y, colour)
    return ImageTexture.create_from_image(image)

## Creature Game: gradual water depth (Dec 9). The sea steps down from sand
## through tide pools, wading water and three Surf shallows to the open sea;
## where two depths meet, each side fades halfway into the other's colour over
## about 8 pixels (stepped, like the sand fade below), so the seam reads as a
## gradient instead of a square step. Sand fades into tide pools and wading
## water from its side only. Still overlays on the shared sheet, keyed by the
## eight neighbours' depths. Tiles whose depth comes from their upper (the
## shallows) are faded on the upper layer, the rest on the ground layer.
const DEPTH_SAND := 9
const DEPTH_FLOOR := ["c4f8dc", "b2eadc", "9ce4f0", "88c8f8", "7898fc", "6868ff"]
const DEPTH_FLOOR_G3 := ["b4e8d0", "9ce0dc", "78cce0", "64b0e8", "5490e0", "4878d8"]
const DEPTH_SAND_COLOUR := ["ceffce", "e8e088"]
var depth_textures: Dictionary = {}
var depth_generation := -1

## 0 tide pool, 1 wading, 2-4 shallows (tidal bars are 2), 5 open sea,
## DEPTH_SAND plain sand, -1 anything else.
func _depth_level(tile) -> int:
    if tile == null:
        return -1
    var base := str(_field(tile, "name", ""))
    if base.begins_with("pool"):
        return 0
    if base.begins_with("wade"):
        return 1
    var upper := str(_field(tile, "name_upper", ""))
    if "~" in upper:
        upper = upper.get_slice("~", 1)
        if upper.begins_with("pool"):
            return 0
    if upper.begins_with("shoalbar"):
        return 2
    if upper.begins_with("shoal") and upper.length() > 5:
        return 1 + clampi(int(upper.substr(5, 1)), 1, 3)
    if base == "water2":
        return 5
    if base.begins_with("sand") and not "_" in base:
        return DEPTH_SAND
    return -1

func _depth_fade_spec(cell: Vector2i, tile) -> Dictionary:
    var level := _depth_level(tile)
    if level < 0 or level == DEPTH_SAND:
        return {}
    # Shallows and plants sunk in them (plant~water) are uppers; the rest is ground.
    if draw_upper != ((level >= 2 and level <= 4) or "~" in str(_field(tile, "name_upper", ""))):
        return {}
    var steps := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT,
        Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]
    var around: Array = []
    var differs := false
    for index in range(8):
        # The open sea is most of the map: it only looks further when a
        # side touches something else.
        if level == 5 and index == 4 and not differs:
            return {}
        var near := _depth_level(_tile_near(cell + steps[index]))
        if near == DEPTH_SAND and level > 1:
            near = -1
        if near < 0 or near == level:
            around.append(-1)
            continue
        around.append(near)
        differs = true
    if not differs:
        return {}
    if depth_generation != TileSheet.generation:
        depth_generation = TileSheet.generation
        depth_textures.clear()
    var key := str(around)
    if not depth_textures.has(key):
        var texture := _make_depth_fade(around)
        depth_textures[key] = {} if texture == null else {"texture": texture, "region": Rect2(0, 0, 16, 16)}
    return depth_textures[key]

func _make_depth_fade(around: Array) -> Texture2D:
    var gen3: bool = preload("res://scripts/gen3_overhaul.gd").enabled
    var floors: Array = DEPTH_FLOOR_G3 if gen3 else DEPTH_FLOOR
    var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
    image.fill(Color(0, 0, 0, 0))
    for y in range(16):
        for x in range(16):
            var p := Vector2(x + 0.5, y + 0.5)
            # Nearest differing neighbour: its distance and depth.
            var best := 99.0
            var best_level := -1
            var sides := [p.y, 16.0 - p.x, 16.0 - p.y, p.x,
                Vector2(16.0 - p.x, p.y).length(), Vector2(16.0 - p.x, 16.0 - p.y).length(),
                Vector2(p.x, 16.0 - p.y).length(), p.length()]
            for index in range(8):
                if int(around[index]) < 0:
                    continue
                # A little roughness so the fade is not ruler-straight.
                var d: float = sides[index] + float(posmod(x * 7 + y * 13 + index * 5, 5)) * 0.35 - 0.7
                if d < best:
                    best = d
                    best_level = int(around[index])
            if best_level < 0:
                continue
            var sand := best_level == DEPTH_SAND
            var alpha := 0.0
            if sand:
                alpha = 0.8 if best < 2.0 else 0.55 if best < 4.5 else 0.3 if best < 7.0 else 0.12 if best < 9.5 else 0.0
            else:
                alpha = 0.5 if best < 2.5 else 0.32 if best < 5.0 else 0.16 if best < 8.0 else 0.0
            if alpha <= 0.0:
                continue
            var colour := Color(DEPTH_SAND_COLOUR[1 if gen3 else 0] if sand else floors[best_level])
            colour.a = alpha
            image.set_pixel(x, y, colour)
    return ImageTexture.create_from_image(image)

## Creature Game: shallow water from the old build. Sand next to the sea gets a
## pale, foamy shallow band (the old sand_shore autotile, animated), and water
## right next to sand shows the sand through it, fading out over ten pixels.
const SHALLOW_SHEET := "res://assets/creature_water/shallow_shore.png"
const SHALLOW_QUARTERS := [
    [Vector2i(2, 4), Vector2i(4, 0), Vector2i(0, 4), Vector2i(2, 2), Vector2i(0, 2)],
    [Vector2i(3, 4), Vector2i(5, 0), Vector2i(5, 4), Vector2i(3, 2), Vector2i(5, 2)],
    [Vector2i(2, 5), Vector2i(4, 1), Vector2i(0, 5), Vector2i(2, 7), Vector2i(0, 7)],
    [Vector2i(3, 5), Vector2i(5, 1), Vector2i(5, 5), Vector2i(3, 7), Vector2i(5, 7)],
]
var shallow_sheet: Texture2D
var shallow_textures: Dictionary = {}
var shallow_generation := -1

func _tile_near(cell: Vector2i):
    return source_tiles.get(cell * tile_size if source_keys_are_pixels else cell)

func _is_water_tile(near) -> bool:
    if near == null:
        return false
    if bool(_field(near, "is_water", false)):
        return true
    var near_name := str(_field(near, "name", ""))
    return near_name.begins_with("water") and not near_name.begins_with("waterfall")

func _is_sand_tile(near) -> bool:
    return near != null and str(_field(near, "name", "")).begins_with("sand")

## Creature Game: a sand shore's edge (Dec 9). The 3x3 water mask is blended
## smoothly over the tile, so the coast rounds off into curves and diagonals
## instead of square steps: the water side takes the colour of the depth of
## water beside it, a foam line washes in and out on the water's two-frame
## beat, and a band of wet sand lies behind it.
var shore_textures: Dictionary = {}
var shore_generation := -1

func _draw_sand_shore(cell: Vector2i, desired: Array, erase_absent: bool) -> void:
    var bits := 0
    var level := 99
    var index := 0
    for dy in range(-1, 2):
        for dx in range(-1, 2):
            var near = _tile_near(cell + Vector2i(dx, dy))
            if (dx != 0 or dy != 0) and _is_water_tile(near):
                bits |= 1 << index
                var near_level := _depth_level(near)
                if near_level >= 0 and near_level != DEPTH_SAND:
                    level = mini(level, near_level)
            index += 1
    if bits == 0:
        return
    if level == 99:
        level = 5
    if shore_generation != TileSheet.generation:
        shore_generation = TileSheet.generation
        shore_textures.clear()
    var key := "%d|%d" % [bits, level]
    if not shore_textures.has(key):
        var texture := _make_sand_shore(bits, level)
        shore_textures[key] = {} if texture == null else {"texture": texture, "region": Rect2(0, 0, 16, 16)}
    var spec: Dictionary = shore_textures[key]
    if spec.is_empty():
        return
    _install(0, cell, spec, Color.WHITE, ["tide", "", 0])
    if erase_absent: desired[0][cell] = true

func _make_sand_shore(bits: int, level: int) -> Texture2D:
    var gen3: bool = preload("res://scripts/gen3_overhaul.gd").enabled
    var water := Color((DEPTH_FLOOR_G3 if gen3 else DEPTH_FLOOR)[clampi(level, 0, 5)])
    var foam := Color(1, 1, 1)
    var v := []
    for index in range(9):
        v.append(1.0 if bits & (1 << index) else 0.0)
    var image := Image.create(32, 16, false, Image.FORMAT_RGBA8)
    image.fill(Color(0, 0, 0, 0))
    for y in range(16):
        for x in range(16):
            var sx := 1 if x >= 8 else -1
            var sy := 1 if y >= 8 else -1
            var tx := smoothstep(0.0, 1.0, absf((x + 0.5) / 16.0 - 0.5))
            var ty := smoothstep(0.0, 1.0, absf((y + 0.5) / 16.0 - 0.5))
            var h: float = v[4 + sx]
            var w: float = v[4 + sy * 3]
            var d: float = v[4 + sy * 3 + sx]
            var f := lerpf(lerpf(0.0, h, tx), lerpf(w, d, tx), ty)
            # A pixel of roughness so the foam is not a ruler line.
            f += float(posmod(x * 5 + y * 11, 7)) * 0.006
            for frame in range(2):
                var surge := 0.035 if frame == 1 else 0.0
                var colour := Color(0, 0, 0, 0)
                if f >= 0.5 - surge:
                    colour = water
                    if f < 0.58 - surge:
                        colour = water.lerp(foam, 0.6)
                elif f >= 0.34 - surge:
                    colour = Color(foam, 0.85 if f >= 0.42 - surge else 0.55)
                elif f >= 0.2:
                    colour = Color(water, 0.28)
                if colour.a > 0.0:
                    image.set_pixel(frame * 16 + x, y, colour)
    return ImageTexture.create_from_image(image)

func _draw_shallow_shore(cell: Vector2i, tile, desired: Array, erase_absent: bool) -> bool:
    if not _is_sand_tile(tile):
        return false
    if not "_puddle" in str(_field(tile, "name", "")):
        _draw_sand_shore(cell, desired, erase_absent)
        return true
    if shallow_sheet == null:
        if not ResourceLoader.exists(SHALLOW_SHEET):
            return false
        shallow_sheet = load(SHALLOW_SHEET)
    for quarter in range(4):
        var dx := 1 if (quarter & 1) == 1 else -1
        var dy := 1 if quarter >= 2 else -1
        var v := not _is_water_tile(_tile_near(cell + Vector2i(0, dy)))
        var h := not _is_water_tile(_tile_near(cell + Vector2i(dx, 0)))
        var d := not _is_water_tile(_tile_near(cell + Vector2i(dx, dy)))
        var state := 4
        if v and h:
            state = 0 if d else 1
        elif v:
            state = 2
        elif h:
            state = 3
        if state == 0:
            continue
        var piece: Vector2i = SHALLOW_QUARTERS[quarter][state]
        var base := Vector2(piece * 8)
        _install(quarter, cell, {"texture": shallow_sheet, "region": Rect2(base, Vector2(8, 8)),
            "offset": Vector2((quarter & 1) * 8, (quarter >> 1) * 8)}, Color.WHITE, ["shore_region", base, 48])
        if erase_absent: desired[quarter][cell] = true
    return true

func _shallow_water_spec(cell: Vector2i) -> Dictionary:
    var steps := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT,
        Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]
    var bits := 0
    for index in range(8):
        if _is_sand_tile(_tile_near(cell + steps[index])):
            bits |= 1 << index
    if bits == 0:
        return {}
    if shallow_generation != TileSheet.generation:
        shallow_generation = TileSheet.generation
        shallow_textures.clear()
    if not shallow_textures.has(bits):
        var texture := _make_shallow(bits)
        shallow_textures[bits] = {} if texture == null else {"texture": texture, "region": Rect2(0, 0, 16, 16)}
    return shallow_textures[bits]

func _make_shallow(bits: int) -> Texture2D:
    var sand: Texture2D = _world_data().texture_for("sand1")
    if sand == null:
        return null
    if sand.has_method("use") and sand.get("current") is Texture2D:
        sand = sand.get("current")
    var source := sand.get_image()
    if source == null:
        return null
    source = source.duplicate()
    if source.is_compressed(): source.decompress()
    source.convert(Image.FORMAT_RGBA8)
    var n := bits & 1 != 0
    var e := bits & 2 != 0
    var s := bits & 4 != 0
    var w := bits & 8 != 0
    var ne := bits & 16 != 0
    var se := bits & 32 != 0
    var sw := bits & 64 != 0
    var nw := bits & 128 != 0
    var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
    image.fill(Color(0, 0, 0, 0))
    for y in range(16):
        for x in range(16):
            var p := Vector2(x + 0.5, y + 0.5)
            var d := 99.0
            if n: d = minf(d, p.y)
            if s: d = minf(d, 16.0 - p.y)
            if w: d = minf(d, p.x)
            if e: d = minf(d, 16.0 - p.x)
            if nw: d = minf(d, p.length())
            if ne: d = minf(d, Vector2(16.0 - p.x, p.y).length())
            if se: d = minf(d, Vector2(16.0 - p.x, 16.0 - p.y).length())
            if sw: d = minf(d, Vector2(p.x, 16.0 - p.y).length())
            var alpha := 0.0
            if d < 3.5: alpha = 0.5
            elif d < 7.0: alpha = 0.34
            elif d < 10.5: alpha = 0.18
            if alpha > 0.0:
                var color := source.get_pixel(x % source.get_width(), y % source.get_height())
                color.a = alpha
                image.set_pixel(x, y, color)
    return ImageTexture.create_from_image(image)

## Creature Game: the beach tide, drawn with smooth edges. Each cell's water
## comes from a field interpolated between the centres of it and its eight
## neighbours (1 = high-tide water or sea, 0 = dry), eased so corners round
## off, and cut at 0.5: straight shores stay on the tile edge, a staircase
## coast becomes a curve (convex corners rounded off, concave corners filled
## in on the dry cell). The water is see-through, with a light rim where it
## meets the sand. Two 16px frames side by side, for the "tide" animation.
const TIDE_ALPHA := 0.5
const TIDE_RIM := 0.08
var tide_textures: Dictionary = {}
var tide_generation := -1

func _tide_wet(cell: Vector2i) -> bool:
    var near = _tile_near(cell)
    return near != null and (_is_beach_high_tide(near) or _is_water_tile(near))

func _tide_spec(cell: Vector2i) -> Dictionary:
    # Only cells with beach tide in or next to them; the sea alone is not tide.
    var any_tide := false
    var bits := 0
    var index := 0
    for dy in range(-1, 2):
        for dx in range(-1, 2):
            var near = _tile_near(cell + Vector2i(dx, dy))
            if near != null and _is_beach_high_tide(near):
                any_tide = true
            if _tide_wet(cell + Vector2i(dx, dy)):
                bits |= 1 << index
            index += 1
    if not any_tide or bits == 0:
        return {}
    if tide_generation != TileSheet.generation:
        tide_generation = TileSheet.generation
        tide_textures.clear()
    if not tide_textures.has(bits):
        var texture := _make_tide(bits)
        tide_textures[bits] = {} if texture == null else {"texture": texture, "region": Rect2(0, 0, 16, 16)}
    return tide_textures[bits]

func _make_tide(bits: int) -> Texture2D:
    var water: Texture2D = _world_data().texture_for("water2")
    if water == null:
        return null
    if water.has_method("use") and water.get("current") is Texture2D:
        water = water.get("current")
    var source := water.get_image()
    if source == null:
        return null
    source = source.duplicate()
    if source.is_compressed(): source.decompress()
    source.convert(Image.FORMAT_RGBA8)
    var v := []
    for index in range(9):
        v.append(1.0 if bits & (1 << index) else 0.0)
    var image := Image.create(32, 16, false, Image.FORMAT_RGBA8)
    image.fill(Color(0, 0, 0, 0))
    var foam := Color(0.94, 0.97, 1.0)
    # Creature Game: the tide's sheet of water is the shallowest step of the
    # sea (Dec 9): tide-pool colours, the open sea's ripple lines kept as its
    # highlights, so the beach runs on into the tide pools and wading water.
    var gen3: bool = preload("res://scripts/gen3_overhaul.gd").enabled
    var sheet_floor := Color((DEPTH_FLOOR_G3 if gen3 else DEPTH_FLOOR)[0])
    var sheet_light := Color("dcf8ec" if gen3 else "e8fff0")
    var plain_light := 0.0
    for sample_x in range(16):
        plain_light += source.get_pixel(sample_x % source.get_width(), 0).get_luminance()
    plain_light /= 16.0
    for y in range(16):
        for x in range(16):
            # Distance (in tiles) from this cell's centre toward the nearest
            # neighbour centres, eased.
            var sx := 1 if x >= 8 else -1
            var sy := 1 if y >= 8 else -1
            var tx := smoothstep(0.0, 1.0, absf((x + 0.5) / 16.0 - 0.5))
            var ty := smoothstep(0.0, 1.0, absf((y + 0.5) / 16.0 - 0.5))
            var c: float = v[4]
            var h: float = v[4 + sx]
            var w: float = v[4 + sy * 3]
            var d: float = v[4 + sy * 3 + sx]
            var f := lerpf(lerpf(c, h, tx), lerpf(w, d, tx), ty)
            if f < 0.5:
                continue
            for frame in range(2):
                var col := source.get_pixel((frame * 16 + x) % source.get_width(), y % source.get_height())
                col = sheet_light if col.get_luminance() > plain_light + 0.04 else sheet_floor
                if f < 0.5 + TIDE_RIM:
                    col = col.lerp(foam, 0.55)
                    col.a = TIDE_ALPHA + 0.15
                else:
                    col.a = TIDE_ALPHA
                image.set_pixel(frame * 16 + x, y, col)
    return ImageTexture.create_from_image(image)

## Creature Game: the seasons update the grass art in place; redraw the grass
## rims from it the same way (no full rebuild).
func refresh_fringes() -> void:
    for key in fringe_textures:
        refresh_fringe(key)

## Keys of the fringe textures, for redoing them a few per frame after a
## season change (all at once held one frame for ~100 ms on PC).
func fringe_keys() -> Array:
    return fringe_textures.keys()

func refresh_fringe(key) -> void:
    var spec: Dictionary = fringe_textures.get(key, {})
    if spec.is_empty(): return
    var parts := String(key).split("|")
    if parts.size() < 2: return
    var fresh := _make_fringe(int(parts[1]), parts[0])
    if fresh == null: return
    var texture := spec["texture"] as ImageTexture
    if texture == null: return
    texture.update(fresh.get_image())
    TileSheet.refresh(texture)

## Creature Game: a sea plant sunk in the painted water: the lower part
## seen through blue water, a light ripple where it breaks the surface.
static var _sunken_cache := {}
static func _sunken_plant(spec: Dictionary, key: String) -> Dictionary:
    if _sunken_cache.has(key):
        return _sunken_cache[key]
    var texture: Texture2D = spec.get("texture")
    if texture == null:
        return spec
    var region: Rect2 = spec.get("region", Rect2(Vector2.ZERO, texture.get_size()))
    var image := texture.get_image()
    if image == null:
        return spec
    if image.is_compressed(): image.decompress()
    image = image.get_region(Rect2i(region))
    image.convert(Image.FORMAT_RGBA8)
    var w := image.get_width()
    var h := image.get_height()
    var top := h
    var bottom := -1
    for y in h:
        for x in w:
            if image.get_pixel(x, y).a > 0.1:
                top = mini(top, y)
                bottom = maxi(bottom, y)
    if bottom < 0:
        return spec
    var line := top + int(float(bottom - top + 1) * 0.6)
    var under := key.begins_with("seaweed")   # kelp stays below the surface
    if under: line = top
    var water := Color("3a86b8")
    var lit := Color("dcf6ff")
    for y in range(line, h):
        var k := 0.3 if under else clampf(0.2 + 0.35 * float(y - line) / maxf(1.0, float(bottom - line)), 0.0, 0.55)
        for x in w:
            var c := image.get_pixel(x, y)
            if c.a < 0.1: continue
            var o := c.lerp(water, k)
            o.a = c.a * (1.0 - k * 0.3)
            image.set_pixel(x, y, o)
    # Ripple: light pixels just either side of the stems at the waterline.
    for x in (0 if under else w):
        var here := image.get_pixel(x, line).a > 0.1
        var left := x > 0 and image.get_pixel(x - 1, line).a > 0.1
        var right := x < w - 1 and image.get_pixel(x + 1, line).a > 0.1
        if not here and (left or right):
            image.set_pixel(x, line, Color(lit, 0.6))
    var out := spec.duplicate()
    out["texture"] = ImageTexture.create_from_image(image)
    out["region"] = Rect2(0, 0, w, h)
    _sunken_cache[key] = out
    return out

static func _off_grid(identity: String, spec: Dictionary) -> bool:
    if identity.begins_with("tree_large") or identity.is_empty():
        return false
    var region: Rect2 = spec.get("region", Rect2())
    if region.size.x > 24.0:
        return false
    for prefix in ["tree", "bush", "swamp_", "jungle_", "mushroom", "palm", "pine", "spruce", "shrub", "cactus", "boulder", "rock", "maple", "blossom", "haunted_tree", "ash_tree", "mangrove", "bamboo", "taiga_tree", "stump"]:
        if identity.begins_with(prefix):
            return true
    return false

static func _grid_jitter(cell: Vector2i) -> Vector2:
    var h := posmod((cell.x * 73856093) ^ (cell.y * 19349663), 1000)
    return Vector2([-3.0, -1.0, 1.0, 3.0][h % 4], [-2.0, 0.0, 2.0][(h / 4) % 3])
