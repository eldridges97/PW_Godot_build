extends Node2D

# Creature Game: the old build's weather, ported. Weather fronts drift across
# the world over time (3D noise: x, y and time) and what falls depends on the
# biome and season: snow and blizzards where it's cold, sandstorms in deserts,
# rain and thunderstorms elsewhere, morning fog in wet woods and on autumn
# mornings, ash near volcanoes, petals in spring woods, leaves in autumn.
# Ambience: fireflies, aurora, shooting stars, heat shimmer, sunbeams, bird
# flocks, drifting cloud shadows, puddles after rain and stars on calm water.
# Cosmetic only: never edits terrain, collision, actors or battle state (main.gd
# reads `state` to carry rain, snow and sandstorms into wild battles).
#
# The effects are drawn in the old build's screen pixels: the node is scaled to
# a quarter, matching the old 4x camera, so sizes and speeds are unchanged.

const CreatureSeasons = preload("res://scripts/creature_seasons.gd")
const THUNDER := preload("res://assets/battle_audio/thunder_enemy_gsc.ogg")
const AMBIENCE := {
	"rain": preload("res://assets/weather/rain.wav"),
	"wind": preload("res://assets/weather/wind.wav"),
	"sand": preload("res://assets/weather/sand.wav"),
	"snow": preload("res://assets/weather/snow.wav")}
const SCALE := 4.0
const DAY_SECONDS := 1440.0
const NIGHT_START := 14.0 / 24.0
const MAX_PARTS := {"rain": 160, "storm": 260, "snow": 120, "blizzard": 260, "sandstorm": 220, "fog": 0, "petals": 60, "ashfall": 130, "leaves": 55}
## Test overlay order.
const KINDS := ["rain", "storm", "snow", "blizzard", "sandstorm", "fog", "petals", "ashfall", "leaves", "clear"]
const GREEN := ["forest", "deep_forest", "savanna", "wooded_lake", "river", "oasis", "beach"]
const WOODS := ["forest", "deep_forest", "wooded_lake"]

var world: Node2D
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var noise_seeded := false
var ambience: Dictionary = {}
var thunder: AudioStreamPlayer
var thunder_delay := -1.0

## Read by main.gd (battle weather) and the test overlay.
var state: Dictionary = {"kind": "", "remaining": 0.0, "light": false, "wx": "clear"}
## -1 natural, else an index into KINDS (test overlay).
var forced := -1
## Creature Game: a legendary's event (set every half second by creature_legends.gd):
## {kind, strength, wind, lightning, overlay, darkness, sun, rainbow, moon,
## meteors, aurora, fade}. Empty = normal weather.
var special: Dictionary = {}

var kind := "clear"
var strength := 0.0
var target_kind := "clear"
var target_strength := 0.0
var tint := Color(1, 1, 1)
var parts: Array = []
var flash := 0.0
var flash_timer := 3.0
var t := 0.0
var fireflies := false
var cam_pos := Vector2.ZERO
var zoom := SCALE
var last_cam := Vector2.ZERO
var flies: Array = []
var fly_amount := 0.0
var aurora := false
var aur_amount := 0.0
var night := 0.0
var stars: Array = []
var heat := 0.0
var beams := 0.0
var motes: Array = []
var flocks: Array = []
var bird_timer := 8.0
var bolt_x := 0.5
var wetness := 0.0
var size := Vector2(1280, 720)
var view := Rect2()
var choose_timer := 0.0
## Puddles lie on the ground: their own layer just above the terrain, under
## items, eggs, Pokemon and the player.
var puddle_layer: Node2D
var biome := ""

func configure(owner_world: Node2D) -> void:
	world = owner_world
	z_as_relative = false
	z_index = 4095
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit
	rng.randomize()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.004
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	puddle_layer = Node2D.new()
	puddle_layer.name = "Puddles"
	puddle_layer.z_as_relative = false
	puddle_layer.z_index = -15
	puddle_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(puddle_layer)
	puddle_layer.draw.connect(_draw_puddles)
	thunder = AudioStreamPlayer.new()
	thunder.name = "WeatherThunder"
	thunder.stream = THUNDER
	thunder.set_meta("world_sound", true)
	preload("res://scripts/game_options.gd").route_audio(thunder)
	thunder.volume_db = -12.0
	add_child(thunder)
	for sound_kind in AMBIENCE:
		var sound := AudioStreamPlayer.new()
		var loop: AudioStreamWAV = AMBIENCE[sound_kind].duplicate()
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_begin = 0
		loop.loop_end = loop.data.size() / 2
		sound.stream = loop
		sound.set_meta("world_sound", true)
		preload("res://scripts/game_options.gd").route_audio(sound)
		sound.volume_db = -16.0
		add_child(sound)
		ambience[sound_kind] = sound
	hide()

