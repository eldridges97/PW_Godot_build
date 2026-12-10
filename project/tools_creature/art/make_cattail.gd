extends SceneTree
## Dec 10: swamp_cattail1 redrawn for the painted overworld: a loose clump
## of reed blades with brown cattail heads on transparent ground (was a
## recoloured square of old tall grass). Run from project/.
const OUT := "res://assets/source_0_8_11/tiles/creature/swamp_cattail1.png"
const BLADE := ["2e3a16", "4a5a22", "6c7c30", "94a044"]
const HEAD := ["3a2414", "5e3a1e", "8a5a2e"]

func _init() -> void:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# soft shadow at the root
	for y in range(12, 16):
		for x in range(2, 14):
			var q := Vector2((x + 0.5 - 8.0) / 6.0, (y + 0.5 - 14.0) / 1.8)
			if q.length() < 1.0: img.set_pixel(x, y, Color(0, 0, 0, 0.25))
	# blades: [root x, top y, lean, has head]
	var blades := [[4, 6, -1, false], [6, 2, 0, true], [7, 5, 1, false], [9, 1, 0, true], [10, 7, 2, false], [12, 4, 1, true], [3, 9, -2, false], [8, 8, -1, false]]
	for b in blades:
		var x0: int = b[0]
		var top: int = b[1]
		var lean: int = b[2]
		for y in range(top, 15):
			var t := float(15 - y) / float(15 - top)
			var x := x0 + int(round(lean * t * t))
			var tone := 1 if t < 0.3 else (2 if t < 0.75 else 3)
			if (x + y) % 5 == 0: tone = maxi(tone - 1, 0)
			img.set_pixel(x, y, Color(BLADE[tone]))
			if y > 12: img.set_pixel(x, y, Color(BLADE[0]))
		if b[3]:
			var hx := x0 + lean
			for y in range(top + 1, top + 4):
				img.set_pixel(hx, y, Color(HEAD[1]))
				img.set_pixel(hx + 1, y, Color(HEAD[0]))
			img.set_pixel(hx, top + 1, Color(HEAD[2]))
			img.set_pixel(hx, top, Color(BLADE[2]))
	img.save_png(ProjectSettings.globalize_path(OUT))
	print("wrote ", OUT)
	quit()
