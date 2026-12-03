extends SceneTree
## Creature Game: draws the bamboo clump (16x32, base cell at the bottom, like
## tree2) for bamboo grove pockets. Original art, Gen 3/4-style outline.
##   godot --headless --path project --script res://tools_creature/art/make_bamboo.gd
const OUT := "res://assets/source_0_8_11/tiles/creature/bamboo1.png"
const OUTLINE := Color8(32, 64, 32)
const DARK := Color8(64, 128, 48)
const BODY := Color8(112, 192, 72)
const LIGHT := Color8(176, 232, 112)
const NODE := Color8(48, 96, 40)
const LEAF := Color8(80, 160, 56)
const LEAF_DARK := Color8(40, 104, 40)
const SHADOW := Color8(24, 48, 24, 110)

var img: Image

func _init() -> void:
	img = Image.create(16, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Ground shadow under the clump.
	for x in range(2, 15):
		_put(x, 30, SHADOW)
		if x > 3 and x < 13: _put(x, 31, SHADOW)
	# Stalks: [left x, top y, bottom y, node offset]; back ones first.
	_stalk(9, 3, 29, 1)
	_stalk(2, 6, 30, 4)
	_stalk(12, 9, 30, 2)
	_stalk(5, 1, 31, 0)
	# Leaf sprays at the tips and a few along the stalks.
	_leaves(6, 1, -1)
	_leaves(10, 3, 1)
	_leaves(3, 6, -1)
	_leaves(13, 9, 1)
	_leaves(7, 12, 1)
	_leaves(4, 17, -1)
	_leaves(11, 15, 1)
	img.save_png(ProjectSettings.globalize_path(OUT))
	print("wrote ", OUT)
	quit()

func _put(x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= 16 or y >= 32: return
	if c.a < 1.0:
		var under := img.get_pixel(x, y)
		if under.a > 0.0: return
	img.set_pixel(x, y, c)

## A stalk 3 pixels wide with an outline either side and a node every 6 rows.
func _stalk(x: int, top: int, bottom: int, node_phase: int) -> void:
	for y in range(top, bottom):
		_put(x - 1, y, OUTLINE)
		_put(x + 3, y, OUTLINE)
		var node := posmod(y + node_phase, 6) == 0
		_put(x, y, NODE if node else LIGHT)
		_put(x + 1, y, NODE if node else BODY)
		_put(x + 2, y, NODE if node else DARK)
	for xx in range(x, x + 3):
		_put(xx, top - 1, OUTLINE)

## A spray of two thin leaves angled to one side (dir -1 left, 1 right).
func _leaves(x: int, y: int, dir: int) -> void:
	for i in range(5):
		_put(x + dir * (i + 1), y + i / 2, LEAF if i < 3 else LEAF_DARK)
		_put(x + dir * (i + 1), y + i / 2 + 1, LEAF_DARK)
	for i in range(4):
		_put(x + dir * (i + 1), y - 1 - i / 2, LEAF)
		_put(x + dir * (i + 1), y - i / 2, LEAF_DARK)
