@tool
extends EditorScript

# Creature Game: builds Gen 5 (Black/White style) battle sprites for every
# species from C:/sprites-master. Run once from the Script editor:
# File > Run (Ctrl+Shift+X). Writes res://assets/gen5_battle/<species>/.

const SRC := "C:/sprites-master/sprites/pokemon/versions/generation-v/black-white/"
const OUT := "res://assets/gen5_battle/"
const BACK_CANVAS := Vector2i(128, 112)

func _run() -> void:
	var jobs = JSON.parse_string(FileAccess.get_file_as_string("res://tools_creature/gen5_jobs.json"))
	if not jobs is Array:
		push_error("gen5_jobs.json missing")
		return
	var made := 0
	var failed: Array = []
	for job in jobs:
		var folder := String(job[0])
		var file := String(job[1])
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + folder))
		var ok := true
		ok = _front(SRC + file, OUT + folder + "/front.png") and ok
		ok = _front(SRC + "shiny/" + file, OUT + folder + "/front_shiny.png") and ok
		ok = _back(SRC + "back/" + file, OUT + folder + "/back.png") and ok
		ok = _back(SRC + "back/shiny/" + file, OUT + folder + "/back_shiny.png") and ok
		if ok: made += 1
		else: failed.append(folder)
	var report := FileAccess.open("res://tools_creature/gen5_report.txt", FileAccess.WRITE)
	report.store_string("made %d\nfailed %s\n" % [made, str(failed)])
	report.close()
	print("GEN5 battle sprites: made %d, failed %d %s" % [made, failed.size(), str(failed)])
	EditorInterface.get_resource_filesystem().scan()

func _load(path: String) -> Image:
	var image := Image.new()
	if image.load(path) != OK:
		return null
	image.convert(Image.FORMAT_RGBA8)
	return image

func _front(src: String, dst: String) -> bool:
	var image := _load(src)
	if image == null: return false
	if image.get_size() != Vector2i(96, 96):
		var canvas := Image.create(96, 96, false, Image.FORMAT_RGBA8)
		var used := image.get_used_rect()
		canvas.blit_rect(image, used, Vector2i((96 - used.size.x) / 2, 96 - used.size.y))
		image = canvas
	return image.save_png(ProjectSettings.globalize_path(dst)) == OK

func _back(src: String, dst: String) -> bool:
	var image := _load(src)
	if image == null: return false
	var used := image.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0: return false
	var crop := image.get_region(used)
	# Gen 5 shows back sprites doubled. Shrink only when the doubled art
	# would not fit above the text box.
	var scale := minf(1.0, minf(float(BACK_CANVAS.x) / used.size.x, float(BACK_CANVAS.y) / used.size.y))
	var w := maxi(1, int(round(used.size.x * scale)))
	var h := maxi(1, int(round(used.size.y * scale)))
	crop.resize(w, h, Image.INTERPOLATE_NEAREST)
	var canvas := Image.create(BACK_CANVAS.x, BACK_CANVAS.y, false, Image.FORMAT_RGBA8)
	canvas.blit_rect(crop, Rect2i(Vector2i.ZERO, Vector2i(w, h)), Vector2i((BACK_CANVAS.x - w) / 2, BACK_CANVAS.y - h))
	return canvas.save_png(ProjectSettings.globalize_path(dst)) == OK
