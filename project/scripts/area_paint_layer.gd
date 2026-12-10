class_name AreaPaintLayer
extends Node2D
## Creature Game (Dec 9): draws the ground as painted chunks (AreaPainter)
## under the tile streams. Chunks near the camera are painted on worker
## threads; once a chunk is ready, the streams stop drawing old ground and
## tall grass on its painted cells (they redraw those cells on the switch).
## Gen 3 mode only.

const CHUNK := 16
const MAX_JOBS := 2
static var enabled := true
static var instance: AreaPaintLayer

var world: Node
var tiles: Dictionary
var streams: Array = []          # base and upper tile streams
var chunks := {}                 # chunk -> {sprite, painted, key}
var jobs := {}                   # chunk -> {task, data, key}
var results := {}
var mutex := Mutex.new()
var dirty := {}
var staged := {}
var view_lo := Vector2i.ZERO
var view_hi := Vector2i(-1, -1)
var season_key := ""
var season_check := 0.0

## Painted water and lava move (Dec 9): a shader on chunks that hold
## them. A per-cell mask says where; pixel colour picks water or melt.
const MOTION_SHADER := """
shader_type canvas_item;
uniform sampler2D mask : filter_nearest;
varying vec2 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy; }
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float m = texture(mask, UV).r;
	vec2 px = floor(wpos);
	float t = floor(TIME * 5.0) / 5.0;
	float mx = max(c.r, max(c.g, c.b));
	float sat = mx > 0.0 ? (mx - min(c.r, min(c.g, c.b))) / mx : 0.0;
	if (m > 0.25 && m < 0.75 && c.b > c.r + 0.12 && sat > 0.3) {
		// Water: glints twinkle out at sea; light lines drift in the shallows.
		vec2 g = floor(px / vec2(16.0, 10.0));
		float ph = fract(t * 0.4 + h(g));
		vec2 at = vec2(floor(h(g + 7.0) * 11.0), floor(h(g + 3.0) * 8.0));
		vec2 l = px - g * vec2(16.0, 10.0);
		if (ph < 0.18 && l.y == at.y && l.x >= at.x && l.x < at.x + (ph < 0.09 ? 4.0 : 2.0)) c.rgb = mix(c.rgb, vec3(0.9, 0.98, 1.0), 0.55);
		else if (dot(c.rgb, vec3(0.3, 0.55, 0.15)) > 0.5) {
			float n = vn(px * vec2(0.07, 0.16) + vec2(t * 0.35, t * 0.12));
			if (abs(n - 0.55) < 0.02) c.rgb = mix(c.rgb, vec3(0.9, 0.99, 0.97), 0.3);
		}
	} else if (m > 0.75 && c.r > c.b + 0.3 && sat > 0.6) {
		// Lava: slow light/dark swells roll through the melt; seams pulse.
		float n = vn(px * 0.06 + vec2(t * 0.2, t * 0.06));
		float lum = dot(c.rgb, vec3(0.3, 0.55, 0.15));
		if (lum > 0.62) {
			float p = vn(px * 0.05 + vec2(0.0, t * 0.6) + 9.0);
			if (p > 0.6) c.rgb = mix(c.rgb, vec3(1.0, 0.94, 0.6), 0.45);
		} else if (n > 0.72) c.rgb = mix(c.rgb, vec3(0.97, 0.66, 0.16), 0.3);
		else if (n < 0.22) c.rgb = mix(c.rgb, vec3(0.54, 0.1, 0.08), 0.25);
	}
	COLOR = c;
}
"""
static var _motion_shader: Shader

static func active() -> bool:
	return enabled and instance != null and is_instance_valid(instance) and GroundArt.active()

## True when the painter draws this cell's ground right now.
static func covers(cell: Vector2i) -> bool:
	if not active():
		return false
	var entry = instance.chunks.get(_chunk_of(cell))
	if entry == null:
		return false
	var local := cell - _chunk_of(cell) * CHUNK
	return (entry.painted as PackedByteArray)[local.y * CHUNK + local.x] == 1

## The painted picture of a cell, for the grass drawn over the player.
static func spec_at(cell: Vector2i) -> Dictionary:
	if not covers(cell):
		return {}
	var entry: Dictionary = instance.chunks[_chunk_of(cell)]
	var local := cell - _chunk_of(cell) * CHUNK
	return {"texture": (entry.sprite as Sprite2D).texture, "region": Rect2(local * 16, Vector2(16, 16))}

