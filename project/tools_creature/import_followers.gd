@tool
extends EditorScript

# Creature Game: builds full-size (32x32, HeartGold-style) overworld sheets for
# every species from the Gen 9 pack's follower sprites. Run from the Script
# editor with File > Run (Ctrl+Shift+X). Output: res://assets/gen9_followers/<species>/.
# Sheet order matches PokeWilds: side (facing left) x2, up x2, down x2.

const SRC := "C:/Generation 9 Pack v3.3.6/Graphics/Characters/Followers/"
const SRC_SHINY := "C:/Generation 9 Pack v3.3.6/Graphics/Characters/Followers shiny/"
const OUT := "res://assets/gen9_followers/"

func _run() -> void:
	var jobs = JSON.parse_string(FileAccess.get_file_as_string("res://tools_creature/follower_jobs.json"))
	if not jobs is Array:
		push_error("follower_jobs.json missing")
		return
	var made := 0
	var failed: Array = []
	for job in jobs:
		var key := String(job[0])
		var name := String(job[1])
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + key))
		var ok := _sheet(SRC + name + ".png", OUT + key + "/overworld.png")
		var shiny_src := (SRC_SHINY if bool(job[2]) else SRC) + name + ".png"
		ok = _sheet(shiny_src, OUT + key + "/overworld_shiny.png") and ok
		if ok: made += 1
		else: failed.append(key)
	print("FOLLOWERS: made %d, failed %d %s" % [made, failed.size(), str(failed)])
	EditorInterface.get_resource_filesystem().scan()

func _sheet(src: String, dst: String) -> bool:
	var image := Image.new()
	if image.load(src) != OK:
		return false
	image.convert(Image.FORMAT_RGBA8)
	# The pack stores the art pixel-doubled; halve back to native pixels.
	image.resize(image.get_width() / 2, image.get_height() / 2, Image.INTERPOLATE_NEAREST)
	var fw := image.get_width() / 4
	var fh := image.get_height() / 4
	# Pack rows: down, left, right, up. Columns: stand, step, stand, step.
	var picks := [[1, 0], [1, 1], [3, 0], [3, 1], [0, 0], [0, 1]]
	var sheet := Image.create(fw * 6, fh, false, Image.FORMAT_RGBA8)
	for index in range(picks.size()):
		var row: int = picks[index][0]
		var col: int = picks[index][1]
		sheet.blit_rect(image, Rect2i(col * fw, row * fh, fw, fh), Vector2i(index * fw, 0))
	return sheet.save_png(ProjectSettings.globalize_path(dst)) == OK
