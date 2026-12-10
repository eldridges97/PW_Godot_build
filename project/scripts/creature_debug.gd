extends CanvasLayer

# Creature Game test overlay. F1 shows/hides the panel, F3 toggles the FPS
# counter. Every button works with the mouse (or a tap on remote desktop) and
# never takes keyboard focus away from the game.

static var no_wild_encounters := false
static var no_night_ghosts := false
static var walk_through_walls := false
static var fast_walk := false
## Marks every cell of the current island explored (minimap and map screen),
## and again on each island reached while it stays on.
static var reveal_map := false
var revealed_bounds := Rect2i()
var frame_worst := 0.0
var frame_window := 0.0
var fps_detail := ""
## Script time of each frame: a node that runs first stamps the start, this
## layer (which runs last) the end. Godot's TIME_PROCESS monitor is the
## slowest frame of the last second including drawing and the wait for the
## screen, so it read 22 ms on a phone running at 59 FPS.
var frame_start_usec := 0
var script_sum := 0.0
var script_max := 0.0
var script_frames := 0
var reveal_check := 0.0
var render_cpu_sum := 0.0
var render_gpu_sum := 0.0
var render_frames := 0

const BIOMES := ["FOREST", "DEEP_FOREST", "SAVANNA", "DESERT", "OASIS", "MOUNTAIN",
	"SNOW", "BEACH", "WOODED_LAKE", "RIVER", "GRAVEYARD", "VOLCANO", "RUINS"]

var main: Node
var panel: PanelContainer
var scroll: ScrollContainer
var content: VBoxContainer
var info: Label
var fps_label: Label
var status: Label
var biome_button: Button
var biome_index := 0
var toggles := {}
var weather_button: Button
var season_button: Button
var legend_button: Button
var legend_index := 0
const CreatureSeasons = preload("res://scripts/creature_seasons.gd")
const CreatureArchipelagoScript = preload("res://scripts/creature_archipelago.gd")
# Move test tools: scripted wild foes and move sets for the party lead.
const MOVE_TEST_FOES := [
	{"name": "Fake Out", "species": "meowscarada", "moves": ["FAKE_OUT"]},
	{"name": "Protects", "species": "kingambit", "moves": ["KINGS_SHIELD", "SPIKY_SHIELD", "BANEFUL_BUNKER", "SILK_TRAP"]},
	{"name": "Taunt/Yawn", "species": "sylveon", "moves": ["TAUNT", "YAWN", "WISH", "AQUA_RING"]},
	{"name": "Snow", "species": "cetitan", "moves": ["HAIL", "SNOWSCAPE", "ICE_SHARD", "TACKLE"]},
	{"name": "U-turn", "species": "lokix", "moves": ["U_TURN", "FIRST_IMPRESSION", "OBSTRUCT", "BURNING_BULWARK"]},
]
const LEAD_TEST_SETS := [
	["U_TURN", "VOLT_SWITCH", "FAKE_OUT", "TAUNT"],
	["KINGS_SHIELD", "SPIKY_SHIELD", "BANEFUL_BUNKER", "YAWN"],
	["WISH", "AQUA_RING", "HAIL", "SNOWSCAPE"],
	["X_SCISSOR", "MOONBLAST", "DRAIN_PUNCH", "FLIP_TURN"],
]
var move_test_index := 0
var lead_set_index := 0
var move_test_button: Button

