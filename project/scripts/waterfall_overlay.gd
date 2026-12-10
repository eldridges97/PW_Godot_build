class_name WaterfallOverlay
extends Node2D
## Creature Game (Dec 9): waterfalls as one object instead of tile art. Every
## waterfall cell (a stream crossing a cliff edge) and the cell it lands in
## are drawn here, above the ground and cliff tiles and below actors, in the
## 3/4 view of cliff_faces.gd:
##  - falling south (toward the camera): a sheet over the whole face, soft
##    bands sliding down, the lower part breaking into white water that runs
##    into round foam in the pool below;
##  - falling east or west: the sheet runs down the slanted side face, the
##    streaks along the slant, foam where it lands;
##  - falling north (away): only the lip shows, a bright curl going over the
##    edge, spray and mist rising beyond it and white water coming out of
##    the hidden landing.
## Neighbouring fall cells share one pattern laid out in world space, so a
## fall several tiles wide is one continuous sheet; its two ends thin out
## (see-through edges) rather than having an outline. 4 frames at 8 a second.
## The waterfall's tiles are unchanged (Waterfall, Surf and collision as
## before); this only draws.

static var enabled := true
static var _cache := {}

const FRAMES := 8
const FRAME_MS := 100
const RADIUS := Vector2i(18, 13)
const MARGIN := 6
## Landing offset per screen exposure.
const LANDING := {"s": Vector2i(0, 1), "e": Vector2i(1, 0), "w": Vector2i(-1, 0), "n": Vector2i(0, -1)}
const RAMP_G3 := ["2e5e96", "3a74aa", "468cbc", "58a8c8", "9ad8d6", "e8fbff"]
const RAMP_G2 := ["3434c0", "4c4ce4", "6868ff", "8c8cff", "b8b8ff", "eeeeff"]

var world: Node2D
var falls: Array = []          # [cell, kind, start_end, finish_end]
var runs: Array = []           # south falls: [first cell, cells wide, water cells near the foot]
var scan_center := Vector2i(2147483647, 2147483647)
var last_frame := -1
var map_revision := -1

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _process(_delta: float) -> void:
	visible = enabled and world != null and world.active_area_id == "OVERWORLD" and world.exact_world != null
	if not visible:
		return
	var cell: Vector2i = world._player_cell()
	var revision := int(world.get("map_art_revision")) if "map_art_revision" in world else 0
	if absi(cell.x - scan_center.x) > MARGIN or absi(cell.y - scan_center.y) > MARGIN or revision != map_revision:
		map_revision = revision
		_scan(cell)
		last_frame = -1
	if falls.is_empty() and runs.is_empty():
		return
	var frame := int(Time.get_ticks_msec() / FRAME_MS) % FRAMES
	if frame != last_frame:
		last_frame = frame
		queue_redraw()

## Screen side a waterfall tile falls toward, from its name's Java suffix.
static func kind_of(name: String) -> String:
	var exposure := CliffFaces.exposure_of(name)
	for side in ["s", "e", "w", "n"]:
		if side in exposure:
			return side
	return ""

func _scan(center: Vector2i) -> void:
	scan_center = center
	falls.clear()
	var found := {}
	for y in range(center.y - RADIUS.y - MARGIN, center.y + RADIUS.y + MARGIN + 1):
		for x in range(center.x - RADIUS.x - MARGIN, center.x + RADIUS.x + MARGIN + 1):
			var tile: SourceTile = world.exact_world.tile_at(Vector2i(x, y))
			if tile == null or not tile.name.begins_with("waterfall"):
				continue
			var kind := kind_of(tile.name)
			if not kind.is_empty():
				found[Vector2i(x, y)] = kind
	runs.clear()
	for cell: Vector2i in found:
		var kind: String = found[cell]
		var across := Vector2i(1, 0) if kind in ["s", "n"] else Vector2i(0, 1)
		if kind == "s":
			# One object per row of south fall cells (see _run_image).
			if found.get(cell - across, "") == "s": continue
			var n := 1
			while found.get(cell + Vector2i(n, 0), "") == "s": n += 1
			var pool := {}
			for y in range(cell.y, cell.y + 6):
				for x in range(cell.x - 3, cell.x + n + 3):
					var t: SourceTile = world.exact_world.tile_at(Vector2i(x, y))
					if t != null and t.name.begins_with("water") and not t.name.begins_with("waterfall"):
						pool[Vector2i(x, y)] = true
			runs.append([cell, n, pool])
			continue
		falls.append([cell, kind, found.get(cell - across, "") != kind, found.get(cell + across, "") != kind])

