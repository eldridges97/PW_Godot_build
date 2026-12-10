extends SceneTree
## Geyser (Dec 8): a vent in a mound of pale mineral crust (sinter) with a
## hot blue pool, and its plume. 8 frames of 16x48 side by side (128x48);
## the vent fills the bottom 16x16 (the tile), the plume rises two tiles
## above it. Frames: 0-1 resting steam, 2 the pool domes up, 3 a spurt,
## 4-5 the full column, 6 falling spray, 7 steam drifting off.
## source_world_data.gd plays them on an 8 s cycle (GEYSER_CYCLE).
##   Godot --headless --path . -s res://tools_creature/art/make_geyser.gd
const OUT := "res://assets/source_0_8_11/tiles/geyser1.png"
const CRUST := ["6e5a44", "9a8466", "c4b08c", "e2d4b2", "f4ecd4"]
const STAIN := ["a8642c", "d08a3c", "e8b45c"]
const POOL := ["1e5a8a", "2e86b8", "56b4dc", "9cdcf0"]
const SPRAY := ["7cc4e4", "b4e4f4", "e4f6fc", "ffffff"]

var img: Image

func _init() -> void:
	img = Image.create(128, 48, false, Image.FORMAT_RGBA8)
	for frame in 8:
		_vent(frame)
		_plume(frame)
	img.save_png(ProjectSettings.globalize_path(OUT))
	print("wrote geyser1")
	quit()

func _put(frame: int, x: int, y: int, colour: Color) -> void:
	if x < 0 or x > 15 or y < 0 or y > 47:
		return
	var at := Vector2i(frame * 16 + x, y)
	if colour.a < 1.0:
		var under := img.get_pixelv(at)
		if under.a > 0.0:
			colour = under.lerp(Color(colour, 1.0), colour.a)
	img.set_pixelv(at, colour)

func _vent(frame: int) -> void:
	# Mound: an ellipse of crust, lit from the upper left, orange mineral
	# stain running off the lower side; the pool in the middle.
	var centre := Vector2(7.5, 40.0)
	for y in range(32, 48):
		for x in 16:
			var p := Vector2(x + 0.5, y + 0.5) - centre
			var e := Vector2(p.x / 7.6, p.y / 6.4).length()
			if e > 1.0:
				continue
			var light := -(p.x + p.y) / 10.0 + (1.0 - e) * 0.8
			var shade := clampi(int(round(1.6 + light * 1.6)), 0, CRUST.size() - 1)
			if e > 0.86:
				shade = 0 if p.y > 0.0 else 1
			var colour := Color(CRUST[shade])
			# Stain streaks on the lower slope.
			if p.y > 1.5 and e > 0.45 and posmod(x * 3 + y, 5) < 2:
				colour = Color(STAIN[clampi(shade - 1, 0, 2)])
			_put(frame, x, y, colour)
	# The pool: domes up (lighter, bigger) before it blows.
	var pool := Vector2(3.4, 2.4)
	if frame == 2:
		pool = Vector2(3.9, 2.9)
	for y in range(32, 48):
		for x in 16:
			var p := Vector2(x + 0.5, y + 0.5) - (centre + Vector2(0, -1))
			var e := Vector2(p.x / pool.x, p.y / pool.y).length()
			if e > 1.0:
				continue
			var tone := 1 if e > 0.7 else (2 if p.y < -0.5 else 1)
			if frame == 2 and e < 0.5:
				tone = 3
			if e > 0.85 and p.y < 0.0:
				tone = 0
			_put(frame, x, y, Color(POOL[tone]))
	# Ripples / glints.
	if frame in [0, 1, 7]:
		_put(frame, 6 + frame % 2, 38, Color(POOL[3]))

func _plume(frame: int) -> void:
	var top := 39.0
	var width := 0.0
	var steam := 0.0
	match frame:
		0: steam = 0.7
		1: steam = 0.8
		2: steam = 0.85
		3: top = 24.0; width = 2.2; steam = 0.6
		4: top = 3.0; width = 3.2; steam = 0.75
		5: top = 1.0; width = 3.6; steam = 0.85
		6: top = 8.0; width = 2.4; steam = 0.95
		7: steam = 1.0
	# Water column: brightest in the core, ragged edges.
	if width > 0.0:
		for y in range(int(top), 39):
			var t := (39.0 - float(y)) / (39.0 - top)
			var half := width * (0.7 + 0.5 * t) + 0.6 * sin(float(y) * 1.7 + frame)
			for x in 16:
				var d := absf(float(x) + 0.5 - 8.0)
				if d > half:
					continue
				var tone := 3 if d < half * 0.35 else (2 if d < half * 0.65 else (1 if d < half - 0.8 else 0))
				_put(frame, x, y, Color(SPRAY[tone]))
		# Spray falling off the top and sides.
		for index in 18:
			var a := float(index) * 2.39 + float(frame)
			var r := 2.0 + float(posmod(index * 7, 6))
			var x := int(round(8.0 + cos(a) * r * 0.9))
			var y := int(round(top + 3.0 + absf(sin(a)) * r + (6.0 if frame == 6 else 0.0) + float(index % 3) * 4.0))
			_put(frame, x, y, Color(SPRAY[index % 3 + 1]))
	# Steam: soft see-through puffs drifting up and to the right.
	var puffs := 5 if frame in [4, 5, 6, 7] else 3
	for index in puffs:
		var rise := float(index) * 6.0 + float(frame) * 1.5
		var cx := 8.0 + float(index) * 0.9 + sin(float(index + frame)) * 1.2
		var cy := 34.0 - rise * (1.6 if frame >= 6 else 1.0)
		if frame in [4, 5]:
			cy = top + 6.0 + float(index) * 5.0
			cx = 8.0 + (3.5 if index % 2 == 0 else -3.5)
		var radius := 2.2 + float(index) * 0.6 + (1.6 if frame >= 6 else 0.0)
		for y in range(int(cy - radius) - 1, int(cy + radius) + 2):
			for x in range(int(cx - radius) - 1, int(cx + radius) + 2):
				var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(cx, cy))
				if d > radius:
					continue
				var alpha := steam * (1.0 - d / radius * 0.5) * (1.0 - 0.7 * float(index) / float(puffs + 1))
				_put(frame, x, y, Color(1, 1, 1, alpha))