func _ready() -> void:
	layer = 120
	# Draw at half scale: the game renders at 320x180, so this keeps the text
	# small but sharp.
	scale = Vector2(0.5, 0.5)
	main = get_parent()
	fps_label = Label.new()
	fps_label.position = Vector2(2, 1)
	fps_label.add_theme_font_size_override("font_size", 12)
	fps_label.add_theme_color_override("font_color", Color(1, 1, 0.4))
	fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
	fps_label.add_theme_constant_override("outline_size", 3)
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.visible = false
	add_child(fps_label)
	var first := Node.new()
	first.name = "FrameStart"
	first.process_priority = -1000000
	first.set_script(_frame_start_script())
	first.set("debug", self)
	add_child(first)
	process_priority = 1000000

	panel = PanelContainer.new()
	panel.position = Vector2(400, 4)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.1, 0.86)
	style.border_color = Color(0.5, 0.8, 1.0)
	style.set_border_width_all(1)
	style.set_content_margin_all(3)
	panel.add_theme_stylebox_override("panel", style)
	panel.visible = false
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	# Scrolls (mouse wheel / drag) when it is taller than the screen.
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	scroll.add_child(box)
	content = box

	_label(box, "TEST TOOLS  (F1 hide)", Color(0.6, 0.9, 1.0))
	info = _label(box, "", Color.WHITE)
	status = _label(box, "", Color(1, 0.85, 0.5))
	_toggle(box, "No wild encounters", "no_wild_encounters")
	_toggle(box, "No night ghosts", "no_night_ghosts")
	_toggle(box, "Walk through walls", "walk_through_walls")
	_toggle(box, "Fast walk", "fast_walk")
	_toggle(box, "Reveal whole map", "reveal_map")
	_toggle_fps(box)

	_label(box, "Teleport (tour)", Color(0.6, 0.9, 1.0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	box.add_child(row)
	_button(row, "<", func(): _cycle_biome(-1))
	biome_button = _button(row, BIOMES[0], func(): _teleport_to_biome(BIOMES[biome_index]))
	biome_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(row, ">", func(): _cycle_biome(1))
	var tour_row := HBoxContainer.new()
	tour_row.add_theme_constant_override("separation", 1)
	box.add_child(tour_row)
	var next_button := _button(tour_row, "Next biome", _next_biome)
	next_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var random_button := _button(tour_row, "Random spot", _teleport_random)
	random_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 1)
	box.add_child(time_row)
	_button(time_row, "Day", func(): _set_time(0.25))
	_button(time_row, "Night", func(): _set_time(-1.0))
	_button(time_row, "+3h", func(): _add_hours(3.0))
	_button(time_row, "+1 day", func(): _add_hours(24.0))
	_button(time_row, "To change", _skip_to_transition)

	season_button = _button(box, "Season: calendar", _cycle_season)
	weather_button = _button(box, "Weather: natural", _cycle_weather)
	island_button = _button(box, "New islands: random type", _cycle_island_type)

	var mon_row := HBoxContainer.new()
	mon_row.add_theme_constant_override("separation", 1)
	box.add_child(mon_row)
	var heal_button := _button(mon_row, "Heal party", _heal_party)
	heal_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var battle_button := _button(mon_row, "Random battle", _random_battle)
	battle_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var egg_button := _button(mon_row, "Eggs", _place_eggs)
	egg_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var move_row := HBoxContainer.new()
	move_row.add_theme_constant_override("separation", 1)
	box.add_child(move_row)
	var gen9_button := _button(move_row, "Gen 9 battle", _gen9_battle)
	gen9_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	move_test_button = _button(move_row, "Foe: " + String(MOVE_TEST_FOES[0].name), _move_test_battle)
	move_test_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(move_row, ">", _cycle_move_test)
	var lead_row := HBoxContainer.new()
	lead_row.add_theme_constant_override("separation", 1)
	box.add_child(lead_row)
	var lead_moves_button := _button(lead_row, "Lead test moves", _lead_test_moves)
	lead_moves_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lead_learn_button := _button(lead_row, "Lead: next lv learns", _lead_next_learn)
	lead_learn_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var party_row := HBoxContainer.new()
	party_row.add_theme_constant_override("separation", 1)
	box.add_child(party_row)
	var add_button := _button(party_row, "Add Gen 9 mon L40", _add_gen9_member)
	add_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var level_button := _button(party_row, "Lead +10 lv", _lead_plus_levels)
	level_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var field_row := HBoxContainer.new()
	field_row.add_theme_constant_override("separation", 1)
	box.add_child(field_row)
	_button(field_row, "<", func(): _cycle_field_move(-1))
	field_move_button = _button(field_row, "", _add_field_move_member)
	field_move_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(field_row, ">", func(): _cycle_field_move(1))
	field_move_button.text = "Add field mon: DIG"
	field_team_button = _button(box, "Field team: all moves (replaces party)", _field_team)
	legend_button = _button(box, "Legend site: start event + go", _legend_event)
	_button(box, "Fly on/off (no Pokemon needed)", _toggle_fly)
	_button(box, "To nearest map edge (flying)", _to_map_edge)

func _label(parent: Node, text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 9)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 150
	parent.add_child(label)
	return label

## Creature Game: island type for islands generated from now on (not ones
## already visited or cached).
const IslandRecipeScript = preload("res://scripts/island_recipe.gd")
const ISLAND_TYPES := ["", "classic", "volcanic", "frozen", "desert", "jungle", "lakeland", "archipelago", "isles", "hotspot", "arc", "atoll", "caldera", "fjordland", "barrier", "karst", "twin", "showcase"]
var island_button: Button
var island_type_index := 0

func _cycle_island_type() -> void:
	island_type_index = (island_type_index + 1) % ISLAND_TYPES.size()
	IslandRecipeScript.force_type = ISLAND_TYPES[island_type_index]
	island_button.text = "New islands: %s" % ("random type" if island_type_index == 0 else ISLAND_TYPES[island_type_index])

func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 9)
	button.custom_minimum_size.y = 14
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _toggle(parent: Node, text: String, flag: String) -> void:
	var check := CheckBox.new()
	check.text = text
	check.focus_mode = Control.FOCUS_NONE
	check.add_theme_font_size_override("font_size", 9)
	check.toggled.connect(func(on: bool): _set_flag(flag, on))
	parent.add_child(check)
	toggles[flag] = check

