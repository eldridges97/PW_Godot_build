extends CharacterBody2D
class_name PlayerController

@onready var input_router: InputRouter = get_node("/root/InputRouterSingleton")

@export var walk_speed: float = 60.0
@export var run_speed: float = 96.0
@onready var sprite: Sprite2D = $Sprite2D
@onready var camera: Camera2D = $Camera2D

var facing: Vector2 = Vector2.DOWN
var field_speed_multiplier: float = 1.0
## Creature Game: ground that slows walking (wading water, Dec 9). Set by
## world.gd every frame; separate from field moves and the debug fast walk.
var terrain_speed_multiplier: float = 1.0
var field_fixed_speed: float = 0.0
var anim_clock: float = 0.0
var walk_phase: bool = false
var source_step_distance := 0.0
var source_alternate_step := false
var walk_texture: Texture2D
var run_texture: Texture2D
var using_run_texture := false
var use_streamed_overworld_depth := false
var ledge_jump_active := false
## Movement once per drawn frame (as in the original game) instead of on the
## separate 60-per-second physics clock.
var frame_locked := true
var ledge_jump_elapsed := 0.0
var ledge_jump_start_offset := Vector2.ZERO
var field_visual_offset := Vector2.ZERO
var field_rider_visual_lock := false
const LEDGE_JUMP_DURATION := 0.30
const LEDGE_JUMP_ARC_HEIGHT := 5.0
## Squeezing diagonally between two blocked corners (trees, rocks): the
## points the player glides through, ignoring collision (Dec 8).
var squeeze_path: Array[Vector2] = []
var squeeze_query_shape := RectangleShape2D.new()

func _ready() -> void:
    if frame_locked:
        camera.process_callback = Camera2D.CAMERA2D_PROCESS_IDLE
        # Before the world's own frame step, which places whatever the player
        # rides, flies or surfs on; after it, the mount trailed by a frame.
        process_priority = -10
    physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
    sprite.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
    camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
    walk_texture = sprite.texture
    sprite.hframes = 8
    sprite.vframes = 1
    sprite.frame = 0
    _update_depth()
    _apply_pixel_render_lock()

func _move(delta: float) -> void:
    if ledge_jump_active:
        velocity = Vector2.ZERO
        ledge_jump_elapsed += delta
        if ledge_jump_elapsed >= LEDGE_JUMP_DURATION:
            ledge_jump_elapsed = LEDGE_JUMP_DURATION
            ledge_jump_active = false
        _update_depth()
        _update_sprite_frame(false)
        _apply_pixel_render_lock()
        return

    var dir: Vector2 = input_router.movement_vector()
    var world = get_parent()
    if world != null and world.has_method("field_movement_direction"):
        dir = Vector2(world.call("field_movement_direction", dir))
    var is_running = (
        dir.length_squared() > 0.0001
        and input_router.is_running()
        and run_texture != null
    )

    if dir.length_squared() > 0.0001:
        _update_facing(dir)
    else:
        source_step_distance = 0.0
        walk_phase = false

    var speed: float = walk_speed
    if is_running:
        speed = run_speed
    if field_fixed_speed > 0.0:
        speed = field_fixed_speed
    else:
        speed *= field_speed_multiplier * terrain_speed_multiplier

    if world != null and world.get("active_field_move") == "DIG":
        var dig_before := position
        world.tick_dig_motion(dir, speed, delta)
        _advance_source_walk_frame(position.distance_to(dig_before))
        _update_depth()
        _update_sprite_frame(is_running)
        _apply_pixel_render_lock()
        return

    velocity = dir * speed
    if frame_locked:
        # Moved once per drawn frame, with the camera on the same step, and
        # not rounded to whole pixels (at a running 1.6 px that gave 2,1,2,2,1,
        # a visible shake). At a steady 60 this is the original's fixed step:
        # 1 px walking, 1.6 running, 2 riding or flying. Unlike the original,
        # a slow frame covers proportionally more ground, so a dip in frame
        # rate never plays the game in slow motion.
        velocity = dir * speed
    var before_position = position
    if not squeeze_path.is_empty():
        _squeeze_step(world, speed, delta, is_running)
        return
    var digging: bool = world != null and world.get("active_field_move") == "DIG"
    if not digging and world != null and world.has_method("try_walk_into_door") and \
            bool(world.call("try_walk_into_door", position, dir)):
        velocity = Vector2.ZERO
        _update_depth()
        _update_sprite_frame(false)
        _apply_pixel_render_lock()
        return
    if not digging and dir.length_squared() > 0.0001 and world != null and \
            world.has_method("try_pre_move_field_jump"):
        var jump_target = world.call("try_pre_move_field_jump", before_position, dir)
        if typeof(jump_target) == TYPE_VECTOR2:
            position = jump_target
            velocity = Vector2.ZERO
            _update_depth()
            _update_sprite_frame(false)
            if world != null and world.has_method("field_motion_completed"):
                world.call("field_motion_completed", before_position, position, dir)
            _apply_pixel_render_lock()
            return
    move_and_slide()
    if world != null and world.has_method("constrain_player_motion"):
        position = world.call("constrain_player_motion",
            before_position, position)
    if position.distance_to(before_position) < speed * delta * 0.3 and _start_squeeze(world, dir):
        position = before_position
    _keep_inside_interior(world, before_position)
    if world != null and world.has_method("field_motion_completed"):
        world.call("field_motion_completed", before_position, position, dir)
    var sliding := world != null and world.get("m3922_ice_slide_direction") != null and Vector2(world.get("m3922_ice_slide_direction")) != Vector2.ZERO
    if sliding:
        walk_phase = false
        source_step_distance = 0.0
        is_running = false
    else:
        _advance_source_walk_frame(position.distance_to(before_position))
    _update_depth()
    _update_sprite_frame(is_running)
    _apply_pixel_render_lock()

