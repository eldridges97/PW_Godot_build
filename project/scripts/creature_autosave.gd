extends Node

# Creature Game: autosave. Saves quietly every few minutes of play (only when
# you are walking around: not in a battle, menu or message), and once more when
# the game window is closed.

const INTERVAL_SECONDS := 300.0

var main: Node
var timer := 0.0
var saving := false
var quitting := false

func _ready() -> void:
	main = get_parent()
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Let us save before the window closes.
	get_tree().set_auto_accept_quit(false)

func _can_save() -> bool:
	if main == null or saving:
		return false
	if not bool(main.get("started")) or bool(main.get("generating")):
		return false
	var coop = main.get("coop_game")
	if coop != null and bool(coop.get("active")):
		return false
	var world = main.get("world")
	if world == null or not is_instance_valid(world):
		return false
	return bool(world.get("generated")) and not bool(world.get("restoring_saved_tiles")) \
		and not bool(world.get("arrival_finishing"))

func _process(delta: float) -> void:
	if quitting:
		return
	timer += delta
	if timer < INTERVAL_SECONDS:
		return
	if not _can_save():
		return
	var world = main.get("world")
	# Wait for a calm moment: walking around, nothing open.
	if not bool(world.get("gameplay_enabled")) or bool(main.get("battle_active")) or bool(main.get("game_menu_open")) \
			or get_tree().paused:
		return
	timer = 0.0
	_save()

func _save() -> void:
	saving = true
	main.set_meta("creature_quiet_save", true)
	var ok: bool = await main.call("_save_current_game_for_quit")
	main.set_meta("creature_quiet_save", false)
	saving = false
	print("Creature autosave: %s" % ("saved" if ok else "FAILED"))

func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or quitting:
		return
	quitting = true
	if _can_save() and not bool(main.get("battle_active")):
		saving = true
		main.set_meta("creature_quiet_save", true)
		await main.call("_save_current_game_for_quit")
	get_tree().quit()
