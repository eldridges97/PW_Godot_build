extends SceneTree
## Stumps and fallen trees, modelled as simple 3D shapes and ray-marched from the
## game's top-down camera: ground (X, Y) is drawn at (X, Y - Z), so upright
## things keep their height and the viewer looks from the south and above.
## Light from the upper left casts real shadows; cut ends show growth rings;
## upward-facing bark grows moss (snow in winter).  Shades snap to Gen 4 style
## ramps.  Writes OUT_DIR/<season>/<name>.png without ground plus
## <name>_shadow.png (alpha 1 core, 0.5 edge) for bake_trees.gd.  -- OUT_DIR
var W := 16
var H := 16
var img: Image
var shadow_img: Image
var winter := false
var prims: Array = []
var seed_i := 0
var y_shift := 0.0
var max_step := 0.6
var L := Vector3(-0.5, -0.45, 0.74).normalized()
const KY := 0.62   # ground is foreshortened: screen y = KY * Y - Z


const SHADOW := ["296d51", "447664", "54917a", "5f7f76", "779c91"]
const RAMPS := {
	"bark": ["1e140e", "2a1c14", "3a2c24", "4a3020", "583820", "604028", "6e4a30", "7a5434", "8c6640"],
	"birch": ["2e2a2a", "4c4646", "7a7470", "a8a296", "cfc9bb", "ebe7dc", "faf8f0"],
	"spruce": ["24140f", "3a2420", "4a2c22", "5a3424", "6e4028", "784a30", "8a5a3a", "9e6c48"],
	"wood": ["5a3a1e", "7a5230", "8a6234", "a87a44", "c49656", "dcb070", "e8c48a", "f4dca8"],
	"wood_birch": ["6a5232", "8a6e48", "a88c60", "c8aa7a", "e0c898", "eedcb6", "f8ecd4"],
	"wood_spruce": ["6a3a1e", "8a5230", "a86a3c", "c4844c", "d8a060", "e8bc80", "f4d6a4"],
	"moss": ["163c08", "20470b", "25550d", "2d6b10", "478128", "5c953c", "6aa349", "77b055", "8ec76a"],
	"hole": ["0e0a06", "1a120c", "2a1c14", "3a2a1e"],
	"earth": ["2a1e14", "3a2a1e", "4e3a28", "64503a", "7a6448", "8e7a5a"],
	"cap": ["5a1a10", "7a2418", "a8402c", "c85438", "e06a48", "f08c68", "f8b090"],
	"cap_brown": ["3a2414", "5a3a20", "7a5430", "9a6e40", "b88a56", "d0a872", "e4c896"],
	"stem": ["8a8070", "b0a690", "d0c6ae", "e8dcc0", "f6eedc"],
	"resin": ["a85a10", "d08820", "f0b040", "f8d070"],
	"snow": ["8a9cb0", "a8bccc", "c8d8e4", "e0eaf2", "f4f8fc"],
}
## Job -> the tile name it becomes in the game.
const NAMES := {
	"stump_oak": "stump_oak1", "stump_mossy": "stump_mossy1", "stump_birch": "stump_birch1",
	"stump_spruce": "stump_spruce1", "stump_snapped": "stump_snapped1", "stump_big": "prop_stump1",
	"log_oak": "prop_log1", "log_hollow": "prop_log2", "log_birch": "prop_log3",
	"log_spruce": "prop_log4", "log_ns": "prop_log5", "log_uprooted": "prop_uprooted1",
}

func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	for season in ["summer", "winter"]:
		DirAccess.make_dir_recursive_absolute(out + "/" + season)
		winter = season == "winter"
		var only: Array = OS.get_cmdline_user_args().slice(1)
		for job in NAMES:
			if not only.is_empty() and not job in only:
				continue
			_build(job)
			for pr in prims: _to_world(pr)
			_render()
			img.save_png("%s/%s/%s.png" % [out, season, NAMES[job]])
			shadow_img.save_png("%s/%s/%s_shadow.png" % [out, season, NAMES[job]])
	quit()

# ---------------------------------------------------------------- shapes
func _cyl(a: Vector3, b: Vector3, r: float, mat: String, wood_a := false, wood_b := false, extra := {}) -> Dictionary:
	var d := {"k": "cyl", "a": a, "b": b, "r": r, "mat": mat, "wa": wood_a, "wb": wood_b, "sub": []}
	d.merge(extra)
	prims.append(d)
	return d