static func tile_biome(tile: SourceTile) -> String:
	if tile == null: return ""
	var route := tile.route_belongs_to.type().to_lower() if tile.route_belongs_to != null else ""
	var tile_biome_name := tile.biome.to_lower()
	if tile.is_tidal or "tidal" in tile.name or tile.name.begins_with("sand") or route == "beach": return "beach"
	return tile_biome_name if not tile_biome_name.is_empty() else route

static func _wintry() -> bool:
	return CreatureSeasons.current == "winter" or (CreatureSeasons.next == "winter" and CreatureSeasons.blend > 0.0)

## Kept for main.gd: whether a battle weather (rain/snow/sand) applies here.
static func allows(tile: SourceTile, battle_kind: String) -> bool:
	if tile == null: return false
	var here := tile_biome(tile)
	match battle_kind:
		"rain": return here not in ["desert"]
		"snow": return here in ["tundra", "snow", "mountain"] or _wintry()
		"sand": return here in ["desert", "oasis"]
	return false

# ---------- Choosing the weather ----------

func _hours() -> float:
	var f := fmod(float(world.world_elapsed_seconds), DAY_SECONDS) / DAY_SECONDS
	# Day runs 6:00-20:00, night 20:00-6:00.
	if f < NIGHT_START:
		return 6.0 + f / NIGHT_START * 14.0
	return fmod(20.0 + (f - NIGHT_START) / (1.0 - NIGHT_START) * 10.0, 24.0)

func _night_amount(hours: float) -> float:
	if hours >= 20.5 or hours < 5.5: return 1.0
	if hours >= 19.5: return hours - 19.5
	if hours < 6.5: return 6.5 - hours
	return 0.0

func weather_at(cell: Vector2i, hours: float) -> Array:
	var b := biome
	var total_hours := float(world.world_elapsed_seconds) / DAY_SECONDS * 24.0
	var w := noise.get_noise_3d(cell.x, cell.y, total_hours * 15.0)
	var season := CreatureSeasons.current
	var turning := CreatureSeasons.blend > 0.0
	var cold := b in ["tundra", "snow"] or (season == "winter" and b not in ["desert", "oasis", "beach", "volcano"]) \
		or (b == "mountain" and season != "summer")
	# Late autumn (first snow) and the thaw: snow, but light.
	var first_snow := season == "autumn" and CreatureSeasons.next == "winter" and turning and b not in ["desert", "oasis", "beach", "volcano"]
	var thaw := season == "winter" and turning and CreatureSeasons.blend > 0.5
	if thaw:
		cold = b in ["tundra", "snow", "mountain"]
	if cold:
		var snow_at := 0.0 if season == "winter" else 0.10
		var bliz_at := 0.32 if season == "winter" else 0.40
		if w > bliz_at:
			return ["blizzard", 1.0]
		if w > snow_at:
			return ["snow", clampf((w - snow_at) / 0.2 + 0.4, 0.4, 1.0)]
		return ["clear", 0.0]
	if first_snow and w > 0.05:
		return ["snow", clampf(0.3 + CreatureSeasons.blend * 0.4, 0.3, 0.6)]
	if b == "desert":
		if w > 0.30:
			return ["sandstorm", clampf((w - 0.30) / 0.2 + 0.4, 0.4, 1.0)]
		return ["clear", 0.0]
	if b == "volcano":
		return ["ashfall", 0.7] if w > -0.3 else ["clear", 0.0]
	var rain_at := 0.15
	if season == "spring" or thaw:
		rain_at -= 0.08
	match b:
		"wooded_lake", "river", "deep_forest": rain_at -= 0.07
		"beach", "beach_blacksand", "oasis": rain_at = maxf(rain_at, 0.1) + (0.15 if b == "oasis" else 0.0)
		"savanna": rain_at = 0.35
	if w > rain_at + 0.30:
		return ["storm", 1.0]
	if w > rain_at:
		return ["rain", clampf((w - rain_at) / 0.2 + 0.4, 0.4, 1.0)]
	var seasonal := b in WOODS or b in ["savanna", "river"]
	if season == "autumn" and seasonal and hours > 4.0 and hours < 10.0 and w > rain_at - 0.4:
		return ["fog", 0.8]
	if season == "spring" and b in WOODS and w > rain_at - 0.35:
		return ["petals", 0.6]
	if season == "autumn" and seasonal:
		return ["leaves", 0.8 if b in WOODS else 0.5]
	if season == "summer" and CreatureSeasons.next == "autumn" and turning and b in WOODS:
		return ["leaves", 0.25 + 0.5 * CreatureSeasons.blend]
	if b in ["deep_forest", "wooded_lake", "river"] and hours > 4.0 and hours < 9.5 and w > rain_at - 0.35:
		return ["fog", 1.0]
	return ["clear", 0.0]