## Caves and other interiors: never stand on rock, a wall or outside the map.
## A bad cell puts the player back where they last stood on a good one (in
## the same area), and the log says where it happened.
var interior_safe_position := Vector2.ZERO
var interior_safe_area := ""
var interior_escapes := 0

func _keep_inside_interior(world: Node, before_position: Vector2) -> void:
    if world == null or not world.has_method("interior_cell_ok"):
        return
    var area := String(world.get("active_area_id"))
    var cell := Vector2i(floori(position.x / 16.0), floori(position.y / 16.0))
    var ok: int = world.call("interior_cell_ok", cell)
    if ok == 1:
        interior_safe_position = position
        interior_safe_area = area
    elif ok == 0 and interior_safe_area == area:
        interior_escapes += 1
        print("Creature: kept the player inside %s (stepped onto %s from %s)" % [area, cell, Vector2i(floori(before_position.x / 16.0), floori(before_position.y / 16.0))])
        position = interior_safe_position
        squeeze_path.clear()

## Pressing diagonally while both side cells are blocked and the diagonal cell
## is open: the box can't fit through the corner, so glide through it instead
## (cell centre, then the diagonal cell's centre).
func _start_squeeze(world: Node, dir: Vector2) -> bool:
    if world == null or absf(dir.x) < 0.3 or absf(dir.y) < 0.3:
        return false
    if String(world.get("active_field_move")) in ["FLY", "DIG"]:
        return false
    # Overworld only: cave and house walls are collision outlines, so the rock
    # behind a diagonal wall corner looked open and the player walked into it.
    if String(world.get("active_area_id")) != "OVERWORLD" or not world.has_method("_is_walkable"):
        return false
    var ice = world.get("m3922_ice_slide_direction")
    if ice != null and Vector2(ice) != Vector2.ZERO:
        return false
    var tile := 16.0
    var cell := Vector2i(floori(position.x / tile), floori(position.y / tile))
    var step := Vector2i(1 if dir.x > 0.0 else -1, 1 if dir.y > 0.0 else -1)
    var here := (Vector2(cell) + Vector2(0.5, 0.5)) * tile
    var there := here + Vector2(step) * tile
    var side_x := here + Vector2(step.x * tile, 0)
    var side_y := here + Vector2(0, step.y * tile)
    if not _space_blocked(side_x) or not _space_blocked(side_y):
        return false
    # Never past a ledge or mountain edge corner: that would skip its one-way rule.
    var exact = world.get("exact_world")
    if exact != null:
        for side in [cell + Vector2i(step.x, 0), cell + Vector2i(0, step.y)]:
            var side_tile = exact.tile_at(side)
            if side_tile != null and (side_tile.is_ledge or side_tile.is_bottom_mtn_layer or "ledge" in String(side_tile.name) + String(side_tile.name_upper)):
                return false
    if _space_blocked(here) or _space_blocked(there):
        return false
    if not bool(world.call("_is_walkable", cell + step)):
        return false
    if world.has_method("constrain_player_motion") and             Vector2(world.call("constrain_player_motion", here, there)) != there:
        return false
    squeeze_path = [here, there]
    return true