func _draw() -> void:
	var frame := maxi(last_frame, 0)
	var gen3 := preload("res://scripts/gen3_overhaul.gd").enabled
	for run in runs:
		var first: Vector2i = run[0]
		if gen3:
			draw_texture(_run_texture(run, frame), Vector2(first.x * 16 - RUN_PAD, first.y * 16 - 16))
		else:
			for i in int(run[1]):
				var cell := first + Vector2i(i, 0)
				draw_texture(_texture("fall", "s", posmod(cell.x, 4), i == 0, i == int(run[1]) - 1, frame % 4, gen3), Vector2(cell * 16))
				draw_texture(_texture("land", "s", posmod(cell.x, 4), i == 0, i == int(run[1]) - 1, frame % 4, gen3), Vector2(cell * 16 + Vector2i(0, 16)))
	frame = frame % 4
	for entry in falls:
		var cell: Vector2i = entry[0]
		var kind: String = entry[1]
		var piece := posmod(cell.x, 4) if kind in ["s", "n"] else posmod(cell.y, 4)
		var at := Vector2(cell * 16)
		draw_texture(_texture("fall", kind, piece, entry[2], entry[3], frame, gen3), at)
		draw_texture(_texture("land", kind, piece, entry[2], entry[3], frame, gen3), at + Vector2(LANDING[kind] * 16))

static func _texture(part: String, kind: String, piece: int, start_end: bool, finish_end: bool, frame: int, gen3: bool) -> Texture2D:
	var key := "%s|%s|%d|%d|%d|%d|%d" % [part, kind, piece, int(start_end), int(finish_end), frame, int(gen3)]
	if not _cache.has(key):
		var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		image.fill(Color(0, 0, 0, 0))
		var ramp: Array = RAMP_G3 if gen3 else RAMP_G2
		if part == "fall":
			_draw_fall(image, kind, piece * 16, start_end, finish_end, frame, ramp)
		else:
			_draw_landing(image, kind, piece * 16, start_end, finish_end, frame)
		_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]

static func _hash(x: int, y: int) -> int:
	return posmod((x * 73856093) ^ (y * 19349663), 1000)

static func _blend(image: Image, x: int, y: int, colour: Color) -> void:
	if x < 0 or y < 0 or x > 15 or y > 15:
		return
	if colour.a < 1.0:
		var under := image.get_pixel(x, y)
		if under.a > 0.0:
			colour = Color(under.lerp(Color(colour, 1.0), colour.a), maxf(under.a, colour.a))
	image.set_pixel(x, y, colour)

## Map tile pixel (x, y) to fall coordinates: a = across the fall in world
## pixels (for the pattern), d = 0..1 down the fall, for each kind.
static func _fall_coords(kind: String, x: int, y: int, base: int) -> Vector2:
	match kind:
		"s":
			return Vector2(base + x, float(y) / 15.0)
		"n":
			return Vector2(base + x, float(15 - y) / 15.0)
		"e":
			var d := float(x - CliffFaces.LIP) / float(CliffFaces.SIDE - 1)
			return Vector2(float(base + y) - d * 14.0, d)
		_:
			var d := float(15 - CliffFaces.LIP - x) / float(CliffFaces.SIDE - 1)
			return Vector2(float(base + y) - d * 14.0, d)

