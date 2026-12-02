extends RefCounted
## Tile art drawn from shared sheets, as the original game's TilesAtlas does.
##
## Each tile's image is still its own file (so mods replace it by path, as
## before), but the first time it is used it is copied onto a shared sheet in
## memory and drawn from there. The graphics chip can then draw a screen of
## mixed terrain in a few calls instead of one call per kind of tile.
const SIZE := 2048
## Space kept round every tile, filled with a copy of its own edge pixels, so
## a neighbour on the sheet never shows through at a tile's border.
const GAP := 1
const LARGEST := 256

static var enabled := true
## Goes up when tile art is swapped while the game runs (the Gen 3 pack).
static var generation := 0
static var pages: Array = []      # each: {"image", "texture", "x", "y", "row", "dirty"}
static var placed: Dictionary = {}
static var sources: Dictionary = {}

## Returns [sheet texture, region on the sheet], or [] to draw the tile from
## its own image (switched off, an unusual kind of texture, or too large).
## Creature Game: quick lookup by [texture, region] before the text key below.
static var quick: Dictionary = {}

static func place(texture: Texture2D, region: Rect2) -> Array:
    if not enabled or texture == null: return []
    if texture.has_method("use") and texture.get("current") is Texture2D:
        texture = texture.get("current")
    var quick_key := [texture.get_instance_id(), region]
    var known = quick.get(quick_key)
    if known != null: return known
    var result := _place(texture, region)
    quick[quick_key] = result
    return result

static func _place(texture: Texture2D, region: Rect2) -> Array:
    if not enabled or texture == null: return []
    # Nearly every tile image is wrapped by the Gen 3 pack's switch, whether or
    # not the pack is on. The picture it currently shows is what goes on the
    # sheet; when the pack is switched, `generation` changes and the tile
    # layers place every tile again.
    if texture.has_method("use") and texture.get("current") is Texture2D:
        texture = texture.get("current")
    if not (texture is CompressedTexture2D or texture is ImageTexture or texture is PortableCompressedTexture2D): return []
    var size := Vector2i(region.size)
    if size.x <= 0 or size.y <= 0 or size.x > LARGEST or size.y > LARGEST: return []
    var key := "%d|%d,%d,%d,%d" % [texture.get_instance_id(), int(region.position.x), int(region.position.y), size.x, size.y]
    if placed.has(key): return placed[key]
    var id := texture.get_instance_id()
    if not sources.has(id):
        var image := texture.get_image()
        if image != null:
            if image.is_compressed(): image.decompress()
            image.convert(Image.FORMAT_RGBA8)
        sources[id] = image
    var source: Image = sources[id]
    var from := Rect2i(Vector2i(region.position), size)
    if source == null or not Rect2i(Vector2i.ZERO, source.get_size()).encloses(from):
        placed[key] = []
        return []
    var need := size + Vector2i(GAP * 2, GAP * 2)
    var page: Dictionary = {} if pages.is_empty() else pages[-1]
    if not page.is_empty() and int(page.x) + need.x > SIZE:
        page.x = 0
        page.y = int(page.y) + int(page.row)
        page.row = 0
    if page.is_empty() or int(page.y) + need.y > SIZE:
        var blank := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
        blank.fill(Color(0, 0, 0, 0))
        page = {"image": blank, "texture": ImageTexture.create_from_image(blank), "x": 0, "y": 0, "row": 0, "dirty": false}
        pages.append(page)
    var at := Vector2i(int(page.x) + GAP, int(page.y) + GAP)
    var sheet: Image = page.image
    sheet.blit_rect(source, from, at)
    # Repeat the tile's own edge into the gap round it.
    sheet.blit_rect(source, Rect2i(from.position, Vector2i(size.x, 1)), at + Vector2i(0, -1))
    sheet.blit_rect(source, Rect2i(from.position + Vector2i(0, size.y - 1), Vector2i(size.x, 1)), at + Vector2i(0, size.y))
    sheet.blit_rect(source, Rect2i(from.position, Vector2i(1, size.y)), at + Vector2i(-1, 0))
    sheet.blit_rect(source, Rect2i(from.position + Vector2i(size.x - 1, 0), Vector2i(1, size.y)), at + Vector2i(size.x, 0))
    page.x = int(page.x) + need.x
    page.row = maxi(int(page.row), need.y)
    page.dirty = true
    placed[key] = [page.texture, Rect2(Vector2(at), Vector2(size))]
    return placed[key]

## Sends newly added tiles to the graphics chip: once per frame, however many
## were added.
static func flush() -> void:
    for page in pages:
        if page.dirty:
            page.dirty = false
            (page.texture as ImageTexture).update(page.image)

## Creature Game: copies a texture's current pixels over every place it already
## has on the sheets (the seasons update tile art in place). Returns false when
## the texture is not on a sheet or its size changed, so the caller can fall
## back to placing everything again.
static func refresh(texture: Texture2D) -> bool:
    if texture == null: return false
    if texture.has_method("use") and texture.get("current") is Texture2D:
        texture = texture.get("current")
    var id := texture.get_instance_id()
    if not sources.has(id): return true
    var image := texture.get_image()
    if image == null: return false
    if image.is_compressed(): image.decompress()
    image.convert(Image.FORMAT_RGBA8)
    var old: Image = sources[id]
    if old != null and old.get_size() != image.get_size(): return false
    sources[id] = image
    var prefix := "%d|" % id
    for key in placed:
        if not String(key).begins_with(prefix): continue
        var entry: Array = placed[key]
        if entry.is_empty(): continue
        var numbers := String(key).substr(prefix.length()).split(",")
        if numbers.size() < 4: continue
        var from := Rect2i(int(numbers[0]), int(numbers[1]), int(numbers[2]), int(numbers[3]))
        var at := Vector2i((entry[1] as Rect2).position)
        var size := from.size
        for page in pages:
            if page.texture != entry[0]: continue
            var sheet: Image = page.image
            sheet.blit_rect(image, from, at)
            sheet.blit_rect(image, Rect2i(from.position, Vector2i(size.x, 1)), at + Vector2i(0, -1))
            sheet.blit_rect(image, Rect2i(from.position + Vector2i(0, size.y - 1), Vector2i(size.x, 1)), at + Vector2i(0, size.y))
            sheet.blit_rect(image, Rect2i(from.position, Vector2i(1, size.y)), at + Vector2i(-1, 0))
            sheet.blit_rect(image, Rect2i(from.position + Vector2i(size.x - 1, 0), Vector2i(1, size.y)), at + Vector2i(size.x, 0))
            page.dirty = true
            break
    return true
