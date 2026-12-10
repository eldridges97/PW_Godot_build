class_name AreaPainter
extends RefCounted
## Creature Game (Dec 9): paints a stretch of the map as one picture, the way
## the approved concept mock-ups were drawn, instead of one 16 px tile at a
## time. Each cell's ground kind (meadow, tall grass, path, sand, water...)
## becomes a soft field; every pixel takes the kind that is strongest there,
## with a little noise in where it samples, so the edges between kinds come
## out rounded and wavy instead of square. Then the concept's details go on
## top: tufts, pebbles, tall grass blades with a shadow under the patch, a
## sunk path with a dark rim, wet sand and foam at the water.
## Only draws: tiles, collision and gameplay are untouched.

const GRASS_SUMMER := ["2f6b35", "3f8640", "52a04a", "68b654", "86cc66", "aee084"]
const TALL_SUMMER := ["1f4f2c", "2c6a36", "3c8a40", "56a84c", "7cc462", "a6dc7e"]
const DIRT := ["6e5236", "8a6a44", "a88458", "c09c6c", "d6b886"]
const FLOOR := ["5e5446", "7a6e5c", "938672", "aa9e88", "c4b8a0"]
const SAND := ["b89860", "cdb070", "dec484", "ecd69c", "f6e6bc"]
const SEA := ["1a3a6a", "224e88", "2a68a8", "3a88c0", "48aec8", "7cd4d0", "c8f4ec"]
const WATER := ["2a5aa0", "3a78c0", "4c94d4", "68b4e0", "8cd0e8", "bce8f0"]
const SAVANNA := ["6e7a34", "8a9440", "aaae5c", "b6b866", "c2c272", "e6e4a6"]
const SAVANNA_TALL := ["4a5220", "626c2c", "7e8a3a", "9ca450", "b8bc66", "dcdc96"]

enum {K_GRASS, K_TALL, K_PATH, K_DIRT, K_SAND, K_WATER, K_SAVANNA, K_FLOOR, K_TALL_SAVANNA, K_SHALLOW, K_NONE, K_LAVA}
## Which kind wins a tie (later wins): water and paths keep their shape.
const PRIORITY := [K_GRASS, K_SAVANNA, K_FLOOR, K_DIRT, K_SAND, K_TALL, K_TALL_SAVANNA, K_PATH, K_SHALLOW, K_WATER, K_LAVA]
const MARGIN := 2
## Other ground tiles get a painted style with colours taken from their own
## texture. Their kinds are numbered from GENERIC up.
const GENERIC := 16
const MAX_KINDS := 160
const STYLES := [["desert", "dune"], ["sand3_desertEdge", "dune"], ["sand4", "dune"],
	["badlands_ground", "rock"], ["volcano", "rock"], ["soot", "rock"], ["mountain4", "rock"],
	["ash_ground", "soft"], ["snow", "soft"], ["salt_flat", "soft"],
	["ice", "ice"], ["glacier_ice", "ice"],
	["swamp_mud", "mud"], ["mudflat", "mud"],
	["swamp_grass", "grass"], ["alpine_green", "grass"], ["taiga_green", "grass"],
	["alpine_grass", "tall"], ["alpine_flower", "grass"], ["grass_mud", "mud"], ["ruins2_path", "pave"], ["grass_graveyard", "tall"], ["grass_sand3", "tall"],
	["city_road", "rock"], ["city_scrap", "rock"], ["city_sidewalk", "pave"],
	["haunted_ground", "mud"], ["haunted_grass", "tall"]]
## One-way grass ledges (hop down): tile -> sides with a little earth bank.
const HOPS := {"ledge_grass_down": "s", "ledge1": "s", "ledge1_down": "s", "ledge_grass_inside_tl": "s",
	"ledge_grass_inside_tr": "s", "ledge_grass_left": "w", "ledge1_left": "w", "ledge_grass_right": "e",
	"ledge1_right": "e", "ledge1_corner_bl": "sw", "ledge1_corner_br": "se"}
static var generic_ids := {}
static var generic_info := {}
static var _generic_count := 0

## Base tiles the game still draws on top of painted ground.
static func draws_over(base_name: String) -> bool:
	if base_name.ends_with("nosprite"): return false
	for p in ["tree_large", "prop_", "tree5", "tree_fairy", "bridge", "cave"]:
		if base_name.begins_with(p): return true
	return false

static func kind_of(tile) -> int:
	if tile == null:
		return K_WATER
	var name := str(tile.name)
	var upper := str(tile.name_upper)
	if "_tidalwater" in name:
		return K_SHALLOW
	if name.begins_with("waterfall"):
		# Painted as the river; the fall is drawn over it (waterfall_overlay).
		return K_WATER
	if name.begins_with("water"):
		return K_WATER
	if name.begins_with("lava1"):
		return K_LAVA
	if name.begins_with("wade") or name.begins_with("pool_") or name.begins_with("pool1_"):
		return K_SHALLOW   # wading water and tide pools
	if name.begins_with("bridge"):
		return K_WATER     # the bridge itself draws over the paint
	if name.begins_with("cave"):
		return K_GRASS     # takes its neighbours' ground (gather)
	if bool(tile.is_water):
		return K_NONE      # coral, kelp, wading water...: the game draws them
	if "_tidal" in name:
		return K_SHALLOW   # tide-washed sand
	if name.begins_with("grass_savanna") or upper.begins_with("grass_savanna"):
		return K_TALL_SAVANNA
	if name in ["grass1", "grass2", "grass4", "grass_sand1", "grass_sand2"] or upper.begins_with("grass2"):
		return K_TALL
	if name in ["sand1", "sand2", "sand3"]:
		return K_SAND
	if name.begins_with("path"):
		return K_PATH
	if name in ["green9", "green10", "green11", "green12"]:
		return K_DIRT
	if name.begins_with("green_savanna"):
		return K_SAVANNA
	if name in ["mountain1", "mountain3", "mountain6"]:
		return K_FLOOR
	if HOPS.has(name) or name == "ledge_grass_ramp":
		return K_GRASS
	if name in ["green1", "green5", "green6", "green7", "green8"] or name.begins_with("flower") 			or name.begins_with("tree_large") or name.begins_with("prop_") 			or name.begins_with("tree5") or name.begins_with("tree_fairy"):
		return K_GRASS
	return _generic(name)

## Kind id for a ground tile with a STYLES entry (K_NONE without one).
static func _generic(name: String) -> int:
	if generic_ids.has(name):
		return generic_ids[name]
	var style := ""
	for entry in STYLES:
		if name.begins_with(entry[0]): style = entry[1]; break
	var id := K_NONE
	# Dec 10: count only styled names (unstyled ones used to take slots, and
	# big mixed islands ran out: swamp, snow and volcano fell back to tiles).
	if not style.is_empty() and _generic_count < MAX_KINDS - GENERIC:
		id = GENERIC + _generic_count
		_generic_count += 1
		generic_info[id] = {"style": style, "ramp": _ramp_of(name)}
	generic_ids[name] = id
	return id

## Six colours dark to light from the tile's own texture.
static func _ramp_of(name: String) -> Array:
	var texture: Texture2D = SourceWorldData.texture_for(name)
	if texture != null and texture.has_method("use") and texture.get("current") is Texture2D:
		texture = texture.get("current")
	var image: Image = texture.get_image() if texture != null else null
	if image == null:
		return FLOOR + [FLOOR[4]]
	image = image.duplicate()
	if image.is_compressed(): image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var colours: Array = []
	for y in mini(16, image.get_height()):
		for x in mini(16, image.get_width()):
			var c := image.get_pixel(x, y)
			if c.a > 0.5: colours.append(c)
	if colours.is_empty():
		return FLOOR + [FLOOR[4]]
	colours.sort_custom(func(a, b): return a.get_luminance() < b.get_luminance())
	var ramp: Array = []
	for q in [0.04, 0.2, 0.4, 0.6, 0.8, 0.97]:
		ramp.append((colours[int(q * (colours.size() - 1))] as Color).to_html(false))
	return ramp

static func is_tall(kind: int) -> bool:
	return kind == K_TALL or kind == K_TALL_SAVANNA or (generic_info.has(kind) and generic_info[kind].style == "tall")

static func _hsh(x: int, y: int) -> int:
	return posmod((x * 73856093) ^ (y * 19349663), 1000)

static func _noise(x: float, y: float, scale: float, salt: int) -> float:
	var fx := x / scale
	var fy := y / scale
	var ix := int(floor(fx))
	var iy := int(floor(fy))
	var tx := fx - ix
	var ty := fy - iy
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var a := _hsh(ix + salt * 7919, iy) / 1000.0
	var b := _hsh(ix + 1 + salt * 7919, iy) / 1000.0
	var d := _hsh(ix + salt * 7919, iy + 1) / 1000.0
	var e := _hsh(ix + 1 + salt * 7919, iy + 1) / 1000.0
	return lerpf(lerpf(a, b, tx), lerpf(d, e, tx), ty)

const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
static func _dith(x: int, y: int, f: float) -> bool:
	return f * 16.0 > float(BAYER[posmod(y, 4) * 4 + posmod(x, 4)]) + 0.5

## Ramps used for this paint (season colours); set before paint_data.
var grass: Array = GRASS_SUMMER
var tall: Array = TALL_SUMMER
var generic := {}

## True when the cell's ground is drawn by the painter (land, not by water).
static func painted_kind(kind: int) -> bool:
	return kind != K_WATER and kind != K_SHALLOW and kind != K_NONE