func kinds() -> Array:
	return KINDS

func force(index: int) -> void:
	forced = index
	choose_timer = 0.0

## Old overlay buttons and other callers.
func begin_event(event_kind: String) -> void:
	var map := {"rain": "rain", "snow": "snow", "sand": "sandstorm", "wind": "blizzard", "fire": "clear"}
	var wanted := String(map.get(event_kind, event_kind))
	forced = KINDS.find(wanted)

func _choose(hours: float) -> void:
	var r: Array
	if forced >= 0 and forced < KINDS.size():
		var forced_kind: String = KINDS[forced]
		r = [forced_kind, 0.0 if forced_kind == "clear" else 1.0]
	elif not special.is_empty():
		var fade := float(special.get("fade", 1.0))
		r = [String(special.get("kind", "clear")), float(special.get("strength", 0.0)) * maxf(fade, 0.35)]
	else:
		r = weather_at(world._player_cell(), hours)
	target_kind = r[0]
	target_strength = r[1]

func _update_state() -> void:
	var battle := {"rain": "rain", "storm": "rain", "snow": "snow", "blizzard": "snow", "sandstorm": "sand"}
	var active := strength > 0.3 and battle.has(kind)
	state["wx"] = kind
	state["kind"] = String(battle.get(kind, "")) if active else ""
	state["remaining"] = 1.0 if active else 0.0
	state["light"] = kind == "snow" and strength < 0.6

# ---------- Frame ----------

func _process(delta: float) -> void:
	if world == null or not is_instance_valid(world): return
	var outdoors: bool = bool(preload("res://scripts/game_options.gd").values.get("weather_events", true)) and world.generated and world.exact_world != null and world.active_area_id == "OVERWORLD" and not world.restoring_saved_tiles and world.is_visible_in_tree()
	visible = outdoors
	if not outdoors:
		for sound in ambience.values(): sound.stop()
		if is_instance_valid(thunder): thunder.stop()
		return
	if not noise_seeded:
		noise_seeded = true
		noise.seed = hash(str(world.exact_world.spawn_cell)) + 9950
	var paused: bool = not world.gameplay_enabled
	for sound in ambience.values(): sound.stream_paused = paused
	thunder.stream_paused = paused
	if paused: return
	var camera := get_viewport().get_camera_2d()
	var span := get_viewport_rect().size / (camera.zoom if camera != null else Vector2.ONE)
	cam_pos = world.environment_camera_center()
	view = Rect2(cam_pos - span * 0.5, span)
	size = span * SCALE
	position = view.position
	scale = Vector2.ONE / SCALE
	var hours := _hours()
	var tile: SourceTile = world.exact_world.tile_at(world._player_cell())
	biome = tile_biome(tile)
	choose_timer -= delta
	if choose_timer <= 0.0:
		choose_timer = 0.5
		_choose(hours)
	_step(delta, hours)
	_update_state()
	_update_sounds(delta)
	queue_redraw()
	puddle_layer.queue_redraw()

