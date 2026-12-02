extends Node

# Creature Game: Gen 4 style text. The game font now carries its own colours
# (dark grey letters with a light shadow), so every control drawing with it is
# set to white, which shows those colours untinted. Controls are fixed as they
# appear, after whoever made them has set them up.

const TEXT_FONT := preload("res://assets/source_text_font.fnt")
var fixed := 0
const BUTTON_STATES := ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]

func _ready() -> void:
	# Keep fixing text while the game is paused (messages pause the world).
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Run after every other script this frame, so colours they set are
	# corrected before the frame is drawn.
	process_priority = 100000
	get_tree().node_added.connect(_on_node_added)
	_sweep(get_tree().root)
	print("Creature UI: %d text controls restyled" % fixed)


func _process(_delta: float) -> void:
	# Some screens set their text colours again when they open; keep the
	# visible text untinted.
	# Every frame: a message can set its colours the moment it opens, and the
	# text would otherwise flash black and bold until the next check.
	var main := get_parent()
	if main == null:
		return
	for child in main.get_children():
		# The world map holds thousands of nodes and no text.
		if child.name == "World" or child == self:
			continue
		if child is CanvasItem and not (child as CanvasItem).visible:
			continue
		if child is Control:
			_apply(child)
		_sweep_visible(child)

func _sweep_visible(node: Node) -> void:
	for child in node.get_children():
		if child is CanvasItem and not (child as CanvasItem).visible:
			continue
		if child is Control:
			_apply(child)
		_sweep_visible(child)

func _sweep(node: Node) -> void:
	for child in node.get_children():
		_apply(child)
		_sweep(child)

func _on_node_added(node: Node) -> void:
	if node is Control:
		_apply.call_deferred(node)

func _apply(node) -> void:
	if not is_instance_valid(node) or not (node is Control):
		return
	var control := node as Control
	if control is RichTextLabel:
		if _is_text_font(control.get_theme_font("normal_font")):
			_white(control, "default_color", Color.WHITE)
		return
	if not (control is Label or control is Button or control is LineEdit):
		return
	if not _is_text_font(control.get_theme_font("font")):
		return
	# A dark tint on the node itself darkened the old black letters harmlessly;
	# it would turn the new grey letters and their light shadow black.
	if control.modulate.r + control.modulate.g + control.modulate.b < 0.9:
		control.modulate = Color(1, 1, 1, control.modulate.a)
	if control.self_modulate.r + control.self_modulate.g + control.self_modulate.b < 0.9:
		control.self_modulate = Color(1, 1, 1, control.self_modulate.a)
	if control is Label and control.get_theme_color("font_color") == Color.WHITE:
		return
	if control is Button:
		for state in BUTTON_STATES:
			_white(control, state, Color.WHITE)
		_white(control, "font_disabled_color", Color(1, 1, 1, 0.45))
	elif control is LineEdit:
		_white(control, "font_color", Color.WHITE)
		_white(control, "font_placeholder_color", Color(1, 1, 1, 0.5))
	else:
		_white(control, "font_color", Color.WHITE)

## Sets a colour only when it differs: setting one makes the control re-lay
## itself out, and doing that to every control every frame stalls the game.
func _white(control: Control, item: String, color: Color) -> void:
	if control.get_theme_color(item) == color:
		return
	fixed += 1
	control.add_theme_color_override(item, color)

func _is_text_font(font) -> bool:
	if font == null:
		return false
	if font == TEXT_FONT:
		return true
	return font is Font and String(font.resource_path).ends_with("source_text_font.fnt")
