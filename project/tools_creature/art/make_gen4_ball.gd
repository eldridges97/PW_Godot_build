extends SceneTree
## Draws the Gen 4/5 style battle Poke Ball (12x12) and its wiggle sheet
## (36x12: upright, leaning right, leaning left) into assets/creature_battle/.
## Red shell for the recolouring in ball_shell_colors.gd (saturated pixels).
const OUTLINE := Color8(40, 40, 48)
const RED := Color8(232, 56, 40)
const RED_DARK := Color8(168, 32, 24)
const RED_LIGHT := Color8(255, 152, 128)
const WHITE := Color8(248, 248, 248)
const GREY := Color8(184, 184, 196)

func _frame(slope: float) -> Image:
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	var c := Vector2(5.5, 5.5)
	var inside: Callable = func(x: int, y: int) -> bool:
		return x >= 0 and y >= 0 and x < 12 and y < 12 and Vector2(x, y).distance_to(c) <= 5.9
	# Button centre moves with the lean.
	var button := c + Vector2(slope * 1.2, 0.0)
	for y in 12:
		for x in 12:
			if not inside.call(x, y): continue
			var edge: bool = not (inside.call(x - 1, y) and inside.call(x + 1, y) and inside.call(x, y - 1) and inside.call(x, y + 1))
			if edge:
				img.set_pixel(x, y, OUTLINE); continue
			var p := Vector2(x, y)
			var d := p.distance_to(button)
			if d < 1.1:
				img.set_pixel(x, y, WHITE); continue
			if d < 2.2:
				img.set_pixel(x, y, OUTLINE); continue
			var v := (y - 5.5) + slope * (x - 5.5)
			if absf(v) < 0.75:
				img.set_pixel(x, y, OUTLINE); continue
			if v < 0.0:
				var col := RED
				if p.distance_to(Vector2(3.4, 2.8) + Vector2(slope, 0)) < 1.2: col = RED_LIGHT
				elif x - y * 0.3 >= 7.6: col = RED_DARK
				img.set_pixel(x, y, col)
			else:
				img.set_pixel(x, y, GREY if x + y >= 15 else WHITE)
	return img

func _initialize() -> void:
	var dir := "res://assets/creature_battle/"
	var upright := _frame(0.0)
	upright.save_png(ProjectSettings.globalize_path(dir + "ball_gen4.png"))
	var sheet := Image.create(36, 12, false, Image.FORMAT_RGBA8)
	var poses := [_frame(0.0), _frame(0.45), _frame(-0.45)]
	for i in 3:
		sheet.blit_rect(poses[i], Rect2i(0, 0, 12, 12), Vector2i(i * 12, 0))
	sheet.save_png(ProjectSettings.globalize_path(dir + "ball_gen4_wiggle.png"))
	print("BALL saved")
	quit()