func _step(delta: float, hours: float) -> void:
	t += delta
	# Fade out the old weather before fading in the new one.
	if target_kind != kind:
		strength = move_toward(strength, 0.0, delta * 0.5)
		if strength <= 0.01:
			kind = target_kind
			parts.clear()
	else:
		strength = move_toward(strength, target_strength, delta * 0.3)
	# Strong wind bends the trees right over (their gale sway frames).
	SourceWorldData.gale = (kind in ["storm", "blizzard", "sandstorm"] and strength > 0.6) or float(special.get("wind", 0.0)) > 0.6
	var want := int(MAX_PARTS.get(kind, 0) * strength)
	while parts.size() < want:
		parts.append(Vector3(randf() * size.x, randf() * size.y, randf()))
	while parts.size() > want:
		parts.pop_back()
	for i in parts.size():
		var p: Vector3 = parts[i]
		match kind:
			"rain", "storm":
				var sp := 520.0 if kind == "rain" else 700.0
				p.x -= sp * 0.25 * delta
				p.y += sp * (0.8 + p.z * 0.4) * delta
			"snow":
				p.x += sin(t * 1.5 + p.z * 20.0) * 18.0 * delta - 8.0 * delta
				p.y += (40.0 + p.z * 40.0) * delta
			"blizzard":
				p.x -= (260.0 + p.z * 140.0) * delta
				p.y += (90.0 + p.z * 60.0) * delta + sin(t * 3.0 + p.z * 30.0) * 30.0 * delta
			"ashfall":
				p.x += sin(t * 1.1 + p.z * 20.0) * 14.0 * delta + 6.0 * delta
				p.y += (26.0 + p.z * 30.0) * delta
			"leaves":
				p.x += (18.0 + sin(t * 0.9 + p.z * 12.0) * 40.0) * delta
				p.y += (34.0 + p.z * 20.0) * delta
			"petals":
				p.x += (25.0 + sin(t * 1.2 + p.z * 15.0) * 30.0) * delta
				p.y += (28.0 + p.z * 22.0) * delta
			"sandstorm":
				p.x += (420.0 + p.z * 260.0) * delta
				p.y += sin(t * 2.0 + p.z * 25.0) * 40.0 * delta
		if special.has("wind") and kind != "sandstorm":
			p.x -= float(special.wind) * 300.0 * delta
		if p.y > size.y + 8.0:
			p.y -= size.y + 16.0
			p.x = randf() * size.x
		if p.x < -16.0:
			p.x += size.x + 32.0
		elif p.x > size.x + 16.0:
			p.x -= size.x + 32.0
		parts[i] = p
	# Lightning in storms, with thunder a moment later.
	if kind == "storm" and strength > 0.5:
		flash_timer -= delta
		if flash_timer <= 0.0:
			flash = 1.0
			bolt_x = randf()
			flash_timer = randf_range(4.0, 12.0) / maxf(1.0, float(special.get("lightning", 1.0)))
			thunder_delay = randf_range(0.3, 1.2)
	flash = move_toward(flash, 0.0, delta * 3.0)
	if thunder_delay >= 0.0:
		thunder_delay -= delta
		if thunder_delay < 0.0:
			thunder.play()
	# Puddles build up in rain and dry out slowly.
	if kind in ["rain", "storm"]:
		wetness = move_toward(wetness, strength, delta * 0.02)
	else:
		wetness = move_toward(wetness, 0.0, delta * 0.004)
	night = _night_amount(hours)
	var clear := kind == "clear" or strength < 0.2
	fireflies = night > 0.5 and clear and biome in GREEN and CreatureSeasons.current in ["spring", "summer"]
	aurora = night > 0.6 and clear and (biome in ["tundra", "snow"] or CreatureSeasons.current == "winter")
	if bool(special.get("aurora", false)) and night > 0.5:
		aurora = true
	var shift := (cam_pos - last_cam) * zoom
	last_cam = cam_pos
	fly_amount = move_toward(fly_amount, 1.0 if fireflies else 0.0, delta * 0.4)
	var want_flies := int(28 * fly_amount)
	while flies.size() < want_flies:
		flies.append(Vector3(randf() * size.x, randf() * size.y, randf()))
	while flies.size() > want_flies:
		flies.pop_back()
	for i in flies.size():
		var f: Vector3 = flies[i]
		f.x += sin(t * 0.7 + f.z * 40.0) * 12.0 * delta - shift.x
		f.y += cos(t * 0.5 + f.z * 25.0) * 10.0 * delta - shift.y
		f.x = fposmod(f.x, size.x)
		f.y = fposmod(f.y, size.y)
		flies[i] = f
	aur_amount = move_toward(aur_amount, 1.0 if aurora else 0.0, delta * 0.25)
	var meteor_rate := 0.06 * float(special.get("meteors", 1.0))
	if night > 0.6 and (clear or special.has("meteors")) and randf() < delta * meteor_rate:
		stars.append([Vector2(randf() * size.x, randf() * size.y * 0.5), Vector2(randf_range(-1, 1) * 420.0, 260.0), 0.0])
	for i in range(stars.size() - 1, -1, -1):
		var st: Array = stars[i]
		st[0] += st[1] * delta
		st[2] += delta
		if st[2] > 0.9:
			stars.remove_at(i)
	var hot := biome in ["desert", "volcano"] and hours > 10.5 and hours < 16.5 and clear
	if float(special.get("sun", 0.0)) > 0.0:
		hot = true
	heat = move_toward(heat, 1.0 if hot else 0.0, delta * 0.3)
	var golden := (hours > 6.0 and hours < 8.5) or (hours > 16.5 and hours < 19.0)
	beams = move_toward(beams, 1.0 if golden and biome in WOODS and kind in ["clear", "petals", "leaves"] else 0.0, delta * 0.3)
	tint = Color(1, 1, 1).lerp(Color(0.34, 0.38, 0.58), night)
	_ambient_step(delta, shift)

