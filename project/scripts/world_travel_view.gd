extends Control
## Presentation only: generation and world persistence remain in main/world.
const BoundaryWater = preload("res://scripts/world_boundary_water.gd")
var elapsed := 0.0
var tile: Texture2D
var water_transform := Transform2D.IDENTITY
var start_tick := 0
## Creature Game: sea scroll speed (px/s, world space) so a crossing reads as
## travelling on, not as a frozen frame.
var drift := Vector2.ZERO
func configure(world: Node) -> void:
    name = "WorldTravelView"
    mouse_filter=Control.MOUSE_FILTER_IGNORE
    size=get_viewport_rect().size;z_index=450
    texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED
    texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
    water_transform=world.get_global_transform_with_canvas()
    start_tick=BoundaryWater.world_tick(world)
    tile=BoundaryWater.water_frame(start_tick)
    var sources: Array[Sprite2D]=[]
    if is_instance_valid(world.m3922_fly_shadow_sprite):sources.append(world.m3922_fly_shadow_sprite)
    if is_instance_valid(world.field_helper_sprite):sources.append(world.field_helper_sprite)
    sources.append(world.player.sprite)
    sources.sort_custom(func(a:Sprite2D,b:Sprite2D):return _effective_z(a)<_effective_z(b))
    for source in sources:
        if not source.visible:continue
        var sprite:=Sprite2D.new()
        sprite.texture=source.texture;sprite.hframes=source.hframes;sprite.vframes=source.vframes;sprite.frame=source.frame
        sprite.offset=source.offset;sprite.centered=source.centered
        sprite.flip_h=source.flip_h;sprite.flip_v=source.flip_v
        sprite.region_enabled=source.region_enabled;sprite.region_rect=source.region_rect
        sprite.modulate=source.modulate;sprite.material=source.material
        sprite.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
        sprite.transform=source.get_global_transform_with_canvas()
        add_child(sprite)
    queue_redraw()
var hint: Label
var hint_text := ""
## Creature Game: after a few seconds a small corner note shows that the
## crossing is still under way ("Sailing on..."), so a long load never looks
## like a frozen game.
func set_hint(text: String) -> void:
    hint_text = text
    if hint == null:
        hint = Label.new()
        hint.add_theme_color_override("font_color", Color.WHITE)
        hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
        hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
        hint.size = Vector2(160, 20)
        hint.position = size - Vector2(168, 26)
        hint.visible = false
        add_child(hint)
func _process(delta: float) -> void:
    elapsed+=delta
    if hint != null:
        hint.visible = elapsed > 3.0
        hint.text = hint_text + ".".repeat(int(elapsed * 2.0) % 4)
    var next := BoundaryWater.water_frame(start_tick+int(elapsed*60.0))
    if tile != next or drift != Vector2.ZERO:
        tile=next
        queue_redraw()
func _draw() -> void:
    if tile==null:return
    var coverage := water_transform.affine_inverse()*Rect2(Vector2.ZERO,size)
    var shift := Vector2(fposmod(-drift.x*elapsed,16.0),fposmod(-drift.y*elapsed,16.0))
    var origin := (coverage.position/16.0).floor()*16.0-Vector2(16,16)+shift
    var end := (coverage.end/16.0).ceil()*16.0+Vector2(16,16)
    draw_set_transform_matrix(water_transform)
    draw_texture_rect(tile,Rect2(origin,end-origin),true)

func _effective_z(item: CanvasItem) -> int:
    var result:=item.z_index
    if item.z_as_relative and item.get_parent() is CanvasItem:
        result+=_effective_z(item.get_parent())
    return result