## Reads what painting needs from the tile table. Main thread only.
static func gather(tiles: Dictionary, origin: Vector2i, size: Vector2i, keys_are_pixels := true) -> Dictionary:
	var gw := size.x + MARGIN * 2
	var gh := size.y + MARGIN * 2
	var kinds := PackedInt32Array()
	kinds.resize(gw * gh)
	var flowers := {}
	for j in gh:
		for i in gw:
			var cell := origin + Vector2i(i - MARGIN, j - MARGIN)
			var tile = tiles.get(cell * 16 if keys_are_pixels else cell)
			kinds[j * gw + i] = kind_of(tile)
			if tile != null and str(tile.name).begins_with("flower"):
				flowers[cell] = str(tile.name)
	# Flowers and objects take the ground most of their neighbours have.
	for j in range(1, gh - 1):
		for i in range(1, gw - 1):
			var tile = tiles.get((origin + Vector2i(i - MARGIN, j - MARGIN)) * 16 if keys_are_pixels else origin + Vector2i(i - MARGIN, j - MARGIN))
			if tile == null: continue
			var n := str(tile.name)
			if not (n.begins_with("flower") or n.begins_with("tree_large") or n.begins_with("prop_") or n.begins_with("tree5") or n.begins_with("tree_fairy") or n.begins_with("cave")): continue
			var votes := {}
			for dj in range(-1, 2):
				for di in range(-1, 2):
					var k := kinds[(j + dj) * gw + i + di]
					if k == K_SAND and n.begins_with("cave"): continue   # sand ring at cave mouths
					if k in [K_DIRT, K_SAVANNA, K_SAND, K_FLOOR] or k >= GENERIC: votes[k] = votes.get(k, 0) + 1
			for k in votes:
				if votes[k] >= 4: kinds[j * gw + i] = k
	# A lone sand cell (no sand beside it) takes the ground around it.
	for j in range(1, gh - 1):
		for i in range(1, gw - 1):
			if kinds[j * gw + i] != K_SAND: continue
			var around := kinds[(j - 1) * gw + i]
			var lone := true
			for o in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
				var k := kinds[(j + o.y) * gw + i + o.x]
				if k == K_SAND or k == K_WATER or k == K_SHALLOW or k == K_NONE: lone = false
			if lone: kinds[j * gw + i] = around
	# Painted: land cells, and water cells with land beside them (the shore).
	var painted := PackedByteArray()
	painted.resize(size.x * size.y)
	for j in size.y:
		for i in size.x:
			var k := kinds[(j + MARGIN) * gw + i + MARGIN]
			var ok := k != K_NONE
			painted[j * size.x + i] = 1 if ok else 0
	# Cliff edges (ledges3 family): variant, exposed sides, inner corner.
	# Looked up further out than the ground: smoothed walls reach about
	# five cells (EXT + BLUR), so neighbouring chunks must agree.
	var ledges := {}
	var cliff_strip := {}
	for j in range(-3, gh + 3):
		for i in range(-3, gw + 3):
			var cell := origin + Vector2i(i - MARGIN, j - MARGIN)
			var tile = tiles.get(cell * 16 if keys_are_pixels else cell)
			if tile == null: continue
			if HOPS.has(str(tile.name)):
				ledges[cell] = ["hop", HOPS[str(tile.name)], false]
				continue
			var up := str(tile.name_upper).to_lower()
			if not up.begins_with("ledges3") or "none" in up: continue
			var base := str(tile.name).to_lower()
			if base.begins_with("lavafall"): continue
			var exposure := CliffFaces.exposure_of(up)
			if exposure.is_empty(): continue
			if base.begins_with("waterfall"):
				# Only south falls; the cliff runs on under them (4th = fall).
				if WaterfallOverlay.kind_of(base) != "s": continue
				ledges[cell] = [CliffFaces.variant_of(up), "s", "inner" in up, true]
				cliff_strip[cell] = _strip_for(CliffFaces.variant_of(up), base)
				continue
			ledges[cell] = [CliffFaces.variant_of(up), exposure, "inner" in up]
			cliff_strip[cell] = _strip_for(CliffFaces.variant_of(up), base)
	var used := {}
	var liquid := false
	for k in kinds:
		if k >= GENERIC: used[k] = generic_info[k]
		if k == K_WATER or k == K_LAVA: liquid = true
	var depth := _liquid_depth(tiles, origin, gw, gh, keys_are_pixels) if liquid else PackedFloat32Array()
	return {"origin": origin, "size": size, "kinds": kinds, "flowers": flowers, "painted": painted, "generic": used, "ledges": ledges, "cliff_strip": cliff_strip, "depth": depth}

## Cells from each water/lava cell to the nearest cell that isn't the same
## liquid (1 = at the edge), up to DEPTH_REACH, looked up over a wider window
## so depth carries on past the chunk. 0 for everything else.
const DEPTH_REACH := 9
static func _liquid_depth(tiles: Dictionary, origin: Vector2i, gw: int, gh: int, keys_are_pixels: bool) -> PackedFloat32Array:
	# Openness looks 4 cells out and needs depth up to ~8 there: window
	# wide enough that neighbouring chunks agree (no seams).
	var r := DEPTH_REACH + 5
	var ww := gw + r * 2
	var wh := gh + r * 2
	var cls := PackedByteArray()
	cls.resize(ww * wh)
	for j in wh:
		for i in ww:
			var cell := origin + Vector2i(i - MARGIN - r, j - MARGIN - r)
			var k := kind_of(tiles.get(cell * 16 if keys_are_pixels else cell))
			cls[j * ww + i] = 1 if k == K_WATER else (2 if k == K_LAVA else 0)
	var d := PackedFloat32Array()
	d.resize(ww * wh)
	for j in wh:
		for i in ww:
			var c := cls[j * ww + i]
			if c == 0: continue
			var edge := false
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
				var a: int = i + o.x
				var b: int = j + o.y
				if a < 0 or b < 0 or a >= ww or b >= wh: continue
				if cls[b * ww + a] != c: edge = true; break
			d[j * ww + i] = 1.0 if edge else 99.0
	# Two chamfer passes within the same liquid.
	for pass_i in 2:
		var js := range(wh) if pass_i == 0 else range(wh - 1, -1, -1)
		var is_ := range(ww) if pass_i == 0 else range(ww - 1, -1, -1)
		var step := -1 if pass_i == 0 else 1
		for j in js:
			for i in is_:
				var at: int = j * ww + i
				var c := cls[at]
				if c == 0: continue
				for o in [Vector2i(step, 0), Vector2i(0, step), Vector2i(step, step), Vector2i(-step, step)]:
					var a: int = i + o.x
					var b: int = j + o.y
					if a < 0 or b < 0 or a >= ww or b >= wh or cls[b * ww + a] != c: continue
					var nd: float = d[b * ww + a] + (1.0 if o.x == 0 or o.y == 0 else 1.414)
					if nd < d[at]: d[at] = nd
	# Second half: openness, 0 for rivers and ponds, 1 near open water
	# (the deepest point within 4 cells is well out from any shore).
	var out := PackedFloat32Array()
	out.resize(gw * gh * 2)
	for j in gh:
		for i in gw:
			var at := (j + r) * ww + i + r
			out[j * gw + i] = minf(d[at], float(DEPTH_REACH))
			var c := cls[at]
			if c == 0: continue
			var most := 0.0
			for b in range(j + r - 4, j + r + 5):
				for a in range(i + r - 4, i + r + 5):
					if cls[b * ww + a] == c: most = maxf(most, minf(d[b * ww + a], 8.0))
			out[gw * gh + j * gw + i] = clampf((most - 4.0) / 3.5, 0.0, 1.0)
	return out

## Paints gathered data. Safe on a worker thread.
func paint_data(data: Dictionary) -> Image:
	var origin: Vector2i = data.origin
	var size: Vector2i = data.size
	var kinds: PackedInt32Array = data.kinds
	var flowers: Dictionary = data.flowers
	var painted: PackedByteArray = data.painted
	generic = data.get("generic", {})
	var generic_kinds: Array = generic.keys()
	var gw := size.x + MARGIN * 2
	var gh := size.y + MARGIN * 2
	var wet := PackedFloat32Array()
	wet.resize(gw * gh)
	for j in gh:
		for i in gw:
			var n := 0
			var all := 0
			for dj in range(-2, 3):
				for di in range(-2, 3):
					var a := i + di
					var b := j + dj
					if a < 0 or b < 0 or a >= gw or b >= gh: continue
					all += 1
					if kinds[b * gw + a] == K_WATER: n += 1
			wet[j * gw + i] = float(n) / float(all)
	var w := size.x * 16
	var h := size.y * 16
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var mask := PackedByteArray()
	mask.resize(w * h)
	var strength := PackedFloat32Array()
	strength.resize(w * h)
	var water_weight := PackedFloat32Array()
	water_weight.resize(w * h)
	var depth := PackedFloat32Array()
	depth.resize(w * h)
	var ox := origin.x * 16
	var oy := origin.y * 16
	var liq: PackedFloat32Array = data.get("depth", PackedFloat32Array())
	var weights := PackedFloat32Array()
	weights.resize(MAX_KINDS)
	var q0 := 0
	var q1 := 0
	var q2 := 0
	var q3 := 0
	for py in h:
		for px in w:
			var wx := ox + px
			var wy := oy + py
			# Boundaries meander (large warp) and fray (small warp), so
			# nothing follows the cell grid.
			var sx := float(px) + (_noise(wx, wy, 7.0, 21) - 0.5) * 6.0 + (_noise(wx, wy, 44.0, 23) - 0.5) * 14.0 + (_noise(wx, wy, 19.0, 25) - 0.5) * 7.0
			var sy := float(py) + (_noise(wx, wy, 7.0, 22) - 0.5) * 6.0 + (_noise(wx, wy, 44.0, 24) - 0.5) * 14.0 + (_noise(wx, wy, 19.0, 26) - 0.5) * 7.0
			var fx := sx / 16.0 - 0.5 + MARGIN
			var fy := sy / 16.0 - 0.5 + MARGIN
			var i0 := clampi(int(floor(fx)), 0, gw - 2)
			var j0 := clampi(int(floor(fy)), 0, gh - 2)
			var tx := clampf(fx - i0, 0.0, 1.0)
			var ty := clampf(fy - j0, 0.0, 1.0)
			# Only the last pixel's four kinds are non-zero: clear just those.
			weights[q0] = 0.0; weights[q1] = 0.0; weights[q2] = 0.0; weights[q3] = 0.0
			q0 = kinds[j0 * gw + i0]; q1 = kinds[j0 * gw + i0 + 1]
			q2 = kinds[(j0 + 1) * gw + i0]; q3 = kinds[(j0 + 1) * gw + i0 + 1]
			weights[q0] += (1.0 - tx) * (1.0 - ty)
			weights[q1] += tx * (1.0 - ty)
			weights[q2] += (1.0 - tx) * ty
			weights[q3] += tx * ty
			if painted[(py / 16) * size.x + px / 16] == 0:
				image.set_pixel(px, py, Color(0, 0, 0, 0))
				mask[py * w + px] = K_NONE
				continue
			var best := K_GRASS
			var best_w := -1.0
			for k in generic_kinds:
				if weights[k] > best_w:
					best_w = weights[k]
					best = k
			for k in PRIORITY:
				if k == K_NONE: continue
				if weights[k] >= best_w:
					best_w = weights[k]
					best = k
			var at := py * w + px
			mask[at] = best
			strength[at] = best_w
			water_weight[at] = weights[K_WATER]
			var wet_here := lerpf(lerpf(wet[j0 * gw + i0], wet[j0 * gw + i0 + 1], tx),
				lerpf(wet[(j0 + 1) * gw + i0], wet[(j0 + 1) * gw + i0 + 1], tx), ty)
			depth[at] = wet_here
			var dist := 0.0
			if not liq.is_empty():
				dist = lerpf(lerpf(liq[j0 * gw + i0], liq[j0 * gw + i0 + 1], tx), lerpf(liq[(j0 + 1) * gw + i0], liq[(j0 + 1) * gw + i0 + 1], tx), ty)
				if best == K_WATER:
					var o := gw * gh
					var open := lerpf(lerpf(liq[o + j0 * gw + i0], liq[o + j0 * gw + i0 + 1], tx), lerpf(liq[o + (j0 + 1) * gw + i0], liq[o + (j0 + 1) * gw + i0 + 1], tx), ty)
					var mix := clampf((open - 0.25) / 0.6 + (_noise(wx, wy, 18.0, 98) - 0.5) * 0.5, 0.0, 1.0)
					if mix < 0.5:
						image.set_pixel(px, py, _inland_colour(wx, wy, best_w, dist))
						continue
			image.set_pixel(px, py, _base_colour(best, wx, wy, best_w, weights[K_WATER], wet_here, dist))
	_shadows(image, mask, w, h)
	_details(image, mask, strength, w, h, ox, oy)
	_tall(image, mask, w, h, ox, oy)
	_flowers(image, mask, w, h, origin, flowers)
	_cliffs(image, data.get("ledges", {}), origin, w, h, data.get("cliff_strip", {}))
	return image

