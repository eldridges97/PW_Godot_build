extends RefCounted
static var slice_usec := 4000
# Same authored raster as main's old MAP, built without a multi-second frame.
static func build(main: Node, bounds: Rect2i, serial: int) -> Texture2D:
    var world = main.world
    var exact = world.exact_world
    var key := cache_key(main, bounds)
    if main.map_art_cache != null and main.map_art_cache_key == key:
        return main.map_art_cache
    var context := context_key(main, bounds)
    var started := Time.get_ticks_usec()
    # Work per frame. Larger while the player is looking at the map and
    # waiting for it, or right after the debug "Reveal whole map" (Dec 7).
    var screen = main.get("game_menu_map_screen")
    var slice := slice_usec * (3 if screen is CanvasItem and screen.visible else 1)
    var deadline := started + slice
    var size: Vector2i = bounds.size * main.SOURCE_MAP_TILE_PIXELS
    var image: Image = world.interior_map_image(bounds)
    var indoor := image != null
    if image == null:
        # Construct the old alternating-cell fog in native byte-array blocks.
        var rows: Array[PackedByteArray] = []
        for parity in [0, 1]:
            var row := PackedByteArray()
            for x in range(bounds.size.x):
                var color := Color(0.025,0.035,0.03,1) if (x+parity)%2 == 0 else Color(0.045,0.055,0.05,1)
                for _pixel in range(main.SOURCE_MAP_TILE_PIXELS):
                    row.append_array(PackedByteArray([int(color.r*255),int(color.g*255),int(color.b*255),255]))
            rows.append(row)
        var bytes := PackedByteArray()
        for y in range(size.y):
            bytes.append_array(rows[int(y/main.SOURCE_MAP_TILE_PIXELS)%2])
            if Time.get_ticks_usec() >= deadline:
                await main.get_tree().process_frame
                if not is_instance_valid(main) or not is_instance_valid(world) or (serial >= 0 and serial != main.map_build_serial) or context_key(main, bounds) != context: return null
                deadline = Time.get_ticks_usec()+slice
        image = Image.create_from_data(size.x,size.y,false,Image.FORMAT_RGBA8,bytes)
    var cells: Array[int] = []
    if not indoor:
        # Creature Game: a fully revealed island (debug "Reveal whole map")
        # has every cell discovered. Walk the bounds instead of parsing
        # ~450k "x,y" keys one at a time (Dec 7).
        var area := bounds.size.x * bounds.size.y
        if world.discovered_cells.size() >= area:
            image.fill(Color(0.025,0.035,0.03,1))
            cells.resize(area)
            for i in range(area): cells[i] = i
        else:
            for raw_key in world.discovered_cells.keys():
                var cell: Vector2i = world._cell_from_key(String(raw_key))
                if bounds.has_point(cell):
                    cells.append((cell.y-bounds.position.y)*bounds.size.x+cell.x-bounds.position.x)
                    image.fill_rect(Rect2i((cell-bounds.position)*main.SOURCE_MAP_TILE_PIXELS,Vector2i.ONE*main.SOURCE_MAP_TILE_PIXELS),Color(0.025,0.035,0.03,1))
                if Time.get_ticks_usec() >= deadline:
                    await main.get_tree().process_frame
                    if not is_instance_valid(main) or not is_instance_valid(world) or (serial >= 0 and serial != main.map_build_serial) or context_key(main, bounds) != context: return null
                    deadline=Time.get_ticks_usec()+slice
            cells.sort()
    var textures := {}
    var previews := {}
    var hidden := {}
    # Creature Game: one small picture per distinct tile, not a render spec
    # and a scaled preview per cell. Most of an island is a few hundred
    # distinct tiles, so the full map drew ~20x faster (Dec 7).
    var pictures := {}
    var px: int = main.SOURCE_MAP_TILE_PIXELS
    for upper in ([] if indoor else [false,true]):
        var index := 0
        var count := cells.size()
        while index < count:
            var cell_index := cells[index]
            index += 1
            var cell:=bounds.position+Vector2i(cell_index%bounds.size.x,int(cell_index/bounds.size.x))
            var dest: Vector2i = (cell-bounds.position)*px
            if world.exact_world_mode and exact != null:
                var tile: SourceTile = exact.tile_at(cell)
                if tile != null:
                    var pkey := tile.name + "|" + tile.name_upper + ("|c" if tile.color else "") + ("|u" if upper else "")
                    var picture: Array = pictures.get(pkey, [])
                    if picture.is_empty():
                        picture = _picture(main, SourceWorldData.render_spec(tile,upper), textures, previews)
                        pictures[pkey] = picture
                    var art: Image = picture[0]
                    if art != null:
                        image.blend_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), dest + picture[1])
                        # Mask only actual artwork overhang into undiscovered cells.
                        if picture[4]:
                            var lo: Vector2i = cell + picture[2]
                            var hi: Vector2i = cell + picture[3]
                            for y in range(lo.y,hi.y):
                                for x in range(lo.x,hi.x):
                                    var at:=Vector2i(x,y)
                                    if bounds.has_point(at) and not world.is_cell_discovered(at):hidden[at]=true
            elif not upper:
                image.fill_rect(Rect2i(dest,Vector2i.ONE*px),world.map_color_for_cell(cell))
            if (index & 255) == 0 and Time.get_ticks_usec() >= deadline:
                await main.get_tree().process_frame
                if not is_instance_valid(main) or not is_instance_valid(world) or (serial >= 0 and serial != main.map_build_serial) or context_key(main, bounds) != context:return null
                deadline=Time.get_ticks_usec()+slice
    if not indoor:
        main._paint_built_structures_on_map(image,bounds.position)
        # Use the drawn sprite bounds, including offset and frame dimensions.
        for cell in world.built_structures:
            var actor: Sprite2D = world.built_structures[cell].get("sprite")
            if not is_instance_valid(actor) or actor.texture == null:continue
            var extent:Vector2=actor.region_rect.size if actor.region_enabled else actor.texture.get_size()/Vector2(actor.hframes,actor.vframes)
            var at:Vector2=actor.position+actor.offset-(extent*0.5 if actor.centered else Vector2.ZERO)
            var lo:=Vector2i((at/16.0).floor())
            var hi:=Vector2i(((at+extent)/16.0).ceil())
            for y in range(lo.y,hi.y):
                for x in range(lo.x,hi.x):
                    var hidden_cell:=Vector2i(x,y)
                    if bounds.has_point(hidden_cell) and not world.is_cell_discovered(hidden_cell):hidden[hidden_cell]=true
            if Time.get_ticks_usec() >= deadline:
                await main.get_tree().process_frame
                if not is_instance_valid(main) or not is_instance_valid(world) or (serial >= 0 and serial != main.map_build_serial) or context_key(main, bounds) != context:return null
                deadline=Time.get_ticks_usec()+slice
        for cell in hidden:
            var local:Vector2i=cell-bounds.position
            var shade:=Color(0.025,0.035,0.03,1) if (local.x+local.y)%2==0 else Color(0.045,0.055,0.05,1)
            image.fill_rect(Rect2i(local*main.SOURCE_MAP_TILE_PIXELS,Vector2i.ONE*main.SOURCE_MAP_TILE_PIXELS),shade)
    if not is_instance_valid(main) or not is_instance_valid(world) or (serial >= 0 and serial != main.map_build_serial) or context_key(main, bounds) != context:return null
    var texture:=ImageTexture.create_from_image(image)
    main.map_art_cache_context=context
    main.map_art_cache_key=key
    main.map_art_cache=texture
    return texture

