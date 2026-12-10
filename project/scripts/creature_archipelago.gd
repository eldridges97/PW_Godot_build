extends Node

# Creature Game: seamless archipelago (phase 1).
#
# Every grid cell of the world map holds one island. Its seed and size come
# from the home island's seed (grid 0,0) and the grid position, so a neighbour
# is known before anyone has been there. While the player explores, this node
# generates the nearest neighbour islands on a background thread and writes
# them to the world cache, so crossing the sea to the next island needs no
# prompt and no generation wait (main.gd _travel_adjacent_world loads the
# cached island while showing open sea).

const IslandRecipeScript = preload("res://scripts/island_recipe.gd")
const DIRECTIONS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const CHECK_SECONDS := 2.0
# Start background work only after the player has been on an island a little
# while (the arrival build is still busy right after travel).
const SETTLE_SECONDS := 8.0

var main: Node
var timer := 0.0
var settle := 0.0
var thread: Thread
var thread_key := ""            # "seed:size" being generated
var job_grid := Vector2i.ZERO     # grid cell of the current job
var job_pid := -1               # background generator process (or -1)
var job_started_unix := 0      # when the current job began (unix seconds)
var failed: Dictionary = {}     # "seed:size" -> true (generation error; do not retry)
var salt: Dictionary = {}       # grid -> retry count after a failed arrival (not saved:
                                # a successful island's seed is saved in adjacent_worlds)
var started_msec := 0
## Timings for the FPS overlay (F3), so phone tests can be read off a
## screenshot: the last background island, the last crossing (control back,
## island finished) and whether that crossing had to wait for a generator.
var last_generation := ""
var last_crossing := ""
var crossing_started := 0
var crossing_control_ms := 0
var crossing_waited := false

func _ready() -> void:
	main = get_parent()
	name = "CreatureArchipelago"
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The next landmass piece's coast across a strait (phase 6).
	add_child(preload("res://scripts/creature_far_coast.gd").new())

static func _mix(value: int) -> int:
	# SplitMix64 finaliser (wrapping 64-bit arithmetic).
	value = (value ^ (value >> 30)) * -4658895280553007687
	value = (value ^ (value >> 27)) * -7723592293110705685
	return value ^ (value >> 31)

func home_seed() -> int:
	if main.current_world_grid == Vector2i.ZERO and is_instance_valid(main.world):
		return int(main.world.world_seed)
	var home: Variant = main.adjacent_worlds.get("0,0", {})
	if home is Dictionary and home.has("seed"):
		return int(home.seed)
	# Old saves made before the archipelago (home not recorded): any fixed
	# value keeps the unvisited islands stable for this save from now on.
	return int(main.world.world_seed) ^ 0x41524348

## {seed, size} for the island at a grid cell. Visited islands keep what they
## were created with; unvisited ones are derived from the home seed.
func island_for(grid: Vector2i) -> Dictionary:
	var home := home_seed()
	var derived := derived_island(home, grid, int(salt.get(grid, 0)))
	var group := landmass_group(home, grid)
	var saved: Variant = main.adjacent_worlds.get(main._world_grid_key(grid), {})
	var island: Dictionary
	if saved is Dictionary and saved.has("seed"):
		island = {"seed": int(saved.seed), "size": int(saved.get("size", 1))}
	else:
		island = derived
		if not group.is_empty(): island.size = int(group.size)
		IslandRecipeScript.landmark_hints[int(island.seed)] = landmark_rotation(grid)
	# A piece of a big landmass (only while it still has its own seed: an
	# island made before the landmass existed stays an island).
	if not group.is_empty() and int(island.seed) == int(derived.seed):
		var hint := landmass_hint(home, grid, group)
		# No strait toward a neighbour that was already made as an island.
		for side in hint.join.duplicate():
			var other: Vector2i = grid + LANDMASS_SIDES[side]
			var other_saved: Variant = main.adjacent_worlds.get(main._world_grid_key(other), {})
			if other_saved is Dictionary and other_saved.has("seed") and int(other_saved.seed) != int(derived_island(home, other, int(salt.get(other, 0))).seed):
				hint.join.erase(side)
				hint.edges.erase(side)
		IslandRecipeScript.landmass_hints[int(island.seed)] = hint
	return island

