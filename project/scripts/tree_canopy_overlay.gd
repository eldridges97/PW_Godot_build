extends Node2D
# Creature Game: draw the part of every nearby tree that rises above its trunk
# footprint over actors, bushes and other objects, so anything standing north of
# a tree is hidden behind its crown instead of poking through it. Trunks keep
# their collision; things south of a tree are never under its crown.
var world: Node2D
var last_cell := Vector2i(2147483647,2147483647)
var last_frame := -1
var last_reach := Vector2i.ZERO

## Cells to cover around the player: the whole visible screen (zoomed out too).
func _reach() -> Vector2i:
    var span := get_viewport_rect().size
    var camera := get_viewport().get_camera_2d()
    if camera != null:
        span /= Vector2(maxf(camera.zoom.x, 0.05), maxf(camera.zoom.y, 0.05))
    return Vector2i(maxi(RADIUS_X, ceili(span.x / 32.0) + 3), maxi(RADIUS_Y, ceili(span.y / 32.0) + 4))
const RADIUS_X := 14
const RADIUS_Y := 10

func _process(_delta: float) -> void:
    # Also while flying: the flying player is drawn above everything anyway.
    visible = world.active_area_id == "OVERWORLD"
    if not visible: return
    var cell: Vector2i = world._player_cell()
    var frame := _sway_frame()
    var reach := _reach()
    if cell != last_cell or frame != last_frame or reach != last_reach:
        last_reach = reach
        last_cell = cell
        last_frame = frame
        queue_redraw()

func _sway_frame() -> int:
    var stream = world.get_node_or_null("GroundLayer/ExactBaseTileStream")
    return int(stream.get("flower_animation_frame")) if stream != null else 0

func _draw() -> void:
    if world.exact_world == null: return
    var cell: Vector2i = world._player_cell()
    var frame := _sway_frame()
    var reach := _reach()
    for y in range(cell.y - reach.y, cell.y + reach.y + 1):
        for x in range(cell.x - reach.x, cell.x + reach.x + 1):
            var anchor := Vector2i(x, y)
            var tile: SourceTile = world.exact_world.tile_at(anchor)
            if tile == null: continue
            var key := (tile.name + tile.name_upper).to_lower()
            if "tree" not in key or "savanna" in key or "planted" in key or "nosprite" in key: continue
            for upper in [false, true]:
                var spec := SourceWorldData.render_spec(tile, upper, frame, 0)
                if spec.is_empty(): continue
                var size: Vector2 = spec.size
                if size.y <= 16: continue
                # Trees whose art is exactly their footprint (old 2x2 trees)
                # only lift their top row; tall Gen 4/5 trees lift everything
                # above the bottom footprint row.
                var lifted := size.y - 16.0
                var origin := Vector2(anchor * 16) + Vector2(spec.get("offset", Vector2.ZERO))
                var region: Rect2 = spec.region
                region.size.y = lifted
                draw_texture_rect_region(spec.texture, Rect2(origin, Vector2(size.x, lifted)), region)