## Tree art changed in place (season swap): forget cut copies, redraw.
static func refresh_cuts() -> void:
	AreaPainter._object_cuts.clear()
	AreaPainter._baked_cuts.clear()
	if not active():
		return
	for chunk in instance.chunks:
		instance._redraw_streams(chunk)

## Tiles changed (cut grass, digging...): repaint the chunks they touch.
static func invalidate(cells) -> void:
	if not active():
		return
	for cell in cells:
		for dy in range(-AreaPainter.MARGIN, AreaPainter.MARGIN + 1, AreaPainter.MARGIN):
			for dx in range(-AreaPainter.MARGIN, AreaPainter.MARGIN + 1, AreaPainter.MARGIN):
				var chunk := _chunk_of(cell + Vector2i(dx, dy))
				if instance.chunks.has(chunk):
					instance.dirty[chunk] = true

static func _chunk_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(cell.x / float(CHUNK)), floori(cell.y / float(CHUNK)))

func _enter_tree() -> void:
	instance = self

func _exit_tree() -> void:
	for chunk in jobs.keys():
		WorkerThreadPool.wait_for_task_completion(jobs[chunk].task)
	jobs.clear()
	if instance == self:
		instance = null

func _process(delta: float) -> void:
	if not GroundArt.active() or tiles.is_empty():
		return
	_collect()
	season_check -= delta
	if season_check <= 0.0:
		season_check = 1.0
		var key := _season_key()
		if key != season_key:
			season_key = key
			for chunk in chunks: dirty[chunk] = true
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	var half: Vector2 = get_viewport().get_visible_rect().size / camera.zoom / 2.0
	var centre := to_local(camera.get_screen_center_position())
	var lo := _chunk_of(Vector2i((centre - half) / 16.0)) - Vector2i.ONE
	var hi := _chunk_of(Vector2i((centre + half) / 16.0)) + Vector2i.ONE
	# Nearest missing or dirty chunks first.
	var want: Array = []
	for cy in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			var chunk := Vector2i(cx, cy)
			if jobs.has(chunk): continue
			if staged.has(chunk) and staged[chunk][1].key == season_key and not dirty.has(chunk): continue
			if not chunks.has(chunk) or dirty.has(chunk) or chunks[chunk].key != season_key:
				want.append(chunk)
	view_lo = lo
	view_hi = hi
	var mid := _chunk_of(Vector2i(centre / 16.0))
	want.sort_custom(func(a, b): return (a - mid).length_squared() < (b - mid).length_squared())
	for chunk in want:
		if jobs.size() >= MAX_JOBS: break
		_start(chunk)
	# Drop chunks well off screen.
	for chunk in chunks.keys():
		if chunk.x < lo.x - 2 or chunk.x > hi.x + 2 or chunk.y < lo.y - 2 or chunk.y > hi.y + 2:
			_drop(chunk)

func _season_key() -> String:
	var seasons = preload("res://scripts/creature_seasons.gd")
	return "%s|%s|%d" % [seasons.current, seasons.next, int(seasons.blend * 4.0)]

func _ramp(table: Dictionary, summer: Array, season: String) -> Array:
	return summer if season == "summer" or not table.has(season) else table[season]

func _start(chunk: Vector2i) -> void:
	dirty.erase(chunk)
	# A cell of padding all round, cropped off after: clumps and pebbles
	# rooted next door still reach into this chunk.
	var data := AreaPainter.gather(tiles, chunk * CHUNK - Vector2i.ONE, Vector2i(CHUNK + 2, CHUNK + 2))
	var seasons = preload("res://scripts/creature_seasons.gd")
	var t := float(int(seasons.blend * 4.0)) / 4.0
	var grass: Array = []
	var tall: Array = []
	var g0 := _ramp(GroundArt.SEASON_GRASS, AreaPainter.GRASS_SUMMER, seasons.current)
	var g1 := _ramp(GroundArt.SEASON_GRASS, AreaPainter.GRASS_SUMMER, seasons.next)
	var t0 := _ramp(GroundArt.SEASON_TALL, AreaPainter.TALL_SUMMER, seasons.current)
	var t1 := _ramp(GroundArt.SEASON_TALL, AreaPainter.TALL_SUMMER, seasons.next)
	for i in AreaPainter.GRASS_SUMMER.size():
		grass.append(Color(g0[i]).lerp(Color(g1[i]), t).to_html(false))
		tall.append(Color(t0[i]).lerp(Color(t1[i]), t).to_html(false))
	data["grass"] = grass
	data["tall"] = tall
	var key := season_key
	var task := WorkerThreadPool.add_task(_paint_task.bind(chunk, data))
	jobs[chunk] = {"task": task, "data": data, "key": key}