func _base_colour(kind: int, x: int, y: int, s: float, water_w: float, wet: float, dist := 0.0) -> Color:
	if kind >= GENERIC:
		return _generic_colour(generic[kind], x, y)
	match kind:
		K_GRASS, K_SAVANNA:
			var n := _noise(x, y, 22.0, 6) * 0.65 + _noise(x, y, 7.0, 7) * 0.35
			var level := n * 2.2 + 1.6
			var t := int(level)
			var frac := level - t
			if frac >= 0.58 or (frac > 0.42 and _dith(x, y, 0.5)): t += 1
			return Color((grass if kind == K_GRASS else SAVANNA)[clampi(t, 2, 4)])
		K_TALL, K_TALL_SAVANNA:
			# Dark bed under the clumps, soft light/dark drift.
			var ramp: Array = tall if kind == K_TALL else SAVANNA_TALL
			var n := _noise(x, y, 9.0, 31)
			return Color(ramp[2 if n > 0.62 or (n > 0.55 and _dith(x, y, 0.5)) else 1])
		K_PATH:
			var n := _noise(x, y, 8.0, 4)
			var t := 2 if n < 0.55 else 3
			if s < 0.62: t = 1     # sunk below the grass: a darker rim
			return Color(DIRT[t])
		K_DIRT:
			var n := _noise(x, y, 22.0, 12) * 0.65 + _noise(x, y, 7.0, 13) * 0.35
			var t := 3 if n > 0.5 else 2
			if absf(n - 0.5) < 0.04 and _dith(x, y, 0.5): t = 5 - t
			if n < 0.2 and _dith(x, y, 0.5): t = 1
			return Color(DIRT[t])
		K_FLOOR:
			var n := _noise(x, y, 20.0, 1) * 0.8 + _noise(x, y, 4.0, 2) * 0.2
			var t := 2
			if n > 0.6: t = 3
			elif n < 0.32: t = 1
			if absf(n - 0.6) < 0.02 and _dith(x, y, 0.5): t = 2
			return Color(FLOOR[t])
		K_SAND:
			var n := _noise(x, y, 10.0, 3)
			var t := 3 if n > 0.4 else 2
			if posmod(int(float(y) * 0.9 + 3.0 * sin(float(x) * 0.11)), 7) == 0 and _hsh(x, y) < 700: t -= 1
			# Wet sand towards the water, dithered in.
			var wetness := clampf((water_w - 0.05) / 0.3, 0.0, 1.0)
			if wetness > 0.0 and _dith(x, y, wetness): t = maxi(t - 1, 1)
			return Color(SAND[t])
		K_SHALLOW:
			# The tide over sand (mock-up Dec 9): sand seen through clear
			# turquoise, a light caustic net, darker toward the water.
			var n := _noise(x, y, 10.0, 3)
			var colour := Color(SAND[3 if n > 0.4 else 2]).lerp(Color(DEEP[2]), 0.5)
			if water_w > 0.3 and _dith(x, y, (water_w - 0.3) / 0.3): colour = Color(DEEP[1])
			if _caustic(x, y, 0.8): colour = colour.lerp(Color("f2fffa"), 0.45)
			return colour
		K_LAVA:
			return _lava_colour(x, y, s, dist)
		K_WATER:
			return _sea_colour(x, y, s, dist)
	return Color.MAGENTA

func _tall_here(k: int) -> bool:
	return k == K_TALL or k == K_TALL_SAVANNA or (k >= GENERIC and generic.has(k) and generic[k].style == "tall")

func _generic_colour(info: Dictionary, x: int, y: int) -> Color:
	var ramp: Array = info.ramp
	match info.style:
		"dune":
			var n := _noise(x, y, 14.0, 41) * 0.7 + _noise(x, y, 5.0, 42) * 0.3
			var t := 2
			if n > 0.6 or (n > 0.56 and _dith(x, y, 0.5)): t = 3
			elif n < 0.36 or (n < 0.4 and _dith(x, y, 0.5)): t = 1
			# Wind ripples: a dark line with a lit crest above it.
			var r := posmod(int(float(y) + 4.0 * sin(float(x) * 0.07) + 2.0 * sin(float(x) * 0.23)), 9)
			if r == 0 and _hsh(x, y) < 800: t = maxi(t - 1, 0)
			elif r == 8 and _hsh(x, y) < 600: t = mini(t + 1, 4)
			return Color(ramp[t])
		"pave":
			# Old flagstones, worn and cracked, moss in some joints.
			var tone := _flag_tone(float(x) * 1.1, float(y) * 1.4, 0.45)
			var t := clampi(tone + 1, 1, 4)
			if tone == 0:
				if _noise(x, y, 26.0, 58) > 0.55: return Color(GRASS_SUMMER[1])
				t = 0
			elif _noise(x, y, 9.0, 59) > 0.78: t = maxi(t - 1, 1)
			return Color(ramp[t])
		"rock":
			var n := _noise(x, y, 20.0, 43) * 0.8 + _noise(x, y, 4.0, 44) * 0.2
			var t := 2
			if n > 0.6: t = 3
			elif n < 0.32: t = 1
			if absf(n - 0.6) < 0.02 and _dith(x, y, 0.5): t = 2
			if absf(_noise(x, y, 11.0, 45) - 0.5) < 0.012: t = 0     # cracks
			return Color(ramp[t])
		"soft":
			var n := _noise(x, y, 18.0, 46) * 0.75 + _noise(x, y, 6.0, 47) * 0.25
			var t := 4 if n > 0.42 else 3
			if absf(n - 0.42) < 0.04 and _dith(x, y, 0.5): t = 7 - t
			if n < 0.2 and _dith(x, y, 0.5): t = 2
			if _hsh(x, y) < 6: t = 5      # glints
			return Color(ramp[t])
		"ice":
			var n := _noise(x, y, 24.0, 48)
			var t := 3 if n > 0.4 else 2
			if absf(n - 0.4) < 0.03 and _dith(x, y, 0.5): t = 5 - t
			# Glints: short diagonal streaks.
			if posmod(x + y, 23) == 0 and _noise(x, y, 9.0, 49) > 0.62: t = 5
			elif posmod(x + y, 23) == 1 and _noise(x, y, 9.0, 49) > 0.62: t = 4
			if absf(_noise(x, y, 16.0, 50) - 0.5) < 0.01: t = 1     # cracks
			return Color(ramp[t])
		"mud":
			var n := _noise(x, y, 14.0, 51) * 0.7 + _noise(x, y, 5.0, 52) * 0.3
			var t := 3 if n > 0.55 or (n > 0.5 and _dith(x, y, 0.5)) else 2
			var pool := _noise(x, y, 8.0, 53)
			if pool > 0.8: t = 1
			elif pool > 0.77: t = 4     # wet rim
			return Color(ramp[t])
		"grass":
			var n := _noise(x, y, 22.0, 54) * 0.65 + _noise(x, y, 7.0, 55) * 0.35
			var level := n * 2.2 + 1.6
			var t := int(level)
			var frac := level - t
			if frac >= 0.58 or (frac > 0.42 and _dith(x, y, 0.5)): t += 1
			return Color(ramp[clampi(t, 2, 4)])
		"tall":
			var n := _noise(x, y, 9.0, 56)
			return Color(ramp[2 if n > 0.62 or (n > 0.55 and _dith(x, y, 0.5)) else 1])
	return Color(ramp[2])

func _blend(image: Image, x: int, y: int, colour: Color) -> void:
	if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height(): return
	if colour.a < 1.0:
		colour = image.get_pixel(x, y).lerp(Color(colour, 1.0), colour.a)
	image.set_pixel(x, y, colour)

## Tall grass casts a soft shadow on the ground just below it; the path's
## north edge is shaded where the grass lip hangs over it.
func _shadows(image: Image, mask: PackedByteArray, w: int, h: int) -> void:
	for y in h:
		for x in w:
			var k := mask[y * w + x]
			if _tall_here(k) or k == K_WATER: continue
			for up in range(1, 4):
				if y - up < 0: break
				var above := mask[(y - up) * w + x]
				if _tall_here(above):
					_blend(image, x, y, Color(0, 0.08, 0, 0.3 - 0.06 * up))
					break
			if k == K_PATH and y > 0:
				var above := mask[(y - 1) * w + x]
				if above == K_GRASS or above == K_SAVANNA:
					image.set_pixel(x, y, Color(DIRT[0]))

func _pebble(image: Image, at: Vector2, r: float, ramp: Array) -> void:
	for y in range(int(at.y - r) - 1, int(at.y + r) + 2):
		for x in range(int(at.x - r) - 1, int(at.x + r) + 2):
			var q := Vector2((x + 0.5 - at.x) / r, (y + 0.5 - at.y) / (r * 0.8))
			if q.length() > 1.0: continue
			var t := 3 if q.x + q.y < -0.4 else 2
			if q.length() > 0.75 and q.y > 0: t = 1
			_blend(image, x, y, Color(ramp[t]))
	for x in range(int(at.x - r), int(at.x + r) + 1):
		_blend(image, x, int(at.y + r * 0.8) + 1, Color(0, 0, 0, 0.18))

