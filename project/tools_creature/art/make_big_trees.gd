extends SceneTree
## Gen 4 size trees (32x56, same frame as tree_large1) rendered like a top-down
## camera sees them: the crown is a heap of leaf clumps, each a small dome made of
## smaller leaf bunches.  Clumps nearer the tree top are nearer the camera, so they
## sit in front of the rows below and cast a shadow down onto them.  Light comes
## from the upper left.  Shades are snapped to a 9-tone ramp.
## Writes OUT_DIR/<season>/<name>.png (no ground) and <name>_shadow.png (alpha 1
## core, 0.5 edge); bake_trees.gd lays them on each season's ground.
## Big trees are 32x56 (2x2 footprint), young trees 16x32 (one tile).  -- OUT_DIR
var W := 32
var H := 56
var img: Image
var shadow_img: Image
var winter := false
var depth := PackedFloat32Array()
var nrm: Array = []
var tint := PackedFloat32Array()
var fid := PackedInt32Array()   # which palm frond owns each pixel
var frond_n := 0
var fback := PackedByteArray()   # 1 where the frond is a back one
var frond_back := false
var cl: Array = []
var trunk_px := {}   # Vector2i -> true for trunk pixels        # [x, y, z, r, tint]
## Wind sway: the picture before the leaves went on (what shows when they move
## aside), fruit that moves with the leaves, and whether the trunk bends too.
var under: Image
var fruit_px := {}
var whole_sway := false
var rng := RandomNumberGenerator.new()
var ring_bunches := 4
var ring_filler := true   # _rings adds a big inner clump on 32-wide trees
var top_y := 4.0
var bot_y := 40.0
var L := Vector3(-0.22, -0.82, 0.53).normalized()

const RAMP := {
	"oak": ["163c08", "20470b", "25550d", "2d6b10", "478128", "5c953c", "6aa349", "77b055", "8ec76a"],
	"oak_autumn": ["3a1a06", "5a2c0a", "6e3c10", "8a5216", "a86a1e", "c4862c", "d89e3c", "e8b85a", "f6d482"],
	"maple": ["1e4208", "2a560a", "3a6c10", "52861a", "6c9e24", "88b430", "a2c640", "bcd85a", "d6ea84"],
	"maple_autumn": ["400c06", "5e140a", "7c1e10", "a02c16", "c0401e", "d85a26", "ea7a34", "f6a04c", "fcc878"],
	"birch": ["2c4a10", "3a5e14", "4c741a", "628c22", "7aa42c", "92b83a", "aacc4c", "c4de6a", "dcee94"],
	"birch_autumn": ["4a3a08", "64500c", "806810", "9c8216", "b89c1e", "d0b42a", "e4ca3e", "f2de60", "fcf094"],
	"spruce": ["0c2a1c", "123626", "1a4430", "22543a", "2c6644", "387a50", "4a8e5e", "64a674", "86c090"],
	# Winter: frosted leaves like the Gen 4 tree's winter art, snow on top.
	"oak_winter": ["14302a", "1e3c34", "2a4e44", "365e52", "46705f", "58826e", "6c937f", "82a592", "9cb8a8"],
	"maple_winter": ["1c342c", "264036", "324e42", "405e50", "50705f", "62826f", "769482", "8ca896", "a6bcae"],
	"birch_winter": ["283a30", "324638", "3e5444", "4c6452", "5c7662", "6e8874", "829a88", "98ae9e", "b2c4b6"],
	# Coconut palms: a warmer, yellower green than the temperate trees.
	"palm": ["0c2c10", "143c16", "1c501c", "286622", "3a7c28", "50922e", "6aa836", "8cc044", "b0d862"],
	"cherry": ["5a2440", "7a3456", "9c4a6e", "bc6488", "d4809e", "e69cb4", "f2b8ca", "f9d2de", "fde8ee"],
	"cherry_autumn": ["3a1410", "5c2016", "84301c", "a84426", "c45c2e", "d87a3a", "e89a4c", "f2b866", "f8d488"],
	"cherry_winter": ["2a1c2a", "3e2a3c", "54384e", "6c4a62", "846078", "9c7890", "b494a8", "ccb2c0", "e2d0da"],
	"palm_winter": ["10302a", "183c32", "224c3c", "2e5e48", "3e7054", "508262", "669672", "80aa88", "9cc0a2"],
	"spruce_winter": ["08201a", "0e2a22", "16362c", "1e4436", "285240", "34624c", "44745a", "5a886c", "76a088"],
}
const SNOW := ["a8bccc", "c8d8e4", "e0eaf2", "f4f8fc"]
const SHADOW := ["296d51", "447664", "54917a", "5f7f76", "779c91"]
const BARK := ["3a2c24", "583820", "604028", "6e5034", "5c713a"]
const BIRCH := ["2e2a2a", "4c4646", "a8a296", "cfc9bb", "ebe7dc", "faf8f0"]

const BIG := {"oak": 2, "maple": 3, "birch": 3, "spruce": 3}
## Coconut palms, 32x40 one-tile uppers centred on their cell: palm1 is the
## beach palm (tree6), palm2-4 its variations (palm_tree2-4).
const PALMS := 8
const YOUNG := ["oak", "maple", "birch", "spruce"]

func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var only: String = OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else ""
	for season in ["summer", "autumn", "winter"]:
		DirAccess.make_dir_recursive_absolute(out + "/" + season)
		winter = season == "winter"
		for v in PALMS:
			rng.seed = hash(["palm", v, 3])
			_palm(v, season)
			_save(out, season, "palm%d" % (v + 1))
		for v in 2:
			W = 32; H = 40
			rng.seed = hash(["cherry", v, 5])
			_cherry(v, season)
			_save(out, season, "cherry%d" % (v + 1))
		if only == "palm" or only == "cherry":
			continue
		for kind in BIG:
			for v in BIG[kind]:
				W = 32; H = 56
				rng.seed = hash([kind, v, 7])
				_tree(kind, v, season)
				_save(out, season, "tree_large1_%s%d" % [kind, v + 1])
		for kind in YOUNG:
			for v in 2:
				W = 16; H = 32
				rng.seed = hash([kind, v, 9])
				_young(kind, v, season)
				_save(out, season, "young_%s%d" % [kind, v + 1])
	quit()

func _save(out: String, season: String, name: String) -> void:
	(_strip() if SWAY_STRIPS else img).save_png("%s/%s/%s.png" % [out, season, name])
	shadow_img.save_png("%s/%s/%s_shadow.png" % [out, season, name])

## Crown offset per frame: 0-3 a breeze (the Gen 4 tree's own 1px rock),
## 4-7 a gale leaning the tree hard downwind (east, like the sandstorm) in gusts.
## Sway strips are switched off (Dec 7: the 1px block shift looked rough on
## the phone and needs finer work); the game no longer reads strips.
const SWAY_STRIPS := false
const SWAY := [0, -1, 0, 1, 1, 2, 2, 1]