static func _draw_fall(image: Image, kind: String, base: int, start_end: bool, finish_end: bool, frame: int, ramp: Array) -> void:
	for y in 16:
		for x in 16:
			# Before the edge on a side fall: the painted river shows.
			if (kind == "e" and x < CliffFaces.LIP) or (kind == "w" and x > 15 - CliffFaces.LIP):
				continue
			# Past a side fall's foot: the lower water, already white.
			if (kind == "e" and x >= CliffFaces.LIP + CliffFaces.SIDE) or (kind == "w" and x <= 15 - CliffFaces.LIP - CliffFaces.SIDE):
				var past := (x - CliffFaces.LIP - CliffFaces.SIDE) if kind == "e" else (15 - CliffFaces.LIP - CliffFaces.SIDE - x)
				# Froth spreading onto the painted water, thinning out.
				if past > 4: continue
				var froth := _hash(x + frame * 7, (base + y) / 2) < 650 - past * 140
				if froth: image.set_pixel(x, y, Color(1, 1, 1, 0.9 - past * 0.15))
				continue
			var p := _fall_coords(kind, x, y, base)
			var a := p.x
			var d := p.y
			var along := (x if kind in ["s", "n"] else y)
			if kind == "n":
				# Away: the stream running to the rim, lighter and faster
				# toward it, a bright curl on the last rows.
				# Only the roll over the far edge shows; the river is painted.
				if y > 3: continue
				var t := 4.0 if y >= 2 else 4.6
				var run := fposmod(float(x) + float(frame) * 2.0 + float(_hash(int(a) / 3, 5)) / 60.0, 8.0)
				if run < 2.0: t += 0.6
				image.set_pixel(x, y, Color(Color(ramp[clampi(int(t), 0, 5)]), 0.5 + 0.15 * float(3 - y)))
				continue
			var steps := 15.0
			var v := d * steps
			var bow := 1.5 * sin(fposmod(a, 64.0) / 64.0 * TAU * 2.0)
			var band := fposmod(v - bow - float(frame) * 2.0, 8.0)
			var t := 3.0 if d < 0.35 else 2.4
			if band < 1.5: t += 1.3
			elif band < 3.0: t += 0.5
			elif band > 6.5: t -= 0.5
			var lane := int(fposmod(a, 64.0)) / 2
			var streak := fposmod(v - float(frame) * 4.0 + float(_hash(lane, 3)) / 60.0, 16.0)
			if _hash(lane, 4) < 180 and streak < 4.0: t = 4.6
			if d < 0.08: t = 4.4
			# White water: round-ended streaks growing toward the foot.
			var air := clampf((d - 0.45) / 0.55, 0.0, 1.0)
			var air_lane := int(fposmod(a, 64.0)) / 3
			var run := fposmod(v - float(frame) * 4.0 + float(_hash(air_lane, 8)) / 60.0, 8.0)
			if air > 0.0 and _hash(air_lane, 9) < 750 and int(fposmod(a, 64.0)) % 3 != 2 and run < 1.0 + air * 6.0:
				t = 5.0 if run > 0.6 else 4.0
			var colour := Color(ramp[clampi(int(t), 0, 5)])
			# The fall's two ends thin out over the rock instead of an outline.
			var edge := 99.0
			if start_end: edge = minf(edge, float(along))
			if finish_end: edge = minf(edge, float(15 - along))
			# Ends of the fall fade out (wavy), no hard top or bottom.
			edge += sin(float(x) * 0.9 + float(base) * 0.3) * 1.2
			if edge < 6.0:
				if edge < 0.8: continue
				colour.a = pow(edge / 6.0, 0.8)
			image.set_pixel(x, y, colour)