func _update_sounds(delta: float) -> void:
	var wanted := {
		"rain": kind in ["rain", "storm"],
		"snow": kind in ["snow", "blizzard"],
		"wind": kind in ["blizzard", "sandstorm"],
		"sand": kind == "sandstorm"}
	for sound_kind in ambience:
		var sound: AudioStreamPlayer = ambience[sound_kind]
		if bool(wanted.get(sound_kind, false)) and strength > 0.05:
			var base := -24.0 if sound_kind == "wind" else -16.0
			if kind == "snow" and sound_kind == "snow": base = -22.0
			sound.volume_db = base + linear_to_db(maxf(0.001, strength))
			if not sound.playing: sound.play()
		elif sound.playing:
			sound.stop()

# ---------- Drawing ----------

func _draw() -> void:
	if not visible or world == null or world.exact_world == null: return
	_ambient_draw()
	if aur_amount > 0.0:
		var cols := [Color(0.3, 1.0, 0.55), Color(0.3, 0.9, 0.9), Color(0.7, 0.45, 1.0)]
		for k in 3:
			var x := 0.0
			while x < size.x:
				var y := size.y * (0.12 + 0.13 * k) + sin(x * 0.006 + t * 0.25 + k * 1.7) * 40.0
				var hgt := 50.0 + 30.0 * sin(x * 0.011 + t * 0.4 + k)
				var c: Color = cols[k]
				c.a = 0.22 * aur_amount * (0.6 + 0.4 * sin(x * 0.02 + t * 0.8 + k * 2.0))
				draw_rect(Rect2(x, y, 8, hgt), c)
				x += 8.0
	for st: Array in stars:
		var pos: Vector2 = st[0]
		var dir: Vector2 = (st[1] as Vector2).normalized()
		var a: float = 1.0 - float(st[2]) / 0.9
		for k in 8:
			draw_rect(Rect2(pos - dir * k * 5.0, Vector2(3, 3)), Color(1, 1, 0.9, a * (1.0 - k / 8.0)))
	for f: Vector3 in flies:
		var blink := 0.5 + 0.5 * sin(t * 2.0 + f.z * 50.0)
		if blink > 0.35:
			var a := (blink - 0.35) * 1.5 * fly_amount
			draw_rect(Rect2(f.x - 6, f.y - 6, 16, 16), Color(0.8, 1.0, 0.4, 0.12 * a))
			draw_rect(Rect2(f.x - 3, f.y - 3, 10, 10), Color(0.85, 1.0, 0.45, 0.25 * a))
			draw_rect(Rect2(f.x, f.y, 4, 4), Color(0.97, 1.0, 0.65, a))
	if strength <= 0.0 and flash <= 0.0:
		return
	var light := Color(1, 1, 1).lerp(tint, 0.6)
	var s := strength
	match kind:
		"rain", "storm":
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.15, 0.2, 0.35, 0.18 * s * (1.6 if kind == "storm" else 1.0)))
			var c := Color(0.75, 0.85, 1.0) * light
			c.a = 0.55
			# All drops in one batched call (was four rects per drop).
			var slant := 0.25 + float(special.get("wind", 0.0)) * 0.5
			var drops := PackedVector2Array()
			drops.resize(parts.size() * 2)
			var i := 0
			for p: Vector3 in parts:
				var ln := 10.0 + p.z * 8.0
				drops[i] = Vector2(p.x + 1.0, p.y + 3.0)
				drops[i + 1] = Vector2(p.x + 1.0 + 0.75 * ln * slant, p.y - 0.75 * ln)
				i += 2
			if not drops.is_empty():
				draw_multiline(drops, c, 3.0)
		"snow", "blizzard":
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.85, 0.9, 1.0, (0.10 if kind == "snow" else 0.28) * s))
			var c := Color(1, 1, 1) * light
			c.a = 0.9
			for p: Vector3 in parts:
				var d := 3.0 if p.z < 0.6 else 4.0
				draw_rect(Rect2(p.x, p.y, d, d), c)
		"sandstorm":
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.85, 0.68, 0.42, 0.34 * s))
			var c := Color(0.95, 0.82, 0.56) * light
			c.a = 0.8
			# Creature Game: at least one screen pixel tall (drawn at 1/4 scale).
			for p: Vector3 in parts:
				draw_rect(Rect2(p.x, p.y, 10.0 + p.z * 16.0, 4.0), c)
		"ashfall":
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.35, 0.3, 0.28, 0.16 * s))
			var c := Color(0.55, 0.52, 0.5) * light
			c.a = 0.85
			for p: Vector3 in parts:
				draw_rect(Rect2(p.x, p.y, 2, 2), c)
		"leaves":
			var leaf_cols := [Color(0.85, 0.35, 0.12), Color(0.95, 0.6, 0.15), Color(0.8, 0.22, 0.15), Color(0.9, 0.75, 0.25)]
			for p: Vector3 in parts:
				var c: Color = leaf_cols[int(p.z * 4.0) % 4] * light
				c.a = 0.95
				match int(t * 2.5 + p.z * 10.0) % 3:
					0:
						draw_rect(Rect2(p.x, p.y, 3, 2), c)
					1:
						draw_rect(Rect2(p.x, p.y, 2, 3), c)
					_:
						draw_rect(Rect2(p.x, p.y, 3, 1), c)
		"petals":
			var c := Color(1.0, 0.75, 0.86) * light
			c.a = 0.95
			for p: Vector3 in parts:
				if int(t * 3.0 + p.z * 10.0) % 2 == 0:
					draw_rect(Rect2(p.x, p.y, 2, 2), c)
				else:
					draw_rect(Rect2(p.x, p.y, 3, 1), c)
		"fog":
			var c := Color(0.9, 0.92, 0.95) * light
			draw_rect(Rect2(Vector2.ZERO, size), Color(c.r, c.g, c.b, 0.30 * s))
			for k in 6:
				var y := fposmod(k * size.y / 6.0 + t * 6.0, size.y + 80.0) - 40.0
				var x := sin(t * 0.2 + k) * 60.0
				draw_rect(Rect2(x - 80.0, y, size.x + 160.0, 28.0), Color(c.r, c.g, c.b, 0.10 * s))
	_draw_special()
	if flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.45 * flash))