## Seed and size of an unvisited grid cell (salt: retries after failures).
static func derived_island(home: int, grid: Vector2i, salt_value := 0) -> Dictionary:
	# y is mixed on its own first: with both coordinates only multiplied, (x, y)
	# and (-x, -y) gave the same seed (two odd factors), so opposite grid cells
	# held the same island. Islands already visited keep their saved seed.
	var mixed := _mix(home ^ _mix(grid.x * 73856093 ^ _mix(grid.y * 19349663 + 0x5EA5) ^ salt_value * 0x9E3779B9))
	var seed_value := 1 + posmod(mixed, 2147483646)
	# Same size spread as the original "new area" (Java radius presets 1-4).
	var size_index := 1 + posmod(mixed >> 33, 4)
	return {"seed": seed_value, "size": size_index}

# --- Big landmasses (phase 6) -------------------------------------------------
# The grid is cut into 3x3 blocks. About half the blocks hold one landmass of
# 2-3 neighbouring grid cells: each cell is one piece, built as a large island
# whose land runs out to the sides it shares with the other pieces and stops
# at a narrow strait there (surf across to the next piece). The pieces share a
# type and a climate that runs across the whole landmass. The home island
# (0, 0) is never part of one.
const LANDMASS_PERCENT := 50
const LANDMASS_SIDES := {"L": Vector2i.LEFT, "R": Vector2i.RIGHT, "U": Vector2i.UP, "D": Vector2i.DOWN}
const LANDMASS_SHAPES := [
	[Vector2i(0, 0), Vector2i(1, 0)],
	[Vector2i(0, 0), Vector2i(0, 1)],
	[Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)],
	[Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2)],
	[Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)],
	[Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)],
	[Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],
	[Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)],
]
const LANDMASS_TYPES := ["classic", "classic", "volcanic", "frozen", "desert", "jungle", "lakeland"]

## {members, size, type, dry} of the landmass holding this grid cell, or {}.
static func landmass_group(home: int, grid: Vector2i) -> Dictionary:
	var block := Vector2i(floori(grid.x / 3.0), floori(grid.y / 3.0))
	var h := _mix(home ^ _mix(block.x * 83492791 ^ block.y * 19349663 ^ 0x4C414E44))
	if posmod(h, 100) >= LANDMASS_PERCENT:
		return {}
	var shape: Array = LANDMASS_SHAPES[posmod(h >> 8, LANDMASS_SHAPES.size())]
	var extent := Vector2i.ZERO
	for cell in shape: extent = Vector2i(maxi(extent.x, cell.x), maxi(extent.y, cell.y))
	var anchor := block * 3 + Vector2i(posmod(h >> 16, 3 - extent.x), posmod(h >> 20, 3 - extent.y))
	var members: Array[Vector2i] = []
	for cell in shape:
		members.append(anchor + Vector2i(cell))
	if Vector2i.ZERO in members or grid not in members:
		return {}
	return {
		"members": members,
		"size": 3 + posmod(h >> 24, 2),
		"type": LANDMASS_TYPES[posmod(h >> 28, LANDMASS_TYPES.size())],
		"dry": float(posmod(h >> 36, 360)) * PI / 180.0,
		"extent": extent + Vector2i.ONE,
	}

## Recipe hint for one piece (island_recipe.gd landmass_hints).
static func landmass_hint(home: int, grid: Vector2i, group: Dictionary) -> Dictionary:
	var members: Array = group.members
	var low: Vector2i = members[0]
	for cell in members: low = Vector2i(mini(low.x, cell.x), mini(low.y, cell.y))
	var extent: Vector2i = group.extent
	var centre := Vector2(low) + Vector2(extent - Vector2i.ONE) * 0.5
	var join: Array = []
	var edges := {}
	for side in LANDMASS_SIDES:
		var other: Vector2i = grid + LANDMASS_SIDES[side]
		if other not in members:
			continue
		join.append(side)
		# One seed per shared edge, the same from both sides.
		var first := Vector2i(mini(grid.x, other.x), mini(grid.y, other.y))
		edges[side] = posmod(_mix(home ^ _mix(first.x * 2654435761 ^ first.y * 40503 ^ (1 if side in ["L", "R"] else 2) * 0x51A17)), 1 << 30)
	return {
		"type": group.type, "join": join, "edges": edges, "dry": group.dry,
		"offset": [float(grid.x) - centre.x, float(grid.y) - centre.y],
		"span": maxi(extent.x, extent.y),
	}