## Foam in the cell the water lands in: a bank of round clumps against the
## fall, bubbles drifting off and shrinking (white discs, pale blue rims);
## for falls going away, mist rising from the hidden landing as well.
static func _draw_landing(image: Image, kind: String, base: int, start_end: bool, finish_end: bool, frame: int) -> void:
	# Work in "landing space": u along the fall's edge (0..15), w away from it.
	var clumps: Array = []
	var start := 3.0 if start_end else -4.0
	var finish := 12.0 if finish_end else 20.0
	var count := 4
	for i in range(-1, count + 1):
		var world_u := float(base) + float(i) * 4.0 + 2.0
		var u := world_u - float(base)
		if u < start - 1.0 or u > finish + 1.0:
			continue
		var wob := sin(world_u * 0.9 + float(frame) * 1.6)
		clumps.append([Vector2(u, 1.0 + wob * 0.8), 3.6 + 0.7 * wob])
	for i in 6:
		var sd := int(base / 16) * 13 + i
		var u := start + float(_hash(sd, 1)) / 1000.0 * (finish - start)
		var life := fposmod(float(_hash(sd, 2)) / 1000.0 + float(frame) * 0.25, 1.0)
		clumps.append([Vector2(u, 4.0 + life * 10.0), maxf(0.8, 2.2 * (1.0 - life * 0.8))])
	for clump in clumps:
		var c: Vector2 = clump[0]
		var r: float = clump[1]
		for w in range(int(c.y - r) - 1, int(c.y + r) + 2):
			for u in range(int(c.x - r) - 1, int(c.x + r) + 2):
				var dist := Vector2(float(u) + 0.5, float(w) + 0.5).distance_to(c)
				if dist > r:
					continue
				var colour := Color(0.80, 0.91, 1.0, 0.85) if dist > r - 1.0 else Color(1, 1, 1, 0.97)
				var px := _landing_pixel(kind, u, w)
				_blend(image, px.x, px.y, colour)
		if r > 2.0:
			var hp := _landing_pixel(kind, int(c.x - r * 0.35), int(c.y - r * 0.35))
			_blend(image, hp.x, hp.y, Color(1, 1, 1, 1))
	if kind == "n":
		for i in 3:
			var cu := 3.0 + float(i) * 5.0 + sin(float(i + frame)) * 1.5
			var cw := 3.0 + fposmod(float(i * 3 + frame * 2), 9.0)
			var rad := 4.0
			for w in range(int(cw - rad), int(cw + rad) + 1):
				for u in range(int(cu - rad), int(cu + rad) + 1):
					var dist := Vector2(u, w).distance_to(Vector2(cu, cw))
					if dist < rad:
						var px := _landing_pixel(kind, u, w)
						_blend(image, px.x, px.y, Color(1, 1, 1, 0.3 * (1.0 - dist / rad)))

static func _landing_pixel(kind: String, u: int, w: int) -> Vector2i:
	match kind:
		"s": return Vector2i(u, w)
		"n": return Vector2i(u, 15 - w)
		"e": return Vector2i(w, u)
		_: return Vector2i(15 - w, u)

# ------------------------------------------------------------ south falls
## Dec 9 (user's GIF as the motion guide): one picture per row of fall
## cells covering the run-up, the drop down the painted cliff face and the
## pool below. The river glides smooth and glassy to a bright lip, breaks
## into moving bands a few rows down, sides wobble and thin out with spray
## coming off them, and it lands in churning foam with bubbles drifting
## out and ripple arcs pushing away from the foot (front halves only, on
## water). 8 frames; every motion loops in 8.
const RUN_PAD := 12
const RUN_TOP := 16                  # run-up rows above the fall cell
const RUN_LIP := 2                   # = AreaPainter.CLIFF_LIP
const RUN_DROP := 32                 # = AreaPainter.DROP
const RUN_LAND := 44
const FALL_RAMP := ["2e5e96", "3a74aa", "468cbc", "58a8c8", "74c4d0", "9ad8d6", "e8fbff"]
static var _run_cache := {}

static func _run_texture(run: Array, frame: int) -> Texture2D:
	var first: Vector2i = run[0]
	var key := "%d|%d|%d|%d" % [first.x, first.y, int(run[1]), frame]
	if not _run_cache.has(key):
		if _run_cache.size() > 96: _run_cache.clear()
		var tops := _river_row(first, int(run[1]))
		var texture := ImageTexture.create_from_image(_run_image(first, int(run[1]), run[2], frame, tops))
		if tops.is_empty(): return texture   # painting not ready: try again later
		_run_cache[key] = texture
	return _run_cache[key]

## The painted river's colours on the row just above the lip, so the fall
## carries on in exactly the same colour. [] if the area isn't painted yet.
static var _tops := {}
static func _river_row(first: Vector2i, n: int) -> Array:
	var tkey := "%d|%d|%d" % [first.x, first.y, n]
	if _tops.has(tkey): return _tops[tkey]
	if _tops.size() > 32: _tops.clear()
	var out := []
	for i in n:
		var spec := AreaPaintLayer.spec_at(first + Vector2i(i, 0))
		if spec.is_empty() or spec["texture"] == null: return []
		var image: Image = (spec["texture"] as Texture2D).get_image()
		if image == null: return []
		var region: Rect2 = spec["region"]
		for x in 16:
			out.append(image.get_pixel(int(region.position.x) + x, int(region.position.y) + RUN_LIP - 1))
	_tops[tkey] = out
	return out