func _set_flag(flag: String, on: bool) -> void:
	match flag:
		"reveal_map":
			reveal_map = on
			revealed_bounds = Rect2i()
		"no_wild_encounters": no_wild_encounters = on
		"no_night_ghosts": no_night_ghosts = on
		"walk_through_walls": walk_through_walls = on
		"fast_walk":
			fast_walk = on
			var world := _world()
			if not on and world != null and world.get("player") != null and world.get("player").has_method("set_field_speed_multiplier"):
				world.get("player").call("set_field_speed_multiplier", 1.0)

func _constant(world: Node, name: String, fallback: float) -> float:
	var script: Script = world.get_script()
	while script != null:
		var constants := script.get_script_constant_map()
		if constants.has(name): return float(constants[name])
		script = script.get_base_script()
	return fallback

func _toggle_fps(parent: Node) -> void:
	var check := CheckBox.new()
	check.text = "FPS counter (F3)"
	check.focus_mode = Control.FOCUS_NONE
	check.add_theme_font_size_override("font_size", 9)
	check.toggled.connect(func(on: bool): fps_label.visible = on)
	parent.add_child(check)
	toggles["fps"] = check

func toggle_panel() -> void:
	panel.visible = not panel.visible

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match (event as InputEventKey).physical_keycode:
		KEY_F1:
			panel.visible = not panel.visible
			get_viewport().set_input_as_handled()
		KEY_F3:
			(toggles["fps"] as CheckBox).button_pressed = not fps_label.visible
			get_viewport().set_input_as_handled()

func _reveal_island(world: Node) -> void:
	var exact = world.get("exact_world")
	if exact == null or not bool(world.get("exact_world_mode")) or world.get("active_area_id") != "OVERWORLD":
		return
	var bounds: Rect2i = exact.bounds()
	var discovered: Dictionary = world.discovered_cells
	# Arriving on an island clears the explored map, so refill when it shrinks.
	if bounds == revealed_bounds and discovered.size() >= bounds.size.x * bounds.size.y:
		return
	revealed_bounds = bounds
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			discovered[world._cell_key(Vector2i(x, y))] = true
	status.text = "Map revealed"
	# Draw the revealed map now at a larger work slice, instead of waiting
	# for the map to sit still and then drawing it 4 ms a frame (took a
	# minute or two on phones; Dec 7).
	if main != null and not bool(main.get("map_cache_warming")) and not bool(main.get("map_building")):
		var raster: GDScript = preload("res://scripts/source_map_raster.gd")
		raster.slice_usec = 12000
		await main._warm_map_cache()
		raster.slice_usec = 4000

func _world() -> Node:
	var world = main.get("world") if main != null else null
	return world if world != null and is_instance_valid(world) else null

func _process(_delta: float) -> void:
	if panel.visible:
		var view := get_viewport().get_visible_rect().size / scale
		var wanted := content.get_combined_minimum_size()
		scroll.custom_minimum_size = Vector2(wanted.x + 12.0, minf(wanted.y, view.y - 16.0))
		panel.size = Vector2.ZERO
		panel.position = Vector2(view.x - panel.size.x - 4, 4)
	if fps_label.visible:
		# Script time per frame (process + physics) against draw work: high
		# script ms means the CPU is the limit, low script ms with low FPS
		# means drawing (GPU) is. The worst frame of the last second shows
		# stutter that the average hides.
		frame_worst = maxf(frame_worst, _delta)
		frame_window += _delta
		# Renderer time of the previous frame: its CPU side (walking and
		# batching what is drawn) and the GPU (Dec 7).
		var vp := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(vp, true)
		render_cpu_sum += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		render_gpu_sum += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		render_frames += 1
		if frame_start_usec > 0:
			var spent := float(Time.get_ticks_usec() - frame_start_usec) / 1000.0
			script_sum += spent
			script_max = maxf(script_max, spent)
			script_frames += 1
		if frame_window >= 1.0:
			frame_window = 0.0
			fps_detail = "script %.1f ms (max %.1f)  physics %.1f ms  worst frame %d ms\nrender cpu %.1f ms  gpu %.1f ms  draw calls %d  objects %d