## The picture as an 8-frame strip (see SWAY).  Leaves (and fruit) move as
## one block.  The trunk stays put on thick trees in a breeze; thin and small
## trees bend from the foot, and in a gale every trunk bends near its top.
func _strip() -> Image:
	var out := Image.create(W * 8, H, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var base := under if under != null else img
	var top := float(H); var foot := 0.0
	for p: Vector2i in trunk_px.keys():
		top = minf(top, p.y); foot = maxf(foot, p.y)
	var leaf := PackedByteArray(); leaf.resize(W * H)
	for i in W * H:
		leaf[i] = 1 if depth.size() == W * H and depth[i] > -1e8 else 0
	for p: Vector2i in fruit_px.keys(): leaf[p.y * W + p.x] = 1
	for f in 8:
		var off: int = SWAY[f]
		# Trunk bend: offset * w^bend, w rising from 0 at the foot to 1 at the top.
		var bend := 1.2 if whole_sway else 99.0
		if f >= 4: bend = 1.0 if whole_sway else 2.5
		for y in H:
			var w := clampf((foot - y) / maxf(1.0, foot - top), 0.0, 1.0)
			var dx := int(round(off * pow(w, bend)))
			for x in W:
				var i := y * W + x
				var c := base.get_pixel(x, y) if leaf[i] == 1 else img.get_pixel(x, y)
				if c.a < 0.5 or not _in(x + dx, y): continue
				out.set_pixel(f * W + x + dx, y, c)
		for y in H:
			for x in W:
				if leaf[y * W + x] == 0 or not _in(x + off, y): continue
				var c := img.get_pixel(x, y)
				if c.a >= 0.5: out.set_pixel(f * W + x + off, y, c)
	return out

func _c(h: String) -> Color: return Color.html(h)
func _in(x: int, y: int) -> bool: return x >= 0 and y >= 0 and x < W and y < H
func _h(x: int, y: int, s: int) -> float: return float(hash([x, y, s]) % 1000) / 1000.0

func _reset() -> void:
	img = Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	shadow_img = Image.create(W, H, false, Image.FORMAT_RGBA8)
	shadow_img.fill(Color(0, 0, 0, 0))
	cl.clear()
	trunk_px.clear()
	fruit_px.clear()
	under = null
	whole_sway = false

## A leaf clump: one dome plus a few smaller bunches poking out of its lit side,
## so every clump has leaf-sized bumps instead of one smooth ball.
func _clump(x: float, y: float, z: float, r: float, t := 0.0, bunches := 4, spread := 0.5) -> void:
	cl.append([x, y, z, r, t])
	for i in bunches:
		var a := rng.randf_range(-PI, PI)
		var d := r * rng.randf_range(0.25, spread)
		var br := r * rng.randf_range(0.42, 0.58)
		var bx := x + cos(a) * d; var by := y + sin(a) * d * 0.9
		var under := sqrt(maxf(0.0, r * r - d * d))
		cl.append([bx, by, z + under - br * 0.8, br, t + rng.randf_range(-0.1, 0.2)])

## Ray-cast the clumps (sphere caps), then light them.
func _render(ramp: Array, zlo: float, zhi: float, glow := 2.6, base := 1.4, light := 4.6, cast := 2.4, outline_top := 2, prefilled := false, crev := 0.35) -> void:
	if under == null: under = img.duplicate()
	if not prefilled:
		_clear_buffers()
	for y in (0 if prefilled else H):
		for x in W:
			var px := x + 0.5; var py := y + 0.5
			var best := -1e9; var n := Vector3.ZERO; var tt := 0.0
			for c in cl:
				var dx: float = px - c[0]; var dy: float = py - c[1]
				var r: float = c[3]
				var d2 := dx * dx + dy * dy
				if d2 >= r * r: continue
				var hgt := sqrt(r * r - d2)
				var z: float = c[2] + hgt
				if z > best:
					best = z; n = Vector3(dx, dy, hgt) / r; tt = c[4]
			depth[y * W + x] = best
			nrm[y * W + x] = n
			tint[y * W + x] = tt
	var tone := PackedInt32Array(); tone.resize(W * H); tone.fill(-1)
	for y in H:
		for x in W:
			var i := y * W + x
			var z := depth[i]
			if z < -1e8: continue
			var n: Vector3 = nrm[i]
			var lam := clampf(n.dot(L), -0.2, 1.0)
			var t := base + lam * light + tint[i]
			var zf := clampf((z - zlo) / (zhi - zlo), 0.0, 1.0)
			var yf := 1.0 - clampf((y - top_y) / (bot_y - top_y), 0.0, 1.0)
			t += (zf * 0.4 + yf * 0.6) * glow
			# Shadow cast by the clumps above (toward the light).
			var occ := 0.0
			for k in range(1, 6):
				var sx := int(round(x + 0.5 - k * 0.55)); var sy := int(round(y + 0.5 - k * 0.85))
				if not _in(sx, sy): continue
				var oz := depth[sy * W + sx]
				if oz > z + 0.9 + k * 0.75: occ = maxf(occ, 1.0 - (k - 1) * 0.16)
			t -= occ * cast
			# Crevices: lower than most neighbours.
			var lower := 0
			for o in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var qx: int = x + o.x; var qy: int = y + o.y
				if _in(qx, qy) and depth[qy * W + qx] > z + 1.6: lower += 1
			t -= lower * crev
			t += (_h(x, y, 3) - 0.5) * 0.2
			tone[i] = clampi(int(round(t)), 0, 8)
	# Soft outline: darker than the leaf it borders, darkest underneath.
	var final := tone.duplicate()
	for y in H:
		for x in W:
			var i := y * W + x
			if tone[i] < 0: continue
			var up := not _in(x, y - 1) or tone[i - W] < 0
			var dn := not _in(x, y + 1) or tone[i + W] < 0
			var lf := not _in(x - 1, y) or tone[i - 1] < 0
			var rt := not _in(x + 1, y) or tone[i + 1] < 0
			if dn: final[i] = mini(tone[i], 0 if y > 20 else 1)
			elif rt: final[i] = mini(tone[i] - 2, 2)
			elif up or lf: final[i] = clampi(tone[i] - outline_top, 1, 6)
	for i in W * H:
		if final[i] >= 0:
			var col := _c(ramp[clampi(final[i], 0, 8)])
			if winter:
				# Snow settles on the upward-facing tops of the clumps.
				var n: Vector3 = nrm[i]
				var y := i / W
				if n.y < -0.42 + (_h(i % W, y, 17) - 0.5) * 0.25 and final[i] >= 3 and tone[i] >= 0:
					col = _c(SNOW[clampi(final[i] - 4, 0, 3)])
			img.set_pixel(i % W, i / W, col)

func _clear_buffers() -> void:
	depth.resize(W * H); depth.fill(-1e9)
	nrm.resize(W * H); nrm.fill(Vector3.ZERO); tint.resize(W * H); tint.fill(0.0)
	fid.resize(W * H); fid.fill(-1); frond_n = 0
	fback.resize(W * H); fback.fill(0)

## Teal shadow pool with grey-teal flecks, as under the Gen 4 tree.
func _shadow(cx: float, cy: float, rx: float, ry: float) -> void:
	for y in H:
		for x in W:
			var dx := (x + 0.5 - cx) / rx; var dy := (y + 0.5 - cy) / ry
			var d := dx * dx + dy * dy
			if d > 1.0: continue
			if d > 0.86 and (x + y) % 2 == 0: continue
			shadow_img.set_pixel(x, y, Color(0, 0, 0, 1.0 if d <= 0.62 else 0.5))

## Gen 4 style trunk from a pixel template: short and wide, bark grooves, a lit
## mossy middle and claw roots spreading into the shadow.  '.' leaves the shadow.
const OAK_TRUNK := [
	"oqqsrrrrsqqo",
	"oqoqsrrrrsqoqo",
	"oqoqssrrssqoqo",
	"ooqsssrrsssqoo",
	"oqqqssssssqqqo",
	"oqqqoqsrrsqoqqqo",
	"oqqo.oqrrqo.oqqo",
	"ooo...oqqo...ooo",
	"......oooo......",
]
const MAPLE_TRUNK := [
	"oqsrrsqo",
	"oqsrrsqo",
	"oqqsrrsqqo",
	"oqqssssqqo",
	"oqqoqssqoqqo",
	"oqo.oqrrqo.oqo",
	"oo...oqqo...oo",
	".....oooo.....",
]
const YOUNG_TRUNK := [
	"oqsrsqo.",
	"oqsrsqo.",
	"oqqssqqo",
	"oqoqsqoqo.",
	"oo.oqqo.oo",
	"....oooo..",
]
const BIRCH_ROOTS := [
	"owweggdo",
	"odwweggddo",
	"odo.wggd.odo",
	"oo..oddo..oo",
	"....oooo....",
]
const SPRUCE_TRUNK := [
	"oqssrsqo",
	"oqsssqqo",
	"oqqsssqqqo",
	"oqo.qssq.oqo",
	"oo..oqqo..oo",
	"....oooo....",
]
const PAL_BROWN := {"o": "3a2c24", "q": "583820", "s": "604028", "r": "5c713a"}
const PAL_BIRCH := {"o": "4c4646", "k": "2e2a2a", "w": "faf8f0", "e": "ebe7dc", "g": "cfc9bb", "d": "a8a296"}
const PAL_SPRUCE := {"o": "3a2420", "q": "5a3424", "s": "784a30", "r": "8a5a3a"}

func _template(rows: Array, top: int, pal: Dictionary, cx := 16) -> void:
	for i in rows.size():
		var row: String = rows[i]
		var x0 := cx - row.length() / 2
		for j in row.length():
			var ch := row[j]
			if ch == "." or not pal.has(ch): continue
			img.set_pixel(x0 + j, top + i, _c(pal[ch]))
			trunk_px[Vector2i(x0 + j, top + i)] = true

## The crown's shade falls on the top of the trunk.
func _tuck(pal: Dictionary) -> void:
	for p: Vector2i in trunk_px.keys():
		if p.y > 0 and depth[(p.y - 1) * W + p.x] > -1e8 and depth[p.y * W + p.x] < -1e8:
			img.set_pixel(p.x, p.y, _c(pal["o"]))

## Birch: white bark with black lenticels down to a Gen 4 style root flare.
func _birch_body(top: int, bot: int) -> void:
	for y in range(top, bot + 1):
		# Black lenticels as short dashes from one edge, never paired on a row.
		var row := "owwegdo"
		if y in [11, 18, 26, 34, 41]: row = "okkwgdo"
		elif y in [14, 22, 30, 38]: row = "owwegkk"
		elif y in [9, 24, 36]: row = "owwkgdo"
		_template([row], y, PAL_BIRCH)

## Two birch stems from one root flare, leaning apart as they rise.
func _birch_twin(top: int, bot: int) -> void:
	for y in range(top, bot + 1):
		var spread := clampf((bot - y) * 0.16, 0.0, 4.5)
		for side in [-1, 1]:
			var row := "owwgdo" if side < 0 else "owegdo"
			if (y + (3 if side > 0 else 0)) in [12, 19, 27, 34, 40, 15, 22, 30, 37]: row = "okkgdo" if (y % 2 == 0) else "owwgkk"
			_template([row], y, PAL_BIRCH, 16 + int(round(side * spread)))

## Short trunk with spreading roots; the crown's shade lies on its top.
func _trunk(top: int, base: int, half: float, roots := 4) -> void:
	for y in range(top, base + 1):
		var f := maxf(0.0, float(y - (base - roots)))
		var l := 16.0 - half - f * 1.2; var r := 16.0 + half + f * 1.2
		for x in W:
			var px := x + 0.5
			if px < l or px > r: continue
			var u := (px - l) / maxf(1.0, r - l)
			var c := BARK[1]
			if u > 0.3 and u < 0.62: c = BARK[2]
			if u > 0.38 and u < 0.55 and y < base - 2 and y > top + 2: c = BARK[4]
			if u > 0.78: c = BARK[0]
			if px - l < 1.0 or r - px < 1.0: c = BARK[0]
			if f > 0.0 and absf(u - 0.5) > 0.2 and absf(u - 0.5) < 0.3: c = BARK[0]  # root gaps
			if y - top < 2: c = BARK[0]
			img.set_pixel(x, y, _c(c))

func _birch_trunk(top: int, base: int, half: float) -> void:
	for y in range(top, base + 1):
		var f := maxf(0.0, float(y - (base - 2)))
		var l := 16.0 - half - f * 0.8; var r := 16.0 + half + f * 0.8
		for x in W:
			var px := x + 0.5
			if px < l or px > r: continue
			var u := (px - l) / maxf(1.0, r - l)
			var c := BIRCH[4] if u < 0.45 else BIRCH[3]
			if u < 0.2: c = BIRCH[5]
			if u > 0.75: c = BIRCH[2]
			if px - l < 1.0 or r - px < 1.0: c = BIRCH[1]
			# Black lenticels: short horizontal dashes.
			if (y * 7 + int(px) * 3) % 13 == 0 or (y % 6 == 0 and u > 0.25 and u < 0.7): c = BIRCH[0]
			img.set_pixel(x, y, _c(c))

## Leaf rings: [y, half_width, sag, clumps].  Clumps run across the ring's
## front half; the middle (nearest the viewer's feet) bows down.
func _rings(cx: float, rings: Array, rmin: float, rmax: float, ztop: float, dz: float) -> void:
	if rings.size() < 7 and W == 32 and ring_filler: _clump(cx, 24.0, -6.0, 11.0, -0.5, 0)   # inner crown, fills any gaps
	for k in rings.size():
		var rg: Array = rings[k]
		var n: int = rg[3]
		for j in n:
			var th := (j + 0.5) / n * PI + rng.randf_range(-0.12, 0.12)
			var x: float = cx - rg[1] * cos(th)
			var y: float = rg[0] + rg[2] * sin(th) - 1.0
			var z := ztop - (k + 1) * dz + sin(th) * 2.0
			_clump(x + rng.randf_range(-0.6, 0.6), y + rng.randf_range(-0.5, 0.5), z, rng.randf_range(rmin, rmax), 0.0, ring_bunches)

## Clump rows across an elliptical crown; higher rows are nearer the camera.
func _rows(cx: float, top: float, bot: float, rx: float, rows: int, rmin: float, rmax: float, step: float, lean := 0.95, bunches := 4, wob := 0.0) -> void:
	# Clump centres stay inside the egg shrunk by a clump radius, so the outline
	# is the egg itself with a scalloped edge.
	var inset := (rmin + rmax) * 0.5
	var t0 := top + inset * 0.7; var b0 := bot - inset * 0.8
	for k in rows:
		var f := float(k) / maxf(1.0, rows - 1)
		var y := t0 + f * (b0 - t0)
		var e := (y - (top + bot) * 0.5) / ((bot - top) * 0.5)
		var ee := e if e < 0.0 else e * 0.8
		var hw := maxf(0.0, (rx - inset * 0.85) * sqrt(maxf(0.0, 1.0 - ee * ee)) + sin(f * 7.0 + wob) * wob)
		var n := maxi(1, int(ceil(hw * 2.0 / step)))
		var off := rng.randf_range(-0.5, 0.5) * step * 0.4 + (step * 0.5 if k % 2 == 1 else 0.0)
		for j in n + 1:
			var x := cx - hw + (j + 0.5) * (hw * 2.0 / n) + off * 0.5 - hw / n * 0.5
			if absf(x - cx) > hw + 0.5 or (hw < 1.0 and j > 0): continue
			var r := rng.randf_range(rmin, rmax)
			var dome := sqrt(maxf(0.0, 1.0 - pow((x - cx) / (hw + 2.0), 2)))
			var z := (bot - y) * lean + dome * 5.0
			_clump(x + rng.randf_range(-0.8, 0.8), y + rng.randf_range(-0.8, 0.8), z, r, 0.0, bunches)

func _tree(kind: String, v: int, season: String) -> void:
	_reset()
	var key := kind if season == "summer" else kind + "_" + season
	if not RAMP.has(key): key = kind
	var ramp: Array = RAMP[key]
	match kind:
		"oak":
			# Extra Gen 4 style oaks to sit beside the Gen 4 tree: same smooth tiers,
			# palette and trunk; an old broad one and a young one.
			ring_bunches = 1
			if v == 0:
				_shadow(16, 46.5, 16.0, 8.5)
				_template(OAK_TRUNK, 40, PAL_BROWN)
				_clump(10.5, 10.0, 42.0, 6.6, 0.2, 2, 0.4); _clump(21.5, 9.0, 42.5, 6.6, 0.2, 2, 0.4)
				_clump(16.0, 6.0, 44.0, 5.0, 0.3, 2)
				_rings(16.0, [[16.0, 11.5, 2.5, 4], [22.5, 12.0, 3.0, 4], [29.0, 11.5, 3.0, 4], [35.0, 9.0, 2.5, 4]], 5.4, 6.2, 40.0, 6.5)
				top_y = 3.0; bot_y = 40.0
			else:
				_shadow(16, 47.0, 12.0, 6.5)
				_template(YOUNG_TRUNK, 41, PAL_BROWN)
				_clump(16.0, 15.0, 40.0, 6.0, 0.25, 2, 0.4)
				_rings(16.0, [[20.0, 7.0, 2.0, 3], [26.0, 8.5, 2.5, 4], [32.0, 8.0, 2.5, 4], [37.0, 5.5, 2.0, 3]], 4.4, 5.0, 38.0, 6.0)
				top_y = 9.0; bot_y = 40.0
			_render(ramp, 0.0, 44.0, 4.4, 1.2, 2.8, 3.0)
			_tuck(PAL_BROWN)
		"maple":
			ring_bunches = 3
			if v == 2:
				# Broad, spreading maple: two crowns side by side, lower and wider.
				_shadow(16, 46.5, 16.0, 8.5)
				_template(MAPLE_TRUNK, 40, PAL_BROWN)
				_clump(10.5, 10.0, 44.0, 5.2, 0.3, 5, 0.55); _clump(21.5, 9.0, 44.5, 5.4, 0.3, 5, 0.55)
				_clump(16.0, 8.5, 46.0, 4.8, 0.4, 4)
				_rings(16.0, [[15.0, 10.5, 2.0, 5], [20.0, 12.0, 2.5, 6], [25.0, 12.5, 2.5, 6], [30.0, 12.0, 2.5, 6], [35.0, 10.0, 2.5, 5], [38.5, 7.0, 2.0, 4]], 3.8, 4.6, 40.0, 5.0)
				top_y = 4.0; bot_y = 40.0
			else:
				_shadow(16, 46.5, 16.0 if v == 0 else 13.0, 8.5 if v == 0 else 7.5)
				_template(MAPLE_TRUNK, 40, PAL_BROWN)
				# One smooth crown dome with a soft point, then tight rings of smaller
				# clumps; the second is a tall narrow one.
				_clump(16.0, 4.0, 46.0, 3.2, 0.4, 3)
				_clump(16.0, 9.0, 43.0, 6.2 if v == 0 else 5.2, 0.2, 6, 0.55)
				var w := 1.0 if v == 0 else 0.72
				_rings(16.0, [[13.0, 8.0 * w, 2.0, 4], [18.0, 10.5 * w, 2.5, 5], [23.0, 11.5 * w, 2.5, 6 if v == 0 else 5], [28.0, 11.5 * w, 2.5, 6 if v == 0 else 5], [33.0, 10.0 * w, 2.5, 5 if v == 0 else 4], [37.0, 7.0 * w, 2.0, 4 if v == 0 else 3]], 3.8, 4.6, 40.0, 5.0)
				top_y = 3.0; bot_y = 40.0
			_render(ramp, 0.0, 44.0, 4.6, 0.2, 3.0, 3.0)
			_tuck(PAL_BROWN)
		"birch":
			whole_sway = true
			# v0 single stem, v1 twin stems, v2 young and slim.
			_shadow(16, 47.0, 13.0 if v != 2 else 10.0, 7.0 if v != 2 else 5.5)
			if v == 1: _birch_twin(17, 43)
			else: _birch_body(8 if v == 0 else 14, 43)
			_template(BIRCH_ROOTS, 44, PAL_BIRCH)
			var sprays := 7 if v != 2 else 6
			var y0 := 6.0 if v != 2 else 12.0
			var wide := 6.0 if v == 0 else 7.5 if v == 1 else 3.6
			for k in sprays:
				var y := y0 + k * 4.6
				var hw := 4.0 + sin(float(k) / sprays * PI) * wide
				if v == 2: hw = 2.8 + sin(float(k) / sprays * PI) * wide
				for side in [-1, 1]:
					var n := 2 if hw < 7.0 else 3
					var cx := 16.0
					if v == 1: cx = 16.0 + side * clampf((43.0 - y) * 0.16, 0.0, 4.5) * 0.8
					if side == -1 and (k % 3 != 1 or v == 1):
						_clump(16.0 + rng.randf_range(-1.0, 1.0), y + 1.0, (50.0 - y) * 0.9 + 4.0, rng.randf_range(2.3, 3.0), 0.2, 3, 0.55)
					for j in n:
						var x: float = cx + side * (1.5 + (j + 0.5) / n * hw)
						var droop := (j + 0.5) / n * 2.0
						if rng.randf() < 0.18 and j > 0: continue
						_clump(x + rng.randf_range(-0.7, 0.7), y + droop, (50.0 - y) * 0.9 + 3.0 - j, rng.randf_range(2.1, 2.9), 0.2, 3, 0.55)
			if v == 1:
				_clump(11.5, y0 - 0.5, 50.0, 2.6, 0.4, 3); _clump(20.5, y0 + 0.5, 50.0, 2.6, 0.4, 3)
			else:
				_clump(16.0, y0 - 1.5, 50.0, 2.6, 0.4, 3)
			top_y = y0 - 2.0; bot_y = 40.0
			_render(ramp, 0.0, 46.0, 4.4, -0.3, 3.6, 2.6, 1)
			_tuck(PAL_BIRCH)
		"spruce":
			whole_sway = true
			# v0 standard, v1 tall and slim, v2 short and bushy.
			_shadow(16, 46.5, 14.0 if v != 1 else 11.0, 7.5 if v != 1 else 6.0)
			_template(SPRUCE_TRUNK, 44, PAL_SPRUCE)
			ring_bunches = 2
			var top := 4.0 if v != 2 else 14.0
			_clump(16.0, top + 0.5, 60.0, 2.4, 0.4, 1)
			var tiers := 8 if v == 0 else 10 if v == 1 else 6
			var spread := 11.0 if v == 0 else 8.0 if v == 1 else 12.5
			var rings := []
			for k in tiers:
				var f := float(k + 1) / tiers
				var hw := 1.5 + f * spread
				var n := maxi(2, int(round(hw / 1.9)) + 1)
				rings.append([top + f * (39.0 - top), hw, 1.2 + f * 2.2, n])
			for k in rings.size():
				var rg: Array = rings[k]
				var n: int = rg[3]
				var z0 := 60.0 - (k + 1) * 5.0
				_clump(16.0, rg[0] - 2.0, z0 - 6.0, rg[1] * 0.6 + 1.5, -1.5, 0)   # inner filler
				for j in n:
					var th := (j + 0.5) / n * PI
					var c := cos(th)
					var x: float = 16.0 - rg[1] * c
					var y: float = rg[0] + rg[2] * 0.5 * sin(th) + absf(c) * absf(c) * 2.6
					var r := rng.randf_range(2.2, 2.9) * (0.85 if absf(c) > 0.8 else 1.0)
					_clump(x, y, z0 + sin(th) * 2.0, r, 0.0, 2, 0.45)
			top_y = top - 1.0; bot_y = 44.0
			_render(ramp, 0.0, 60.0, 3.4, 1.4, 4.4, 3.8)
			_tuck(PAL_SPRUCE)

## Young trees: one tile, 16x32, for single trees that stand on their own.
const SMALL_TRUNK := ["oqsrqo", "oqsrqo", "oqqssqqo", "oo.oqqo.oo", "...oooo..."]
const SMALL_SPRUCE := ["oqsqo.", "oqssqo", "o.oqqo.o", "..oooo.."]
const SMALL_BIRCH_ROOTS := ["owwgdo", "o.owgdo.o", "...ooo..."]

func _young(kind: String, v: int, season: String) -> void:
	_reset()
	whole_sway = true   # small trees bend from the foot
	var key := kind if season == "summer" else kind + "_" + season
	if not RAMP.has(key): key = kind
	var ramp: Array = RAMP[key]
	var s := 1.0 if v == 0 else -1.0
	match kind:
		"oak":
			_shadow(8, 28.5, 7.5, 3.4)
			_template(SMALL_TRUNK, 23, PAL_BROWN, 8)
			ring_bunches = 1
			_clump(8.0 - s * 0.8, 8.5, 32.0, 5.6, 0.25, 2, 0.4)
			_clump(8.0 + s * 2.6, 6.5, 31.0, 3.6, 0.25, 2, 0.4)
			_rings(8.0, [[12.5, 4.4, 1.5, 3], [17.0, 4.8, 1.5, 3], [21.0, 3.4, 1.2, 2]], 2.9, 3.4, 30.0, 4.0)
			top_y = 2.0; bot_y = 23.0
			_render(ramp, 0.0, 34.0, 4.4, 1.2, 2.8, 3.0)
			_tuck(PAL_BROWN)
		"maple":
			_shadow(8, 28.5, 7.5, 3.4)
			_template(SMALL_TRUNK, 23, PAL_BROWN, 8)
			ring_bunches = 3
			_clump(8.0, 2.8, 36.0, 2.2, 0.4, 2)
			_clump(8.0, 7.0, 34.0, 4.3, 0.2, 4, 0.55)
			_rings(8.0, [[10.0, 3.8 + s * 0.3, 1.2, 3], [14.0, 4.8, 1.5, 3], [18.0, 4.6, 1.5, 3], [21.5, 3.2, 1.0, 2]], 2.4, 3.0, 32.0, 4.0)
			top_y = 1.0; bot_y = 23.0
			_render(ramp, 0.0, 36.0, 4.6, 0.2, 3.0, 3.0)
			_tuck(PAL_BROWN)
		"birch":
			_shadow(8, 28.5, 6.5, 3.0)
			for y in range(6, 27):
				var row := "owgdo"
				if y in [9, 15, 21]: row = "okgdo"
				elif y in [12, 18, 24]: row = "owgkk"
				_template([row], y, PAL_BIRCH, 8)
			_template(SMALL_BIRCH_ROOTS, 27, PAL_BIRCH, 8)
			for k in 5:
				var y := 3.0 + k * 3.8
				var hw := 1.8 + sin(float(k) / 5.0 * PI) * (3.6 if v == 0 else 3.0)
				for side in [-1, 1]:
					for j in 2:
						if rng.randf() < 0.15 and j > 0: continue
						var x: float = 8.0 + side * (1.0 + (j + 0.5) / 2.0 * hw)
						_clump(x + rng.randf_range(-0.5, 0.5), y + j * 1.2, (30.0 - y) + 2.0 - j, rng.randf_range(1.6, 2.2), 0.2, 2, 0.5)
				if k % 2 == 0: _clump(8.0, y + 0.8, (30.0 - y) + 3.0, 1.9, 0.2, 2, 0.5)
			_clump(8.0, 2.0, 34.0, 1.9, 0.4, 2)
			top_y = 1.0; bot_y = 22.0
			_render(ramp, 0.0, 34.0, 4.4, -0.3, 3.6, 2.6, 1)
			_tuck(PAL_BIRCH)
		"spruce":
			_shadow(8, 28.5, 7.0, 3.2)
			_template(SMALL_SPRUCE, 25, PAL_SPRUCE, 8)
			_clump(8.0, 2.0, 40.0, 1.7, 0.4, 1)
			var tiers := 6 if v == 0 else 5
			for k in tiers:
				var f := float(k + 1) / tiers
				var hw := 0.8 + f * (5.6 if v == 0 else 6.2)
				var yk := 2.0 + f * 21.0
				var n := maxi(2, int(round(hw / 1.5)) + 1)
				var z0 := 40.0 - (k + 1) * 4.0
				_clump(8.0, yk - 1.5, z0 - 4.0, hw * 0.6 + 1.0, -1.5, 0)
				for j in n:
					var th := (j + 0.5) / n * PI
					var c := cos(th)
					_clump(8.0 - hw * c, yk + 0.6 * sin(th) + c * c * 1.8, z0 + sin(th) * 1.5, rng.randf_range(1.6, 2.1), 0.0, 1, 0.45)
			top_y = 1.0; bot_y = 26.0
			_render(ramp, 0.0, 40.0, 3.4, 1.4, 4.4, 3.8)
			_tuck(PAL_SPRUCE)

## Cherry blossom tree (32x40, one cell), after the pixel cherry trees the
## user picked: a thick trunk forking into dark branches that spread up and
## out, carrying separate fluffy puffs of pale blossom; the branches show
## below the crown and as twigs in its shaded gaps.  v0 broad umbrella, v1
## a curving, leaning trunk with a lopsided crown.  Autumn leaves go
## orange-red; winter keeps a dusky crown under snow like the other trees.
const PAL_CHERRY := {"o": "34201c", "q": "54362a", "s": "74503a", "r": "92684a"}
const PETALS := ["f2b8ca", "f9d2de", "fde8ee"]
## Limbs: [points..., foot width, tip width]; the first is the trunk.
const CHERRY_LIMBS := [
	[[Vector2(16, 37), Vector2(16, 31), Vector2(15.5, 26)], 3.2, 2.0],
	[[Vector2(15.5, 26), Vector2(11, 21), Vector2(6, 14)], 1.7, 0.7],
	[[Vector2(15.5, 26), Vector2(21, 21), Vector2(26, 14)], 1.7, 0.7],
	[[Vector2(15.5, 26), Vector2(16.5, 18), Vector2(15, 9)], 1.3, 0.6],
	[[Vector2(12, 22), Vector2(9, 19), Vector2(10, 10)], 0.9, 0.5],
	[[Vector2(20, 22), Vector2(23, 19), Vector2(21, 9)], 0.9, 0.5],
]
const CHERRY_PUFFS := [[5.5, 15.5, 4.6, 35.0], [26.5, 15.0, 4.6, 35.0], [15.5, 6.0, 5.2, 41.0], [9.0, 9.5, 4.8, 39.0], [22.5, 9.0, 4.8, 39.0], [11.5, 17.0, 4.4, 33.0], [20.5, 17.5, 4.4, 33.0], [16.0, 13.0, 5.0, 37.0]]
const CHERRY_LIMBS2 := [
	[[Vector2(17, 37), Vector2(14.5, 31), Vector2(16.5, 25), Vector2(20.5, 20)], 3.0, 1.7],
	[[Vector2(20.5, 20), Vector2(24, 16), Vector2(27, 12)], 1.2, 0.6],
	[[Vector2(17, 24), Vector2(12, 19), Vector2(6, 14)], 1.3, 0.6],
	[[Vector2(20.5, 20), Vector2(19.5, 14), Vector2(17, 7)], 1.1, 0.5],
	[[Vector2(13, 20), Vector2(11, 14)], 0.8, 0.5],
]
const CHERRY_PUFFS2 := [[27.0, 12.5, 4.4, 36.0], [6.5, 14.5, 4.6, 34.5], [17.5, 5.5, 5.0, 41.0], [11.0, 9.0, 4.4, 38.5], [24.0, 7.0, 4.2, 39.5], [19.5, 12.5, 4.6, 37.0], [12.5, 16.5, 4.0, 33.0], [24.5, 16.5, 3.8, 33.5]]
var twig_px := {}

func _limb(pts: Array, w0: float, w1: float) -> void:
	var total := 0.0
	for k in pts.size() - 1: total += (pts[k + 1] - pts[k]).length()
	var run := 0.0
	for k in pts.size() - 1:
		var a: Vector2 = pts[k]; var b: Vector2 = pts[k + 1]
		var seg := (b - a).length()
		var n := int(seg * 4.0) + 1
		for m in n + 1:
			var t := float(m) / n
			var p := a.lerp(b, t)
			var r := lerpf(w0, w1, (run + seg * t) / total)
			for y in range(int(p.y - r) - 1, int(p.y + r) + 2):
				for x in range(int(p.x - r) - 1, int(p.x + r) + 2):
					if not _in(x, y): continue
					var d := Vector2(x + 0.5, y + 0.5) - p
					if d.length() > r: continue
					var u := d.x / maxf(r, 0.5)
					var tn := 2
					if u < -0.35: tn = 3
					if u > 0.35: tn = 1
					if d.length() > r - 0.6: tn = 0
					var q := Vector2i(x, y)
					# Keep the darkest outline where limbs cross.
					if trunk_px.has(q) and int(trunk_px[q]) != 0 and tn == 0: continue
					trunk_px[q] = tn; twig_px[q] = tn
					img.set_pixel(x, y, _c(PAL_CHERRY[["o", "q", "s", "r"][tn]]))
		run += seg

func _cherry(v: int, season: String) -> void:
	_reset()
	twig_px.clear()
	whole_sway = true
	var key := "cherry" if season == "summer" else "cherry_" + season
	var ramp: Array = RAMP[key]
	_shadow(16, 36.0, 12.0 if v == 0 else 10.5, 3.6)
	for lm: Array in (CHERRY_LIMBS if v == 0 else CHERRY_LIMBS2):
		_limb(lm[0], lm[1], lm[2])
	# Each puff is a loose cluster of small blossom bunches, not one round
	# dome, so the crown reads as massed flowers instead of bubbles.
	for pf: Array in (CHERRY_PUFFS if v == 0 else CHERRY_PUFFS2):
		var r: float = pf[2] + 0.6
		cl.append([pf[0], pf[1] + 0.6, pf[3] - 1.2, r * 0.8, 0.2])
		for k in 11:
			var a := rng.randf_range(-PI, PI)
			var d := r * sqrt(rng.randf()) * 0.85
			var br := r * rng.randf_range(0.3, 0.44)
			cl.append([pf[0] + cos(a) * d, pf[1] + sin(a) * d * 0.85, pf[3] + rng.randf_range(-0.6, 1.0) - d * 0.25, br, 0.2 + rng.randf_range(-0.15, 0.15)])
	top_y = 0.0; bot_y = 23.0
	_render(ramp, 20.0, 46.0, 3.0, 2.4, 2.4, 1.4, 1, false, 0.22)
	# Speckle: single flowers lighter or deeper than their neighbours, so the
	# shading breaks up like blossom rather than smooth shiny balls.
	for y in H:
		for x in W:
			var i := y * W + x
			if depth[i] < -1e8 or twig_px.has(Vector2i(x, y)): continue
			var c := img.get_pixel(x, y)
			if c.a < 0.5: continue
			var ti := ramp.find(c.to_html(false))
			if ti < 2 or ti > 7: continue
			var hv := _h(x, y, 41 + v)
			if hv < 0.14: img.set_pixel(x, y, _c(ramp[ti + 1]))
			elif hv > 0.9: img.set_pixel(x, y, _c(ramp[ti - 1]))
	# Twigs show through the shaded side of the puffs.
	for q: Vector2i in twig_px.keys():
		var i := q.y * W + q.x
		if depth[i] > -1e8 and (nrm[i] as Vector3).dot(L) < -0.05 and _h(q.x, q.y, 23) < 0.8:
			img.set_pixel(q.x, q.y, _c(PAL_CHERRY["o" if int(twig_px[q]) < 2 else "q"]))
	if season == "summer":
		# Single bright blossoms dotted on the lit side of the crown...
		for k in 16:
			var x := rng.randi_range(2, W - 3); var y := rng.randi_range(2, 20)
			if depth[y * W + x] > -1e8 and (nrm[y * W + x] as Vector3).dot(L) > 0.25:
				img.set_pixel(x, y, _c(PETALS[2]))
		# ...and a few fallen petals on the ground around the foot.
		for k in 5:
			var a := rng.randf() * TAU; var r := rng.randf_range(5.0, 11.0)
			var x := int(16 + cos(a) * r); var y := int(36.0 + sin(a) * r * 0.32)
			if _in(x, y) and img.get_pixel(x, y).a < 0.5:
				img.set_pixel(x, y, _c(PETALS[rng.randi_range(0, 1)]))

## Coconut palm, seen from the same raised camera as the other trees: a
## banded trunk curving up to a crown of fronds that spread out on all sides.
## Each frond is modelled as a leaf in 3D (arching up from the crown, then
## drooping, its two halves sloping down from the midrib, notched into
## leaflets) and written into the same depth/normal buffers the leaf clumps
## use, so it is lit, shaded, shadowed and outlined exactly like them: fronds
## at the back are lower and darker, front ones hang over the trunk.
const PALM_BARK := ["3a2418", "5e3c22", "7e542e", "9c6c3c", "b88a52"]
const NUTS := ["2e1c0c", "4a2e12", "6e4a22", "94683a"]
## Bundles: green coconuts, orange dates, and the stalks that carry them.
const FRUIT_COCO := ["3a2a08", "6a5012", "a07c20", "d0a832", "f2d45a"]
const FRUIT_DATE := ["4a1806", "7e2c0c", "b44a14", "e07424", "f8a844"]
const STALK := ["5a3a14", "946428", "c8963e"]
const PALM_LOOK := [
	# lean, crown y, fronds, reach, droop, coconuts, bundles (1 coconut bunch, 2 dates)
	[3.0, 14.0, 7, 13.5, 9.0, 3, 0],
	[-3.0, 12.0, 6, 13.0, 10.0, 2, 0],
	[1.0, 20.0, 7, 11.0, 7.0, 0, 0],
	[6.0, 15.0, 8, 13.0, 9.5, 4, 0],
	[2.0, 14.0, 7, 13.0, 9.0, 0, 1],
	[-1.5, 12.0, 9, 13.5, 9.5, 0, 2],
]

func _palm_frond(c: Vector2, a: float, reach: float, rise: float, droop: float, width: float, tt: float) -> void:
	var steps := int(reach * 6.0)
	frond_n += 1
	var across := Vector3(-sin(a), cos(a), 0.0)
	for k in steps + 1:
		var t := float(k) / steps
		var g := Vector3(cos(a), sin(a), 0.0) * reach * t
		var z := rise * sin(t * PI * 0.8) - droop * t * t
		var dz := rise * PI * 0.8 * cos(t * PI * 0.8) - 2.0 * droop * t
		var tan3 := Vector3(cos(a) * reach, sin(a) * reach, dz).normalized()
		var n0 := tan3.cross(across).normalized()
		if n0.z < 0.0: n0 = -n0
		var w := width * pow(sin(PI * clampf(0.06 + t * 0.94, 0.0, 1.0)), 0.6)
		# Leaflets: the edge is cut back in short notches toward the tip.
		var cut := fmod(t * reach / 1.4, 1.0) < 0.3 and t > 0.2
		var sx := -w
		while sx <= w:
			var side := signf(sx)
			if cut and absf(sx) > w * 0.55:
				sx += 0.3
				continue
			var q := g + across * sx + Vector3(0, 0, z - absf(sx) * 0.5)
			var nn := (n0 + across * side * 0.5 * minf(1.0, absf(sx) / maxf(w, 0.01))).normalized()
			var px := int(floor(c.x + q.x)); var py := int(floor(c.y + q.y * 0.55 - q.z))
			if _in(px, py):
				var d := 40.0 + crown_bias + q.z + q.y * 0.45
				var i := py * W + px
				if d > depth[i]:
					depth[i] = d
					# World normal (x, south, up) to the clumps' screen frame.
					nrm[i] = Vector3(nn.x, nn.y * 0.45 - nn.z * 0.75, nn.z * 0.7 + nn.y * 0.55).normalized()
					tint[i] = tt + (0.35 if absf(sx) < 0.4 else 0.0)
					fid[i] = frond_n
					fback[i] = 1 if frond_back else 0
			sx += 0.3

## Where a frond passes in front of another, the leaf behind gets a soft
## edge two tones darker, so neighbouring fronds read apart.
func _frond_edges(ramp: Array) -> void:
	var cols: Array = []
	for hx: String in ramp: cols.append(_c(hx))
	var dark: Array = []
	for y in H:
		for x in W:
			var i := y * W + x
			if fid[i] < 0 or img.get_pixel(x, y).a < 0.5: continue
			for o: Vector2i in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]:
				if not _in(x + o.x, y + o.y): continue
				var j := (y + o.y) * W + x + o.x
				if fid[j] >= 0 and fid[j] != fid[i] and depth[j] > depth[i] + 0.6:
					dark.append(Vector2i(x, y)); break
	for p: Vector2i in dark:
		var col := img.get_pixel(p.x, p.y)
		var best := 0; var bd := 9.0
		for k in cols.size():
			var cc: Color = cols[k]
			var d := absf(cc.r - col.r) + absf(cc.g - col.g) + absf(cc.b - col.b)
			if d < bd: bd = d; best = k
		if bd > 0.12: continue   # not a leaf tone (outline, fruit)
		img.set_pixel(p.x, p.y, cols[maxi(best - 2, 1)])