## Creature Game: the extra looks of a legendary's event.
func _draw_special() -> void:
	if special.is_empty():
		return
	var fade := clampf(float(special.get("fade", 1.0)), 0.0, 1.0)
	if special.has("darkness"):
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.06, float(special.darkness) * fade))
	if special.has("overlay"):
		var c: Color = special.overlay
		draw_rect(Rect2(Vector2.ZERO, size), Color(c.r, c.g, c.b, c.a * fade))
	if float(special.get("sun", 0.0)) > 0.0 and night < 0.4:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.95, 0.7, 0.10 * float(special.sun) * fade))
	if bool(special.get("rainbow", false)) and night < 0.4:
		var colours := [Color(1, 0.2, 0.2), Color(1, 0.6, 0.1), Color(1, 0.95, 0.2), Color(0.3, 0.9, 0.3),
			Color(0.3, 0.6, 1), Color(0.5, 0.3, 0.9)]
		var centre := Vector2(size.x * 0.5, size.y * 1.05)
		var radius := size.x * 0.55
		for band in colours.size():
			var col: Color = colours[band]
			col.a = 0.22 * fade
			var r := radius - band * 14.0
			var steps := 90
			for i in steps:
				var a := PI + PI * float(i) / steps
				var point := centre + Vector2(cos(a), sin(a)) * r
				draw_rect(Rect2(point, Vector2(16, 14)), col)
	if bool(special.get("moon", false)) and night > 0.4:
		var moon_at := Vector2(size.x * 0.82, size.y * 0.16)
		draw_circle(moon_at, 150.0, Color(0.85, 0.9, 1.0, 0.12 * fade))
		draw_circle(moon_at, 90.0, Color(0.97, 0.97, 0.9, 0.85 * fade))

# ---------- Ambience ----------

func _ambient_step(delta: float, shift: Vector2) -> void:
	var want := int(30 * beams)
	while motes.size() < want:
		motes.append(Vector3(randf() * size.x, randf() * size.y, randf()))
	while motes.size() > want:
		motes.pop_back()
	for i in motes.size():
		var m: Vector3 = motes[i]
		m.x = fposmod(m.x + sin(t * 0.4 + m.z * 30.0) * 6.0 * delta - shift.x, size.x)
		m.y = fposmod(m.y - 4.0 * delta + cos(t * 0.3 + m.z * 20.0) * 4.0 * delta - shift.y, size.y)
		motes[i] = m
	bird_timer -= delta
	if bird_timer <= 0.0:
		bird_timer = randf_range(20.0, 45.0)
		if night < 0.3 and kind in ["clear", "petals", "leaves"]:
			var from_left := randf() < 0.5
			var pos := Vector2(-60.0 if from_left else size.x + 60.0, randf_range(0.1, 0.9) * size.y)
			var vel := Vector2(170.0 if from_left else -170.0, randf_range(-40.0, 40.0))
			flocks.append([pos, vel, randi_range(4, 7)])
	for i in range(flocks.size() - 1, -1, -1):
		var f: Array = flocks[i]
		f[0] = (f[0] as Vector2) + (f[1] as Vector2) * delta - shift
		var p: Vector2 = f[0]
		if p.x < -200.0 or p.x > size.x + 200.0 or p.y < -200.0 or p.y > size.y + 200.0:
			flocks.remove_at(i)