static func _fall_tone(t: float) -> Color:
	return Color(FALL_RAMP[clampi(int(round(t)), 0, 6)])

static func _h(x: int, y: int, s: int) -> float:
	return float(_hash(x + s * 7919, y * 31 + s)) / 1000.0

static func _run_image(first: Vector2i, n: int, pool: Dictionary, frame: int, tops: Array = []) -> Image:
	var fw := n * 16
	var w := fw + RUN_PAD * 2
	var lip := RUN_TOP + RUN_LIP
	var foot := lip + RUN_DROP
	var h := foot + RUN_LAND
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var ph := float(frame) / float(FRAMES)
	var ox := first.x * 16 - RUN_PAD
	var oy := first.y * 16 - RUN_TOP
	var on_water := func(lx: int, ly: int) -> bool:
		return pool.has(Vector2i(floori(float(ox + lx) / 16.0), floori(float(oy + ly) / 16.0)))
	for ly in range(lip, foot + 2):
		# Sides wobble and spread a little as the water falls.
		var v := float(ly - lip)
		var settle := clampf(v / 8.0, 0.0, 1.0)
		var spread := v * 0.07
		var wl := (sin(ly * 0.33 + ph * TAU) * 0.9 + sin(ly * 0.12 + 1.7) * 0.7) * settle
		var wr := (sin(ly * 0.29 + ph * TAU + 2.1) * 0.9 + sin(ly * 0.1 + 0.4) * 0.7) * settle
		var left := float(RUN_PAD) - spread - wl
		var right := float(RUN_PAD + fw) + spread + wr
		for lx in range(int(floor(left)), int(ceil(right))):
			if lx < 0 or lx >= w: continue
			var u := lx - RUN_PAD
			var side := maxf(0.0, minf(float(lx) - left, right - float(lx) - 1.0))
			# Over the edge it is still the river (its painted colour); it
			# only changes once falling. Bands start lower in the middle.
			var q := clampf((float(u) - float(fw) * 0.5) / (float(fw) * 0.5), -1.0, 1.0)
			var vr := v - 3.0 * (1.0 - q * q)
			var base: Color = tops[clampi(u, 0, fw - 1)] if not tops.is_empty() else _fall_tone(4.0)
			var k := clampf((vr - 1.0) / 8.0, 0.0, 1.0)
			var bv := vr - ph * 24.0
			var rowi := floori(bv / 6.0)
			var wave := 1.5 * sin(float(u) * 0.3 + float(rowi) * 1.9) + 0.7 * sin(float(u) * 0.13 + float(rowi))
			var b := fposmod(bv + wave, 6.0)
			var t := 3.0
			if b < 1.0: t = 6.0
			elif b < 2.0: t = 5.0
			elif b < 3.0: t = 4.0
			elif b > 4.8: t = 1.0
			elif b > 3.9: t = 2.0
			var lane := posmod(u, 64) / 2
			if k > 0.5 and _h(lane, 4, 1) < 0.2 and fposmod(v - ph * 48.0 + _h(lane, 3, 1) * 24.0, 24.0) < 6.0: t = maxf(t, 5.0)
			var air := clampf((v - float(RUN_DROP) * 0.6) / (float(RUN_DROP) * 0.4), 0.0, 1.0)
			var rn := fposmod(v - ph * 48.0 + _h(lane, 8, 2) * 24.0, 8.0)
			if air > 0.0 and _h(lane, 9, 2) < 0.6 and rn < air * 5.0: t = 6.0
			var colour := _fall_tone(t) if k > 0.0 and _h(lx, ly, 13) < k else base
			# See-through at the sides once falling, more solid inward.
			var alpha := 1.0
			if side < 6.0:
				alpha = lerpf(1.0, 0.3 + 0.7 * pow(side / 6.0, 0.8), clampf(v / 6.0, 0.0, 1.0))
			_put_blend(image, lx, ly, Color(colour, alpha))
	# Spray off both sides, in front of the cliff.
	for i in 18:
		var s := -1 if i % 2 == 0 else 1
		var t := fposmod(_h(i, 1, 5) + ph, 1.0)
		var sy := float(lip) + 6.0 + _h(i, 2, 5) * 16.0
		var sx := (float(RUN_PAD) if s < 0 else float(RUN_PAD + fw)) + float(s) * (1.0 + t * 6.0)
		var py := sy + t * 9.0 - sin(t * PI) * 3.0
		_put_blend(image, int(sx), int(py), Color(0.92, 0.98, 1.0, 0.85 * (1.0 - t)))
		if _h(i, 3, 5) < 0.4: _put_blend(image, int(sx) - s, int(py) - 1, Color(0.92, 0.98, 1.0, 0.5 * (1.0 - t)))
	# Ripples pushing out from the foot: front halves, on water only.
	var cx := float(RUN_PAD) + float(fw) * 0.5
	var cy := float(foot) + 2.0
	for ly in range(foot + 2, h):
		for lx in w:
			if not on_water.call(lx, ly): continue
			var l := Vector2((float(lx) - cx) / 2.0, float(ly) - cy).length()
			for k in 4:
				var r := 6.0 + float(fw) * 0.2 + float(k) * 7.0 + ph * 7.0
				if absf(l - r) < 0.5 and _h(lx, ly, 6) < 0.85:
					_put_blend(image, lx, ly, Color(0.85, 0.97, 0.96, 0.6 * clampf(1.0 - r / 40.0, 0.0, 1.0)))
	# Splash: round puffs of foam churning along the foot, a few drops
	# thrown up in front of the fall.
	var puffs := maxi(3, fw / 5)
	for i in range(puffs + 2):
		var pu := float(RUN_PAD) - 3.0 + (float(fw) + 6.0) * float(i) / float(puffs + 1)
		var bob := sin(ph * TAU * 2.0 + float(i) * 2.3)
		var pc := Vector2(pu + bob * 0.8, float(foot) + 1.0 + bob * 0.7)
		var pr := 3.2 + 0.8 * sin(ph * TAU + float(i) * 1.7) - (0.8 if i == 0 or i == puffs + 1 else 0.0)
		for by in range(int(pc.y - pr) - 1, int(pc.y + pr) + 2):
			for bx in range(int(pc.x - pr) - 1, int(pc.x + pr) + 2):
				var d := Vector2(float(bx) + 0.5, float(by) + 0.5).distance_to(pc)
				if d > pr: continue
				var col := Color(1, 1, 1, 0.97)
				if d > pr - 1.0: col = Color(0.80, 0.94, 0.98, 0.9)
				elif float(by) > pc.y + pr * 0.3: col = Color(0.88, 0.97, 1.0, 0.95)
				_put_blend(image, bx, by, col)
	for i in 10:
		var t := fposmod(_h(i, 1, 11) + ph * 2.0, 1.0)
		var dx := float(RUN_PAD) + _h(i, 2, 11) * float(fw)
		var dy := float(foot) - 2.0 - sin(t * PI) * 6.0
		_put_blend(image, int(dx + (t - 0.5) * 4.0 * (1.0 if i % 2 == 0 else -1.0)), int(dy), Color(1, 1, 1, 0.9 * (1.0 - t * 0.6)))
	for i in 12:
		var t := fposmod(_h(i, 1, 9) + ph, 1.0)
		var a := (_h(i, 2, 9) - 0.5) * PI * 0.9 + PI * 0.5
		var p := Vector2(cx, float(foot) + 2.0) + Vector2(cos(a) * (float(fw) * 0.5 + 2.0 + t * 16.0), sin(a) * (4.0 + t * 12.0))
		if not on_water.call(int(p.x), int(p.y)): continue
		var r := 1.2 * (1.0 - t) + 0.3
		for by in range(int(p.y - r) - 1, int(p.y + r) + 2):
			for bx in range(int(p.x - r) - 1, int(p.x + r) + 2):
				var d := Vector2(float(bx) + 0.5, float(by) + 0.5).distance_to(p)
				if d <= r: _put_blend(image, bx, by, Color(1, 1, 1, 0.9) if d < r - 0.8 else Color(0.78, 0.93, 0.97, 0.85))
	return image

static func _put_blend(image: Image, x: int, y: int, colour: Color) -> void:
	if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height(): return
	var under := image.get_pixel(x, y)
	if under.a <= 0.0:
		image.set_pixel(x, y, colour)
	else:
		image.set_pixel(x, y, Color(under.lerp(Color(colour, 1.0), colour.a), maxf(under.a, colour.a)))