func _space_blocked(at: Vector2) -> bool:
    var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
    if shape_node == null:
        return true
    squeeze_query_shape.size = Vector2(8, 8)
    var query := PhysicsShapeQueryParameters2D.new()
    query.shape = squeeze_query_shape
    query.transform = Transform2D(0.0, at + shape_node.position)
    query.collision_mask = collision_mask
    query.exclude = [get_rid()]
    return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

func _squeeze_step(world: Node, speed: float, delta: float, is_running: bool) -> void:
    if position.distance_to(squeeze_path[0]) > 24.0:
        # Moved some other way (teleport, area change): drop the glide.
        squeeze_path.clear()
        return
    var before := position
    var budget := speed * delta
    while budget > 0.0 and not squeeze_path.is_empty():
        var target: Vector2 = squeeze_path[0]
        var gap := position.distance_to(target)
        if gap <= budget:
            position = target
            budget -= gap
            squeeze_path.remove_at(0)
        else:
            position = position.move_toward(target, budget)
            budget = 0.0
    velocity = Vector2.ZERO
    if world != null and world.has_method("field_motion_completed"):
        world.call("field_motion_completed", before, position, (position - before).normalized())
    _advance_source_walk_frame(position.distance_to(before))
    _update_depth()
    _update_sprite_frame(is_running)
    _apply_pixel_render_lock()

func _advance_source_walk_frame(distance: float) -> void:
    # PlayerMoving/PlayerRunning: moving frame only between 2 and 13 pixels
    # of each 16-pixel stride. Collision stalls do not advance the legs.
    if field_rider_visual_lock:
        walk_phase = false
        source_step_distance = 0.0
        return
    source_step_distance += distance
    while source_step_distance >= 16.0:
        source_step_distance -= 16.0
        source_alternate_step = not source_alternate_step
    walk_phase = distance > 0.0001 and source_step_distance > 2.0 and source_step_distance < 13.0

func _apply_pixel_render_lock() -> void:
    # Keep collision movement continuous while presenting both the character
    # and its camera on the same integer pixel. This prevents diagonal shimmer
    # without changing speed, cadence, or collision behavior.
    if ledge_jump_active:
        var progress := clampf(
            ledge_jump_elapsed / LEDGE_JUMP_DURATION, 0.0, 1.0
        )
        var travel_offset := ledge_jump_start_offset.lerp(
            Vector2.ZERO, progress
        )
        var arc_offset := Vector2(
            0.0, -sin(progress * PI) * LEDGE_JUMP_ARC_HEIGHT
        )
        sprite.position = (
            global_position + travel_offset + arc_offset
        ).round() - global_position + field_visual_offset
        camera.position = (
            global_position + travel_offset
        ).round() - global_position
        return
    # The camera follows the player to the nearest pixel of the screen, not of
    # the game world. Whole world pixels made the scroll uneven; no rounding
    # at all let the edges of the map's drawing blocks fall halfway between
    # two screen pixels, where two blocks can round apart and show a one
    # pixel line of sky down or across the whole screen. On whole screen
    # pixels every block edge lands exactly on a pixel boundary.
    var pixel_offset := global_position.round() - global_position
    if frame_locked:
        var per_pixel := camera.zoom.x * get_viewport().get_stretch_transform().get_scale().x
        pixel_offset = Vector2.ZERO if per_pixel <= 0.0 else (global_position * per_pixel).round() / per_pixel - global_position
    sprite.position = pixel_offset + field_visual_offset
    camera.position = pixel_offset

func begin_ledge_jump_visual(start_offset: Vector2) -> void:
    ledge_jump_start_offset = start_offset
    ledge_jump_elapsed = 0.0
    ledge_jump_active = true
    anim_clock = 0.0
    walk_phase = false
    _apply_pixel_render_lock()

func is_ledge_jump_active() -> bool:
    return ledge_jump_active

func ledge_jump_travel_offset() -> Vector2:
    if not ledge_jump_active:
        return Vector2.ZERO
    var progress := clampf(
        ledge_jump_elapsed / LEDGE_JUMP_DURATION, 0.0, 1.0
    )
    return ledge_jump_start_offset.lerp(Vector2.ZERO, progress)