## Landmark rotation: in every 2x2 block of grid cells, one fixed island always
## gets the mansion, one (picked separately) the Regi cave, and so on, so
## none goes missing for long. Fixed by the home seed and the grid, so co-op
## players get the same islands. The random odds per island type still add
## more on other islands.
func landmark_rotation(grid: Vector2i) -> Array:
	var block := Vector2i(floori(grid.x / 2.0), floori(grid.y / 2.0))
	var out: Array = []
	var landmarks := ["mansion", "regi", "ruins", "oasis"]
	for i in landmarks.size():
		var h := _mix(home_seed() ^ _mix(block.x * 83492791 ^ block.y * 50331653 ^ (i + 1) * 0x2545F491))
		if block * 2 + Vector2i(posmod(h, 2), posmod(h >> 7, 2)) == grid:
			out.append(landmarks[i])
	return out

## The island at this grid cell could not be built: use another seed next time.
func note_failure(grid: Vector2i) -> void:
	failed[_job_key(island_for(grid))] = true
	salt[grid] = int(salt.get(grid, 0)) + 1

static func _job_key(island: Dictionary) -> String:
	return "%d:%d" % [int(island.seed), int(island.size)]

# --- Preload: within PRELOAD_CELLS of an edge whose neighbour is cached, load
# that island and convert it to game data on a thread, so the crossing only
# has to build it. (A few seconds of thread work; generation itself stays in
# its own process.) Dropped again when the player turns away from that edge.
const PRELOAD_CELLS := 48
const DROP_CELLS := 140
var preload_thread: Thread
var preload_key := ""
var preload_grid := Vector2i.ZERO
var prepared: Dictionary = {}   # {seed, size, grid, result, exact_world}

static func _preload_job(seed_value: int, size_index: int) -> Dictionary:
	var result: Dictionary = SourceWorldCache.load_result(seed_value, size_index)
	if result.is_empty():
		return {}
	var exact = SourceExactWorldAdapter.from_generator_result(result, SourceJavaRandom.new(absi(seed_value) ^ 0x535041574E))
	return {"seed": seed_value, "size": size_index, "result": result, "exact_world": exact}

func _collect_preload() -> void:
	if preload_thread == null or preload_thread.is_alive():
		return
	var done: Dictionary = preload_thread.wait_to_finish()
	preload_thread = null
	if not done.is_empty():
		done["grid"] = preload_grid
		prepared = done
		print("Creature archipelago: island %s preloaded for crossing (%d ms)" % [preload_key, Time.get_ticks_msec() - preload_started])
	preload_key = ""

var preload_started := 0
var preload_timer := 0.0

func _edge_distance(direction: Vector2i) -> int:
	var bounds: Rect2i = main.world.get_map_bounds()
	var cell: Vector2i = main.world._player_cell()
	match direction:
		Vector2i.LEFT: return cell.x - bounds.position.x
		Vector2i.RIGHT: return bounds.end.x - 1 - cell.x
		Vector2i.UP: return cell.y - bounds.position.y
		_: return bounds.end.y - 1 - cell.y

func _update_preload() -> void:
	_collect_preload()
	var grid: Vector2i = main.current_world_grid
	if not prepared.is_empty():
		var held: Vector2i = prepared.grid
		if (held - grid).length_squared() != 1 or _edge_distance(held - grid) > DROP_CELLS:
			prepared = {} # turned away (or already elsewhere): free the memory
	if preload_thread != null or not _phone_can_start(PRELOAD_NEED_MB):
		return
	for direction in DIRECTIONS:
		if _edge_distance(direction) > PRELOAD_CELLS:
			continue
		# Only an edge the player is heading for (not the one just arrived from).
		var facing: Variant = main.world.player.get("facing")
		if facing is Vector2 and Vector2(direction).dot(facing) <= 0.0:
			continue
		var island := island_for(grid + direction)
		var key := _job_key(island)
		if not prepared.is_empty() and _job_key(prepared) == key:
			return
		if is_generating(island) or not SourceWorldCache.has_cache(int(island.seed), int(island.size)):
			continue
		preload_thread = Thread.new()
		preload_key = key
		preload_grid = grid + direction
		preload_started = Time.get_ticks_msec()
		if preload_thread.start(_preload_job.bind(int(island.seed), int(island.size)), Thread.PRIORITY_LOW) != OK:
			preload_thread = null
			preload_key = ""
		return

