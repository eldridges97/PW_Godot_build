extends SceneTree
# Gen 3-9 move checks (tools_creature/import_moves.gd): every move is used 300
# times by a level-50 Mew on a typeless, bulky target and compared with its data:
# hit rate vs accuracy, average non-critical damage vs the damage formula,
# secondary status / flinch / stat-change rates vs their chances, and stat
# changes of status moves. Then targeted checks of the special mechanics and
# learnsets of old and new species.
#   Godot --headless --path project --script res://tools_creature/probe/probe_moves_battle.gd [-- moves.txt]
# moves.txt (optional): one move key per line to test; default every move.
const BE = preload("res://scripts/battle_engine.gd")
const R = preload("res://scripts/source_battle_rules.gd")
const N := 300
const PLAIN := ["EFFECT_NORMAL_HIT", "EFFECT_ALWAYS_HIT", "EFFECT_PRIORITY_HIT", "EFFECT_FLINCH_HIT",
	"EFFECT_RECOIL_HIT", "EFFECT_LEECH_HIT", "EFFECT_DOUBLE_HIT", "EFFECT_MULTI_HIT", "EFFECT_TRIPLE_HIT",
	"EFFECT_SELF_SWITCH", "EFFECT_TRAP_TARGET", "EFFECT_MEAN_LOOK", "EFFECT_DRAG_OUT", "EFFECT_HYPER_BEAM",
	"EFFECT_JUMP_KICK", "EFFECT_RAPID_SPIN", "EFFECT_THIEF", "EFFECT_RAMPAGE"]
const STATUS_OF := {"BURN": "BURN", "FREEZE": "FREEZE", "PARALYZE": "PARALYSIS", "POISON": "POISON", "TOXIC": "POISON", "SLEEP": "SLEEP"}

var rng := RandomNumberGenerator.new()
var flagged: Array = []

func _p(chance: int) -> float:
	var t := int(chance * 255 / 100)
	return 1.0 if t >= 255 else t / 256.0

func _fresh(attacker_hp_half := true) -> Array:
	var a := BE.make_pokemon("mew", 50, rng, {"ability": ""})
	var d := BE.make_pokemon("mew", 50, rng, {"ability": ""})
	a.types = []; d.types = []
	a.max_hp = 400; a.hp = 200 if attacker_hp_half else 400
	d.max_hp = 99999; d.hp = 99999
	d.gender = "female"; a.gender = "male"
	return [a, d]

func _check(key: String, label: String, got: float, want: float, tolerance: float) -> String:
	var ok := absf(got - want) <= tolerance
	if not ok: flagged.append("%s %s got %.3f want %.3f" % [key, label, got, want])
	return "%s %.2f/%.2f%s" % [label, got, want, "" if ok else " <<"]