memory %d MB  free %d MB" % [
				script_sum / maxi(script_frames, 1), script_max,
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				int(frame_worst * 1000.0),
				render_cpu_sum / maxi(render_frames, 1), render_gpu_sum / maxi(render_frames, 1),
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
				CreatureArchipelagoScript.game_memory_mb(), CreatureArchipelagoScript.free_memory_mb()]
			frame_worst = 0.0
			script_sum = 0.0; script_max = 0.0; script_frames = 0
			render_cpu_sum = 0.0; render_gpu_sum = 0.0; render_frames = 0
		var travel := ""
		if is_instance_valid(main) and is_instance_valid(main.get("archipelago")):
			travel = "
" + String(main.archipelago.timing_text())
		fps_label.text = "FPS %d  %s%s" % [Engine.get_frames_per_second(), fps_detail, travel]
	var world := _world()
	if world == null:
		return
	if reveal_map:
		reveal_check -= _delta
		if reveal_check <= 0.0:
			reveal_check = 1.0
			_reveal_island(world)
	var player = world.get("player")
	if fast_walk and player != null and player.has_method("set_field_speed_multiplier") \
			and String(world.get("active_field_move")).is_empty():
		player.call("set_field_speed_multiplier", 2.5)
	if panel.visible and Engine.get_process_frames() % 10 == 0 and player != null:
		var cell: Vector2i = world.call("_player_cell")
		var night := bool(world.call("_is_night_time"))
		var season_text := "%s day %d" % [CreatureSeasons.current.to_upper(), CreatureSeasons.day_of_season]
		if CreatureSeasons.blend > 0.0:
			season_text += " > %s %d%%" % [CreatureSeasons.next.to_upper(), int(CreatureSeasons.blend * 100.0)]
		var weather = world.get_node_or_null("WorldEnvironmentSystem/RandomWorldWeather")
		if weather != null and weather.get("kind") != null:
			season_text += "  %s %d%%" % [String(weather.kind).to_upper(), int(float(weather.strength) * 100.0)]
		var facing = player.get("facing")
		var ahead: Vector2i = cell + (Vector2i(facing) if facing is Vector2 else Vector2i.DOWN)
		info.text = "Cell %d,%d\n%s  %s\n%s\nHere: %s\nAhead: %s" % [cell.x, cell.y, String(world.call("biome_at", cell)), "NIGHT" if night else "DAY", season_text, _tile_text(world, cell), _tile_text(world, ahead)]
		info.text += "\n" + _archipelago_text()

func _next_biome() -> void:
	_cycle_biome(1)
	_teleport_to_biome(BIOMES[biome_index])

func _cycle_biome(step: int) -> void:
	biome_index = posmod(biome_index + step, BIOMES.size())
	biome_button.text = BIOMES[biome_index]

func _teleport_to_biome(biome: String) -> void:
	var world := _world()
	if world == null: return
	var origin: Vector2i = world.call("_player_cell")
	# Search outward in rings, skipping the area right around the player so a
	# repeated press moves on to the next patch of that biome.
	for radius in range(12, 420, 3):
		for offset in range(-radius, radius + 1, 3):
			for cell in [origin + Vector2i(offset, -radius), origin + Vector2i(offset, radius),
					origin + Vector2i(-radius, offset), origin + Vector2i(radius, offset)]:
				if not String(world.call("biome_at", cell)).begins_with(biome):
					continue
				if not bool(world.call("_is_walkable", cell)):
					continue
				_move_player(world, cell)
				status.text = "Went to %s" % biome
				return
	status.text = "No %s on this island" % biome

func _teleport_random() -> void:
	var world := _world()
	if world == null: return
	var origin: Vector2i = world.call("_player_cell")
	for attempt in range(400):
		var cell := origin + Vector2i(randi_range(-150, 150), randi_range(-150, 150))
		if bool(world.call("_is_walkable", cell)):
			_move_player(world, cell)
			status.text = "Random spot: %s" % String(world.call("biome_at", cell))
			return
	status.text = "No open ground found"

func _move_player(world: Node, cell: Vector2i) -> void:
	var player = world.get("player")
	player.position = world.call("_cell_center", cell)
	if world.has_method("_sync_follower_to_player"):
		world.call("_sync_follower_to_player")

func _day_seconds(world: Node) -> float:
	return _constant(world, "WORLD_DAY_SECONDS", 1200.0)

func _set_time(fraction: float) -> void:
	var world := _world()
	if world == null: return
	var day := _day_seconds(world)
	var elapsed := float(world.get("world_elapsed_seconds"))
	var start := floorf(elapsed / day) * day
	if fraction < 0.0:
		fraction = _constant(world, "NIGHT_START_FRACTION", 0.75) + 0.09
	var target := start + fraction * day
	if target < elapsed: target += day
	world.set("world_elapsed_seconds", target)
	status.text = "Time set to %s" % ("night" if fraction > 0.5 else "day")