func _ambient_draw() -> void:
	# Cloud shadows drifting across the land (world-anchored), thicker in bad weather.
	var cover := 0.25
	if kind in ["rain", "snow", "fog"]:
		cover = 0.6
	elif kind in ["storm", "blizzard"]:
		cover = 0.9
	if night < 0.6:
		var drift := Vector2(t * 9.0, t * 3.0)
		var cell := 220.0
		var half := size / zoom / 2.0
		var tl := cam_pos - half - drift
		var gx0 := floori(tl.x / cell) - 1
		var gy0 := floori(tl.y / cell) - 1
		for gy in range(gy0, gy0 + int(size.y / zoom / cell) + 3):
			for gx in range(gx0, gx0 + int(size.x / zoom / cell) + 3):
				var hh := posmod((gx * 73856093) ^ (gy * 19349663), 1000)
				if hh / 1000.0 > cover:
					continue
				var wc := Vector2(gx * cell + (hh % 97), gy * cell + (hh % 61)) + drift
				var sp := (wc - cam_pos) * zoom + size / 2.0
				var r := (60.0 + hh % 60) * zoom
				var a := 0.035 * (1.0 - night)
				# Two soft rings (was four): each ring is a full-size translucent
				# circle redrawn every frame, a lot of fill on a phone screen.
				for ring in 2:
					var rr := r * (1.0 - ring * 0.35)
					draw_circle(sp, rr, Color(0, 0, 0.05, a * 1.9))
					draw_circle(sp + Vector2(rr * 0.6, rr * 0.15), rr * 0.7, Color(0, 0, 0.05, a * 1.5))
	# Lightning bolt during the flash of a storm.
	if kind == "storm" and flash > 0.6:
		var bx := fposmod(bolt_x, 1.0) * size.x
		var y := 0.0
		var x := bx
		while y < size.y * 0.7:
			var nx := x + (randf() - 0.5) * 30.0
			draw_line(Vector2(x, y), Vector2(nx, y + 22.0), Color(1, 1, 0.85, flash), 3.0)
			x = nx
			y += 22.0
	# Heat shimmer: faint wavering bands and a warm haze.
	if heat > 0.01:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.75, 0.4, 0.05 * heat))
		var y := 0.0
		while y < size.y:
			var off := sin(t * 3.0 + y * 0.05) * 4.0
			draw_rect(Rect2(off, y, size.x, 3), Color(1, 1, 1, 0.035 * heat))
			y += 11.0
	# Sunbeams slanting through the trees, with dust motes.
	if beams > 0.01:
		for k in 4:
			var x0 := fposmod(k * size.x / 4.0 + t * 6.0, size.x + 200.0) - 100.0
			var band := PackedVector2Array([Vector2(x0, 0), Vector2(x0 + 60, 0), Vector2(x0 - 140, size.y), Vector2(x0 - 200, size.y)])
			draw_colored_polygon(band, Color(1.0, 0.9, 0.55, 0.07 * beams))
		for m: Vector3 in motes:
			var a := (0.5 + 0.5 * sin(t * 1.5 + m.z * 40.0)) * beams
			draw_rect(Rect2(m.x, m.y, 3, 3), Color(1.0, 0.95, 0.7, 0.7 * a))
	# Bird shadows in a loose V.
	for f: Array in flocks:
		var p: Vector2 = f[0]
		var dir := signf((f[1] as Vector2).x)
		var flap := int(t * 6.0) % 2
		for b in int(f[2]):
			var row := (b + 1) / 2
			var side := 1 if b % 2 == 0 else -1
			var bp := p + Vector2(-dir * row * 22.0, side * row * 16.0)
			var c := Color(0, 0, 0, 0.28)
			draw_rect(Rect2(bp + Vector2(-8, -2 if flap == 0 else 0), Vector2(6, 3)), c)
			draw_rect(Rect2(bp + Vector2(2, -2 if flap == 0 else 0), Vector2(6, 3)), c)
			draw_rect(Rect2(bp + Vector2(-2, 1), Vector2(4, 3)), c)
	# Stars twinkling in calm water on clear nights.
	if night > 0.6 and kind == "clear":
		# Spots kept until the view's cell range or the map changes.
		var first := Vector2i(floori(view.position.x / 16.0), floori(view.position.y / 16.0))
		var last := Vector2i(floori(view.end.x / 16.0), floori(view.end.y / 16.0))
		var key := [first, last, world.exact_world, int(world.get("map_art_revision"))]
		if key != water_star_key:
			water_star_key = key
			water_star_spots.clear()
			for ty in range(first.y, last.y + 1):
				for tx in range(first.x, last.x + 1):
					var h := _hash(tx * 17 + 3, ty * 29 + 7)
					if h >= 6:
						continue
					var tile: SourceTile = world.exact_world.tile_at(Vector2i(tx, ty))
					if tile == null or not tile.is_water or tile.is_lava:
						continue
					water_star_spots.append(Vector3i(tx, ty, h))
		for spot: Vector3i in water_star_spots:
			var h := spot.z
			var a := (0.5 + 0.5 * sin(t * 2.0 + h * 1.7)) * (night - 0.6) * 2.5
			var wp := Vector2(spot.x * 16 + 2 + h * 2, spot.y * 16 + 3 + (h * 5) % 10)
			var sp := (wp - cam_pos) * zoom + size / 2.0
			draw_rect(Rect2(sp, Vector2(2.4, 2.4)), Color(1, 1, 0.92, 0.8 * clampf(a, 0.0, 1.0)))