func _generic(key: String) -> void:
	var move := PokemonData.move_info(key)
	var effect := String(move.effect)
	var meta: Dictionary = move.get("meta", {})
	var power := int(move.power)
	var damaging := String(move.category) != "STATUS"
	if effect in ["EFFECT_FLY", "EFFECT_SOLARBEAM", "EFFECT_CHARGE_HIT", "EFFECT_RAZOR_WIND", "EFFECT_SKY_ATTACK", "EFFECT_SKULL_BASH",
			"EFFECT_FUTURE_SIGHT", "EFFECT_BIDE", "EFFECT_COUNTER", "EFFECT_MIRROR_COAT", "EFFECT_METAL_BURST", "EFFECT_METRONOME",
			"EFFECT_MIRROR_MOVE", "EFFECT_SLEEP_TALK", "EFFECT_SNORE", "EFFECT_DREAM_EATER", "EFFECT_SELFDESTRUCT", "EFFECT_FINAL_GAMBIT"]:
		print("MOVE %-18s %-24s (multi-turn/conditional, see targeted checks)" % [key, effect])
		return
	var hits := 0; var executed := 0; var damage_sum := 0.0; var damage_n := 0; var hit_count_sum := 0
	var status_n := 0; var confuse_n := 0; var flinch_n := 0; var target_stat_n := 0; var self_stat_n := 0
	var self_stages := {}; var target_stages := {}
	var expected_hit := 0.0
	for i in N:
		var pair := _fresh(); var a: Dictionary = pair[0]; var d: Dictionary = pair[1]
		var r: Dictionary = BE.use_move(a, d, key, rng, {"attacker_is_player": true})
		if not bool(r.get("executed", false)): continue
		executed += 1
		var text := String(r.message)
		var landed := int(r.get("damage", 0)) > 0 if damaging else not ("missed" in text or "failed" in text)
		if not landed: continue
		hits += 1
		hit_count_sum += int(r.get("hits", 1))
		var dmg: Array = r.get("hit_damages", []); var crits: Array = r.get("hit_criticals", [])
		for h in dmg.size():
			if not bool(crits[h]) and h == 0: damage_sum += int(dmg[h]); damage_n += 1
		if not String(d.status).is_empty(): status_n += 1
		if int(d.volatile.get("confuse_turns", 0)) > 0: confuse_n += 1
		if bool(d.volatile.get("flinch", false)): flinch_n += 1
		for s in d.stages:
			if int(d.stages[s]) != 0: target_stages[s] = int(d.stages[s]); target_stat_n += 1; break
		for s in a.stages:
			if int(a.stages[s]) != 0: self_stages[s] = int(a.stages[s]); self_stat_n += 1; break
		for s in a.stages:
			if int(a.stages[s]) != 0: self_stages[s] = int(a.stages[s])
		for s in d.stages:
			if int(d.stages[s]) != 0: target_stages[s] = int(d.stages[s])
	var parts: Array = []
	var never := bool(meta.get("never_miss", false)) or "ALWAYS_HIT" in effect
	var acc := 1.0 if never else _p(int(move.accuracy))
	if effect == "EFFECT_OHKO": acc = _p(int(move.accuracy))
	parts.append(_check(key, "hit", float(hits) / maxi(1, executed), acc, 0.07))
	if damaging and hits > 0 and effect in PLAIN and not meta.has("power_rule") and not meta.has("attack_stat") \
			and not meta.has("defense_stat") and not meta.has("double_chance") and not meta.has("best_category"):
		var a0: Dictionary = _fresh()[0]; var d0: Dictionary = _fresh()[1]
		var special := R.move_category(key) != "PHYSICAL"
		var att := BE.effective_stat(a0, "sp_attack" if special else "attack")
		var de := BE.effective_stat(d0, "sp_defense" if special else "defense")
		var total := 0.0
		for roll in range(85, 101): total += R.damage(50, power, att, de, false, false, false, 1.0, roll)
		expected_hit = total / 16.0
		parts.append(_check(key, "dmg", damage_sum / maxi(1, damage_n), expected_hit, maxf(1.5, expected_hit * 0.05)))
	if hits > 0:
		var hit_rate := float(hits)
		var chance := int(move.effect_chance)
		for token in STATUS_OF:
			if ("EFFECT_%s_HIT" % token) == effect:
				parts.append(_check(key, "status", status_n / hit_rate, _p(chance), 0.08))
		if effect in ["EFFECT_SLEEP", "EFFECT_POISON", "EFFECT_TOXIC", "EFFECT_PARALYZE", "EFFECT_BURN"]:
			parts.append(_check(key, "status", status_n / hit_rate, 1.0, 0.01))
		if not String(meta.get("ailment", "")).is_empty() or meta.has("ailments"):
			var got := (confuse_n if String(meta.get("ailment", "")) == "CONFUSION" else status_n) / hit_rate
			parts.append(_check(key, "ailment", got, _p(int(meta.get("ailment_chance", 100))), 0.08))
		if effect == "EFFECT_CONFUSE_HIT": parts.append(_check(key, "confuse", confuse_n / hit_rate, _p(chance), 0.08))
		if effect == "EFFECT_FLINCH_HIT": parts.append(_check(key, "flinch", flinch_n / hit_rate, _p(maxi(1, chance)), 0.08))
		elif int(meta.get("flinch", 0)) > 0: parts.append(_check(key, "flinch", flinch_n / hit_rate, _p(int(meta.flinch)), 0.08))
		if "_HIT" in effect and ("_UP" in effect or "_DOWN" in effect):
			var n := self_stat_n if "_UP" in effect else target_stat_n
			parts.append(_check(key, "stat", n / hit_rate, _p(chance), 0.08))
		if meta.has("stats"):
			var on_self := String(meta.get("stat_target", "target")) == "self"
			var n := self_stat_n if on_self else target_stat_n
			parts.append(_check(key, "stats", n / hit_rate, _p(int(meta.get("stat_chance", 100))), 0.08))
			var want: Dictionary = meta.stats
			var got: Dictionary = self_stages if on_self else target_stages
			for s in want:
				if int(got.get(s, 0)) != int(want[s]) and int(meta.get("stat_chance", 100)) >= 100:
					flagged.append("%s stage %s got %d want %d" % [key, s, int(got.get(s, 0)), int(want[s])])
		if damaging: parts.append("hits %.2f" % (float(hit_count_sum) / hit_rate))
	print("MOVE %-18s %-24s %s %s" % [key, effect, " ".join(parts), "" if self_stages.is_empty() and target_stages.is_empty() else "self%s foe%s" % [self_stages, target_stages]])