func mount_visual_offset() -> Vector2:
    # Mount sprites follow pixel rounding and the complete ledge-jump travel/arc,
    # but not the rider-only vertical lift.  This keeps the Pokemon directly
    # underneath the player instead of sliding a tile ahead during RIDE hops.
    return sprite.position - field_visual_offset

func _update_depth() -> void:
    if get_parent().get("active_field_move") == "FLY":
        z_index = 4094
        return
    if use_streamed_overworld_depth:
        # The exact Java overworld is centered on (0, 0), so valid cells can
        # have a large negative Y.  Feeding that absolute coordinate into the
        # bounded-map depth formula puts the player behind both streamed tile
        # layers.  Those layers have fixed Z values, so the player needs one
        # stable foreground depth while on this streamed overworld.
        z_index = 100
        return
    # Depth follows the character's feet.  World props use the same scale, so
    # signs, boulders, doors and trees naturally pass behind/in front instead
    # of being permanently drawn over the player's head.
    z_index = clampi(100 + roundi(global_position.y), -4096, 4095)

func set_streamed_overworld_depth(enabled: bool) -> void:
    use_streamed_overworld_depth = enabled
    _update_depth()

func _update_facing(dir: Vector2) -> void:
    var ax: float = abs(dir.x)
    var ay: float = abs(dir.y)

    if ax > ay * 1.20:
        if dir.x > 0.0:
            facing = Vector2.RIGHT
        else:
            facing = Vector2.LEFT
    elif ay > ax * 1.20:
        if dir.y > 0.0:
            facing = Vector2.DOWN
        else:
            facing = Vector2.UP

func _update_sprite_frame(is_running: bool = false) -> void:
    if field_rider_visual_lock:
        is_running = false
        walk_phase = false
    var should_use_run := is_running and run_texture != null
    if should_use_run != using_run_texture:
        sprite.texture = run_texture if should_use_run else walk_texture
        sprite.hframes = 8
        sprite.vframes = 1
        using_run_texture = should_use_run

    var idle_frame: int = 0
    var walking_frame: int = 4

    if facing == Vector2.UP:
        idle_frame = 1
        walking_frame = 5
    elif facing == Vector2.LEFT:
        idle_frame = 2
        walking_frame = 6
    elif facing == Vector2.RIGHT:
        idle_frame = 3
        walking_frame = 7

    sprite.flip_h = walk_phase and source_alternate_step and facing in [Vector2.UP, Vector2.DOWN]
    if walk_phase:
        sprite.frame = walking_frame
    else:
        sprite.frame = idle_frame

func set_character_textures(
        new_walk_texture: Texture2D,
        new_run_texture: Texture2D
    ) -> void:
    walk_texture = new_walk_texture
    run_texture = new_run_texture
    using_run_texture = false
    sprite.texture = walk_texture
    sprite.hframes = 8
    sprite.vframes = 1
    sprite.frame = 0

func set_field_speed_multiplier(multiplier: float) -> void:
    field_speed_multiplier = maxf(multiplier, 0.1)

func set_field_fixed_speed_pixels_per_frame(pixels_per_frame: float) -> void:
    field_fixed_speed = maxf(0.0, pixels_per_frame) * 60.0

func set_field_visual_offset(offset: Vector2) -> void:
    field_visual_offset = offset
    _apply_pixel_render_lock()

func set_field_rider_visual_lock(enabled: bool) -> void:
    field_rider_visual_lock = enabled
    if enabled:
        anim_clock = 0.0
        walk_phase = false
    _update_sprite_frame(false)
    _apply_pixel_render_lock()

## Movement runs once per drawn frame, before the world's own frame step.
func _process(delta: float) -> void:
    _move(delta)
    _fit_tall_frame()

## Creature Game: frames taller than a tile keep the feet on the tile and let
## the head rise into the tile above.
func _fit_tall_frame() -> void:
    var texture := sprite.texture
    if texture == null: return
    var frame_height := int(texture.get_height() / maxi(1, sprite.vframes))
    var lift := -float(maxi(0, frame_height - 16)) / 2.0
    if not is_equal_approx(sprite.offset.y, lift):
        sprite.offset = Vector2(sprite.offset.x, lift)
