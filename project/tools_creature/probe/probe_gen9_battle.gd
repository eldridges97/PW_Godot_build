extends SceneTree
# Gen 9 battle-rule checks: formula vs a hand-computed Showdown value, then
# 4000 real use_move calls for damage spread, critical rate, paralysis, burn,
# sleep length and confusion.
const BE = preload("res://scripts/battle_engine.gd")
func _init() -> void:
	var R = load("res://scripts/source_battle_rules.gd")
	# L50, 90 power, A=D=100, STAB, neutral: base 41 -> STAB 61 (roll 100), 51 (roll 85).
	print("G9 formula roll100 ", R.damage(50, 90, 100, 100, false, false, true, 1.0, 100), " (want 61)  roll85 ", R.damage(50, 90, 100, 100, false, false, true, 1.0, 85), " (want 51)  crit ", R.damage(50, 90, 100, 100, true, false, true, 1.0, 100), " (want 91)")
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var crits := 0; var lo := 99999; var hi := 0; var n := 4000
	for i in n:
		var a := BE.make_pokemon("pikachu", 50, rng, {"ability": ""})
		var d := BE.make_pokemon("rattata", 50, rng, {"ability": ""})
		d.max_hp = 9999; d.hp = 9999
		var r: Dictionary = BE.use_move(a, d, "THUNDERBOLT", rng)
		if bool(r.get("critical", false)): crits += 1
		elif int(r.damage) > 0: lo = mini(lo, int(r.damage)); hi = maxi(hi, int(r.damage))
	print("G9 thunderbolt non-crit damage %d..%d (ratio %.2f, want ~0.85)  crit rate %.1f%% (want ~4.2)" % [lo, hi, float(lo) / hi, 100.0 * crits / n])
	var slash_crits := 0
	for i in n:
		var a := BE.make_pokemon("sandslash", 50, rng, {"ability": ""}); var d := BE.make_pokemon("rattata", 50, rng, {"ability": ""})
		d.max_hp = 9999; d.hp = 9999
		if bool(BE.use_move(a, d, "SLASH", rng).get("critical", false)): slash_crits += 1
	print("G9 slash crit rate %.1f%% (want ~12.5)" % (100.0 * slash_crits / n))
	var para := 0
	for i in n:
		var p := BE.make_pokemon("rattata", 50, rng); p.status = "PARALYSIS"
		if BE.can_act(p, rng, "", "TACKLE").contains("paralyzed"): para += 1
	print("G9 full paralysis %.1f%% (want 25)" % (100.0 * para / n))
	var burned := BE.make_pokemon("rattata", 50, rng); burned.status = "BURN"; burned.max_hp = 160; burned.hp = 160
	BE.after_action_residual(burned)
	print("G9 burn residual %d of 160 (want 10)" % (160 - int(burned.hp)))
	var lengths := {}
	for i in 2000:
		var s := BE.make_pokemon("rattata", 50, rng)
		BE._set_status(s, "SLEEP", rng)
		var turns := 0
		while BE.can_act(s, rng, "", "TACKLE").contains("asleep"): turns += 1
		lengths[turns] = int(lengths.get(turns, 0)) + 1
	print("G9 sleep turns asleep ", lengths, " (want 1..3)")
	var conf := 0
	for i in n:
		var c := BE.make_pokemon("rattata", 50, rng); c.volatile.confuse_turns = 3; c.max_hp = 9999; c.hp = 9999
		if BE.can_act(c, rng, "", "TACKLE").contains("confusion"): conf += 1
	print("G9 confusion self-hit %.1f%% (want 33)" % (100.0 * conf / n))
	quit()