## Tufts on meadow and savanna, pebbles on paths, dirt and rock, a few
## shells on the sand. On a jittered grid in world space, so no tiling.
func _details(image: Image, mask: PackedByteArray, strength: PackedFloat32Array, w: int, h: int, ox: int, oy: int) -> void:
	var gy0 := int(floor(oy / 6.0)) * 6
	var gx0 := int(floor(ox / 7.0)) * 7
	for gy in range(gy0, oy + h, 6):
		for gx in range(gx0, ox + w, 7):
			var x := gx + _hsh(gx, gy) % 6 - ox
			var y := gy + _hsh(gy, gx) % 5 - oy
			if x < 1 or y < 2 or x >= w - 1 or y >= h - 2: continue
			var k := mask[y * w + x]
			var roll := _hsh(gx, gy + 3)
			if k >= GENERIC and generic.has(k):
				var ramp: Array = generic[k].ramp
				match generic[k].style:
					"rock":
						if roll < 260: _pebble(image, Vector2(x, y), 1.2 + _hsh(y, x) / 700.0, ramp)
					"grass":
						if roll < 520:
							_blend(image, x, y + 2, Color(ramp[1]))
							_blend(image, x - 1, y + 1, Color(ramp[1]))
							_blend(image, x + 1, y + 1, Color(ramp[1]))
							_blend(image, x - 1, y, Color(ramp[4]))
							_blend(image, x + 1, y - 1, Color(ramp[5]))
							_blend(image, x, y + 1, Color(ramp[3]))
					"dune":
						if roll < 40: _blend(image, x, y, Color(ramp[1]))
				continue
			match k:
				K_GRASS:
					if roll > 520: continue
					_blend(image, x, y + 2, Color(grass[1]))
					_blend(image, x - 1, y + 1, Color(grass[1]))
					_blend(image, x + 1, y + 1, Color(grass[1]))
					_blend(image, x - 1, y, Color(grass[4]))
					_blend(image, x + 1, y - 1, Color(grass[5]))
					_blend(image, x, y + 1, Color(grass[3]))
				K_SAVANNA:
					if roll > 560: continue
					_blend(image, x, y + 2, Color(SAVANNA[1]))
					_blend(image, x, y + 1, Color(SAVANNA[2]))
					_blend(image, x - 1, y + 1, Color(SAVANNA[1]))
					_blend(image, x + 1, y, Color(SAVANNA[3]))
					_blend(image, x - 1, y - 1, Color(SAVANNA[5]))
					_blend(image, x + 1, y - 2, Color(SAVANNA[5]))
				K_PATH:
					if roll < 160 and strength[y * w + x] > 0.75:
						_pebble(image, Vector2(x, y), 1.0 + _hsh(y, x) / 900.0, DIRT)
				K_DIRT:
					if roll < 300:
						_pebble(image, Vector2(x, y), 1.0 + _hsh(y, x) / 900.0, DIRT)
					elif roll < 380:
						_blend(image, x, y + 1, Color(grass[2]))
						_blend(image, x - 1, y, Color(grass[3]))
						_blend(image, x + 1, y - 1, Color(grass[4]))
				K_FLOOR:
					if roll < 450:
						_pebble(image, Vector2(x, y), 1.6 + _hsh(y, x) / 600.0, FLOOR)
				K_SAND:
					if roll < 90:
						_blend(image, x, y, Color(SAND[1]))
					elif roll < 110:
						_blend(image, x, y, Color("f4e8e0"))
						_blend(image, x + 1, y, Color("e0c8c0"))

## Tall grass: tufts of three blades on a staggered 4 px grid, drawn top row
## first so the lower ones overlap; the front row hangs over the edge.
func _tall(image: Image, mask: PackedByteArray, w: int, h: int, ox: int, oy: int) -> void:
	# Leafy clumps on a jittered 6x5 grid, back rows first so front ones overlap.
	var y0 := int(floor(oy / 5.0)) * 5
	var x0 := int(floor(ox / 6.0)) * 6
	for gy in range(y0 - 5, oy + h + 10, 5):
		for gx in range(x0 - 6, ox + w + 6, 6):
			var tx := gx + _hsh(gx, gy) % 5 - 2 + (3 if posmod(gy / 5, 2) else 0)
			var ty := gy + _hsh(gy + 7, gx) % 3
			var lx := tx - ox
			var ly := ty - oy
			if lx < 0 or lx >= w or ly - 1 < 0 or ly - 1 >= h: continue
			var k := mask[(ly - 1) * w + lx]
			if not _tall_here(k): continue
			var ramp: Array = tall if k == K_TALL else (SAVANNA_TALL if k == K_TALL_SAVANNA else generic[k].ramp)
			var bh := 7 + _hsh(tx, ty) % 3
			var lit := _hsh(ty, tx) % 3 == 0
			_blend(image, lx - 1, ly + 1, Color(0, 0.06, 0, 0.35))
			_blend(image, lx, ly + 1, Color(0, 0.06, 0, 0.35))
			_blend(image, lx + 1, ly + 1, Color(0, 0.06, 0, 0.35))
			# Five leaves: outer ones short and bent out, centre tallest.
			for leaf in [-2, 2, -1, 1, 0]:
				var lh: int = bh - absi(leaf) * 2
				for j in lh:
					var f := float(j) / float(maxi(lh - 1, 1))
					var lean := int(round(float(leaf) * (0.5 + f * f * 1.2)))
					var t := 1 if f < 0.25 else (2 if f < 0.6 else 3)
					if f >= 0.85: t = 4
					if leaf > 0: t = maxi(t - 1, 1)
					if lit and leaf == 0 and j == lh - 1: t = 5
					_blend(image, lx + lean, ly - j, Color(ramp[t]))

## A small cluster of flowers on each flower cell, colours by its kind.
const FLOWER_COLOURS := [["f4f0e8", "f0c840"], ["f8a8c8", "fff0a0"], ["f0d040", "c86020"], ["c8a0f0", "fff0a0"], ["f06048", "f8d050"]]
func _flowers(image: Image, mask: PackedByteArray, w: int, h: int, origin: Vector2i, flowers: Dictionary) -> void:
	for cell in flowers:
		var colours: Array = FLOWER_COLOURS[posmod(str(flowers[cell]).hash(), FLOWER_COLOURS.size())]
		var centre := Vector2((cell.x - origin.x) * 16 + 8, (cell.y - origin.y) * 16 + 8)
		for i in 4:
			var p := centre + Vector2(_hsh(i, cell.x * 31 + cell.y) % 11 - 5, _hsh(cell.y * 17 + cell.x, i) % 9 - 4)
			var x := int(p.x)
			var y := int(p.y)
			if x < 1 or y < 2 or x >= w - 1 or y >= h - 2: continue
			if mask[y * w + x] != K_GRASS and mask[y * w + x] != K_SAVANNA: continue
			_blend(image, x, y + 1, Color(grass[1]))
			_blend(image, x + 1, y + 2, Color(grass[2]))
			for o in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				_blend(image, x + o.x, y + o.y - 1, Color(colours[0]))
			_blend(image, x, y - 1, Color(colours[1]))
			_blend(image, x + 1, y - 2, Color(1, 1, 1, 0.5))

## Cliffs in the approved concept style: flagstone faces lit at the top and
## dark at the foot, hanging DROP px down from the plateau edge (into the
## tile below), side walls slanting out, a lit grass lip, stones on back rims.
const DROP := 32
const SKEW := 8
const CLIFF_LIP := 2
const CLIFF_ROCK := {"ledges3": ["3a2a22", "5a4232", "7a5c44", "9a7a5a", "bca07c"]}
const RIM_STONE := ["4a4a52", "6e6e78", "9696a0", "c4c4cc"]

## Layered basalt for volcanic walls: wavy horizontal beds, darker
## down the wall, a seam under each bed and now and then a crack.
static func _strata_tone(wx: int, r: int, f: float) -> int:
	var v := float(r) + 2.4 * sin(float(wx) * 0.07) + 1.2 * sin(float(wx) * 0.23 + 1.3)
	var bed := floori(v / 7.0)
	var in_bed := v - bed * 7.0
	var tone := 3 if f < 0.25 else (2 if f < 0.7 else 1)
	if _hsh(bed, 41) < 300: tone -= 1
	# Seams fade in and out along a bed instead of running straight across.
	var seam_on := sin(float(wx) * 0.13 + float(bed) * 2.1) > -0.2
	if in_bed < 1.0 and seam_on: return maxi(tone - 1, 0)
	if in_bed < 2.0 and seam_on and f < 0.8: tone += 1
	var cx := floori(wx / 13.0) * 13 + _hsh(floori(wx / 13.0), bed) % 9
	if absi(wx - cx) == 0 and _hsh(cx, bed + 3) < 180 and in_bed > 2.0: return maxi(tone - 2, 0)
	if _hsh(wx, r) > 930: tone -= 1
	if f < 0.07: tone = 4
	return clampi(tone, 0, 4)

static func _flag_tone(u: float, v: float, f: float) -> int:
	var best := 999.0
	var second := 999.0
	var centre := Vector2.ZERO
	var p := Vector2(u, v)
	var gx := int(floor(u / 12.0))
	var gy := int(floor(v / 9.0))
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			var cx := gx + ox
			var cy := gy + oy
			var q := Vector2((cx + 0.2 + 0.6 * _hsh(cx, cy) / 1000.0) * 12.0, (cy + 0.2 + 0.6 * _hsh(cy, cx + 7) / 1000.0) * 9.0)
			var d := p.distance_to(q)
			if d < best: second = best; best = d; centre = q
			elif d < second: second = d
	var tone := 3 if f < 0.3 else (2 if f < 0.75 else 1)
	if second - best < 1.3: return 0
	var rel := p - centre
	if rel.x + rel.y < -4.0: tone += 1
	elif rel.x + rel.y > 4.5: tone -= 1
	if f < 0.07: tone = 4
	if f > 0.93: tone = 0
	return clampi(tone, 0, 4)

func _put(image: Image, x: int, y: int, colour: Color) -> void:
	if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height():
		image.set_pixel(x, y, colour)