## Palm clumps: several stems from one foot, splaying apart as they rise.
## Each stem: [foot offset, lean, crown y, fronds, reach, droop, coconuts,
## depth bias (crowns lower on the screen are nearer the camera)].
const PALM_CLUMPS := [
	[[-1.0, -11.0, 13.0, 7, 12.5, 9.0, 2, 0.0], [1.0, 11.5, 18.0, 7, 12.0, 9.0, 2, 1.5]],
	[[0.0, 1.5, 9.0, 7, 12.0, 8.5, 3, -1.5], [-1.5, -14.0, 19.0, 7, 11.5, 8.5, 0, 1.0], [1.5, 14.0, 22.0, 7, 11.5, 9.0, 2, 2.0]],
]
var crown_bias := 0.0

func _palm(v: int, season: String) -> void:
	var stems: Array = []
	if v < PALM_LOOK.size():
		W = 32; H = 40
		var lk: Array = PALM_LOOK[v]
		stems.append([0.0, lk[0], lk[1], lk[2], lk[3], lk[4], lk[5], 0.0, lk[6]])
	else:
		W = 64; H = 48
		for st: Array in PALM_CLUMPS[v - PALM_LOOK.size()]:
			stems.append(st + [0])
	_reset()
	# Palm wood is stiff: only the fronds move, but the short young palm bends.
	whole_sway = v == 2
	var key := "palm_winter" if season == "winter" else "palm"
	var ramp: Array = RAMP[key]
	var base_y := H - 3
	var foot := W * 0.5 - float(stems[0][1]) * 0.45 if stems.size() == 1 else W * 0.5
	var spread := 0.0
	for st: Array in stems: spread = maxf(spread, absf(float(st[1])))
	_shadow(W * 0.5 + (float(stems[0][1]) * 0.05 if stems.size() == 1 else 0.0), H - 2.5, 10.5 + spread * 0.6 * float(stems.size() > 1), 3.4)
	stems.sort_custom(func(p: Array, q: Array) -> bool: return float(p[7]) < float(q[7]))
	var dy := float(H - 40)
	var fw := 2.3 if stems.size() == 1 else 2.0
	# Trunks: stacked bands, lit on the left, wider at the foot.
	for st: Array in stems:
		var bx: float = foot + float(st[0])
		var lean: float = st[1]; var cy: float = float(st[2]) + dy
		for y in range(int(cy) + 1, base_y + 1):
			var f := float(base_y - y) / (base_y - cy)
			var cx := bx + lean * f * f
			var half := lerpf(2.4 if stems.size() == 1 else 2.0, 1.4, f) + (0.8 if y >= base_y - 1 else 0.0)
			var band := (base_y - y + v + int(st[0] * 3.0)) % 3
			for x in W:
				var px := x + 0.5
				var u := (px - (cx - half)) / (half * 2.0)
				if u < -0.05 or u > 1.05: continue
				var tn := 3 if u < 0.45 else 2
				if u < 0.22: tn = 4
				if band == 0: tn = mini(tn + 1, 4) if u < 0.7 else 2
				if band == 2: tn = maxi(tn - 1, 1)
				if u < 0.1 or u > 0.9: tn = 0
				img.set_pixel(x, y, _c(PALM_BARK[tn]))
				trunk_px[Vector2i(x, y)] = tn
	# Crowns, all into one depth buffer so they overlap and shade each other.
	_clear_buffers()
	var hearts: Array = []
	for st: Array in stems:
		crown_bias = st[7]
		var c := Vector2(foot + float(st[0]) + float(st[1]) + 0.5, float(st[2]) + dy + 0.5)
		hearts.append([c, st])
		var n: int = st[3]
		for i in n:
			var a := float(i) / n * TAU + rng.randf_range(-0.2, 0.2) + 0.3
			var back := sin(a) < -0.3
			var front := sin(a) > 0.3
			var reach: float = float(st[4]) * rng.randf_range(0.88, 1.08) * (0.85 if front else 1.0)
			# Back fronds stand up behind the crown; front ones hang toward the viewer.
			var droop: float = float(st[5]) * rng.randf_range(0.85, 1.1) * (0.4 if back else 1.15 if front else 1.0)
			var rise := rng.randf_range(4.0, 5.0) if back else rng.randf_range(2.0, 3.0)
			if int(st[8]) > 0 and front:
				# Fruit palms: front fronds lift so the bunch shows beneath them.
				droop *= 0.5; reach *= 0.85
			if stems.size() > 1:
				# In a clump each crown fans away from the others: fronds toward
				# the clump stay short and upright, outer ones reach and droop.
				var outward := cos(a) * signf(float(st[1]) + 0.01)
				if outward < -0.2:
					reach *= rng.randf_range(0.66, 0.8); droop *= 0.55; rise += 1.2
				elif outward > 0.3:
					reach *= 1.08; droop *= 1.15
			frond_back = back
			_palm_frond(c, a, reach, rise, droop, fw, rng.randf_range(-0.2, 0.2) - (0.4 if back else 0.0))
		# A heart of short young fronds standing up in the middle.
		frond_back = false
		for i in 3:
			var a := -PI * 0.5 + (i - 1) * 0.9
			_palm_frond(c + Vector2(0, -0.5), a, 4.5, 3.0, 1.0, 1.6, 0.3)
	crown_bias = 0.0
	var tops: float = 99.0; var bots: float = 0.0
	for h: Array in hearts:
		tops = minf(tops, (h[0] as Vector2).y); bots = maxf(bots, (h[0] as Vector2).y)
	top_y = tops - 8.0; bot_y = bots + 10.0
	_render(ramp, 28.0, 50.0, 3.0, 1.4, 4.0, 3.6, 2, true, 1.6)
	_frond_edges(ramp)
	for h: Array in hearts:
		var c: Vector2 = h[0]; var st: Array = h[1]
		var lim := 40.5 + float(st[7])
		# Coconuts tucked under the heart, hidden where a frond hangs in front.
		for k in int(st[6]):
			var nc := Vector2(c.x - 1.8 + k * 1.5, c.y + 1.5 + (k % 2) * 1.0)
			for y in range(int(nc.y) - 2, int(nc.y) + 3):
				for x in range(int(nc.x) - 2, int(nc.x) + 3):
					if not _in(x, y): continue
					var dd := Vector2(x + 0.5, y + 0.5) - nc
					if dd.length() > 1.3: continue
					if depth[y * W + x] > lim: continue
					var tn := 2 if dd.x < 0.0 and dd.y < 0.0 else 1
					if dd.length() > 0.9: tn = 0
					if dd.x < -0.2 and dd.y < -0.2 and dd.length() < 0.7: tn = 3
					img.set_pixel(x, y, _c(NUTS[tn])); trunk_px.erase(Vector2i(x, y)); fruit_px[Vector2i(x, y)] = true
		match int(st[8]):
			1:
				# A heavy bunch of ripe coconuts hanging under the heart.
				_bundle(c, c + Vector2(0.5, 6.0), FRUIT_COCO, 1.7, [Vector2(-1.7, 0), Vector2(1.7, 0),
					Vector2(-3.0, 2.4), Vector2(0, 2.2), Vector2(3.0, 2.4)])
			2:
				# Date palm: orange clusters on arching stalks either side of the trunk.
				var tear := [Vector2(-1.1, 0), Vector2(1.1, 0), Vector2(0, -1.0), Vector2(-1.6, 1.5), Vector2(0, 1.4),
					Vector2(1.6, 1.5), Vector2(-0.8, 2.9), Vector2(0.8, 2.9), Vector2(0, 4.2)]
				_bundle(c, c + Vector2(-6.0, 7.5), FRUIT_DATE, 0.8, tear)
				_bundle(c, c + Vector2(5.5, 8.0), FRUIT_DATE, 0.8, tear)
	# The crowns' shade on the trunks below them.
	for p: Vector2i in trunk_px.keys():
		if depth[p.y * W + p.x] > -1e8: continue
		for k in range(1, 5):
			if p.y - k >= 0 and depth[(p.y - k) * W + p.x] > -1e8:
				img.set_pixel(p.x, p.y, _c(PALM_BARK[maxi(0, int(trunk_px[p]) - (2 if k <= 2 else 1))]))
				break