var water_star_key: Array = []
var water_star_spots: Array = []


## Puddles on sand and paths while it rains, drying out afterwards.
## Puddle spots in view, kept until the view's cell range or the map changes
## (scanning every cell in view each frame cost ~1 ms on phones zoomed out).
var puddle_key: Array = []
var puddle_spots: Array = []

func _draw_puddles() -> void:
	if wetness <= 0.05 or world == null or world.exact_world == null:
		return
	var player_cell: Vector2i = world._player_cell()
	var first := Vector2i(floori(view.position.x / 16.0), floori(view.position.y / 16.0))
	var last := Vector2i(floori(view.end.x / 16.0), floori(view.end.y / 16.0))
	var key := [first, last, world.exact_world, int(world.get("map_art_revision"))]
	if key != puddle_key:
		puddle_key = key
		puddle_spots.clear()
		for ty in range(first.y, last.y + 1):
			for tx in range(first.x, last.x + 1):
				var h := _hash(tx * 9 + 4, ty * 13 + 6)
				if h >= 14:
					continue
				var tile: SourceTile = world.exact_world.tile_at(Vector2i(tx, ty))
				if tile == null or tile.is_water or not tile.name_upper.is_empty():
					continue
				var ground := tile.name
				if not (ground.begins_with("sand") or ground.begins_with("path") or ground in ["green9", "green10", "green11", "green12"]):
					continue
				if tile.is_tidal:
					continue
				puddle_spots.append(Vector3i(tx, ty, h))
	for spot: Vector3i in puddle_spots:
		var h := spot.z
		if Vector2i(spot.x, spot.y) == player_cell:
			continue
		var wp := Vector2(spot.x * 16 + 3 + h % 4, spot.y * 16 + 5 + h % 5)
		var p := (wp - cam_pos) * zoom + size / 2.0
		var w := (6.0 + (h % 4) * 1.5) * zoom
		var a := clampf(wetness * 1.4 - (h % 10) * 0.05, 0.0, 1.0)
		puddle_layer.draw_rect(Rect2(p + Vector2(zoom, 0), Vector2(w, 4 * zoom)), Color(0.42, 0.55, 0.78, 0.55 * a))
		puddle_layer.draw_rect(Rect2(p + Vector2(0, zoom), Vector2(w + 2 * zoom, 2 * zoom)), Color(0.42, 0.55, 0.78, 0.55 * a))
		puddle_layer.draw_rect(Rect2(p + Vector2(2 * zoom, zoom), Vector2(2 * zoom, zoom)), Color(0.85, 0.92, 1.0, 0.7 * a))
		if kind in ["rain", "storm"] and fposmod(t * 1.3 + h * 0.1, 1.0) < 0.35:
			puddle_layer.draw_rect(Rect2(p + Vector2(w / 2.0, zoom), Vector2(2 * zoom, zoom)), Color(1, 1, 1, 0.6 * a))

func _hash(x: int, y: int) -> int:
	return posmod((x * 73856093) ^ (y * 19349663), 100)