func _add_hours(hours: float) -> void:
	var world := _world()
	if world == null: return
	world.set("world_elapsed_seconds", float(world.get("world_elapsed_seconds")) + _day_seconds(world) * hours / 24.0)
	status.text = "+%d hours" % int(hours)
	if CreatureSeasons.forced >= 0:
		CreatureSeasons.forced = -1
		season_button.text = "Season: calendar"

func _skip_to_transition() -> void:
	var world := _world()
	if world == null: return
	CreatureSeasons.forced = -1
	season_button.text = "Season: calendar"
	var elapsed := float(world.get("world_elapsed_seconds"))
	var target: float = CreatureSeasons.transition_start(elapsed)
	if target <= elapsed:
		target += CreatureSeasons.SEASON_DAYS * CreatureSeasons.DAY_SECONDS
	world.set("world_elapsed_seconds", target)
	status.text = "Start of the season change"

func _cycle_season() -> void:
	CreatureSeasons.forced = CreatureSeasons.forced + 1
	if CreatureSeasons.forced >= CreatureSeasons.SEASONS.size():
		CreatureSeasons.forced = -1
	season_button.text = "Season: calendar" if CreatureSeasons.forced < 0 else "Season: " + String(CreatureSeasons.SEASONS[CreatureSeasons.forced]).capitalize()

func _cycle_weather() -> void:
	var world := _world()
	if world == null: return
	var weather = world.get_node_or_null("WorldEnvironmentSystem/RandomWorldWeather")
	if weather == null or not weather.has_method("force"):
		status.text = "Weather not ready"
		return
	var next_index: int = int(weather.forced) + 1
	if next_index >= weather.kinds().size():
		next_index = -1
	weather.force(next_index)
	weather_button.text = "Weather: natural" if next_index < 0 else "Weather: " + String(weather.kinds()[next_index])

func _heal_party() -> void:
	var party = main.get("caught_pokemon")
	if not party is Array: return
	for pokemon in party:
		if pokemon is Dictionary and not bool(pokemon.get("is_egg", false)):
			pokemon["hp"] = int(pokemon.get("max_hp", pokemon.get("hp", 1)))
			pokemon["status"] = ""
	status.text = "Party healed"

func _random_battle() -> void:
	var world := _world()
	if world == null: return
	if bool(main.get("battle_active")):
		status.text = "Already in a battle"
		return
	var all := PokemonData.all_species()
	var species := ""
	for attempt in range(50):
		var pick := String(all[randi() % all.size()])
		if pick.begins_with("mega_") or pick.begins_with("unown_king"): continue
		if PokemonData.texture(pick, "front") == null: continue
		species = pick
		break
	if species.is_empty(): return
	var context := {"id": "test_battle", "kind": "wild", "can_run": true,
		"can_catch": true, "fixed_level": true, "party": [{"species": species, "level": 10}]}
	world.set("pending_battle_context", context.duplicate(true))
	world.emit_signal("battle_requested", context)
	status.text = "Battle: %s" % species.to_upper()

func _start_test_battle(member: Dictionary) -> void:
	var world := _world()
	if world == null: return
	if bool(main.get("battle_active")):
		status.text = "Already in a battle"
		return
	var context := {"id": "test_battle", "kind": "wild", "can_run": true,
		"can_catch": true, "fixed_level": true, "party": [member]}
	world.set("pending_battle_context", context.duplicate(true))
	world.emit_signal("battle_requested", context)

func _gen9_battle() -> void:
	var species := _random_gen9()
	if species.is_empty():
		status.text = "No Gen 9 species"
		return
	_start_test_battle({"species": species, "level": 30})
	status.text = "Gen 9 battle: %s L30" % species.to_upper()

func _add_gen9_member() -> void:
	var party = main.get("caught_pokemon")
	if not party is Array: return
	if (party as Array).size() >= 6:
		status.text = "Party full"
		return
	var species := _random_gen9()
	if species.is_empty(): return
	var pokemon := BattleEngine.make_pokemon(species, 40)
	(party as Array).append(pokemon)
	status.text = "Added %s L40: %s" % [species.to_upper(), ", ".join(pokemon.get("moves", []))]

func _lead_plus_levels() -> void:
	var lead := _lead_pokemon()
	if lead.is_empty(): return
	var species := String(lead.get("species", ""))
	var level := mini(100, int(lead.get("level", 1)) + 10)
	lead["level"] = level
	PokemonState.apply_stats(lead, false)
	lead["exp"] = BattleEngine.exp_for_level(species, level)
	status.text = "%s now L%d" % [species.to_upper(), level]