func _cap(a: Vector3, b: Vector3, r: float, r2: float, mat: String, extra := {}) -> Dictionary:
	var d := {"k": "cap", "a": a, "b": b, "r": r, "r2": r2, "mat": mat, "sub": []}
	d.merge(extra)
	prims.append(d)
	return d

func _dome(c: Vector3, r: float, mat: String, squash := 0.6) -> Dictionary:
	var d := {"k": "dome", "a": c, "r": r, "sq": squash, "mat": mat, "sub": []}
	prims.append(d)
	return d

func _sd_cyl(p: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var ba := b - a; var pa := p - a
	var baba := ba.dot(ba); var paba := pa.dot(ba)
	var x := (pa * baba - ba * paba).length() - r * baba
	var y := absf(paba - baba * 0.5) - baba * 0.5
	var x2 := x * x; var y2 := y * y * baba
	var d: float
	if maxf(x, y) < 0.0: d = -minf(x2, y2)
	else: d = (x2 if x > 0.0 else 0.0) + (y2 if y > 0.0 else 0.0)
	return signf(d) * sqrt(absf(d)) / baba

func _sd(pr: Dictionary, p: Vector3) -> float:
	var d: float
	match pr["k"]:
		"cyl":
			d = _sd_cyl(p, pr["a"], pr["b"], pr["r"])
		"cap":
			var a: Vector3 = pr["a"]; var ba: Vector3 = pr["b"] - a
			var h := clampf((p - a).dot(ba) / ba.dot(ba), 0.0, 1.0)
			d = (p - a - ba * h).length() - lerpf(pr["r"], pr["r2"], h)
		"dome":
			var q: Vector3 = p - pr["a"]
			q.z /= pr["sq"]
			d = maxf((q.length() - pr["r"]) * pr["sq"], -q.z - 0.3)
	for s: Dictionary in pr["sub"]:
		d = maxf(d, -_sd(s, p))
	return d

## Scene distance and the primitive that owns the surface.
func _scene(p: Vector3) -> Array:
	var best := 1e9; var bi := -1
	for i in prims.size():
		var d := _sd(prims[i], p)
		if d < best: best = d; bi = i
	return [best, bi]

func _dist(p: Vector3) -> float:
	var best := 1e9
	for pr in prims:
		best = minf(best, _sd(pr, p))
	return best

func _normal(p: Vector3) -> Vector3:
	var e := 0.08
	return Vector3(
		_dist(p + Vector3(e, 0, 0)) - _dist(p - Vector3(e, 0, 0)),
		_dist(p + Vector3(0, e, 0)) - _dist(p - Vector3(0, e, 0)),
		_dist(p + Vector3(0, 0, e)) - _dist(p - Vector3(0, 0, e))).normalized()

func _h(a: int, b: int, s: int) -> float: return float(hash([a, b, s, seed_i]) % 1000) / 1000.0
func _n1(x: float, s: int) -> float:
	var i := int(floor(x)); var f := x - i
	f = f * f * (3.0 - 2.0 * f)
	return lerpf(_h(i, 0, s), _h(i + 1, 0, s), f)

## Shapes are placed with screen-space y for the ground; turn that into world Y.
func _to_world(pr: Dictionary) -> void:
	for k in ["a", "b"]:
		if pr.has(k):
			var v: Vector3 = pr[k]
			pr[k] = Vector3(v.x, (v.y + y_shift) / KY, v.z)
	for sub: Dictionary in pr["sub"]: _to_world(sub)

# ---------------------------------------------------------------- render
func _render() -> void:
	img = Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	shadow_img = Image.create(W, H, false, Image.FORMAT_RGBA8)
	shadow_img.fill(Color(0, 0, 0, 0))
	var ramp_of := {}; var idx := {}
	for sy in H:
		for sx in W:
			var px := sx + 0.5; var py := sy + 0.5
			# March from the camera side (large t) down to the ground (t = 0).
			var t := 26.0; var hit := false
			while t > 0.0:
				var p := Vector3(px, (py + t) / KY, t)
				var d := _dist(p) * KY
				if d < 0.0:
					hit = true
					break
				t -= maxf(0.12, minf(d * 0.7, max_step))
			if hit:
				# Refine the surface between t and t + step.
				var lo := t; var hi := t + max_step
				for k in 8:
					var mid := (lo + hi) * 0.5
					if _dist(Vector3(px, (py + mid) / KY, mid)) < 0.0: lo = mid
					else: hi = mid
				var p := Vector3(px, (py + lo) / KY, lo)
				var res := _shade(p)
				ramp_of[Vector2i(sx, sy)] = res[0]; idx[Vector2i(sx, sy)] = res[1]
			else:
				var g := Vector3(px, py / KY, 0.0)
				var sh := _ground_shadow(g)
				if sh >= 0:
					shadow_img.set_pixel(sx, sy, Color(0, 0, 0, 0.5 if sh == 2 else 1.0))
	# Outline: darkest underneath and on the shaded side, softer on the lit side.
	for key: Vector2i in idx.keys():
		var ramp: Array = RAMPS[ramp_of[key]]
		var i: int = idx[key]
		var dn := not idx.has(key + Vector2i(0, 1)); var rt := not idx.has(key + Vector2i(1, 0))
		var up := not idx.has(key + Vector2i(0, -1)); var lf := not idx.has(key + Vector2i(-1, 0))
		if dn or rt: i = 0 if not ramp_of[key] in ["birch", "snow"] else 1
		elif up or lf: i = maxi(0, i - 2)
		img.set_pixel(key.x, key.y, Color.html(ramp[clampi(i, 0, ramp.size() - 1)]))

func _shadowed(p: Vector3, n: Vector3) -> float:
	var q := p + n * 0.35
	var t := 0.3
	while t < 16.0:
		var d := _dist(q + L * t)
		if d < 0.02: return 1.0
		t += maxf(0.15, d * 0.8)
	return 0.0

## -1: plain ground.  0: contact shade, 1: cast shadow, 2: shadow edge.
func _ground_shadow(g: Vector3) -> int:
	var d0 := _dist(g + Vector3(0, 0, 0.4))
	if d0 < 0.6: return 0
	var t := 0.2; var mind := 1e9
	while t < 18.0:
		var d := _dist(g + L * t)
		if d < 0.02: return 1
		mind = minf(mind, d / t)
		t += maxf(0.15, d * 0.8)
	if d0 < 1.4: return 1
	if mind < 0.06 and (int(g.x) + int(g.y)) % 2 == 0: return 2
	return -1

func _shade(p: Vector3) -> Array:
	var sc := _scene(p)
	var pr: Dictionary = prims[sc[1]]
	var n := _normal(p)
	var mat: String = pr["mat"]
	var lam := n.dot(L)
	var sh := _shadowed(p, n)
	# Ambient occlusion from how close other surfaces are.
	var ao := 0.0
	for k in [0.6, 1.3, 2.2]:
		ao += maxf(0.0, k - _dist(p + n * k)) / k
	ao = clampf(ao / 2.0, 0.0, 1.0)
	var tex := 0.0
	var hole := false
	for s: Dictionary in pr["sub"]:
		if -_sd(s, p) > _sd_raw(pr, p) - 0.05: hole = true
	if pr["k"] == "cyl" or pr["k"] == "cap":
		var a: Vector3 = pr["a"]; var b: Vector3 = pr["b"]
		var ln := (b - a).length(); var u := (b - a) / ln
		var hh := (p - a).dot(u)
		var rv := (p - a) - u * hh
		var rho := rv.length()
		var e1 := u.cross(Vector3(0, 0, 1))
		if e1.length() < 0.1: e1 = Vector3(1, 0, 0)
		e1 = e1.normalized(); var e2 := u.cross(e1)
		var th := atan2(rv.dot(e2), rv.dot(e1)) / TAU + 0.5
		var r: float = pr["r"]
		var on_face: bool = pr["k"] == "cyl" and ((pr["wb"] and hh > ln - 0.3) or (pr["wa"] and hh < 0.3)) and rho < r - 0.55
		if hole:
			mat = "hole"
			tex = -0.15
		elif on_face:
			mat = "wood" if mat == "bark" else "wood_birch" if mat == "birch" else "wood_spruce"
			var q := rho / r
			var ring := fmod(q * (3.2 + r * 0.25) + _n1(th * 6.0, 5) * 0.35, 1.0)
			tex = 0.12 - q * 0.08
			if ring < 0.22: tex -= 0.2
			if q < 0.15: tex -= 0.2
			# Radial drying cracks.
			if fmod(th * 3.0 + 0.1, 1.0) < 0.05 and q > 0.2 and q < 0.85: tex -= 0.3
			if pr.has("resin") and q > 0.35 and q < 0.6 and th > 0.15 and th < 0.25: mat = "resin"; tex = 0.1
			lam = maxf(lam, 0.55)   # faces are flat and catch the light evenly
		elif mat == "bark" or mat == "spruce":
			# Furrows run along the trunk, wandering a little.
			var f := fmod(th * (7.0 + r) + _n1(hh * 0.5, 9) * 0.8, 1.0)
			if f < 0.28: tex -= 0.22
			elif f < 0.4: tex += 0.06
			tex += (_n1(hh * 1.3 + th * 20.0, 11) - 0.5) * 0.12
		elif mat == "birch":
			# Black lenticels: short dashes across the bark.
			var band := fmod(hh * 0.55 + _n1(th * 5.0, 13) * 0.6, 1.0)
			if band < 0.12 and fmod(th * 2.0 + hh * 0.13, 1.0) < 0.45: tex -= 0.6
			if pr.has("peel") and fmod(th * 3.0, 1.0) < 0.12 and band > 0.4 and band < 0.6: tex -= 0.25
		# Moss on upward-facing bark.
		if not hole and not on_face and pr.get("moss", 0.0) > 0.0 and n.z > 0.35:
			var m := _n1(p.x * 0.6 + p.y * 0.25, 21) * 0.7 + _n1(p.y * 0.7 - p.x * 0.2, 23) * 0.5
			var thr := 1.05 - float(pr["moss"]) * (0.4 + n.z * 0.5)
			if m > thr:
				mat = "moss"
				tex = -0.22 + (n.z - 0.6) * 0.25 + (_h(int(p.x), int(p.y * 2.0), 41) - 0.5) * 0.12
				if m < thr + 0.06: tex -= 0.15   # cushion edge
	elif mat == "cap" or mat == "cap_brown":
		if _h(int(p.x * 2.0), int(p.y * 2.0 + p.z * 2.0), 31) < 0.12 and mat == "cap": mat = "stem"; tex = 0.2
	var snow_odds := 0.92 + n.z * 0.1
	if winter and n.z > 0.5 and mat != "hole" and _h(int(p.x * 2.0), int(p.y * 2.0), 61) < snow_odds:
		mat = "snow"; tex = 0.05
	var ramp: Array = RAMPS[mat]
	var v := 0.5 + lam * 0.55 + tex - sh * 0.3 - ao * 0.25
	if mat == "hole": v = 0.2 + lam * 0.25 - ao * 0.3 - sh * 0.2
	if mat == "earth": v = 0.55 + lam * 0.35 + (_h(int(p.x * 1.5), int(p.z * 1.5), 51) - 0.5) * 0.3 - sh * 0.15 - ao * 0.2
	var i := clampi(int(round(clampf(v, 0.0, 1.0) * (ramp.size() - 1))), 0, ramp.size() - 1)
	return [mat, i]

func _sd_raw(pr: Dictionary, p: Vector3) -> float:
	var copy := pr.duplicate(); copy["sub"] = []
	return _sd(copy, p)

# ---------------------------------------------------------------- objects
func _roots(c: Vector3, r: float, mat: String, angles: Array, reach: float, moss := 0.0) -> void:
	for a: float in angles:
		var d := Vector3(cos(a), sin(a), 0)
		_cap(c + d * (r * 0.6) + Vector3(0, 0, 1.8), c + d * (r + reach) + Vector3(0, 0, -0.3), 1.7, 0.6, mat, {"moss": moss})

func _mushroom(x: float, y: float, z: float, s: float, mat := "cap") -> void:
	_cap(Vector3(x, y, z), Vector3(x, y, z + s * 1.4), s * 0.45, s * 0.4, "stem")
	_dome(Vector3(x, y, z + s * 1.4), s, mat, 0.55)

func _build(job: String) -> void:
	prims.clear()
	seed_i = hash(job) % 1000
	y_shift = 0.0
	max_step = 0.6
	if job.begins_with("log_") and job != "log_uprooted": y_shift = 6.0
	if job == "log_uprooted": y_shift = 4.0
	match job:
		"stump_oak":
			W = 16; H = 18
			var c := Vector3(8, 13, 0)
			_cyl(c + Vector3(0, 0, -1), c + Vector3(0, 0, 5.5), 5.2, "bark", false, true, {"moss": 0.3})
			_roots(c, 5.2, "bark", [PI * 0.85, PI * 0.15, PI * 0.5, PI * 0.62, -PI * 0.75, -PI * 0.2], 2.4, 0.3)
		"stump_mossy":
			W = 16; H = 18
			var c := Vector3(8, 13, 0)
			var st := _cyl(c + Vector3(0, 0, -1), c + Vector3(0, 0, 4.6), 5.4, "bark", false, true, {"moss": 0.8})
			st["sub"].append({"k": "cyl", "a": c + Vector3(0, 0, 1.2), "b": c + Vector3(0, 0, 6.0), "r": 3.5, "sub": []})
			_roots(c, 5.4, "bark", [PI * 0.9, PI * 0.1, PI * 0.45, -PI * 0.6], 2.2, 1.0)
			_mushroom(13.4, 15.2, 0.0, 1.8)
			_mushroom(15.0, 13.2, 0.0, 1.3)
			_mushroom(2.6, 15.6, 0.0, 1.3, "cap_brown")
		"stump_birch":
			W = 16; H = 18
			var c := Vector3(8, 13, 0)
			_cyl(c + Vector3(0, 0, -1), c + Vector3(0, 0, 6.5), 4.2, "birch", false, true, {"peel": true})
			_roots(c, 4.2, "birch", [PI * 0.8, PI * 0.25, -PI * 0.5], 1.6)
		"stump_spruce":
			W = 16; H = 18
			var c := Vector3(8, 13, 0)
			_cyl(c + Vector3(0, 0, -1), c + Vector3(0, 0, 4.8), 4.8, "spruce", false, true, {"resin": true, "moss": 0.15})
			_roots(c, 4.8, "spruce", [PI * 0.75, PI * 0.3, PI * 0.52, -PI * 0.85, -PI * 0.15], 2.0)
		"stump_snapped":
			W = 16; H = 24
			var c := Vector3(8, 19, 0)
			_cyl(c + Vector3(0, 0, -1), c + Vector3(0, 0, 6.5), 4.6, "bark", false, false, {"moss": 0.25})
			# Splintered break: jagged spikes of torn wood round the rim.
			for i in 9:
				var a := float(i) / 9.0 * TAU + 0.3
				var hgt := 1.5 + _h(i, 1, 3) * 4.5
				var d := Vector3(cos(a), sin(a), 0) * 3.1
				_cap(c + d + Vector3(0, 0, 6.0), c + d * 0.8 + Vector3(_h(i, 2, 3) - 0.5, 0, 6.0 + hgt), 1.3, 0.25, "bark" if i % 3 == 0 else "wood")
			_cyl(c + Vector3(0, 0, 5.5), c + Vector3(0, 0, 6.8), 3.6, "bark", false, true)
			_roots(c, 4.6, "bark", [PI * 0.85, PI * 0.2, PI * 0.55, -PI * 0.4], 2.2, 0.25)
		"stump_big":
			W = 32; H = 26
			var c := Vector3(16, 19, 0)
			var st := _cyl(c + Vector3(0, 0, -1), c + Vector3(0, 0, 6.0), 7.6, "bark", false, true, {"moss": 0.45})
			st["sub"].append({"k": "cyl", "a": c + Vector3(0.5, 0.5, 3.0), "b": c + Vector3(0.5, 0.5, 8.0), "r": 3.0, "sub": []})
			_roots(c, 7.6, "bark", [PI * 0.95, PI * 0.05, PI * 0.35, PI * 0.62, PI * 0.8, -PI * 0.3, -PI * 0.7], 4.0, 0.45)
			_mushroom(25.5, 22.5, 0.0, 1.2, "cap_brown")
			_mushroom(27.0, 21.0, 0.0, 0.9, "cap_brown")
		"log_oak":
			W = 32; H = 26
			# Angled toward the viewer so the sawn end shows its rings.
			var A := Vector3(5, 5, 3.4); var B := Vector3(25, 15, 3.4)
			_cyl(A, B, 3.4, "bark", false, true, {"moss": 0.35})
			for i in 6:
				var an := float(i) / 6.0 * TAU
				var d := Vector3(0, cos(an), sin(an)) * 1.9
				_cap(A + Vector3(0.6, 0, 0) + d, A + Vector3(-0.8 - _h(i, 4, 4) * 1.8, -0.4, 0) + d * 1.05, 1.0, 0.25, "wood")
			_cap(Vector3(12, 8.5, 6.0), Vector3(9.5, 4.5, 9.0), 1.1, 0.55, "bark")
			_cap(Vector3(19, 14.5, 1.6), Vector3(20.5, 18.0, 0.6), 0.9, 0.45, "bark")
		"log_hollow":
			W = 32; H = 26
			var A := Vector3(4, 5, 3.6); var B := Vector3(25, 15, 3.6)
			var lg := _cyl(A, B, 3.6, "bark", true, true, {"moss": 0.6})
			lg["sub"].append({"k": "cyl", "a": A.lerp(B, 0.45), "b": B + (B - A).normalized() * 3.0, "r": 2.4, "sub": []})
			# Bracket fungi stepping up the front of the log.
			for k in 3:
				var c := A.lerp(B, 0.25 + k * 0.09) + Vector3(0, 2.9, 1.2 + k * 1.3)
				_dome(c, 2.3 - k * 0.35, "cap_brown", 0.45)
			_mushroom(5.0, 14.0, 0.0, 2.0)
			_mushroom(7.5, 15.0, 0.0, 1.4)
		"log_birch":
			W = 32; H = 24
			var A := Vector3(5, 7, 2.6); var B := Vector3(26, 14, 2.6)
			_cyl(A, B, 2.6, "birch", true, true, {"peel": true})
			_cap(Vector3(11, 8.5, 4.8), Vector3(9.5, 5.5, 7.2), 0.7, 0.35, "birch")
			_cap(Vector3(19, 11.5, 4.5), Vector3(21.0, 8.0, 6.4), 0.6, 0.3, "birch")
		"log_spruce":
			W = 32; H = 26
			var A := Vector3(4, 6, 3.0); var B := Vector3(26, 15, 3.0)
			_cyl(A, B, 3.0, "spruce", false, true, {"moss": 0.2})
			# Dead branch stubs jut out all round.
			for i in 7:
				var c := A.lerp(B, 0.12 + i * 0.12)
				var an := _h(i, 5, 6) * PI * 0.9 + 0.1
				var d := Vector3(0, -cos(an), sin(an))
				_cap(c + d * 2.6, c + Vector3(-1.2, 0, 0) + d * (4.0 + _h(i, 6, 6) * 2.0), 0.6, 0.3, "spruce")
		"log_ns":
			W = 32; H = 40
			# Lying north-south: the sawn end faces the viewer.
			_cyl(Vector3(15, 4, 3.3), Vector3(15.5, 28, 3.3), 3.3, "bark", true, true, {"moss": 0.45})
			_cap(Vector3(16.5, 12, 6.0), Vector3(19.5, 10.0, 8.0), 0.9, 0.5, "bark")
		"log_uprooted":
			W = 48; H = 34
			# Toppled tree: the trunk runs off to the upper right, snapped; the root
			# plate stands on edge facing the viewer, roots and earth torn up with it.
			var A := Vector3(13, 20, 3.6); var B := Vector3(45, 8, 3.4)
			var u := (B - A).normalized()
			_cyl(A, B, 3.6, "bark", false, true, {"moss": 0.3})
			var pc := A - u * 1.0 + Vector3(0, 0, 4.2)
			_cyl(pc - u * 1.4, pc + u * 0.8, 7.6, "earth")
			var e1 := u.cross(Vector3(0, 0, 1)).normalized()
			for i in 12:
				var an := float(i) / 12.0 * TAU + 0.2
				var d := e1 * cos(an) + Vector3(0, 0, 1) * sin(an)
				var reach := 7.6 + _h(i, 7, 8) * 2.8
				_cap(pc - u * 1.0 + d * 4.5, pc - u * (2.0 + _h(i, 8, 8) * 3.0) + d * reach, 1.0, 0.35, "bark")
			# A few roots poking out of the earth face itself.
			for i in 5:
				var an := float(i) / 5.0 * TAU + 0.9
				var d := e1 * cos(an) + Vector3(0, 0, 1) * sin(an)
				_cap(pc - u * 1.2 + d * 2.5, pc - u * 3.4 + d * 3.2, 0.8, 0.35, "bark")
			_cap(A.lerp(B, 0.5) + Vector3(0, 0, 3.0), A.lerp(B, 0.5) + Vector3(-1, -4, 7.0), 1.2, 0.6, "bark")
			_cap(A.lerp(B, 0.75) + Vector3(0, 0, 2.5), A.lerp(B, 0.75) + Vector3(3, 3.5, 4.0), 1.0, 0.5, "bark")