func _cliffs(image: Image, ledges: Dictionary, origin: Vector2i, w: int, h: int, cliff_strip := {}) -> void:
	_hop_banks(image, ledges, origin, w, h)
	_back_rims(image, ledges, origin, w, h)
	_side_faces(image, ledges, origin, w, h, cliff_strip)
	_south_faces(image, ledges, origin, w, h, cliff_strip)
	var cells: Array = ledges.keys()
	cells.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	for cell in cells:
		var info: Array = ledges[cell]
		if info[0] == "hop":
			continue   # _hop_banks
		continue   # cliffs: _south_faces / _side_faces / _back_rims
		var ramp: Array = CLIFF_ROCK.get(info[0], CliffFaces.RAMPS.get(info[0], CLIFF_ROCK["ledges3"]))
		var exposure: String = info[1]
		var inner: bool = info[2]
		var x0: int = (cell.x - origin.x) * 16
		var y0: int = (cell.y - origin.y) * 16
		var wx0: int = cell.x * 16
		var wy0: int = cell.y * 16
		var south := "s" in exposure
		var east := "e" in exposure
		var west := "w" in exposure
		var north := "n" in exposure
		var below = ledges.get(cell + Vector2i(0, 1))
		var drop := DROP if below == null or not ("s" in str(below[1])) else 16 - CLIFF_LIP
		if south and false:
			# (Old per-cell faces; see _south_faces.)
			for d in drop:
				var f := float(d) / float(drop - 1)
				var spread := 0 if inner else int(float(SKEW) * float(d) / float(DROP))
				var xa := x0 - (spread if west else 0)
				var xb := x0 + 16 + (spread if east else 0)
				for x in range(xa, xb):
					var tone := _flag_tone(float(wx0 + x - x0), float(d), f)
					if not inner and east and x >= x0 + 13: tone = clampi(tone - 1, 0, 4)
					_put(image, x, y0 + CLIFF_LIP + d, Color(ramp[tone]))
			for k in 3:
				for x in range(x0 - (SKEW if west and not inner else 0), x0 + 16 + (SKEW if east and not inner else 0)):
					var at := Vector2i(x, y0 + CLIFF_LIP + drop + k)
					if at.x >= 0 and at.y >= 0 and at.x < w and at.y < h:
						_blend(image, at.x, at.y, Color(0, 0, 0, 0.22 - 0.07 * k))
			# The plateau's lip: a lit row, grass hanging over here and there.
			for x in range(x0, x0 + 16):
				if y0 + CLIFF_LIP - 1 >= 0 and y0 + CLIFF_LIP - 1 < h and x >= 0 and x < w:
					_put(image, x, y0 + CLIFF_LIP - 1, image.get_pixel(x, y0 + CLIFF_LIP - 1).lightened(0.25))
				if _hsh(wx0 + x, wy0) < 300:
					_put(image, x, y0 + CLIFF_LIP, Color(grass[2]))
		if exposure == "e" or exposure == "w":
			# Side wall: column k shows the wall from k/SKEW of the way down.
			var side := 1 if east else -1
			for y in range(y0, y0 + 16):
				for k in SKEW:
					var t := float(k) / float(SKEW - 1)
					var top := float(wy0 + y - y0) - float(DROP) * t * 0.5
					var tone := _flag_tone(top * 1.3 + float(side * 50), float(k) * 1.6, 0.15 + t * 0.7)
					tone = clampi(tone + (-1 if east else 0), 0, 4)
					if k == 0: tone = 3 if east else 4
					var x := x0 + CLIFF_LIP + k if east else x0 + 15 - CLIFF_LIP - k
					_put(image, x, y, Color(ramp[tone]))
				var shade_x := x0 + CLIFF_LIP + SKEW if east else x0 + 15 - CLIFF_LIP - SKEW
				if shade_x >= 0 and shade_x < w and y >= 0 and y < h:
					_blend(image, shade_x, y, Color(0, 0, 0, 0.2))
				var lip_x := x0 + CLIFF_LIP - 1 if east else x0 + 16 - CLIFF_LIP
				if lip_x >= 0 and lip_x < w and y >= 0 and y < h and y < y0 + 16:
					_put(image, lip_x, y, image.get_pixel(lip_x, y).lightened(0.22))
		if north and not inner:
			# Back rim: the plateau ends in a lit lip with stones along it.
			for x in range(x0, x0 + 16):
				if x < 0 or x >= w: continue
				if y0 >= 0 and y0 < h: _put(image, x, y0, image.get_pixel(x, y0).lightened(0.3))
				if y0 + 1 >= 0 and y0 + 1 < h: _put(image, x, y0 + 1, image.get_pixel(x, y0 + 1).lightened(0.12))
				if y0 + 2 >= 0 and y0 + 2 < h: _blend(image, x, y0 + 2, Color(0, 0, 0, 0.18))
			if _hsh(wx0, wy0 + 5) < 450:
				var sx := float(x0 + 3 + _hsh(wx0, wy0) % 10)
				var rx := 2.2 + float(_hsh(wy0, wx0)) / 500.0
				var ry := rx * 0.7
				for y in range(y0 - 2, y0 + 3):
					for x in range(int(sx - rx) - 1, int(sx + rx) + 2):
						var q := Vector2((x + 0.5 - sx) / rx, (y + 0.5 - float(y0) - 0.5) / ry)
						if q.length() > 1.0: continue
						var tone := 3 if q.x + q.y < -0.5 else 2
						if q.length() > 0.8: tone = 1
						_put(image, x, y, Color(RIM_STONE[tone]))

## South-facing cliffs as one painted cliff (mock-up Dec 9): the plateau
## edge of every south-facing ledge cell is joined up and its cell steps
## rounded off (box blur of a strip above each edge), then a rock face
## hangs DROP px below the rounded edge. Edges at waterfalls stay exactly
## on the cell line so the fall starts where the river ends, with no lip.
const BLUR := 16
const EXT := 64
## Painted wall strips (Gemini, Dec 10): 128 x 40 each, 8 rows of lip
## then 32 of face, tiling left to right. Rows: forest earth, desert
## sandstone, swamp mud, ice, sea cliff, badlands.
const STRIPS: Image = preload("res://assets/cliffs/cliff_strips.res")
const STRIP_W := 128
const STRIP_LIP := 8

## Which strip a cliff uses, from its variant and the plateau's ground;
## -1 keeps the drawn rock (mountain stone, snow, volcano).
static func _strip_for(variant: String, base: String) -> int:
	match variant:
		"ledges3pale": return 4
		"ledges3olive": return 0
		"ledges3red": return 1 if ("desert" in base or "sand" in base) else 5
		"ledges3snow": return 3 if ("ice" in base or "glacier" in base) else 7
		"ledges3volcano": return 6
	if "volcano" in base or "soot" in base or "ash" in base: return 6
	if "swamp" in base or "mud" in base or "mangrove" in base: return 2
	if "badlands" in base: return 5
	if "desert" in base or "sand" in base: return 1
	if "mountain" in base or "rock" in base or "snow" in base: return 7
	return 0

## Average colour of each strip's lip, for tinting it to the ground.
static var _lip_avg: Array = []
static func _static_init() -> void:
	for i in STRIPS.get_height() / 40:
		var c := Color(0, 0, 0)
		for y in STRIP_LIP:
			for x in STRIP_W: c += STRIPS.get_pixel(x, i * 40 + y)
		c = c / float(STRIP_LIP * STRIP_W)
		c.a = 1.0
		_lip_avg.append(c)

## A lip pixel recoloured so its average matches the ground above it:
## keeps the strip's grass blades and stones, takes the ground's colour.
static func _lip_on(ground: Color, lip: Color, si: int) -> Color:
	var avg: Color = _lip_avg[si]
	var c := Color(ground.r * lip.r / maxf(avg.r, 0.05), ground.g * lip.g / maxf(avg.g, 0.05), ground.b * lip.b / maxf(avg.b, 0.05), lip.a)
	return Color(clampf(c.r, 0, 1), clampf(c.g, 0, 1), clampf(c.b, 0, 1), lip.a)

func _south_faces(image: Image, ledges: Dictionary, origin: Vector2i, w: int, h: int, cliff_strip := {}) -> void:
	var ew := w + EXT * 2
	var eh := h + EXT * 2
	var strip := PackedByteArray()
	strip.resize(ew * eh)
	var fall_cols := PackedByteArray()
	fall_cols.resize(ew)
	var any := false
	for cell in ledges:
		var info: Array = ledges[cell]
		if info[0] == "hop" or not ("s" in str(info[1])): continue
		any = true
		var x0: int = (cell.x - origin.x) * 16 + EXT
		var y0: int = (cell.y - origin.y) * 16 + EXT + CLIFF_LIP
		for y in range(maxi(y0 - 40, 0), mini(y0, eh)):
			for x in range(maxi(x0, 0), mini(x0 + 16, ew)):
				strip[y * ew + x] = 1
		if info.size() > 3:
			for x in range(maxi(x0 - 2, 0), mini(x0 + 18, ew)): fall_cols[x] = 1
	if not any: return
	var ox := origin.x * 16 - EXT
	var oy := origin.y * 16 - EXT
	var top := _blur_mask(strip, ew, eh, fall_cols, ox, oy)
	for py in h:
		for px in w:
			var x := px + EXT
			var y := py + EXT
			if top[y * ew + x] == 1: continue
			var r := 1
			while r <= DROP + 3 and top[(y - r) * ew + x] == 0: r += 1
			if r > DROP + 3: continue
			if r > DROP:
				_blend(image, px, py, Color(0, 0, 0, 0.22 - 0.07 * (r - DROP - 1)))
				continue
			var wx := ox + x
			var wy := oy + y
			var cell := Vector2i(floori(float(wx) / 16.0), floori(float(wy - r) / 16.0))
			var info = ledges.get(cell, ledges.get(cell + Vector2i(0, 1), null))
			var variant: String = info[0] if info != null and info[0] != "hop" else "ledges3"
			var ramp: Array = CLIFF_ROCK.get(variant, CliffFaces.RAMPS.get(variant, CLIFF_ROCK["ledges3"]))
			var f := float(r - 1) / float(DROP - 1)
			# Dec 10: layered rock on every cliff (no block pattern); grass
			# hangs over green cliffs, snow over snowy ones.
			var colour := Color(ramp[_strata_tone(wx, r, f)])
			var at_fall := fall_cols[x] == 1
			var si: int = cliff_strip.get(cell, cliff_strip.get(cell + Vector2i(0, 1), -1))
			if si >= 0:
				var sx := posmod(wx, STRIP_W)
				colour = STRIPS.get_pixel(sx, si * 40 + STRIP_LIP + mini(r - 1, 31))
				if r == 1 and not at_fall:
					# The strip's lip hangs over the plateau edge, fading in.
					var ground := image.get_pixel(px, maxi(py - STRIP_LIP - 3, 0))
					for k in range(1, STRIP_LIP + 1):
						if py - k < 0: break
						var lip := _lip_on(ground, STRIPS.get_pixel(sx, si * 40 + STRIP_LIP - k), si)
						lip.a = clampf(1.15 - float(k) / float(STRIP_LIP), 0.0, 1.0)
						_blend(image, px, py - k, lip)
				_put(image, px, py, colour)
				continue
			if not at_fall and "snow" in variant:
				if r < 2 + _hsh(wx, 11) % 3: colour = Color("eef2f6" if r == 1 else "dce4ec")
			elif not at_fall and variant == "ledges3":
				# Grass hanging over the lip; now and then a vine.
				if r < 2 + _hsh(wx, 11) % 4 and _hsh(wx, 3) < 300: colour = Color(grass[1])
				var vx := floori(wx / 23.0)
				if _hsh(vx, 12) < 350 and wx == vx * 23 + 6 + _hsh(vx, 13) % 10 and r < 6 + _hsh(vx, 14) % 18:
					colour = Color(grass[0] if (r + wx) % 3 else grass[2])
			_put(image, px, py, colour)
			# The plateau's lip: a lit row (not where water goes over).
			if r == 1 and not at_fall and py > 0 and top[(y - 1) * ew + x] == 1:
				_put(image, px, py - 1, image.get_pixel(px, py - 1).lightened(0.2))