func _random_gen9() -> String:
	var picks: Array[String] = []
	for raw in PokemonData.all_species():
		var species := String(raw)
		if species.begins_with("mega_"): continue
		if int(PokemonData.info(species).get("dex", 0)) < 906: continue
		if PokemonData.texture(species, "front") == null: continue
		picks.append(species)
	if picks.is_empty():
		return ""
	return picks[randi() % picks.size()]

func _cycle_move_test() -> void:
	move_test_index = (move_test_index + 1) % MOVE_TEST_FOES.size()
	move_test_button.text = "Foe: " + String(MOVE_TEST_FOES[move_test_index].name)

func _move_test_battle() -> void:
	var foe: Dictionary = MOVE_TEST_FOES[move_test_index]
	var species := String(foe.species)
	if PokemonData.info(species).is_empty():
		status.text = "Missing species " + species
		return
	_start_test_battle({"species": species, "level": 25, "moves": (foe.moves as Array).duplicate()})
	status.text = "Test foe %s: %s" % [species.to_upper(), ", ".join(foe.moves)]

func _lead_pokemon() -> Dictionary:
	var party = main.get("caught_pokemon")
	if not party is Array: return {}
	for pokemon in party:
		if pokemon is Dictionary and not bool(pokemon.get("is_egg", false)):
			return pokemon
	return {}

func _lead_test_moves() -> void:
	var lead := _lead_pokemon()
	if lead.is_empty(): return
	var moves: Array = (LEAD_TEST_SETS[lead_set_index] as Array).duplicate()
	lead_set_index = (lead_set_index + 1) % LEAD_TEST_SETS.size()
	lead["moves"] = moves
	BattleEngine.refill_pp(lead)
	status.text = "Lead moves: " + ", ".join(moves)

func _lead_next_learn() -> void:
	var lead := _lead_pokemon()
	if lead.is_empty(): return
	var species := String(lead.get("species", ""))
	var level := int(lead.get("level", 1))
	var known: Array = lead.get("moves", [])
	var target := -1
	for check_level in range(level + 1, 101):
		for move_name in BattleEngine.moves_learned_at_level(species, check_level):
			if not known.has(move_name):
				target = check_level
				break
		if target > 0: break
	if target < 0:
		status.text = "No later level-up move for " + species
		return
	lead["level"] = target - 1
	PokemonState.apply_stats(lead, true)
	lead["exp"] = BattleEngine.exp_for_level(species, target) - 1
	status.text = "%s now L%d, learns %s at L%d" % [species.to_upper(), target - 1,
		", ".join(BattleEngine.moves_learned_at_level(species, target)), target]

## Field-move helpers. Each move's pick is the Pokemon with the most field
## moves (ties: highest base stats), so one pick covers as much as possible.
## Six Pokemon can cover at most 14 of the 15 moves: PAINT is Smeargle's alone
## and Smeargle has nothing else, so the full team covers everything but PAINT.
## Each entry is one member's moves; the species is chosen at runtime.
const FIELD_TEAM_PLAN := [
	["DIG", "HEADBUTT", "REPEL"],
	["POWER", "SURF", "TELEPORT"],
	["ATTACK", "CUT", "RIDE"],
	["FLY", "SMASH"],
	["BUILD", "FLASH"],
	["CHARM", "SURF"],
]
const FIELD_MEMBER_LEVEL := 50
var field_move_index := 0
var field_move_button: Button
var field_team_button: Button
var saved_party: Array = []
var field_candidates := {}
var field_best := {}

func _field_candidates() -> Dictionary:
	if not field_candidates.is_empty():
		return field_candidates
	for raw in PokemonData.all_species():
		var species := String(raw)
		var data := PokemonData.info(species)
		if species.begins_with("mega_") or not String(data.get("mega_base_species", "")).is_empty(): continue
		var moves := FieldMoveData.field_moves_for(species)
		if moves.is_empty(): continue
		var total := 0
		for stat in data.get("stats", []): total += int(stat)
		field_candidates[species] = {"moves": moves, "total": total}
	return field_candidates

func _usable(species: String) -> bool:
	return PokemonData.texture(species, "front") != null and PokemonData.texture(species, "overworld") != null

## Best species with every move in `wanted`. `exact` (team plan) also needs
## no other moves; otherwise more field moves win. Ties: highest base stats.
func _best_field_species(wanted: Array, exact: bool) -> String:
	var key := ",".join(wanted) + ("=" if exact else "")
	if field_best.has(key):
		return field_best[key]
	var all := _field_candidates()
	var matches: Array = []
	for species in all:
		var moves: Array = all[species].moves
		var ok := true
		for move in wanted:
			if not moves.has(move): ok = false
		if ok and not (exact and moves.size() != wanted.size()):
			matches.append(species)
	matches.sort()
	# Ties keep name order, so the pick never changes between runs.
	matches.sort_custom(func(a, b): return _field_score(a) > _field_score(b) or (_field_score(a) == _field_score(b) and a < b))
	var best := ""
	# Loading sprites is slow, so check them only until one works.
	for species in matches:
		if _usable(species):
			best = species
			break
	field_best[key] = best
	return best

