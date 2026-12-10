extends Node2D
# Creature Game: draw the part of every nearby tree (savanna trees too) that rises above its trunk
# footprint over actors, bushes and other objects, so anything standing north of
# a tree is hidden behind its crown instead of poking through it. Trunks keep
# their collision; things south of a tree are never under its crown.
#
# Each row of trees is its own canvas item with the depth of that row (the same
# depth formula as actors, world_base _depth_z): one fixed depth for every crown
# put Pokemon and eggs a few rows south of the player in front of crowns they
# stand behind.
#
# The trees around the player are found once and kept: a step or a sway frame
# only redraws the kept trees. Scanning every cell on screen on each step cost
# several ms on phones when zoomed out. A redraw asked for by anyone else (the
# map or the season changed) scans again.
var world: Node2D
var last_frame := -1
var last_reach := Vector2i.ZERO
var last_player_row := 2147483647
## Cell the kept trees were found around.
var scan_center := Vector2i(2147483647, 2147483647)
## Footprint row -> [[tile, anchor cell, upper], ...]
var rows: Dictionary = {}
## Footprint row -> canvas item RID.
var row_items: Dictionary = {}
var own_redraw := false

## Cells to cover around the player: the whole visible screen (zoomed out too).
func _reach() -> Vector2i:
    var span := get_viewport_rect().size
    var camera := get_viewport().get_camera_2d()
    if camera != null:
        span /= Vector2(maxf(camera.zoom.x, 0.05), maxf(camera.zoom.y, 0.05))
    return Vector2i(maxi(RADIUS_X, ceili(span.x / 32.0) + 3), maxi(RADIUS_Y, ceili(span.y / 32.0) + 4))
const RADIUS_X := 14
const RADIUS_Y := 10
## Extra cells scanned past the screen, so walking does not need a new scan.
const MARGIN := 8

func _ready() -> void:
    add_to_group("tree_canopy")   # repainted chunks ask for a redraw
    # Row items carry their own absolute depth.
    z_index = 0
    visibility_changed.connect(func():
        for item in row_items.values(): RenderingServer.canvas_item_set_visible(item, visible))

func _exit_tree() -> void:
    _free_rows()

func _free_rows() -> void:
    for item in row_items.values():
        RenderingServer.free_rid(item)
    row_items.clear()

func _process(_delta: float) -> void:
    # Also while flying: the flying player is drawn above everything anyway.
    visible = world.active_area_id == "OVERWORLD"
    if not visible: return
    var cell: Vector2i = world._player_cell()
    var frame := _sway_frame()
    var reach := _reach()
    var moved := absi(cell.x - scan_center.x) > MARGIN or absi(cell.y - scan_center.y) > MARGIN
    if moved or frame != last_frame or reach != last_reach:
        if moved or reach != last_reach:
            scan_center = Vector2i(2147483647, 2147483647) # scan again
        last_reach = reach
        last_frame = frame
        own_redraw = true
        queue_redraw()
    if cell.y != last_player_row:
        last_player_row = cell.y
        for row in row_items:
            RenderingServer.canvas_item_set_z_index(row_items[row], _row_z(row))

## Under actors on the footprint row and south of it, over actors north of it.
func _row_z(row: int) -> int:
    var relative_y := clampi(row - int(world._player_cell().y), -32, 32)
    return clampi(100 + relative_y * 2 - 1, 15, 189)

func _sway_frame() -> int:
    var stream = world.get_node_or_null("GroundLayer/ExactBaseTileStream")
    return int(stream.get("flower_animation_frame")) if stream != null else 0

func _scan(cell: Vector2i, reach: Vector2i) -> void:
    scan_center = cell
    rows.clear()
    var names := {}
    for y in range(cell.y - reach.y - MARGIN, cell.y + reach.y + MARGIN + 1):
        for x in range(cell.x - reach.x - MARGIN, cell.x + reach.x + MARGIN + 1):
            var anchor := Vector2i(x, y)
            var tile: SourceTile = world.exact_world.tile_at(anchor)
            if tile == null: continue
            var pair := tile.name + "|" + tile.name_upper
            var is_tree = names.get(pair)
            if is_tree == null:
                var key := pair.to_lower()
                is_tree = ("tree" in key or "cattail" in key or "mushroom" in key) and not ("planted" in key or "nosprite" in key)
                names[pair] = is_tree
            if not is_tree: continue
            for upper in [false, true]:
                var spec := SourceWorldData.render_spec(tile, upper, 0, 0)
                if spec.is_empty(): continue
                var size: Vector2 = spec.size
                if size.y <= 16: continue
                var offset: Vector2 = spec.get("offset", Vector2.ZERO)
                var row := y + floori((offset.y + size.y - 1.0) / 16.0)
                if not rows.has(row): rows[row] = []
                rows[row].append([tile, anchor, upper])

func _draw() -> void:
    if world.exact_world == null: return
    if not own_redraw:
        scan_center = Vector2i(2147483647, 2147483647) # the map changed
    own_redraw = false
    var frame := _sway_frame()
    if scan_center.x == 2147483647:
        _scan(world._player_cell(), _reach())
    # One canvas item per row, children of this node (same transform/filter).
    for row in row_items.keys():
        if not rows.has(row):
            RenderingServer.free_rid(row_items[row])
            row_items.erase(row)
    for row in rows:
        var item: RID = row_items.get(row, RID())
        if not item.is_valid():
            item = RenderingServer.canvas_item_create()
            RenderingServer.canvas_item_set_parent(item, get_canvas_item())
            RenderingServer.canvas_item_set_z_as_relative_to_parent(item, false)
            RenderingServer.canvas_item_set_default_texture_filter(item, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
            row_items[row] = item
        RenderingServer.canvas_item_clear(item)
        RenderingServer.canvas_item_set_z_index(item, _row_z(row))
        for entry in rows[row]:
            var spec := SourceWorldData.render_spec(entry[0], entry[2], frame, 0)
            if spec.is_empty(): continue
            if not entry[2] and AreaPaintLayer.covers(entry[1]) and str(entry[0].name).to_lower().begins_with("tree_large"):
                spec = AreaPainter.cut_object(spec)   # no old baked ground on painted cells
            var size: Vector2 = spec.size
            if size.y <= 16: continue
            # Trees whose art is exactly their footprint (old 2x2 trees)
            # only lift their top row; tall Gen 4/5 trees lift everything
            # above the bottom footprint row.
            var lifted := size.y - 16.0
            var origin := Vector2(entry[1] * 16) + Vector2(spec.get("offset", Vector2.ZERO))
            var region: Rect2 = spec.region
            region.size.y = lifted
            (spec.texture as Texture2D).draw_rect_region(item, Rect2(origin, Vector2(size.x, lifted)), region)