## Box blur (summed table) of a strip mask, threshold 0.5 with a wobble;
## columns flagged in keep stay as they are.
func _blur_mask(strip: PackedByteArray, ew: int, eh: int, keep: PackedByteArray, ox: int, oy: int, radius := BLUR) -> PackedByteArray:
	var sum := PackedInt32Array()
	sum.resize((ew + 1) * (eh + 1))
	for y in eh:
		var row := 0
		for x in ew:
			row += strip[y * ew + x]
			sum[(y + 1) * (ew + 1) + x + 1] = sum[y * (ew + 1) + x + 1] + row
	var top := PackedByteArray()
	top.resize(ew * eh)
	for y in eh:
		for x in ew:
			if not keep.is_empty() and keep[x] == 1:
				top[y * ew + x] = strip[y * ew + x]
				continue
			var x1 := maxi(x - radius, 0)
			var x2 := mini(x + radius + 1, ew)
			var y1 := maxi(y - radius, 0)
			var y2 := mini(y + radius + 1, eh)
			var n := sum[y2 * (ew + 1) + x2] - sum[y1 * (ew + 1) + x2] - sum[y2 * (ew + 1) + x1] + sum[y1 * (ew + 1) + x1]
			if n == 0: continue
			var v := float(n) / float((x2 - x1) * (y2 - y1)) + (_noise(ox + x, oy + y, 9.0, 57) - 0.5) * 0.2
			top[y * ew + x] = 1 if v > 0.5 else 0
	return top

## Strip mask of plateau just inside every ledge edge exposed on `side`.
func _edge_strip(ledges: Dictionary, origin: Vector2i, ew: int, eh: int, side: String) -> PackedByteArray:
	var strip := PackedByteArray()
	var any := false
	for cell in ledges:
		var info: Array = ledges[cell]
		if info[0] == "hop" or info.size() > 3 or not (side in str(info[1])): continue
		if side == "n" and info[2]: continue
		if strip.is_empty(): strip.resize(ew * eh)
		any = true
		var x0: int = (cell.x - origin.x) * 16 + EXT
		var y0: int = (cell.y - origin.y) * 16 + EXT
		var r := Rect2i()
		match side:
			"e": r = Rect2i(x0 + CLIFF_LIP - 40, y0, 40, 16)
			"w": r = Rect2i(x0 + 16 - CLIFF_LIP, y0, 40, 16)
			"n": r = Rect2i(x0, y0, 16, 40)
		for y in range(maxi(r.position.y, 0), mini(r.end.y, eh)):
			for x in range(maxi(r.position.x, 0), mini(r.end.x, ew)):
				strip[y * ew + x] = 1
	return strip if any else PackedByteArray()

func _ramp_at(ledges: Dictionary, wx: int, wy: int) -> Array:
	var info = ledges.get(Vector2i(floori(wx / 16.0), floori(wy / 16.0)), null)
	var variant: String = info[0] if info != null and info[0] != "hop" else "ledges3"
	return CLIFF_ROCK.get(variant, CliffFaces.RAMPS.get(variant, CLIFF_ROCK["ledges3"]))

## Side walls (3/4 view: seen a little from the south): a slanted band
## SKEW px wide on the low side of a smoothed edge, the east-facing side
## in shade, the west-facing side lit, a lit lip along the plateau.
func _side_faces(image: Image, ledges: Dictionary, origin: Vector2i, w: int, h: int, cliff_strip := {}) -> void:
	var ew := w + EXT * 2
	var eh := h + EXT * 2
	var ox := origin.x * 16 - EXT
	var oy := origin.y * 16 - EXT
	for side in ["e", "w"]:
		var strip := _edge_strip(ledges, origin, ew, eh, side)
		if strip.is_empty(): continue
		var top := _blur_mask(strip, ew, eh, PackedByteArray(), ox, oy)
		var dir := -1 if side == "e" else 1   # where the plateau is
		for py in h:
			for px in w:
				var x := px + EXT
				var y := py + EXT
				if top[y * ew + x] == 1: continue
				var d := 1
				while d <= SKEW + 1 and top[y * ew + x + dir * d] == 0: d += 1
				if d > SKEW + 1: continue
				var sk := SKEW
				var vinfo = ledges.get(Vector2i(floori(float(ox + x + dir * d) / 16.0), floori(float(oy + y) / 16.0)), null)
				if vinfo != null and "volcano" in str(vinfo[0]): sk = 4
				if d > sk + 1: continue
				if d == sk + 1:
					_blend(image, px, py, Color(0, 0, 0, 0.2))
					continue
				var wx := ox + x
				var wy := oy + y
				var t := float(d - 1) / float(sk - 1)
				var si: int = cliff_strip.get(Vector2i(floori(float(wx + dir * d) / 16.0), floori(float(wy) / 16.0)), -1)
				if si >= 0:
					# Strip art turned to the side: its layers still run level
					# (rows follow y, mirrored every 32 px so there's no seam).
					var row := posmod(wy, 64)
					if row >= 32: row = 63 - row
					var sc := STRIPS.get_pixel(posmod(wy * 3 + d * 5, STRIP_W), si * 40 + STRIP_LIP + row)
					sc = sc.darkened(0.28 + 0.1 * t) if side == "e" else sc.lightened(0.04).darkened(0.1 * t)
					if d == 1: sc = sc.lightened(0.18)
					_put(image, px, py, sc)
					continue
				var ramp := _ramp_at(ledges, wx + dir * d, wy)
				var tv := float(wy) - float(DROP) * t * 0.5
				var tone := _flag_tone(tv * 1.3 + float(-dir * 50), float(d - 1) * 1.6, 0.15 + t * 0.7)
				tone = clampi(tone + (-1 if side == "e" else 0), 0, 4)
				if d == 1: tone = 3 if side == "e" else 4
				_put(image, px, py, Color(ramp[tone]))
				if d == 1:
					var lx := px + dir
					if lx >= 0 and lx < w: _put(image, lx, py, image.get_pixel(lx, py).lightened(0.22))

## Back rims (edges facing away): only the plateau's lip shows, lit, with
## stones along it, following the smoothed edge.
func _back_rims(image: Image, ledges: Dictionary, origin: Vector2i, w: int, h: int) -> void:
	var ew := w + EXT * 2
	var eh := h + EXT * 2
	var strip := _edge_strip(ledges, origin, ew, eh, "n")
	if strip.is_empty(): return
	var ox := origin.x * 16 - EXT
	var oy := origin.y * 16 - EXT
	var top := _blur_mask(strip, ew, eh, PackedByteArray(), ox, oy)
	for py in h:
		for px in w:
			var x := px + EXT
			var y := py + EXT
			if top[y * ew + x] == 0: continue
			var r := 0
			while r < 3 and top[(y - r - 1) * ew + x] == 1: r += 1
			if r == 0: _put(image, px, py, image.get_pixel(px, py).lightened(0.3))
			elif r == 1: _put(image, px, py, image.get_pixel(px, py).lightened(0.12))
			elif r == 2: _blend(image, px, py, Color(0, 0, 0, 0.12))
	# Stones sitting on the rim now and then.
	for px in w:
		var wx := ox + px + EXT
		if posmod(wx, 16) != 3 + _hsh(floori(wx / 16.0), 5) % 10: continue
		if _hsh(floori(wx / 16.0), 9) >= 450: continue
		for py in range(1, h):
			var x := px + EXT
			var y := py + EXT
			if top[y * ew + x] == 1 and top[(y - 1) * ew + x] == 0:
				var sx := float(px)
				var sy := float(py)
				var rx := 2.2 + float(_hsh(wx, py)) / 500.0
				var ry := rx * 0.7
				for yy in range(int(sy - ry) - 1, int(sy + ry) + 2):
					for xx in range(int(sx - rx) - 1, int(sx + rx) + 2):
						var q := Vector2((xx + 0.5 - sx) / rx, (yy + 0.5 - sy) / ry)
						if q.length() > 1.0: continue
						var tone := 3 if q.x + q.y < -0.5 else 2
						if q.length() > 0.8: tone = 1
						_put(image, xx, yy, Color(RIM_STONE[tone]))