func _field_score(species: String) -> int:
	var entry: Dictionary = field_candidates[species]
	return (entry.moves as Array).size() * 10000 + int(entry.total)

func _cycle_field_move(step: int) -> void:
	var order: Array = FieldMoveData.FIELD_MOVE_ORDER
	field_move_index = posmod(field_move_index + step, order.size())
	var move := String(order[field_move_index])
	var species := _best_field_species([move], false)
	field_move_button.text = "Add %s: %s" % [move, species.to_upper() if not species.is_empty() else "none"]

func _make_field_member(species: String) -> Dictionary:
	var pokemon := BattleEngine.make_pokemon(species, FIELD_MEMBER_LEVEL)
	pokemon["exp"] = BattleEngine.exp_for_level(species, FIELD_MEMBER_LEVEL)
	return pokemon

func _add_field_move_member() -> void:
	var party = main.get("caught_pokemon")
	if not party is Array: return
	if (party as Array).size() >= 6:
		status.text = "Party full"
		return
	var move := String(FieldMoveData.FIELD_MOVE_ORDER[field_move_index])
	var species := _best_field_species([move], false)
	if species.is_empty():
		status.text = "No Pokemon has " + move
		return
	(party as Array).append(_make_field_member(species))
	status.text = "Added %s L%d: %s" % [species.to_upper(), FIELD_MEMBER_LEVEL,
		" / ".join(FieldMoveData.field_moves_for(species))]

func _field_team() -> void:
	var party = main.get("caught_pokemon")
	if not party is Array: return
	var world := _world()
	if world != null and not String(world.get("active_field_move")).is_empty():
		status.text = "Stop the active field move first"
		return
	if bool(main.get("battle_active")):
		status.text = "Not during a battle"
		return
	if not saved_party.is_empty():
		# Second press puts the old party back.
		(party as Array).clear()
		(party as Array).append_array(saved_party)
		saved_party = []
		field_team_button.text = "Field team: all moves (replaces party)"
		status.text = "Old party restored"
		return
	var team: Array = []
	var names: Array[String] = []
	var covered := {}
	for wanted in FIELD_TEAM_PLAN:
		var species := _best_field_species(wanted, true)
		if species.is_empty(): species = _best_field_species(wanted, false)
		if species.is_empty(): continue
		team.append(_make_field_member(species))
		names.append(species.to_upper())
		for move in FieldMoveData.field_moves_for(species): covered[move] = true
	if team.is_empty():
		status.text = "No field team found"
		return
	saved_party = (party as Array).duplicate()
	(party as Array).clear()
	(party as Array).append_array(team)
	field_team_button.text = "Restore old party"
	var missing: Array[String] = []
	for move in FieldMoveData.FIELD_MOVE_ORDER:
		if not covered.has(move): missing.append(String(move))
	status.text = "Field team: %s. Missing: %s" % [", ".join(names), ", ".join(missing) if not missing.is_empty() else "none"]

func _tile_text(world: Node, cell: Vector2i) -> String:
	var exact = world.get("exact_world")
	if exact == null:
		return "-"
	var tile = exact.tile_at(cell)
	if tile == null:
		return "none"
	var text: String = tile.name + ("" if tile.name_upper.is_empty() else " / " + tile.name_upper)
	# Which picture this tile is drawn with (for chasing tiles that miss the
	# season art): "live" = seasonal art, "pack" = art pack, "base" = original.
	var spec: Dictionary = SourceWorldData.render_spec(tile, false, 0, 0)
	var texture = spec.get("texture")
	if texture != null:
		var shown = texture.get("current") if texture.has_method("use") else texture
		var source := "other"
		if shown != null and shown in preload("res://scripts/creature_seasons.gd").live.values():
			source = "live"
		elif shown != null and shown in load("res://scripts/gen3_overhaul.gd").replacements.values():
			source = "pack"
		elif shown != null and shown in load("res://scripts/gen3_overhaul.gd").baseline.values():
			source = "base"
		text += " [%s%s]" % [source, "" if texture.has_method("use") else " direct"]
	return text

## Lays four wild eggs of different species around the player (egg colours,
## shiver and rain puddles can be checked without waiting for breeding).
func _place_eggs() -> void:
	var world := _world()
	if world == null or not world.has_method("_add_wild_egg"):
		return
	var cell: Vector2i = world.call("_player_cell")
	var picks := [["bulbasaur", Vector2i(2, 0)], ["charmander", Vector2i(-2, 0)],
		["squirtle", Vector2i(0, 2)], ["pikachu", Vector2i(0, -2)]]
	for pick in picks:
		world.call("_add_wild_egg", String(pick[0]), cell + Vector2i(pick[1]))
	status.text = "Laid 4 eggs around you"