# [image or null, draw offset, overhang low, overhang high, overhangs?]
static func _picture(main: Node, spec: Dictionary, textures: Dictionary, previews: Dictionary) -> Array:
    var texture := spec.get("texture") as Texture2D
    if spec.is_empty() or texture == null:
        return [null]
    var texture_id := texture.get_instance_id()
    if not textures.has(texture_id):
        textures[texture_id] = texture.get_image()
    var source: Image = textures[texture_id]
    if source == null:
        return [null]
    var px: int = main.SOURCE_MAP_TILE_PIXELS
    var region: Rect2 = spec.get("region", Rect2(0, 0, 16, 16))
    var offset: Vector2 = spec.get("offset", Vector2.ZERO)
    var preview_key := "%d|%s" % [texture_id, region]
    if not previews.has(preview_key):
        var preview := source.get_region(Rect2i(region))
        preview.resize(maxi(1, roundi(region.size.x * px / 16.0)), maxi(1, roundi(region.size.y * px / 16.0)), Image.INTERPOLATE_NEAREST)
        previews[preview_key] = preview
    var lo := Vector2i((offset/16.0).floor())
    var hi := Vector2i(((offset+region.size)/16.0).ceil())
    return [previews[preview_key], Vector2i((offset * px / 16.0).round()), lo, hi, lo != Vector2i.ZERO or hi != Vector2i.ONE]

static func cache_key(main: Node, bounds: Rect2i) -> String:
    var world = main.world
    var exact = world.exact_world
    return str([exact.get_instance_id() if exact != null else 0,
        bounds, world.active_area_id, world.active_built_house_door,
        world.map_art_revision, world.discovered_cells.size(), world.built_structures.size()])

static func context_key(main: Node, bounds: Rect2i) -> String:
    var exact = main.world.exact_world
    return str([exact.get_instance_id() if exact != null else 0, bounds, main.world.active_area_id, main.world.active_built_house_door])