## Grass ledges (hop down): a low rock bank HOP_H px tall on the hop-down
## side, its line smoothed like the cliffs so rows of ledge cells make one
## winding bank with tapered ends.
const HOP_H := 8
func _hop_banks(image: Image, ledges: Dictionary, origin: Vector2i, w: int, h: int) -> void:
	var ew := w + EXT * 2
	var eh := h + EXT * 2
	var ox := origin.x * 16 - EXT
	var oy := origin.y * 16 - EXT
	for side in ["s", "e", "w"]:
		var strip := PackedByteArray()
		for cell in ledges:
			var info: Array = ledges[cell]
			if info[0] != "hop" or not (side in str(info[1])): continue
			if strip.is_empty(): strip.resize(ew * eh)
			var x0: int = (cell.x - origin.x) * 16 + EXT
			var y0: int = (cell.y - origin.y) * 16 + EXT
			var r := Rect2i(x0, y0 - 5, 16, 12)
			if side == "e": r = Rect2i(x0 - 5, y0, 12, 16)
			elif side == "w": r = Rect2i(x0 + 9, y0, 12, 16)
			# Dec 10: the bank wanders a few px off the cell line, so long
			# hop ledges are not ruler-straight.
			for y in range(maxi(r.position.y - 4, 0), mini(r.end.y + 4, eh)):
				for x in range(maxi(r.position.x - 4, 0), mini(r.end.x + 4, ew)):
					var wv := (_noise(ox + x if side == "s" else oy + y, 0, 21.0, 33) - 0.5) * 9.0
					var q := Vector2i(x, y - int(wv)) if side == "s" else Vector2i(x - int(wv), y)
					if r.has_point(q): strip[y * ew + x] = 1
		if strip.is_empty(): continue
		var top := _blur_mask(strip, ew, eh, PackedByteArray(), ox, oy, 9)
		var step := Vector2i(0, -1) if side == "s" else (Vector2i(-1, 0) if side == "e" else Vector2i(1, 0))
		for py in h:
			for px in w:
				var x := px + EXT
				var y := py + EXT
				if top[y * ew + x] == 1: continue
				var d := 1
				while d <= HOP_H + 2 and top[(y + step.y * d) * ew + x + step.x * d] == 0: d += 1
				if d > HOP_H + 2: continue
				if d > HOP_H:
					_blend(image, px, py, Color(0, 0, 0, 0.2 - 0.08 * (d - HOP_H - 1)))
					continue
				var wx := ox + x
				var wy := oy + y
				var wa := float(wx if side == "s" else wy)
				if d <= 2 and _hsh(int(wa), d + 7) < (500 if d == 1 else 220):
					_put(image, px, py, Color(grass[1 if d == 2 else 2]))
					continue
				# Dec 10: a low earth bank from the forest strip (roots and
				# soil), squashed to HOP_H, instead of a lit rock band that
				# read as a fallen log.
				var row := STRIP_LIP + int(float(d - 1) / float(HOP_H - 1) * 31.0)
				var bank := STRIPS.get_pixel(posmod(int(wa) * 2, STRIP_W), row)
				if side == "e": bank = bank.darkened(0.22)
				elif side == "w": bank = bank.darkened(0.06)
				_put(image, px, py, bank)
				if d == 1 and side == "s":
					# Grass hangs over the bank's lip (tinted to the ground).
					var ground := image.get_pixel(px, maxi(py - 6, 0))
					for k in range(1, 5):
						if py - k < 0: break
						var lip := _lip_on(ground, STRIPS.get_pixel(posmod(int(wa) * 2, STRIP_W), STRIP_LIP - k), 0)
						lip.a = clampf(1.2 - float(k) / 4.0, 0.0, 1.0)
						_blend(image, px, py - k, lip)

## A grass ledge: a low rock bank (8 px) on the hop-down side (old, unused).
func _hop(image: Image, cell: Vector2i, sides: String, origin: Vector2i, w: int, h: int) -> void:
	var x0: int = (cell.x - origin.x) * 16
	var y0: int = (cell.y - origin.y) * 16
	for side in sides:
		for a in 16:
			for d in 9:
				var x: int
				var y: int
				match side:
					"s": x = x0 + a; y = y0 + 7 + d
					"e": x = x0 + 7 + d; y = y0 + a
					_: x = x0 + 8 - d; y = y0 + a
				if x < 0 or y < 0 or x >= w or y >= h: continue
				if d == 0:
					image.set_pixel(x, y, image.get_pixel(x, y).lightened(0.25))
					continue
				var f := float(d - 1) / 7.0
				var wa := float((cell.x if side == "s" else cell.y) * 16 + a)
				# Grass tufts hang over the bank's top.
				if d <= 2 and _hsh(int(wa), d + cell.y * 7) < (500 if d == 1 else 220):
					image.set_pixel(x, y, Color(grass[1 if d == 2 else 2]))
					continue
				var tone := _flag_tone(wa * 1.4, float(d) * 2.2, f)
				if side == "e": tone = clampi(tone - 1, 0, 4)
				image.set_pixel(x, y, Color(CLIFF_ROCK["ledges3"][clampi(tone, 0, 4)]))
		if side == "s":
			for k in 2:
				for a in 16:
					var y := y0 + 16 + k
					if x0 + a >= 0 and x0 + a < w and y >= 0 and y < h:
						_blend(image, x0 + a, y, Color(0, 0, 0, 0.2 - 0.08 * k))

## Big trees have old grass and a tinted shadow baked into their lower
## 32 px. Clear the grass (border colours, flood filled) and turn the
## shadow into plain dark alpha so the painted ground shows through.
static var _object_cuts := {}

static func cut_object(spec: Dictionary) -> Dictionary:
	var region: Rect2 = spec.get("region", Rect2())
	if region.size.y <= 32.0:
		return cut_baked(spec)   # old 2x2 trees: no crown rows to learn from
	return _cut_strip(spec, _object_cuts, func(im: Image) -> void: _cut_object_frame(im))

## Every frame of an animation strip (same row, frame-wide steps) is cut
## in place, so the sway shader still finds its frames. Region unchanged.
static func _cut_strip(spec: Dictionary, cache: Dictionary, cut: Callable, tag := "") -> Dictionary:
	var texture := spec.get("texture") as Texture2D
	if texture == null: return spec
	if texture.has_method("use") and texture.get("current") is Texture2D:
		texture = texture.get("current")   # season wrapper
	var region: Rect2 = spec.get("region", Rect2(Vector2.ZERO, texture.get_size()))
	var key := str(texture.get_instance_id()) + str(region) + tag
	if not cache.has(key):
		if cache.size() > 256: cache.clear()
		var image := texture.get_image()
		if image == null: return spec
		image = image.duplicate()
		if image.is_compressed(): image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		var fw := int(region.size.x)
		var fh := int(region.size.y)
		var y0 := int(region.position.y)
		var x := int(region.position.x) % fw
		while x + fw <= image.get_width():
			var frame := image.get_region(Rect2i(x, y0, fw, fh))
			cut.call(frame)
			image.blit_rect(frame, Rect2i(0, 0, fw, fh), Vector2i(x, y0))
			x += fw
		cache[key] = ImageTexture.create_from_image(image)
	var out := spec.duplicate()
	out["texture"] = cache[key]
	return out

static func _cut_object_frame(image: Image) -> void:
	var w := image.get_width()
	var h := image.get_height()
	# Ground rows: up from the bottom while both edge pixels are bottom-row
	# colours (a crown touching the edge stops it).
	var bottom := {}
	for x in w:
		bottom[image.get_pixel(x, h - 1).to_html(false)] = true
	var g0 := h - 1
	while g0 > h - 32 and bottom.has(image.get_pixel(0, g0 - 1).to_html(false)) and bottom.has(image.get_pixel(w - 1, g0 - 1).to_html(false)):
		g0 -= 1
	var crown := {}
	for y in g0:
		for x in w:
			var c := image.get_pixel(x, y)
			if c.a > 0.5: crown[c.to_html(false)] = true
	var ground := bottom.duplicate()
	for y in range(g0, h):
		for x in [0, w - 1]:
			ground[image.get_pixel(x, y).to_html(false)] = true
	# Flood from the ground border through ground colours and specks.
	var stack: Array = []
	for y in h:
		stack.append(Vector2i(0, y)); stack.append(Vector2i(w - 1, y))
	for x in w:
		stack.append(Vector2i(x, h - 1)); stack.append(Vector2i(x, 0))
	var seen := {}
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if seen.has(p) or p.x < 0 or p.y < 0 or p.x >= w or p.y >= h: continue
		seen[p] = true
		var c := image.get_pixel(p.x, p.y)
		var html := c.to_html(false)
		var speck := c.a > 0.5 and not crown.has(html) and c.g >= c.r and c.get_luminance() > 0.55
		# Above the ground rows only exact old-grass colours (baked backdrop).
		if p.y < g0 and c.a > 0.5 and not bottom.has(html): continue
		if c.a > 0.5 and not ground.has(html) and not speck: continue
		image.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			stack.append(p + o)
	# What is left below the crown and not crown colour: green/blue
	# shadow -> dark alpha; brown trunk and roots stay.
	# The old shadow is a square patch: clear it and lay a soft oval
	# under the trunk instead (3/4 view, light from the top left).
	for y in range(maxi(0, g0 - 4), g0):
		for x in w:
			var c := image.get_pixel(x, y)
			if c.a > 0.5 and c.b > c.g: image.set_pixel(x, y, Color(0, 0, 0, 0))   # old shadow's top line
	var trunk_y := -1
	var trunk_x := 0.0
	var trunk_n := 0
	for y in range(g0, h):
		for x in w:
			var c := image.get_pixel(x, y)
			if c.a < 0.5: continue
			if c.b > c.g and c.b > c.r:
				image.set_pixel(x, y, Color(0, 0, 0, 0))   # blue shade, even in crown colours
				continue
			if crown.has(c.to_html(false)): continue
			if c.g >= c.r:
				image.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				trunk_y = maxi(trunk_y, y)
				trunk_x += x
				trunk_n += 1
	var cx := trunk_x / trunk_n if trunk_n > 0 else w * 0.5
	var cy := float(trunk_y if trunk_y >= 0 else h - 5) - 1.0
	var rx := w * 0.42
	var ry := 5.0
	for y in range(int(cy - ry) - 1, mini(h, int(cy + ry) + 2)):
		for x in w:
			if y < 0: continue
			var dx := (x + 0.5 - cx - 1.5) / rx
			var dy := (y + 0.5 - cy) / ry
			var d := dx * dx + dy * dy
			if d > 1.0: continue
			var a := 0.42 if d < 0.45 else (0.26 if d < 0.8 or posmod(x + y, 2) == 0 else 0.0)
			if a <= 0.0: continue
			var c := image.get_pixel(x, y)
			if c.a < 0.05:
				image.set_pixel(x, y, Color(0, 0, 0, a))
			elif c.a > 0.5 and not crown.has(c.to_html(false)):
				image.set_pixel(x, y, c.darkened(a * 0.6))

## Water (mock-up Dec 9): turquoise over sand at the shore, a light
## caustic net in the shallows, soft steps to teal, blue and navy, long
## low ripples out at sea; a solid foam line, lace foam behind it and a
## thin second line. s: water weight here; dist: cells from the shore.
const DEEP := ["c4e8d2", "9adcca", "74cec6", "52b8c2", "3c98ba", "2f7aae", "265e9c", "1e4a86", "183c70"]

static func _caustic(x: int, y: int, k: float) -> bool:
	var wx := x + (_noise(x, y, 16.0, 91) - 0.5) * 8.0
	var wy := y * 1.2 + (_noise(x, y, 16.0, 92) - 0.5) * 8.0
	return k > 0.05 and float(_vor(wx, wy, 15.0, 11.0, 21)[0]) < 0.35 + 0.75 * k