## Crossing: the preloaded island for this seed/size (waits if it is still
## loading), or {} when there is none. The memory is handed over.
func take_prepared(island: Dictionary) -> Dictionary:
	var key := _job_key(island)
	while preload_thread != null and preload_key == key and preload_thread.is_alive():
		await get_tree().process_frame
	_collect_preload()
	if prepared.is_empty() or _job_key(prepared) != key:
		prepared = {} # another neighbour's: free it before the crossing builds
		return {}
	var handed := prepared
	prepared = {}
	return handed

func busy() -> bool:
	return thread != null or job_pid > 0

func is_generating(island: Dictionary) -> bool:
	return busy() and thread_key == _job_key(island)

## Awaited by travel when the destination is still being generated here.
func wait_for(island: Dictionary) -> void:
	SourceTile.throttle_rest_msec = 0 # full speed while the crossing waits
	while is_generating(island) and _job_running():
		await get_tree().process_frame
	_collect()

## On phones the background island is generated on a thread inside the game.
## A second generation must not run next to it: the generators share static
## state, and two at once is too much for a phone's memory (teleporting to an
## edge other than the one being prepared, then crossing, froze and crashed
## the game). Waits for it at full speed.
func finish_background() -> void:
	if thread == null:
		return
	SourceTile.throttle_rest_msec = 0
	while thread != null and thread.is_alive():
		await get_tree().process_frame
	_collect()

## A crossing to another island than the one being made in the background:
## ask the thread to stop at its next stage (SourceTile.aborted) instead of
## waiting for the whole build (Dec 8 phone: "generator busy" crossings of
## 94-145 s waited for one island, then generated another). The stopped
## island is simply made again later.
var aborting := false

func stop_background() -> void:
	if thread == null:
		return
	if thread.is_alive():
		aborting = true
		SourceTile.abort_thread_id = SourceTile.throttle_thread_id
	SourceTile.throttle_rest_msec = 0
	while thread != null and thread.is_alive():
		await get_tree().process_frame
	_collect()

## Phones: a background island build peaks at ~1.7 GB more memory (size 2,
## measured Dec 8) and a preload holds 0.6-1 GB. Together, or with little
## free memory, Android killed the game (froze and closed while flying onto a
## new island). So in-game (thread) jobs run one at a time, never next to a
## held preload, and only with this much memory free. A skipped build is
## simply made at the crossing instead.
## (Lowered Dec 8 once the phone reading worked: a size-4 build peaks at
## ~1.25 GB, and a crossing now frees the old island first anyway.)
const PRELOAD_NEED_MB := 1200
const GENERATE_NEED_MB := 800
const GENERATE_NEED_MB_PER_SIZE := 300
static var low_memory_skips := 0

## Free system memory in MB, or -1 when unknown. Godot reports "available"
## as -1 on Android, so phones read MemAvailable from /proc/meminfo.
static func free_memory_mb() -> int:
	var available := int(OS.get_memory_info().get("available", -1))
	if available >= 0:
		return available / 1048576
	var kb := _proc_kb("/proc/meminfo", "MemAvailable:")
	return kb / 1024 if kb >= 0 else -1

## Memory this game uses in MB: Godot's own count (debug builds only), or
## the process's resident memory from /proc (exported builds on phones).
static func game_memory_mb() -> int:
	var used := OS.get_static_memory_usage()
	if used > 0:
		return used / 1048576
	var kb := _proc_kb("/proc/self/status", "VmRSS:")
	return kb / 1024 if kb >= 0 else 0

static func _proc_kb(path: String, field: String) -> int:
	if not FileAccess.file_exists(path):
		return -1
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return -1
	# /proc files report a length of 0, so line reading stopped at once on
	# Android (F3 still showed 0 / -1 in test-dec8b). Read a raw block instead.
	var text := file.get_buffer(16384).get_string_from_utf8()
	file.close()
	for line in text.split("\n"):
		if line.begins_with(field):
			return int(line.substr(field.length()).strip_edges().split(" ")[0])
	return -1

func _phone_can_start(need_mb: int) -> bool:
	if _use_process():
		return true
	if thread != null:
		return false # never next to a running build
	if not OS.has_feature("mobile"):
		return true
	var available := free_memory_mb()
	if available < 0 or available >= need_mb:
		return true
	low_memory_skips += 1
	return false

func _job_running() -> bool:
	if job_pid > 0:
		return OS.is_process_running(job_pid)
	return thread != null and thread.is_alive()