## Starts the next legend site's event on this island today and takes you
## close to it (for testing the encounters).
func _legend_event() -> void:
	var world := _world()
	if world == null:
		return
	var legends = world.get("creature_legends")
	if legends == null:
		status.text = "No legend system"
		return
	var species: String = legends.force_next(legend_index)
	legend_index += 1
	var sites: Dictionary = world.get_meta("creature_legend_sites", {})
	if not sites.has(species):
		status.text = species
		return
	var site: Vector2i = sites[species]
	var spot := site + Vector2i(0, 6)
	for offset in [Vector2i(0, 6), Vector2i(6, 0), Vector2i(-6, 0), Vector2i(0, -6), Vector2i(4, 4), Vector2i(-4, -4)]:
		if bool(world.call("_is_walkable", site + offset)):
			spot = site + offset
			break
	_move_player(world, spot)
	status.text = "%s at %d,%d (event may need day/night)" % [species.to_upper(), site.x, site.y]

## Seamless archipelago: island grid cell and the background job.
func _archipelago_text() -> String:
	var main := get_parent()
	var archipelago = main.get("archipelago")
	var grid: Vector2i = main.get("current_world_grid")
	var text := "Island %d,%d" % [grid.x, grid.y]
	if archipelago == null or not is_instance_valid(archipelago):
		return text
	if archipelago.busy():
		text += "  making %s %ds" % [archipelago.thread_key, (Time.get_ticks_msec() - archipelago.started_msec) / 1000]
	var ready := ""
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var island: Dictionary = archipelago.island_for(grid + direction)
		ready += "+" if SourceWorldCache.has_cache(int(island.seed), int(island.size)) else "-"
	return text + "  ready W E N S: " + ready

## Seamless archipelago test: fly out to sea a few cells inside the nearest
## map edge, facing outward. Keep flying that way to cross to the next island.
func _to_map_edge() -> void:
	var world := _world()
	if world == null or String(world.get("active_area_id")) != "OVERWORLD":
		status.text = "Only on the overworld"
		return
	var bounds: Rect2i = world.call("get_map_bounds")
	var cell: Vector2i = world.call("_player_cell")
	var distances := {
		Vector2i.LEFT: cell.x - bounds.position.x, Vector2i.RIGHT: bounds.end.x - 1 - cell.x,
		Vector2i.UP: cell.y - bounds.position.y, Vector2i.DOWN: bounds.end.y - 1 - cell.y}
	var direction: Vector2i = Vector2i.LEFT
	for key in distances:
		if distances[key] < distances[direction]:
			direction = key
	var target := cell
	match direction:
		Vector2i.LEFT: target.x = bounds.position.x + 6
		Vector2i.RIGHT: target.x = bounds.end.x - 7
		Vector2i.UP: target.y = bounds.position.y + 6
		_: target.y = bounds.end.y - 7
	if String(world.get("active_field_move")) != "FLY":
		_toggle_fly()
	_move_player(world, target)
	world.get("player").set("facing", Vector2(direction))
	status.text = "At the %s edge: keep flying that way" % {Vector2i.LEFT: "west", Vector2i.RIGHT: "east", Vector2i.UP: "north", Vector2i.DOWN: "south"}[direction]

## Flies with a stand-in PIDGEOT: over trees, water and off the island edge to
## the next island. Press again (over open ground) to land.
func _toggle_fly() -> void:
	var world := _world()
	if world == null:
		return
	if String(world.get("active_field_move")) == "FLY":
		if not bool(world.call("_valid_fly_landing", world.call("_player_cell"))):
			status.text = "Fly over open ground to land"
			return
		world.call("clear_active_field_move", false)
		status.text = "Landed"
		return
	var flyer := {"species": "pidgeot", "nickname": "PIDGEOT", "level": 50, "hp": 150, "max_hp": 150,
		"moves": ["FLY"], "creature_debug_flyer": true}
	if bool(world.call("set_active_field_move", flyer, "FLY")):
		status.text = "Flying (F1 > Fly again to land)"
	else:
		status.text = "Could not fly here"

## The node that stamps the start of each frame's scripts.
static func _frame_start_script() -> GDScript:
	var gd := GDScript.new()
	gd.source_code = "extends Node\nvar debug: Node\nfunc _process(_d: float) -> void:\n\tif debug != null: debug.frame_start_usec = Time.get_ticks_usec()\n"
	gd.reload()
	return gd