func _sea_colour(x: int, y: int, s: float, dist: float) -> Color:
	var edge := s + (_noise(x, y, 6.0, 93) - 0.5) * 0.08
	if edge < 0.55: return Color("f8fffc")
	if edge < 0.58: return Color("bfeee6")
	var d := clampf(dist / 8.0 + (_noise(x, y, 40.0, 81) - 0.5) * 0.3 + (_noise(x, y, 96.0, 83) - 0.5) * 0.5, 0.0, 1.0)
	var bay: float = BAYER[posmod(y, 4) * 4 + posmod(x, 4)] / 16.0
	var idx := clampi(int(floor(d * 8.0 + 0.3 + (bay - 0.5) * 0.25)), 0, 8)
	var colour := Color(DEEP[idx])
	# Sand still showing through the first shallows.
	if dist < 1.0:
		var t := dist + (_noise(x, y, 8.0, 94) - 0.5) * 0.4
		if t < 0.45 and (t < 0.25 or bay > 0.5): colour = Color(SAND[2]).lerp(Color(DEEP[0]), 0.55)
	if d < 0.32 and _caustic(x, y, 0.7 * (1.0 - d / 0.32)):
		colour = colour.lerp(Color("f0fff8"), 0.15 + 0.3 * (1.0 - d / 0.32))
	# Lace foam behind the line, fading out; a thin second line further out.
	if edge < 0.8:
		var fade := 1.0 - (edge - 0.58) / 0.22
		if float(_vor(x, y * 1.4, 4.5, 3.2, 33)[0]) < 0.9 * fade: return Color("f2fffb") if fade > 0.4 else Color("dcf6f0")
	if absf(edge - 0.9) < 0.012 and _noise(x, y, 14.0, 95) > 0.42: return Color("e0f8f2")
	# Long low ripples on deeper water: lit top row, dark row under.
	if idx >= 4:
		var cw := 30.0
		var ch := 9.0
		var gy := int(floor(y / ch))
		var shift := 15.0 if posmod(gy, 2) == 1 else 0.0
		var gx := int(floor((x + shift) / cw))
		if _hsh(gx, gy + 7) < int((0.2 + idx * 0.08) * 1000.0):
			var cx := gx * cw - shift + 8.0 + _hsh(gx + 1, gy) / 1000.0 * 14.0
			var cy := gy * ch + 2.0 + _hsh(gy, gx + 3) / 1000.0 * 4.0
			var half := 4.0 + _hsh(gx + 6, gy) / 1000.0 * 6.0
			var u := x - cx
			if absf(u) <= half:
				var yy := int(cy + round(sin(u * 0.45 + _hsh(gx, gy + 8) / 160.0) * 1.1))
				var edge_px := absf(u) >= half - 1.0
				if y == yy: return Color(DEEP[maxi(idx - (1 if edge_px else 2), 0)])
				if y == yy + 1 and not edge_px: return Color(DEEP[mini(idx + 1, 8)])
	return colour

## Nearest-point cells: [gap to the 2nd nearest, distance, cell hash, rel].
static func _vor(x: float, y: float, cw: float, ch: float, seed: int) -> Array:
	var best := 999.0
	var second := 999.0
	var id := 0
	var rel := Vector2.ZERO
	var gx := int(floor(x / cw))
	var gy := int(floor(y / ch))
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			var cx := gx + ox
			var cy := gy + oy
			var q := Vector2((cx + 0.15 + 0.7 * _hsh(cx + seed, cy) / 1000.0) * cw, (cy + 0.15 + 0.7 * _hsh(cy, cx + seed * 3) / 1000.0) * ch)
			var d := Vector2(x, y).distance_to(q)
			if d < best:
				second = best; best = d; id = _hsh(cx * 7 + seed, cy * 13); rel = Vector2(x, y) - q
			elif d < second:
				second = d
	return [second - best, best, id, rel]

## Rivers and ponds (mock-up Dec 9): clear teal-blue, deeper in the
## middle, a shaded bank edge instead of surf, a light caustic net near
## the banks and a few drifting light dashes.
const RIVER := ["9ad8d6", "74c4d0", "58a8c8", "468cbc", "3a74aa", "2e5e96"]

func _inland_colour(x: int, y: int, s: float, dist: float) -> Color:
	var edge := s + (_noise(x, y, 6.0, 96) - 0.5) * 0.08
	var d := clampf(dist / 3.5 + (_noise(x, y, 30.0, 97) - 0.5) * 0.35 + (_noise(x, y, 80.0, 99) - 0.5) * 0.6, 0.0, 1.0)
	var bay: float = BAYER[posmod(y, 4) * 4 + posmod(x, 4)] / 16.0
	var idx := clampi(int(floor(d * 5.0 + 0.3 + (bay - 0.5) * 0.25)), 0, 5)
	var colour := Color(RIVER[idx])
	if d < 0.45 and _caustic(x, y, 0.5 * (1.0 - d / 0.45)):
		colour = colour.lerp(Color("f2fffa"), 0.3)
	var gy := int(floor(y / 5.0))
	var gx := int(floor((x + (11 if posmod(gy, 2) == 1 else 0)) / 22.0))
	var ox := gx * 22 - (11 if posmod(gy, 2) == 1 else 0) + _hsh(gx + 1, gy) % 14
	if y == gy * 5 + _hsh(gy, gx + 3) % 4 and x >= ox and x < ox + 3 + _hsh(gx + 6, gy) % 5 and _hsh(gx, gy + 5) < 450:
		colour = Color(RIVER[maxi(idx - 2, 0)]).lerp(Color("f2fffa"), 0.2)
	if edge < 0.6: colour = colour.darkened(0.2)   # bank shadow
	elif edge < 0.63: colour = colour.lerp(Color("d8f6f2"), 0.35)   # wet light line
	return colour

## Lava (mock-up Dec 9): a crusted lip of dark stones with red-hot gaps and
## a bright line inside it; smooth melt, hotter away from the edge, with
## flowing yellow veins; a few big dark plates with glowing seams; bubbles.
const MELT := ["7a1810", "a8241a", "d03a1a", "ec6018", "f88c20", "fcb838", "ffe07a", "fff6c8"]
const RIM_STONES := ["18141a", "2a2228", "3e343a", "54484e"]

func _lava_colour(x: int, y: int, s: float, dist: float) -> Color:
	var edge := s + (_noise(x, y, 6.0, 71) - 0.5) * 0.08
	if edge < 0.68:
		var v := _vor(float(x), float(y), 11.0, 8.0, 17)
		var gap: float = v[0]
		if gap < 1.0: return Color(MELT[2] if edge > 0.6 else MELT[1])
		var up: float = _vor(float(x), float(y - 1), 11.0, 8.0, 17)[0]
		var colour := Color(RIM_STONES[1])
		if up < 1.0 or gap > 3.0: colour = Color(RIM_STONES[2])
		if up < 1.0 and gap > 1.5: colour = Color(RIM_STONES[3])
		if gap < 1.6 and edge > 0.63: colour = colour.lerp(Color(MELT[2]), 0.5)
		return colour
	if edge < 0.72: return Color(MELT[5])
	var wx := x * 0.35 + (_noise(x, y, 50.0, 61) - 0.5) * 32.0
	var wy := y * 1.1 + (_noise(x, y, 50.0, 62) - 0.5) * 32.0
	var n := _noise(wx, wy, 30.0, 63)
	var heat := clampf((dist - 0.8) / 3.0, 0.0, 1.0) * 0.6 + n * 0.4
	var i := clampi(int(heat * 5.0) + 1, 2, 5)
	var colour := Color(MELT[i])
	if absf(n - 0.6) < 0.011 or absf(n - 0.42) < 0.009: colour = Color(MELT[mini(i + 2, 6)])
	if dist > 2.6:
		var v := _vor(x * 0.9, float(y), 26.0, 18.0, 31)
		if int(v[2]) > 600:
			var gap: float = v[0]
			if gap < 1.2: return Color(MELT[5])
			if gap < 3.0: return Color(MELT[1])
			var lit := float(_vor(x * 0.9, float(y - 2), 26.0, 18.0, 31)[0]) < 3.0
			colour = Color(RIM_STONES[3] if lit else RIM_STONES[2])
			if _hsh(x, y) < 60: colour = Color(RIM_STONES[1])
			return colour
	# Bubbles: a bright dome with a dark ring and a highlight.
	if dist > 1.6:
		var gx := int(floor(x / 24.0))
		var gy := int(floor(y / 18.0))
		if _hsh(gx + 41, gy) < 220:
			var c := Vector2(gx * 24 + 5 + _hsh(gx, gy + 2) % 14, gy * 18 + 5 + _hsh(gy, gx + 9) % 8)
			var r := 1.5 + (_hsh(gx + 3, gy) % 2)
			var l := Vector2(x, y).distance_to(c)
			if l <= r - 0.6: return Color(MELT[7] if x == int(c.x - r * 0.4) and y == int(c.y - r * 0.4) else MELT[6])
			if l <= r + 0.5: return Color(MELT[3])
	return colour

## Objects drawn on painted ground (caves, palms, bridges) with an old
## ground or water square baked in: clear those colours from the edges in.
const BAKED_GROUNDS := ["sand1", "sand2", "sand3", "green1", "snow1", "snow2", "snow3", "mountain1", "desert4", "water2"]
static var _baked_palette := {}
static var _baked_cuts := {}

## sandy: also clear yellow sand shades (cave mounds carry their own).
static func cut_baked(spec: Dictionary, sandy := false) -> Dictionary:
	if _baked_palette.is_empty():
		for name in BAKED_GROUNDS:
			var t: Texture2D = SourceWorldData.texture_for(name)
			if t != null and t.has_method("use") and t.get("current") is Texture2D: t = t.get("current")
			var im: Image = t.get_image() if t != null else null
			if im == null: continue
			im = im.duplicate()
			if im.is_compressed(): im.decompress()
			im.convert(Image.FORMAT_RGBA8)
			for y in im.get_height():
				for x in im.get_width():
					_baked_palette[im.get_pixel(x, y).to_html(false)] = true
	return _cut_strip(spec, _baked_cuts, func(im: Image) -> void: _cut_baked_frame(im, sandy), "s" if sandy else "")

static func _is_sand(c: Color) -> bool:
	return c.h > 0.105 and c.h < 0.19 and c.s > 0.28 and c.v > 0.62

static func _cut_baked_frame(image: Image, sandy: bool) -> void:
	var w := image.get_width()
	var h := image.get_height()
	var stack: Array = []
	for x in w:
		stack.append(Vector2i(x, 0)); stack.append(Vector2i(x, h - 1))
	for y in h:
		stack.append(Vector2i(0, y)); stack.append(Vector2i(w - 1, y))
	var seen := {}
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if seen.has(p) or p.x < 0 or p.y < 0 or p.x >= w or p.y >= h: continue
		seen[p] = true
		var c := image.get_pixel(p.x, p.y)
		if c.a > 0.5 and not _baked_palette.has(c.to_html(false)) and not (sandy and _is_sand(c)): continue
		image.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			stack.append(p + o)