func _collect() -> void:
	if not busy() or _job_running():
		return
	var island := thread_key.split(":")
	var ok := false
	if thread != null:
		ok = thread.wait_to_finish()
	else:
		ok = SourceWorldCache.has_cache(int(island[0]), int(island[1]))
	if aborting:
		aborting = false
		SourceTile.abort_thread_id = -1
		print("Creature archipelago: island %s stopped for a crossing" % thread_key)
		last_generation = "size %s stopped for a crossing" % island[1]
		thread = null
		thread_key = ""
		return
	if not ok:
		failed[thread_key] = true
		# The generator rejected this seed (its validator found e.g. an
		# overwritten mansion). Give that grid cell a new seed now, so the
		# background tries again instead of a crossing waiting on a seed
		# that is known to fail.
		salt[job_grid] = int(salt.get(job_grid, 0)) + 1
	print("Creature archipelago: island %s %s in %d s" % [
		thread_key, "ready" if ok else "FAILED", (Time.get_ticks_msec() - started_msec) / 1000])
	last_generation = "size %s %s in %.1f s (%s)" % [island[1], "made" if ok else "FAILED",
		(Time.get_ticks_msec() - started_msec) / 1000.0, "process" if job_pid > 0 else "thread"]
	thread = null
	job_pid = -1
	thread_key = ""

static func _generate_job(seed_value: int, size_index: int) -> bool:
	SourceTile.throttle_thread_id = OS.get_thread_caller_id()
	var result: Dictionary = SourceWorldGenerator.generate_exact_source_world(seed_value, size_index)
	SourceTile.throttle_thread_id = -1
	if result.is_empty() or result.has("generation_error"):
		return false
	return SourceWorldCache.save_result(seed_value, size_index, result)

## Rest of the in-game generator thread per 4 ms of work (SourceTile
## throttle). Phones: 6 ms, so it takes ~40% of one core while you play.
## A crossing waiting for the island lifts it (wait_for).
const THREAD_REST_MSEC_MOBILE := 6
const THREAD_REST_MSEC_DESKTOP := 0

static func _thread_rest() -> int:
	return THREAD_REST_MSEC_MOBILE if OS.has_feature("mobile") else THREAD_REST_MSEC_DESKTOP

## Generation runs in a separate headless Godot process when the project
## folder is on disk (playing from the editor or the launcher): a thread in
## the game process shares Godot's object/memory locks and slowed the game
## by 50-75%. An exported game falls back to a low-priority thread.

static func _has_project_dir() -> bool:
	return FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("project.godot"))

## Probes: run the job as an in-game thread (as on phones) even with the
## project folder on disk.
static var force_thread := false

static func _use_process() -> bool:
	return _has_project_dir() and not force_thread

func _start_job(seed_value: int, size_index: int) -> bool:
	var project_dir := ProjectSettings.globalize_path("res://")
	if _use_process():
		var args := PackedStringArray(["--headless", "--path", project_dir,
			"--script", "res://scripts/creature_island_job.gd", "--", str(seed_value), str(size_index), ",".join(PackedStringArray(IslandRecipeScript.landmark_hints.get(seed_value, []))),
			Marshalls.variant_to_base64(IslandRecipeScript.landmass_hints.get(seed_value, {}))])
		job_pid = OS.create_process(OS.get_executable_path(), args)
		if job_pid > 0:
			return true
		job_pid = -1
	SourceTile.throttle_rest_msec = _thread_rest()
	thread = Thread.new()
	if thread.start(_generate_job.bind(seed_value, size_index), Thread.PRIORITY_LOW) != OK:
		thread = null
		return false
	return true

func _can_work() -> bool:
	if not bool(main.get("started")) or bool(main.get("generating")) or bool(main.get("edge_travel_busy")):
		return false
	var coop = main.get("coop_game")
	if coop != null and is_instance_valid(coop) and bool(coop.get("active")):
		return false # online areas come from the host
	var world = main.get("world")
	if world == null or not is_instance_valid(world) or not bool(world.get("generated")) \
			or bool(world.get("arrival_finishing")):
		return false
	return String(world.active_area_id) == "OVERWORLD"