func _paint_task(chunk: Vector2i, data: Dictionary) -> void:
	var painter := AreaPainter.new()
	painter.grass = data.grass
	painter.tall = data.tall
	var image := painter.paint_data(data).get_region(Rect2i(16, 16, CHUNK * 16, CHUNK * 16))
	mutex.lock()
	results[chunk] = image
	mutex.unlock()

func _collect() -> void:
	for chunk in jobs.keys():
		var job: Dictionary = jobs[chunk]
		if not WorkerThreadPool.is_task_completed(job.task):
			continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		jobs.erase(chunk)
		mutex.lock()
		var image: Image = results.get(chunk)
		results.erase(chunk)
		mutex.unlock()
		if image == null:
			continue
		# A season repaint waits so every chunk on screen swaps together
		# (no squares of old and new grass side by side).
		var have = chunks.get(chunk)
		if have != null and have.key != job.key:
			staged[chunk] = [image, job]
			continue
		_apply(chunk, image, job)
	if staged.is_empty():
		return
	for chunk in chunks:
		if chunk.x < view_lo.x or chunk.y < view_lo.y or chunk.x > view_hi.x or chunk.y > view_hi.y: continue
		if chunks[chunk].key != season_key and not (staged.has(chunk) and staged[chunk][1].key == season_key):
			return
	for chunk in staged.keys():
		if chunks.has(chunk) and staged[chunk][1].key == season_key:
			_apply(chunk, staged[chunk][0], staged[chunk][1])
	staged.clear()

func _apply(chunk: Vector2i, image: Image, job: Dictionary) -> void:
		var entry = chunks.get(chunk)
		var old_painted := PackedByteArray()
		if entry == null:
			var sprite := Sprite2D.new()
			sprite.centered = false
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sprite.position = Vector2(chunk * CHUNK * 16)
			add_child(sprite)
			entry = {"sprite": sprite}
			chunks[chunk] = entry
		else:
			old_painted = entry.painted
		(entry.sprite as Sprite2D).texture = ImageTexture.create_from_image(image)
		(entry.sprite as Sprite2D).material = _motion_material(job.data.kinds)
		var padded: PackedByteArray = job.data.painted
		var inner := PackedByteArray()
		inner.resize(CHUNK * CHUNK)
		for y in CHUNK:
			for x in CHUNK:
				inner[y * CHUNK + x] = padded[(y + 1) * (CHUNK + 2) + x + 1]
		entry.painted = inner
		entry.key = job.key
		if old_painted != entry.painted:
			_redraw_streams(chunk)

## Mask of water (128) and lava (255) cells, grown a cell so the painted
## shore blend moves too; null when the chunk has neither.
func _motion_material(kinds: PackedInt32Array) -> ShaderMaterial:
	var gw := CHUNK + 2 + AreaPainter.MARGIN * 2
	var bytes := PackedByteArray()
	bytes.resize(CHUNK * CHUNK)
	var any := false
	for y in CHUNK:
		for x in CHUNK:
			var v := 0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var k := kinds[(y + 1 + AreaPainter.MARGIN + dy) * gw + x + 1 + AreaPainter.MARGIN + dx]
					if k == AreaPainter.K_LAVA: v = 255
					elif k == AreaPainter.K_WATER and v == 0: v = 128
			bytes[y * CHUNK + x] = v
			any = any or v > 0
	if not any:
		return null
	if _motion_shader == null:
		_motion_shader = Shader.new()
		_motion_shader.code = MOTION_SHADER
	var material := ShaderMaterial.new()
	material.shader = _motion_shader
	material.set_shader_parameter("mask", ImageTexture.create_from_image(Image.create_from_data(CHUNK, CHUNK, false, Image.FORMAT_L8, bytes)))
	return material

func _drop(chunk: Vector2i) -> void:
	staged.erase(chunk)
	var entry: Dictionary = chunks[chunk]
	chunks.erase(chunk)
	dirty.erase(chunk)
	(entry.sprite as Node).queue_free()
	_redraw_streams(chunk)

## The streams redraw the chunk's cells, adding or dropping old ground.
func _redraw_streams(chunk: Vector2i) -> void:
	var cells := {}
	for y in CHUNK:
		for x in CHUNK:
			cells[chunk * CHUNK + Vector2i(x, y)] = true
	for stream in streams:
		if is_instance_valid(stream):
			stream._redraw_cells(cells)
	# Tree crowns drawn over actors cut their old ground once painted.
	if is_inside_tree(): get_tree().call_group("tree_canopy", "queue_redraw")