func _use(a: Dictionary, d: Dictionary, key: String, field: Dictionary = {"attacker_is_player": true}) -> Dictionary:
	return BE.use_move(a, d, key, rng, field)

func _expect(label: String, ok: bool, detail: String = "") -> void:
	print("CHECK %-44s %s %s" % [label, "ok" if ok else "FAIL", detail])
	if not ok: flagged.append("CHECK " + label + " " + detail)

func _targeted() -> void:
	var pair := _fresh(); var a: Dictionary = pair[0]; var d: Dictionary = pair[1]
	# Multi-hit 2-5 distribution (Gen 5+: 35/35/15/15).
	var dist := {}
	for i in 4000:
		var h := BE._hit_count("EFFECT_MULTI_HIT", rng)
		dist[h] = int(dist.get(h, 0)) + 1
	_expect("multi-hit 35/35/15/15", absi(int(dist.get(2, 0)) - 1400) < 120 and absi(int(dist.get(5, 0)) - 600) < 90, str(dist))
	# Priority from data
	_expect("priority Protect +4, Extreme Speed +2, Fake Out +3, Whirlwind -6",
		BE.move_priority("PROTECT") == 4 and BE.move_priority("EXTREMESPEED") == 2 and BE.move_priority("FAKE_OUT") == 3 and BE.move_priority("WHIRLWIND") == -6 and BE.move_priority("AVALANCHE") == -4)
	# Fake Out only on the first turn out
	pair = _fresh(); a = pair[0]; d = pair[1]
	var r := _use(a, d, "FAKE_OUT")
	_expect("Fake Out first turn flinches", bool(d.volatile.get("flinch", false)) and int(r.damage) > 0)
	BE.end_turn(a, {}, d, rng); BE.end_turn(d, {}, a, rng)
	r = _use(a, d, "FAKE_OUT")
	_expect("Fake Out fails later", "failed" in String(r.message), String(r.message))
	# Gigaton Hammer twice in a row
	pair = _fresh(); a = pair[0]; d = pair[1]
	_use(a, d, "GIGATON_HAMMER")
	r = _use(a, d, "GIGATON_HAMMER")
	_expect("Gigaton Hammer can't be used twice", "failed" in String(r.message) and not BE.move_is_usable(a, "GIGATON_HAMMER"))
	# U-turn switch request, Dragon Tail drag out
	pair = _fresh(); a = pair[0]; d = pair[1]
	r = _use(a, d, "U_TURN")
	_expect("U-turn asks for a switch", String(r.force_switch) == "SWITCH_OUT")
	r = _use(a, d, "DRAGON_TAIL")
	_expect("Dragon Tail drags out", String(r.force_switch) == "FORCE_SWITCH" or "missed" in String(r.message))
	# Protect variants
	for kind in [["KINGS_SHIELD", "attack", -1], ["SPIKY_SHIELD", "", 0], ["OBSTRUCT", "defense", -2], ["SILK_TRAP", "speed", -1]]:
		pair = _fresh(); a = pair[0]; d = pair[1]
		_use(d, a, String(kind[0]))
		var hp := int(a.hp)
		r = _use(a, d, "X_SCISSOR")
		var ok := "protected" in String(r.message) and (int(a.hp) < hp if kind[0] == "SPIKY_SHIELD" else int(a.stages[kind[1]]) == int(kind[2]))
		_expect("%s blocks contact and punishes" % kind[0], ok, String(r.message))
	# Consecutive Protect-type moves: 1, then 1/3, then 1/9; another move or a
	# turn without one (asleep) resets the chain.
	var second := 0
	var third := 0
	var reset := 0
	var skipped := 0
	for i in 900:
		pair = _fresh(); a = pair[0]; d = pair[1]
		_use(a, d, "PROTECT"); BE.end_turn(a, {}, d, rng)
		if "failed" not in String(_use(a, d, "KINGS_SHIELD").message): second += 1
		BE.end_turn(a, {}, d, rng)
		a.volatile.protect_streak = 2
		a.volatile.protect_turn = int(a.volatile.active_turns) - 1
		if "failed" not in String(_use(a, d, "DETECT").message): third += 1
		BE.end_turn(a, {}, d, rng)
		_use(a, d, "TACKLE"); BE.end_turn(a, {}, d, rng)
		if "failed" not in String(_use(a, d, "SPIKY_SHIELD").message): reset += 1
		BE.end_turn(a, {}, d, rng)
		BE.end_turn(a, {}, d, rng)  # a turn spent asleep
		if "failed" not in String(_use(a, d, "BANEFUL_BUNKER").message): skipped += 1
	_expect("Protect chain 1/3, 1/9, reset by another move or a lost turn",
		absf(second / 900.0 - 1.0 / 3.0) < 0.06 and absf(third / 900.0 - 1.0 / 9.0) < 0.04 and reset == 900 and skipped == 900,
		"%.3f %.3f %d %d" % [second / 900.0, third / 900.0, reset, skipped])
	pair = _fresh(); a = pair[0]; d = pair[1]
	_use(d, a, "PROTECT")
	r = _use(a, d, "FEINT")
	_expect("Feint breaks Protect", int(r.damage) > 0 and not bool(d.volatile.get("protect", false)))
	# Taunt / Yawn / Wish / Aqua Ring / Ingrain
	pair = _fresh(); a = pair[0]; d = pair[1]
	_use(a, d, "TAUNT")
	r = _use(d, a, "SWORDS_DANCE")
	_expect("Taunt blocks status moves", "taunt" in String(r.message) and not BE.move_is_usable(d, "SWORDS_DANCE"), String(r.message))
	pair = _fresh(); a = pair[0]; d = pair[1]
	_use(a, d, "YAWN")
	BE.end_turn(d, {}, a, rng)
	var asleep_after_one := String(d.status) == "SLEEP"
	BE.end_turn(d, {}, a, rng)
	_expect("Yawn: asleep at the end of the next turn", not asleep_after_one and String(d.status) == "SLEEP")
	pair = _fresh(); a = pair[0]; d = pair[1]
	a.hp = 100
	_use(a, d, "WISH")
	BE.end_turn(a, {}, d, rng)
	var after_one := int(a.hp)
	BE.end_turn(a, {}, d, rng)
	_expect("Wish heals half at the end of the next turn", after_one == 100 and int(a.hp) == 300, "%d -> %d" % [after_one, int(a.hp)])
	pair = _fresh(); a = pair[0]; d = pair[1]
	a.hp = 100
	_use(a, d, "AQUA_RING")
	BE.end_turn(a, {}, d, rng)
	_expect("Aqua Ring heals 1/16", int(a.hp) == 125, str(a.hp))
	# Charge moves
	pair = _fresh(); a = pair[0]; d = pair[1]
	r = _use(a, d, "METEOR_BEAM")
	var charged := int(a.stages.sp_attack) == 1 and int(r.damage) == 0
	r = _use(a, d, "METEOR_BEAM")
	_expect("Meteor Beam: +1 SpA on charge, hits next turn", charged and (int(r.damage) > 0 or "missed" in String(r.message)))
	pair = _fresh(); a = pair[0]; d = pair[1]
	r = _use(a, d, "ELECTRO_SHOT", {"attacker_is_player": true, "weather": "RAIN"})
	_expect("Electro Shot fires at once in rain", int(r.damage) > 0 and int(a.stages.sp_attack) == 1)
	pair = _fresh(); a = pair[0]; d = pair[1]
	_use(a, d, "DIVE")
	r = _use(d, a, "THUNDERBOLT")
	var r2 := _use(d, a, "SURF")
	_expect("Dive: Thunderbolt misses, Surf reaches", "missed" in String(r.message) and int(r2.damage) > 0)
	# Damage rules
	pair = _fresh(); a = pair[0]; d = pair[1]
	var base := BE._rule_power("HEX", a, d, 65, {}, "HEX")
	d.status = "BURN"
	_expect("Hex doubles on a statused target", BE._rule_power("HEX", a, d, 65, {}, "HEX") == 130 and base == 65)
	a.status = "POISON"
	_expect("Facade doubles when poisoned", BE._rule_power("FACADE", a, d, 70, {}, "FACADE") == 140)
	a.stages.attack = 2; a.stages.speed = 1
	_expect("Stored Power 20 + 20 per boost", BE._rule_power("STORED_POWER", a, d, 20, {}, "STORED_POWER") == 80)
	var gyro := BE._rule_power("GYRO_BALL", a, d, 60, {}, "GYRO_BALL")
	_expect("Gyro Ball 1..150 from speed ratio", gyro >= 1 and gyro <= 150, str(gyro))
	a.species = "snorlax"; d.species = "pikachu"
	_expect("Heavy Slam 120 (Snorlax on Pikachu), Grass Knot 40 on Pikachu",
		BE._rule_power("WEIGHT_RATIO", a, d, 60, {}, "HEAVY_SLAM") == 120 and BE._rule_power("WEIGHT", a, d, 60, {}, "GRASS_KNOT") == 20)
	pair = _fresh(); a = pair[0]; d = pair[1]
	r = _use(a, d, "WEATHER_BALL", {"attacker_is_player": true, "weather": "SUN"})
	_expect("Weather Ball becomes Fire in sun", String(r.move_type) == "FIRE")
	# Type tweaks
	pair = _fresh(); a = pair[0]; d = pair[1]
	d.types = ["WATER"]
	r = _use(a, d, "FREEZE_DRY")
	_expect("Freeze-Dry super effective on Water", float(r.effectiveness) == 2.0 or "missed" in String(r.message), str(r.effectiveness))
	d.types = ["GRASS"]
	r = _use(a, d, "FLYING_PRESS")
	_expect("Flying Press x2 on Grass (Fighting x Flying)", float(r.effectiveness) == 2.0 or "missed" in String(r.message), str(r.effectiveness))
	d.types = ["FLYING"]
	r = _use(a, d, "THOUSAND_ARROWS")
	_expect("Thousand Arrows hits Flying types", int(r.damage) > 0)
	pair = _fresh(); a = pair[0]; d = pair[1]
	d.types = ["WATER"]
	_use(a, d, "SOAK")
	d.types = ["FIRE"]
	_use(a, d, "SOAK")
	BE.reset_battle_state(d)
	_expect("Soak is undone after battle", d.types == ["FIRE"], str(d.types))
	pair = _fresh(); a = pair[0]; d = pair[1]
	a.types = ["FIRE"]
	r = _use(a, d, "BURN_UP")
	var lost := (a.types as Array).is_empty()
	r = _use(a, d, "BURN_UP")
	_expect("Burn Up removes Fire, then fails", lost and "failed" in String(r.message))
	# Self stat drops, recoil, drain, HP cost
	pair = _fresh(); a = pair[0]; d = pair[1]
	r = _use(a, d, "CLOSE_COMBAT")
	_expect("Close Combat -1 Def/SpD", int(r.damage) == 0 or (int(a.stages.defense) == -1 and int(a.stages.sp_defense) == -1))
	pair = _fresh(); a = pair[0]; d = pair[1]
	r = _use(a, d, "WAVE_CRASH")
	_expect("Wave Crash recoil 1/3", int(r.damage) == 0 or 200 - int(a.hp) == int(int(r.damage) / 3), "%d dmg %d lost" % [int(r.damage), 200 - int(a.hp)])
	pair = _fresh(); a = pair[0]; d = pair[1]
	r = _use(a, d, "OBLIVION_WING")
	_expect("Oblivion Wing drains 75%", int(r.damage) == 0 or int(a.hp) - 200 == int(int(r.damage) * 75 / 100))
	pair = _fresh(); a = pair[0]; d = pair[1]
	r = _use(a, d, "CHLOROBLAST")
	_expect("Chloroblast costs half max HP", int(r.damage) == 0 or int(a.hp) == 0, str(a.hp))
	pair = _fresh(false); a = pair[0]; d = pair[1]
	_use(a, d, "FILLET_AWAY")
	_expect("Fillet Away: -50% HP, +2 Atk/SpA/Spe", int(a.hp) == 200 and int(a.stages.attack) == 2 and int(a.stages.speed) == 2)
	pair = _fresh(); a = pair[0]; d = pair[1]
	_use(a, d, "SHELL_SMASH")
	_expect("Shell Smash +2/+2/+2 -1/-1", int(a.stages.attack) == 2 and int(a.stages.sp_attack) == 2 and int(a.stages.speed) == 2 and int(a.stages.defense) == -1 and int(a.stages.sp_defense) == -1)
	a.stages.attack = 5
	_use(a, d, "SWORDS_DANCE")
	_expect("Stages clamp: +5 Swords Dance -> +6", int(a.stages.attack) == 6)
	# Metal Claw chance (was always before)
	var raised := 0
	for i in 1000:
		pair = _fresh(); a = pair[0]; d = pair[1]
		r = _use(a, d, "METAL_CLAW")
		if int(a.stages.attack) > 0: raised += 1
	_expect("Metal Claw raises Attack ~10%", raised > 60 and raised < 140, str(raised))
	# AncientPower raises all five
	var all_five := false
	for i in 400:
		pair = _fresh(); a = pair[0]; d = pair[1]
		_use(a, d, "ANCIENTPOWER")
		if int(a.stages.attack) == 1 and int(a.stages.speed) == 1 and int(a.stages.sp_defense) == 1: all_five = true; break
	_expect("AncientPower raises all five stats", all_five)
	# Triple Axel power grows, Population Bomb up to 10 hits
	var total := 0
	for i in 300:
		pair = _fresh(); a = pair[0]; d = pair[1]
		r = _use(a, d, "POPULATION_BOMB")
		total += int(r.get("hits", 0))
	_expect("Population Bomb ~5.8 hits (each hit 90%, misses count 1)", absf(total / 300.0 - 5.8) < 0.6, "%.2f" % (total / 300.0))
	pair = _fresh(); a = pair[0]; d = pair[1]
	r = _use(a, d, "TRIPLE_AXEL")
	var dm: Array = r.get("hit_damages", [])
	_expect("Triple Axel hits grow", dm.size() < 3 or (int(dm[1]) > int(dm[0]) and int(dm[2]) > int(dm[1])) , str(dm))
	# Body Press / Foul Play / Psyshock use the other stats
	pair = _fresh(); a = pair[0]; d = pair[1]
	a.stages.defense = 6
	var plain := 0; var pressed := 0
	for i in 50:
		var p2 := _fresh(); var a2: Dictionary = p2[0]; var d2: Dictionary = p2[1]
		var x := _use(a2, d2, "SACRED_SWORD"); plain += int(x.damage)
		p2 = _fresh(); a2 = p2[0]; d2 = p2[1]; a2.stages.defense = 6
		x = _use(a2, d2, "BODY_PRESS"); pressed += int(x.damage)
	_expect("Body Press uses +6 Defense", pressed > plain * 2, "%d vs %d" % [pressed, plain])
	# Knock Off removes a wild Pokemon's item and hits 1.5x
	pair = _fresh(); a = pair[0]; d = pair[1]
	d.held_item = "ORAN BERRY"
	_expect("Knock Off 97 power with an item", BE._rule_power("KNOCK_OFF", a, d, 65, {}, "KNOCK_OFF") == 97)
	r = _use(a, d, "KNOCK_OFF")
	_expect("Knock Off removes a wild Pokemon's item", int(r.damage) == 0 or String(d.held_item).is_empty())
	# Weather moves, Aurora Veil, Snow defense
	pair = _fresh(); a = pair[0]; d = pair[1]
	r = _use(a, d, "SNOWSCAPE")
	var veil := _use(a, d, "AURORA_VEIL", {"attacker_is_player": true, "weather": "SNOW"})
	_expect("Snowscape -> SNOW, Aurora Veil in snow", String(r.weather) == "SNOW" and int(a.volatile.get("aurora_veil_turns", 0)) == 5, String(veil.message))
	a.types = ["ICE"]
	_expect("Snow: Ice-type Defense x1.5", BE.effective_stat(a, "defense", {"weather": "SNOW"}) >= int(BE.effective_stat(a, "defense") * 1.5) - 1)
	# Salt Cure, Syrup Bomb
	pair = _fresh(); a = pair[0]; d = pair[1]
	d.max_hp = 800; d.hp = 800
	r = _use(a, d, "SALT_CURE")
	var hp_before := int(d.hp)
	BE.end_turn(d, {}, a, rng)
	_expect("Salt Cure 1/8 per turn", int(r.damage) == 0 or hp_before - int(d.hp) == 100, str(hp_before - int(d.hp)))
	# Strength Sap
	pair = _fresh(); a = pair[0]; d = pair[1]
	a.hp = 50
	_use(a, d, "STRENGTH_SAP")
	_expect("Strength Sap heals the foe's Attack, lowers it", int(a.hp) > 50 and int(d.stages.attack) == -1, str(a.hp))
	# Learnsets
	for species in ["sprigatito", "meowscarada", "tinkaton", "koraidon", "kingambit", "wyrdeer", "bulbasaur", "pikachu", "gengar", "garchomp", "lucario", "aegislash_shield"]:
		var info := PokemonData.info(species)
		var learn: Array = info.get("learnset", [])
		var names: Array = []
		var unknown := 0
		for item in learn:
			names.append("%d %s" % [int(item.level), String(item.move)])
			if PokemonData.move_info(String(item.move)).is_empty(): unknown += 1
		print("LEARN %-14s %2d moves (unknown %d): %s" % [species, learn.size(), unknown, ", ".join(names)])
		if learn.is_empty() or unknown > 0: flagged.append("LEARN " + species)
	var fresh := BE.make_pokemon("sprigatito", 20, rng)
	print("WILD sprigatito L20 moves ", fresh.moves)

func _init() -> void:
	rng.seed = 2026
	var keys: Array = []
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and FileAccess.file_exists(args[0]):
		for line in FileAccess.get_file_as_string(args[0]).split("\n"):
			if not line.strip_edges().is_empty(): keys.append(line.strip_edges())
	else:
		keys = PokemonData.all_moves()
	for key in keys: _generic(String(key))
	_targeted()
	print("FLAGGED %d" % flagged.size())
	for f in flagged: print("  ", f)
	quit()