func _process(delta: float) -> void:
	# Crossing diagnostics: any frame over 0.3 s during or just after a
	# crossing goes to the log (Output / logs folder).
	if delta > 0.3 and (bool(main.get("edge_travel_busy")) or (is_instance_valid(main.world) and bool(main.world.get("arrival_finishing")))):
		print("Creature timing: long frame %d ms during crossing" % int(delta * 1000.0))
	_collect()
	if crossing_started > 0 and crossing_control_ms > 0 and is_instance_valid(main.world) 			and not bool(main.world.get("arrival_finishing")):
		last_crossing = "control %.1f s, done %.1f s%s" % [crossing_control_ms / 1000.0,
			(Time.get_ticks_msec() - crossing_started) / 1000.0, " (generator busy)" if crossing_waited else ""]
		crossing_started = 0
	if not _can_work():
		settle = 0.0
		return
	settle += delta
	timer += delta
	preload_timer += delta
	if preload_timer >= 0.5 and settle >= SETTLE_SECONDS:
		preload_timer = 0.0
		_update_preload()
	if busy() or settle < SETTLE_SECONDS or timer < CHECK_SECONDS:
		return
	timer = 0.0
	var next := _next_island()
	if next.is_empty():
		return
	if not _use_process() and (preload_thread != null or not prepared.is_empty() 			or not _phone_can_start(GENERATE_NEED_MB + GENERATE_NEED_MB_PER_SIZE * int(next.size))):
		return
	thread_key = _job_key(next)
	job_grid = next.grid
	started_msec = Time.get_ticks_msec()
	job_started_unix = int(Time.get_unix_time_from_system())
	if not _start_job(int(next.seed), int(next.size)):
		failed[thread_key] = true
		thread_key = ""
		return
	print("Creature archipelago: generating neighbour %s (island %s) in the %s" % [
		next.grid, thread_key, "background process %d" % job_pid if job_pid > 0 else "background thread"])

## Called by main when a crossing starts and when control comes back.
func crossing_begin() -> void:
	crossing_started = Time.get_ticks_msec()
	crossing_control_ms = 0
	crossing_waited = busy()

func crossing_control() -> void:
	if crossing_started > 0:
		crossing_control_ms = Time.get_ticks_msec() - crossing_started

func timing_text() -> String:
	return "last island: %s  |  last crossing: %s" % [
		last_generation if not last_generation.is_empty() else ("making one now" if busy() else "-"),
		last_crossing if not last_crossing.is_empty() else ("in progress" if crossing_started > 0 else "-")] 		+ ("  |  low-memory waits %d" % low_memory_skips if low_memory_skips > 0 else "")

## The not-yet-cached neighbour whose shared edge is closest to the player.
func _next_island() -> Dictionary:
	var world = main.world
	var bounds: Rect2i = world.get_map_bounds()
	var cell: Vector2i = world._player_cell()
	var best := {}
	var best_distance := INF
	for direction in DIRECTIONS:
		var distance: float
		match direction:
			Vector2i.LEFT: distance = cell.x - bounds.position.x
			Vector2i.RIGHT: distance = bounds.end.x - 1 - cell.x
			Vector2i.UP: distance = cell.y - bounds.position.y
			_: distance = bounds.end.y - 1 - cell.y
		if distance >= best_distance:
			continue
		# In the exported game (phones) the generator is a thread inside the
		# game process. In Dec 1 builds it held a phone in single-digit frame
		# rates for minutes right after an arrival (together with the arrival
		# build and the spring floods, both lighter now). Since Dec 6 it runs
		# again: only after the arrival is finished, and throttled on phones
		# (SourceTile.throttle_tick).
		var grid: Vector2i = main.current_world_grid + direction
		var island := island_for(grid)
		if failed.has(_job_key(island)) or SourceWorldCache.has_cache(int(island.seed), int(island.size)):
			continue
		island["grid"] = grid
		best = island
		best_distance = distance
	return best


func _exit_tree() -> void:
	if preload_thread != null:
		preload_thread.wait_to_finish() # a few seconds at most
		preload_thread = null
	if job_pid > 0:
		if OS.is_process_running(job_pid):
			# Closing mid-job: stop the generator process and drop a cache
			# file it may have been writing (it is made again next time).
			OS.kill(job_pid)
			var island := thread_key.split(":")
			var path := SourceWorldCache.cache_path(int(island[0]), int(island[1]))
			if FileAccess.file_exists(path) and FileAccess.get_modified_time(path) >= job_started_unix - 1:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		job_pid = -1
		return
	if thread == null:
		return
	if not thread.is_alive():
		thread.wait_to_finish()
		thread = null
		return
	# Thread fallback (exported game): the generator cannot be interrupted and
	# freeing scripts under it would crash, so end the process after the save.
	print("Creature archipelago: closing during background generation")
	OS.kill(OS.get_process_id())