## A fruit bundle: a stalk from the crown's heart to b, then round fruits
## packed around b, each lit at its upper left with a dark rim.  A frond
## hanging in front still covers it.
## Fruit hangs inside the crown: it shows only through gaps, or over the
## fronds standing up behind the heart, never over a frond in front.
func _bare(i: int) -> bool:
	return fid[i] < 0 or fback[i] == 1

func _bundle(c: Vector2, b: Vector2, pal: Array, r: float, spots: Array) -> void:
	var n := int((b - c).length() * 3.0)
	for k in n + 1:
		var t := float(k) / maxf(1, n)
		var p := c.lerp(b, t) + Vector2(0, -sin(t * PI) * 1.2)
		var x := int(floor(p.x)); var y := int(floor(p.y))
		if _in(x, y) and _bare(y * W + x):
			img.set_pixel(x, y, _c(STALK[1 if t < 0.6 else 0])); trunk_px.erase(Vector2i(x, y)); fruit_px[Vector2i(x, y)] = true
	# Back fruits first so the front ones overlap them.
	var order: Array = spots.duplicate()
	order.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.y < q.y)
	for o: Vector2 in order:
		var fc: Vector2 = b + o
		for y in range(int(fc.y - r) - 1, int(fc.y + r) + 2):
			for x in range(int(fc.x - r) - 1, int(fc.x + r) + 2):
				if not _in(x, y): continue
				var d := Vector2(x + 0.5, y + 0.5) - fc
				var l := d.length()
				if l > r + 0.35: continue
				if not _bare(y * W + x): continue
				var tn := 2
				if l > r - 0.15: tn = 0
				elif d.x + d.y < -0.6: tn = 4 if l < r * 0.5 else 3
				elif d.x + d.y > 0.7: tn = 1
				img.set_pixel(x, y, _c(pal[tn])); trunk_px.erase(Vector2i(x, y)); fruit_px[Vector2i(x, y)] = true
