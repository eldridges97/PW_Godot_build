extends SceneTree

# Creature Game: adds the moves PokeWilds' 299-move engine is missing (Gen 3-9)
# from the local PokeAPI CSV dump, and puts back the real learnsets of the 127
# species added on Nov 14 (tools_creature/import_missing_species.py swapped
# their unknown moves for the nearest Gen 1-2 move of the same type).
#
#   Godot --headless --path project --script res://tools_creature/import_moves.gd -- --stage 1|2 [--write]
#
#   --stage 1  only the moves the 127 new species learn (Scarlet/Violet level-up,
#              TM and egg; newest version group with a real level-up list when
#              a species is not in SV), and their learnsets.
#   --stage 2  every missing move the engine can run, and legacy spellings in the
#              older species' learnsets (SOLAR_BEAM -> SOLARBEAM ...).
#
# Each new move gets the engine's closest effect code plus a "meta" dictionary
# that BattleEngine reads for the generic parts (stat changes, drain, recoil,
# flinch, extra ailments, hit counts, critical stage, never-miss, contact ...).
# Moves whose mechanics the engine cannot express are skipped and listed (they
# stay in learnsets; PokemonData drops moves the engine does not know).
# "anim" names an existing move whose battle animation/sound to reuse.
# Without --write it only prints what it would do.

const DB := "res://data/pokemon_db.json"
const ORIGINAL_DB := "res://data/pokemon_db_original.json"
const CATEGORIES := "res://data/source_move_categories.json"
const MANIFEST := "res://assets/battle_animations/manifest.json"
const CSV := "C:/pokeapi-master/data/v2/csv/"
const ALIASES := {"faintattack": "feintattack", "hijumpkick": "highjumpkick"}
const CLASSES := {"1": "STATUS", "2": "PHYSICAL", "3": "SPECIAL"}
const STATS := {"2": "attack", "3": "defense", "4": "sp_attack", "5": "sp_defense", "6": "speed", "7": "accuracy", "8": "evasion"}
const STAT_TOKENS := {"attack": "ATTACK", "defense": "DEFENSE", "sp_attack": "SP_ATK", "sp_defense": "SP_DEF", "speed": "SPEED", "accuracy": "ACCURACY", "evasion": "EVASION"}
const AILMENTS := {"1": "PARALYSIS", "2": "SLEEP", "3": "FREEZE", "4": "BURN", "5": "POISON", "6": "CONFUSION", "7": "ATTRACT", "8": "TRAP", "18": "LEECH_SEED"}
const AILMENT_HIT := {"PARALYSIS": "EFFECT_PARALYZE_HIT", "SLEEP": "EFFECT_SLEEP_HIT", "FREEZE": "EFFECT_FREEZE_HIT", "BURN": "EFFECT_BURN_HIT", "POISON": "EFFECT_POISON_HIT", "TOXIC": "EFFECT_TOXIC_HIT", "CONFUSION": "EFFECT_CONFUSE_HIT"}
const AILMENT_STATUS := {"PARALYSIS": "EFFECT_PARALYZE", "SLEEP": "EFFECT_SLEEP", "BURN": "EFFECT_BURN", "POISON": "EFFECT_POISON", "TOXIC": "EFFECT_TOXIC", "CONFUSION": "EFFECT_CONFUSE", "ATTRACT": "EFFECT_ATTRACT", "LEECH_SEED": "EFFECT_LEECH_SEED"}
const SELF_TARGETS := ["4", "5", "7", "13", "15"]
const RELATED_ANIM_TYPES := {"FAIRY": {"PSYCHIC": 100.0, "NORMAL": 150.0}}
const FIELD_ORDER := ["name", "effect", "power", "type", "accuracy", "pp", "effect_chance", "category", "priority", "anim", "meta"]
const SV_GROUPS := [25, 27, 26]
const FALLBACK_GROUPS := [20, 23, 24, 22, 21, 18, 17, 16, 15, 14, 11, 10, 9, 8, 7, 6, 5]
const TOXIC_EFFECTS := ["34", "203"]

# PokeAPI move_effect ids whose behaviour is fully described by move_meta
# (damage, ailment, stat changes, drain/recoil, flinch, hits, crit, priority).
const AUTO := ["1", "2", "3", "4", "5", "7", "11", "18", "21", "30", "32", "33", "44", "45", "53", "59",
	"62", "63", "70", "71", "72", "73", "74", "77", "104", "141", "151", "167", "183", "200", "201", "203",
	"205", "206", "207", "209", "210", "212", "213", "219", "230", "261", "268", "272", "274", "275", "276",
	"277", "278", "285", "289", "290", "291", "296", "297", "302", "309", "313", "322", "323", "325", "326",
	"327", "328", "329", "330", "331", "334", "335", "336", "337", "344", "346", "349", "357", "358", "359",
	"361", "365", "372", "375", "379", "381", "390", "396", "397", "405", "406", "411", "412", "421", "422",
	"443", "450", "467", "468", "469", "470", "486", "394", "269", "225", "315", "288", "208", "473", "479",
	"478", "480", "360"]
# Effects the engine runs with an existing or a small new effect code.
const RULES := {
	"39": {"effect": "EFFECT_OHKO"}, "41": {"effect": "EFFECT_SUPER_FANG"},
	"43": {"effect": "EFFECT_TRAP_TARGET"}, "81": {"effect": "EFFECT_HYPER_BEAM"},
	"102": {"effect": "EFFECT_FALSE_SWIPE"}, "103": {"effect": "EFFECT_HEAL_BELL"},
	"105": {"effect": "EFFECT_TRIPLE_KICK", "meta": {"each_hit_accuracy": true}},
	"106": {"effect": "EFFECT_THIEF"}, "107": {"effect": "EFFECT_MEAN_LOOK"},
	"114": {"effect": "EFFECT_FORESIGHT"}, "118": {"effect": "EFFECT_ROLLOUT"},
	"149": {"effect": "EFFECT_FUTURE_SIGHT"}, "152": {"effect": "EFFECT_SOLARBEAM"},
	"159": {"effect": "EFFECT_FLINCH_HIT", "effect_chance": 100, "meta": {"first_turn": true}},
	"383": {"meta": {"first_turn": true}},
	"165": {"effect": "EFFECT_HAIL"},
	"169": {"effect": "EFFECT_MEMENTO"},
	"170": {"meta": {"power_rule": "FACADE"}}, "172": {"meta": {"power_rule": "SMELLING_SALTS", "cure_target_status": "PARALYSIS"}},
	"175": {"effect": "EFFECT_CHARGE"}, "176": {"effect": "EFFECT_TAUNT"},
	"180": {"effect": "EFFECT_WISH"}, "182": {"effect": "EFFECT_INGRAIN"},
	"186": {"meta": {"power_rule": "AVALANCHE"}}, "187": {"meta": {"screen_break": true}},
	"188": {"effect": "EFFECT_YAWN"}, "190": {"effect": "EFFECT_ENDEAVOR", "power": 1},
	"191": {"effect": "EFFECT_DRAGON_ENERGY"}, "194": {"effect": "EFFECT_REFRESH"},
	"197": {"meta": {"power_rule": "WEIGHT"}, "power": 60}, "204": {"meta": {"power_rule": "WEATHER_BALL"}},
	"215": {"effect": "EFFECT_HEAL", "meta": {"roost": true}},
	"218": {"meta": {"power_rule": "WAKE_UP_SLAP", "cure_target_status": "SLEEP"}},
	"220": {"meta": {"power_rule": "GYRO_BALL"}, "power": 60}, "222": {"meta": {"power_rule": "BRINE"}},
	"224": {"meta": {"ignore_protect": true, "break_protect": true}},
	"227": {"effect": "EFFECT_ACUPRESSURE"}, "228": {"effect": "EFFECT_METAL_BURST", "power": 1},
	"229": {"effect": "EFFECT_SELF_SWITCH"},
	"231": {"meta": {"power_rule": "PAYBACK"}}, "232": {"meta": {"power_rule": "ASSURANCE"}},
	"236": {"meta": {"power_rule": "TRUMP_CARD"}, "power": 40}, "238": {"effect": "EFFECT_CRUSH_GRIP", "power": 120},
	"244": {"effect": "EFFECT_STAGE_SWAP", "meta": {"swap_stats": ["attack", "sp_attack"]}},
	"245": {"effect": "EFFECT_STAGE_SWAP", "meta": {"swap_stats": ["defense", "sp_defense"]}},
	"251": {"effect": "EFFECT_STAGE_SWAP", "meta": {"swap_stats": ["attack", "defense", "sp_attack", "sp_defense", "speed", "accuracy", "evasion"]}},
	"246": {"meta": {"power_rule": "PUNISHMENT"}, "power": 60}, "252": {"effect": "EFFECT_AQUA_RING"},
	"256": {"effect": "EFFECT_FLY"}, "259": {"effect": "EFFECT_DEFOG"}, "264": {"effect": "EFFECT_FLY"},
	"266": {"meta": {"opposite_gender": true}}, "273": {"effect": "EFFECT_FLY", "meta": {"ignore_protect": true}},
	"283": {"meta": {"defense_stat": "defense"}}, "284": {"meta": {"power_rule": "VENOSHOCK"}},
	"292": {"meta": {"power_rule": "WEIGHT_RATIO"}, "power": 60}, "293": {"effect": "EFFECT_SYNCHRONOISE"},
	"294": {"meta": {"power_rule": "ELECTRO_BALL"}, "power": 60},
	"295": {"effect": "EFFECT_SET_TYPE", "meta": {"set_type": "WATER"}},
	"298": {"meta": {"attack_stat": "target_attack"}}, "303": {"effect": "EFFECT_ECHOED_VOICE"},
	"304": {"meta": {"ignore_stages": true}}, "305": {"meta": {"clear_target_stages": true}},
	"306": {"meta": {"power_rule": "STORED_POWER"}}, "310": {"effect": "EFFECT_HEAL_TARGET"},
	"311": {"meta": {"power_rule": "HEX"}}, "314": {"effect": "EFFECT_DRAG_OUT"},
	"318": {"meta": {"power_rule": "ACROBATICS"}}, "319": {"effect": "EFFECT_SET_TYPE", "meta": {"set_type": "COPY"}},
	"321": {"effect": "EFFECT_FINAL_GAMBIT", "power": 1},
	"332": {"effect": "EFFECT_CHARGE_HIT"}, "333": {"effect": "EFFECT_CHARGE_HIT"},
	"338": {"meta": {"extra_type": "FLYING"}}, "342": {"meta": {"ko_stats": {"attack": 3}}},
	"343": {"effect": "EFFECT_SET_TYPE", "meta": {"set_type": "ADD_GHOST"}},
	"376": {"effect": "EFFECT_SET_TYPE", "meta": {"set_type": "ADD_GRASS"}},
	"347": {"effect": "EFFECT_STATS_DOWN", "meta": {"self_switch": true}},
	"348": {"effect": "EFFECT_TOPSY_TURVY"},
	"356": {"effect": "EFFECT_PROTECT", "meta": {"protect_kind": "KINGS_SHIELD"}},
	"362": {"effect": "EFFECT_PROTECT", "meta": {"protect_kind": "SPIKY_SHIELD"}},
	"384": {"effect": "EFFECT_PROTECT", "meta": {"protect_kind": "BANEFUL_BUNKER"}},
	"472": {"effect": "EFFECT_PROTECT", "meta": {"protect_kind": "OBSTRUCT"}},
	"364": {"meta": {"requires_target_status": "POISON"}},
	"366": {"effect": "EFFECT_CHARGE_HIT"},
	"370": {"effect": "EFFECT_SPLASH"}, "371": {"effect": "EFFECT_SPLASH"}, "368": {"effect": "EFFECT_SPLASH"},
	"373": {"meta": {"hits_airborne": true}}, "374": {"effect": "EFFECT_MEAN_LOOK"}, "385": {"effect": "EFFECT_MEAN_LOOK"},
	"380": {"meta": {"super_vs": "WATER"}}, "382": {"effect": "EFFECT_HEAL", "meta": {"heal_sand": 67}},
	"386": {"meta": {"cure_target_status": "BURN"}}, "387": {"effect": "EFFECT_HEAL_TARGET"},
	"388": {"effect": "EFFECT_STRENGTH_SAP"}, "391": {"effect": "EFFECT_LASER_FOCUS"},
	"398": {"meta": {"lose_type": "FIRE"}}, "401": {"meta": {"type_from_user": true}},
	"407": {"effect": "EFFECT_AURORA_VEIL"}, "409": {"meta": {"power_rule": "STOMPING_TANTRUM"}},
	"420": {"meta": {"recoil_max_hp": 50}}, "445": {"effect": "EFFECT_MEAN_LOOK", "meta": {"trap_both": true}},
	"447": {"meta": {"trap_self": true}}, "448": {"effect": "EFFECT_TAR_SHOT"},
	"449": {"effect": "EFFECT_SET_TYPE", "meta": {"set_type": "PSYCHIC"}}, "452": {"effect": "EFFECT_OCTOLOCK"},
	"453": {"meta": {"power_rule": "BOLT_BEAK"}}, "465": {"meta": {"hp_cost": 33}},
	"466": {"meta": {"attack_stat": "defense"}}, "471": {"effect": "EFFECT_HEAL"},
	"475": {"effect": "EFFECT_CHARGE_HIT", "meta": {"charge_stats": {"sp_attack": 1}}},
	"476": {"meta": {"best_category": true}}, "477": {"effect": "EFFECT_SELFDESTRUCT"},
	"483": {"meta": {"requires_target_item": true}}, "485": {"effect": "EFFECT_HEAL", "meta": {"heal": 25, "cure_status": true}},
	"487": {"meta": {"target_pp_loss": 3}}, "189": {"meta": {"power_rule": "KNOCK_OFF"}},
}
# Per-move data: the Legends Arceus / Scarlet-Violet moves PokeAPI has no
# effect data for, plus corrections on top of the rules above.
const OVERRIDES := {
	"dire-claw": {"meta": {"crit": 1, "ailments": ["POISON", "PARALYSIS", "SLEEP"], "ailment_chance": 50}},
	"psyshield-bash": {"effect": "EFFECT_DEFENSE_UP_HIT", "effect_chance": 100},
	"springtide-storm": {"effect": "EFFECT_ATTACK_DOWN_HIT", "effect_chance": 30},
	"mystical-power": {"effect": "EFFECT_SP_ATK_UP_HIT", "effect_chance": 100},
	"raging-fury": {"effect": "EFFECT_RAMPAGE"},
	"wave-crash": {"effect": "EFFECT_RECOIL_HIT", "meta": {"recoil": 33}},
	"chloroblast": {"meta": {"recoil_max_hp": 50}},
	"mountain-gale": {"effect": "EFFECT_FLINCH_HIT", "effect_chance": 30},
	"victory-dance": {"effect": "EFFECT_STATS_UP", "meta": {"stats": {"attack": 1, "defense": 1, "speed": 1}, "stat_target": "self"}},
	"headlong-rush": {"meta": {"stats": {"defense": -1, "sp_defense": -1}, "stat_target": "self", "stat_chance": 100}},
	"barb-barrage": {"effect": "EFFECT_POISON_HIT", "effect_chance": 50, "meta": {"power_rule": "VENOSHOCK"}},
	"esper-wing": {"effect": "EFFECT_SPEED_UP_HIT", "effect_chance": 100, "meta": {"crit": 1}},
	"bitter-malice": {"effect": "EFFECT_ATTACK_DOWN_HIT", "effect_chance": 100},
	"shelter": {"effect": "EFFECT_DEFENSE_UP_2"},
	"triple-arrows": {"effect": "EFFECT_DEFENSE_DOWN_HIT", "effect_chance": 50, "meta": {"crit": 1, "flinch": 30}},
	"infernal-parade": {"effect": "EFFECT_BURN_HIT", "effect_chance": 30, "meta": {"power_rule": "HEX"}},
	"ceaseless-edge": {"meta": {"crit": 1, "set_spikes": true}},
	"bleakwind-storm": {"effect": "EFFECT_SPEED_DOWN_HIT", "effect_chance": 30, "meta": {"rain_never_miss": true}},
	"wildbolt-storm": {"effect": "EFFECT_PARALYZE_HIT", "effect_chance": 20, "meta": {"rain_never_miss": true}},
	"sandsear-storm": {"effect": "EFFECT_BURN_HIT", "effect_chance": 20, "meta": {"rain_never_miss": true}},
	"lunar-blessing": {"effect": "EFFECT_HEAL", "meta": {"heal": 25, "cure_status": true}},
	"take-heart": {"effect": "EFFECT_STATS_UP", "meta": {"stats": {"sp_attack": 1, "sp_defense": 1}, "stat_target": "self", "cure_status": true}},
	"tera-blast": {},
	"silk-trap": {"effect": "EFFECT_PROTECT", "meta": {"protect_kind": "SILK_TRAP"}},
	"burning-bulwark": {"effect": "EFFECT_PROTECT", "meta": {"protect_kind": "BURNING_BULWARK"}},
	"axe-kick": {"effect": "EFFECT_JUMP_KICK", "meta": {"ailment": "CONFUSION", "ailment_chance": 30}},
	"lumina-crash": {"effect": "EFFECT_SP_DEF_DOWN_2_HIT", "effect_chance": 100},
	"order-up": {},
	"jet-punch": {"effect": "EFFECT_PRIORITY_HIT"},
	"spicy-extract": {"effect": "EFFECT_STAT_TARGET", "meta": {"stats": {"attack": 2, "defense": -2}, "stat_target": "target"}},
	"spin-out": {"meta": {"stats": {"speed": -2}, "stat_target": "self", "stat_chance": 100}},
	"population-bomb": {"meta": {"hits": [10, 10], "each_hit_accuracy": true}},
	"ice-spinner": {},
	"salt-cure": {"meta": {"salt_cure": true}},
	"triple-dive": {"effect": "EFFECT_TRIPLE_HIT", "meta": {"hits": [3, 3]}},
	"mortal-spin": {"effect": "EFFECT_RAPID_SPIN", "meta": {"ailment": "POISON", "ailment_chance": 100}},
	"fillet-away": {"effect": "EFFECT_STATS_UP", "meta": {"stats": {"attack": 2, "sp_attack": 2, "speed": 2}, "stat_target": "self", "hp_cost": 50}},
	"kowtow-cleave": {"effect": "EFFECT_ALWAYS_HIT"},
	"flower-trick": {"effect": "EFFECT_ALWAYS_HIT", "meta": {"crit": 6}},
	"torch-song": {"effect": "EFFECT_SP_ATK_UP_HIT", "effect_chance": 100},
	"aqua-step": {"effect": "EFFECT_SPEED_UP_HIT", "effect_chance": 100},
	"raging-bull": {"meta": {"screen_break": true}},
	"make-it-rain": {"meta": {"stats": {"sp_attack": -1}, "stat_target": "self", "stat_chance": 100}},
	"psyblade": {},
	"hydro-steam": {"meta": {"sun_boost": true}},
	"ruination": {"effect": "EFFECT_SUPER_FANG"},
	"collision-course": {"meta": {"se_boost": true}}, "electro-drift": {"meta": {"se_boost": true}},
	"tidy-up": {"effect": "EFFECT_STATS_UP", "meta": {"stats": {"attack": 1, "speed": 1}, "stat_target": "self", "clear_hazards": true}},
	"snowscape": {"effect": "EFFECT_SNOWSCAPE"},
	"pounce": {"effect": "EFFECT_SPEED_DOWN_HIT", "effect_chance": 100},
	"trailblaze": {"effect": "EFFECT_SPEED_UP_HIT", "effect_chance": 100},
	"chilling-water": {"effect": "EFFECT_ATTACK_DOWN_HIT", "effect_chance": 100},
	"hyper-drill": {"meta": {"ignore_protect": true}},
	"twin-beam": {"effect": "EFFECT_DOUBLE_HIT"},
	"rage-fist": {"meta": {"power_rule": "RAGE_FIST"}},
	"armor-cannon": {"meta": {"stats": {"defense": -1, "sp_defense": -1}, "stat_target": "self", "stat_chance": 100}},
	"bitter-blade": {"effect": "EFFECT_LEECH_HIT"},
	"double-shock": {"meta": {"lose_type": "ELECTRIC"}},
	"gigaton-hammer": {"meta": {"no_repeat": true}}, "blood-moon": {"meta": {"no_repeat": true}},
	"comeuppance": {"effect": "EFFECT_METAL_BURST", "power": 1},
	"aqua-cutter": {"meta": {"crit": 1}},
	"matcha-gotcha": {"effect": "EFFECT_BURN_HIT", "effect_chance": 20, "meta": {"drain": 50, "thaws_user": true}},
	"syrup-bomb": {"meta": {"syrup": true}},
	"ivy-cudgel": {"meta": {"crit": 1}},
	"electro-shot": {"effect": "EFFECT_CHARGE_HIT", "meta": {"charge_stats": {"sp_attack": 1}, "charge_skip_weather": "RAIN"}},
	"tera-starstorm": {},
	"fickle-beam": {"meta": {"double_chance": 30}},
	"mighty-cleave": {"meta": {"ignore_protect": true}},
	"tachyon-cutter": {"effect": "EFFECT_DOUBLE_HIT", "meta": {"never_miss": true}},
	"hard-press": {"meta": {"power_rule": "HARD_PRESS"}, "power": 100},
	"supercell-slam": {"effect": "EFFECT_JUMP_KICK"},
	"malignant-chain": {"effect": "EFFECT_TOXIC_HIT", "effect_chance": 50},
	"scale-shot": {"effect": "EFFECT_MULTI_HIT", "meta": {"stats": {"speed": 1, "defense": -1}, "stat_target": "self", "stat_chance": 100}},
	"shell-smash": {"effect": "EFFECT_STATS_UP"},
	"clangorous-soul": {"effect": "EFFECT_STATS_UP"},
	"no-retreat": {"effect": "EFFECT_STATS_UP"},
	"hurricane": {"meta": {"rain_never_miss": true}},
	"thunderous-kick": {}, "geomancy": {"meta": {"charge_stats": {}}},
	"meteor-beam": {"meta": {"charge_stats": {"sp_attack": 1}}},
	"freeze-shock": {"meta": {"ailment": "PARALYSIS", "ailment_chance": 30}},
	"ice-burn": {"meta": {"ailment": "BURN", "ailment_chance": 30}},
	"bounce": {"meta": {"ailment": "PARALYSIS", "ailment_chance": 30}},
	"captivate": {"effect": "EFFECT_SP_ATK_DOWN_2"},
	"venom-drench": {"effect": "EFFECT_STATS_DOWN"},
	"memento": {"meta": {"user_faints": true}},
	"final-gambit": {"meta": {}},
	"echoed-voice": {"power": 40},
	"stomping-tantrum": {}, "temper-flare": {"meta": {"power_rule": "STOMPING_TANTRUM"}},
	"psychic-fangs": {},
	"knock-off": {"meta": {"power_rule": "KNOCK_OFF"}},
	"jungle-healing": {}, "life-dew": {"meta": {"heal": 25}},
	"aura-wheel": {},
	"misty-explosion": {},
	"multi-attack": {}, "judgment": {}, "techno-blast": {},
	"steel-beam": {}, "mind-blown": {},
}
# Learnable moves left out: the engine has no equivalent mechanic.
const SKIP := {
	"power-shift": "swaps Attack and Defense with their stat changes",
	"stone-axe": "sets Stealth Rock (no entry hazards but Spikes)",
	"last-respects": "power from fainted party members (party not visible to the engine)",
	"glaive-rush": "user takes double damage until its next turn",
	"revival-blessing": "revives a fainted party member", "doodle": "copies the target's ability",
	"shed-tail": "passes a Substitute to a switched-in ally", "chilly-reception": "snow plus switching out",
	"dragon-cheer": "boosts allies' critical rate (double battles)",
	"thunderclap": "fails unless the target is about to use a damaging move (needs the target's chosen move)",
	"alluring-voice": "confuses only if the target's stats rose this turn",
	"psychic-noise": "Heal Block", "upper-hand": "only works against priority moves",
	"blazing-torque": "Starmobile only", "wicked-torque": "Starmobile only", "noxious-torque": "Starmobile only",
	"combat-torque": "Starmobile only", "magical-torque": "Starmobile only",
	"corrosive-gas": "removes held items (status move)",
	"pika-papow": "Let's Go partner move, power from friendship", "veevee-volley": "Let's Go partner move, power from friendship",
	"baddy-bad": "Let's Go partner move (damage + Reflect)", "glitzy-glow": "Let's Go partner move (damage + Light Screen)",
	"freezy-frost": "Let's Go partner move (damage + Haze)", "sappy-seed": "Let's Go partner move (damage + Leech Seed)",
	"sparkly-swirl": "Let's Go partner move (damage + party heal)", "zippy-zap": "Let's Go and SwSh versions differ",
}
# Older engine moves: secondary effects their Gen 2 effect code lacks.
const ENGINE_META := {"STOMP": {"flinch": 30}}

var types := {}
var engine_keys := {}  # normalized name -> engine key

func _csv(name: String) -> Array:
	var rows: Array = []
	var file := FileAccess.open(CSV + name, FileAccess.READ)
	var header := file.get_csv_line()
	while not file.eof_reached():
		var line := file.get_csv_line()
		if line.size() < header.size(): continue
		var row := {}
		for i in header.size(): row[header[i]] = line[i]
		rows.append(row)
	return rows

static func _norm(text: String) -> String:
	return text.to_lower().replace("_", "").replace(" ", "").replace("-", "")

func _key(identifier: String) -> String:
	var n := _norm(identifier)
	return String(engine_keys.get(n, identifier.to_upper().replace("-", "_")))

func _encode(value) -> String:
	if value is Dictionary:
		var parts: Array = []
		var keys: Array = value.keys()
		keys.sort()
		for k in keys: parts.append("%s: %s" % [JSON.stringify(String(k)), _encode(value[k])])
		return "{" + ", ".join(parts) + "}"
	if value is Array:
		var parts: Array = []
		for v in value: parts.append(_encode(v))
		return "[" + ", ".join(parts) + "]"
	if value is String: return JSON.stringify(value)
	if value is bool: return "true" if value else "false"
	if value is float and value != floor(value): return str(value)
	return str(int(value))

func _derive(row: Dictionary, meta: Dictionary, changes: Dictionary, flags: Array) -> Dictionary:
	var category := String(CLASSES.get(String(row.damage_class_id), "STATUS"))
	var entry := {"name": String(row.identifier).to_upper().replace("-", " "), "effect": "",
		"power": int(row.power) if not String(row.power).is_empty() else 0,
		"type": String(types.get(row.type_id, "NORMAL")),
		"accuracy": int(row.accuracy) if not String(row.accuracy).is_empty() and int(row.accuracy) > 0 else 100,
		"pp": int(row.pp) if not String(row.pp).is_empty() else 5, "effect_chance": 0, "category": category}
	var m := {}
	if String(row.accuracy).is_empty() or int(row.accuracy) == 0: m.never_miss = true
	if int(row.priority) != 0: entry.priority = int(row.priority)
	if 1 in flags: m.contact = true
	elif category == "PHYSICAL": m.contact = false
	if 11 in flags: m.thaws_user = true
	if String(row.target_id) == "11": m.spread = "opponents"
	elif String(row.target_id) == "9": m.spread = "adjacent"
	var stats := {}
	for stat_id in changes: stats[STATS[stat_id]] = int(changes[stat_id])
	var damaging := category != "STATUS"
	var self_target := String(row.target_id) in SELF_TARGETS
	if not meta.is_empty():
		var cat := int(meta.meta_category_id)
		var ailment := String(AILMENTS.get(String(meta.meta_ailment_id), ""))
		if ailment == "POISON" and String(row.effect_id) in TOXIC_EFFECTS: ailment = "TOXIC"
		if not String(meta.min_hits).is_empty(): m.hits = [int(meta.min_hits), int(meta.max_hits)]
		if int(meta.crit_rate) > 0: m.crit = int(meta.crit_rate)
		var drain := int(meta.drain)
		if drain > 0: m.drain = drain
		elif drain < 0: m.recoil = -drain
		if int(meta.flinch_chance) > 0: m.flinch = int(meta.flinch_chance)
		if int(meta.healing) > 0: m.heal = int(meta.healing)
		elif int(meta.healing) < 0: m.hp_cost = -int(meta.healing)
		if not ailment.is_empty():
			m.ailment = ailment
			m.ailment_chance = int(meta.ailment_chance) if int(meta.ailment_chance) > 0 else 100
		if not stats.is_empty():
			m.stats = stats
			m.stat_target = "self" if (cat == 7 or (not damaging and self_target)) else "target"
			if damaging: m.stat_chance = int(meta.stat_chance) if int(meta.stat_chance) > 0 else 100
		if cat == 9: entry.effect = "EFFECT_OHKO"
	# Moves without PokeAPI meta get every effect from OVERRIDES (their stat
	# change rows are form-specific, e.g. Tera Blast Stellar, Silk Trap contact).
	if damaging and int(entry.power) == 0: entry.power = 1
	entry.meta = m
	return entry

## Folds single generic effects into the engine's existing effect codes so its
## AI, targeting and messages keep working; what is left stays in meta.
func _simplify(entry: Dictionary) -> void:
	var m: Dictionary = entry.meta
	var damaging := String(entry.category) != "STATUS"
	if not String(entry.effect).is_empty(): return
	var stats: Dictionary = m.get("stats", {})
	var single_stat := stats.size() == 1 and absi(int(stats.values()[0])) <= 2
	var stat_name := String(stats.keys()[0]) if single_stat else ""
	var amount := int(stats.values()[0]) if single_stat else 0
	var stat_dir_ok := single_stat and ((amount > 0) == (String(m.get("stat_target", "")) == "self"))
	var stat_effect := ""
	if stat_dir_ok:
		stat_effect = "EFFECT_%s_%s%s" % [STAT_TOKENS[stat_name], "UP" if amount > 0 else "DOWN", "_2" if absi(amount) == 2 else ""]
	if damaging:
		var ailment := String(m.get("ailment", ""))
		if ailment == "TRAP":
			entry.effect = "EFFECT_TRAP_TARGET"; m.erase("ailment"); m.erase("ailment_chance")
		elif AILMENT_HIT.has(ailment) and stats.is_empty():
			entry.effect = AILMENT_HIT[ailment]; entry.effect_chance = int(m.ailment_chance)
			m.erase("ailment"); m.erase("ailment_chance")
		elif ailment.is_empty() and stat_dir_ok:
			entry.effect = stat_effect + "_HIT"; entry.effect_chance = int(m.get("stat_chance", 100))
			m.erase("stats"); m.erase("stat_target"); m.erase("stat_chance")
		elif m.has("flinch") and ailment.is_empty() and stats.is_empty():
			entry.effect = "EFFECT_FLINCH_HIT"; entry.effect_chance = int(m.flinch); m.erase("flinch")
		elif m.has("hits") and ailment.is_empty() and stats.is_empty():
			var hits: Array = m.hits
			entry.effect = "EFFECT_DOUBLE_HIT" if hits == [2, 2] else "EFFECT_MULTI_HIT" if hits == [2, 5] else "EFFECT_TRIPLE_HIT" if hits == [3, 3] else "EFFECT_NORMAL_HIT"
		elif int(m.get("drain", 0)) == 50 and ailment.is_empty():
			entry.effect = "EFFECT_LEECH_HIT"; m.erase("drain")
		elif int(m.get("recoil", 0)) > 0:
			entry.effect = "EFFECT_RECOIL_HIT"
		elif bool(m.get("never_miss", false)):
			entry.effect = "EFFECT_ALWAYS_HIT"
		elif int(entry.get("priority", 0)) > 0:
			entry.effect = "EFFECT_PRIORITY_HIT"
		else:
			entry.effect = "EFFECT_NORMAL_HIT"
	else:
		var ailment := String(m.get("ailment", ""))
		if AILMENT_STATUS.has(ailment):
			entry.effect = AILMENT_STATUS[ailment]; m.erase("ailment"); m.erase("ailment_chance")
		elif m.has("heal") and stats.is_empty():
			entry.effect = "EFFECT_HEAL"
			if int(m.heal) == 50: m.erase("heal")
		elif stat_dir_ok and not m.has("hp_cost") and ailment.is_empty():
			entry.effect = stat_effect; m.erase("stats"); m.erase("stat_target")
		elif not stats.is_empty():
			var self_side := String(m.get("stat_target", "")) == "self"
			var all_down := true
			for v in stats.values(): all_down = all_down and int(v) < 0
			entry.effect = "EFFECT_STATS_UP" if self_side else "EFFECT_STATS_DOWN" if all_down else "EFFECT_STAT_TARGET"
		else:
			entry.effect = ""

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var stage := 2
	var at_stage := args.find("--stage")
	if at_stage >= 0 and at_stage + 1 < args.size(): stage = int(args[at_stage + 1])
	var write := "--write" in args
	for row in _csv("types.csv"): types[row.id] = String(row.identifier).to_upper()

	var text := FileAccess.get_file_as_string(DB)
	var marker := "\"moves\": "
	var at := text.find(marker)
	assert(at > 0 and text.ends_with("}}"))
	var db: Dictionary = JSON.parse_string(text)
	var moves: Dictionary = db.moves
	var original: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(ORIGINAL_DB)) as Dictionary).species
	var categories: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CATEGORIES))
	var manifest: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(MANIFEST)) as Dictionary).get("animations", {})
	for key in moves:
		var n := _norm(String(key))
		n = String(ALIASES.get(n, n))
		if not engine_keys.has(n) or String(key) == String(engine_keys[n]).replace("FAINT", "FEINT"):
			engine_keys[n] = String(key)

	# --- PokeAPI move data
	var rows := {}
	for row in _csv("moves.csv"):
		if int(row.id) < 10000: rows[row.id] = row
	var metas := {}
	for row in _csv("move_meta.csv"): metas[row.move_id] = row
	var changes := {}
	for row in _csv("move_meta_stat_changes.csv"):
		if not changes.has(row.move_id): changes[row.move_id] = {}
		changes[row.move_id][row.stat_id] = int(row.change)
	var flags := {}
	for row in _csv("move_flag_map.csv"):
		if not flags.has(row.move_id): flags[row.move_id] = []
		flags[row.move_id].append(int(row.move_flag_id))
	var prose := {}
	for row in _csv("move_effect_prose.csv"):
		if row.local_language_id == "9": prose[row.move_effect_id] = row.short_effect
	var id_of := {}
	for id in rows: id_of[String(rows[id].identifier)] = id

	# --- learn data for the species added on Nov 14 (not in the original DB)
	var new_species: Array = []
	for key in db.species:
		if not original.has(key) and int(db.species[key].get("dex", 0)) > 0: new_species.append(String(key))
	new_species.sort()
	var dex_of := {}
	for key in new_species: dex_of[int(db.species[key].dex)] = key
	var per_group := {}  # dex -> vg -> {"level": [[lvl, order, move_id]], "egg": [], "tm": []}
	var file := FileAccess.open(CSV + "pokemon_moves.csv", FileAccess.READ)
	file.get_csv_line()
	while not file.eof_reached():
		var line := file.get_csv_line()
		if line.size() < 5: continue
		var dex := int(line[0])
		if not dex_of.has(dex): continue
		var vg := int(line[1])
		if not per_group.has(dex): per_group[dex] = {}
		if not per_group[dex].has(vg): per_group[dex][vg] = {"level": [], "egg": [], "tm": []}
		match line[3]:
			"1": per_group[dex][vg].level.append([int(line[4]) if not line[4].is_empty() else 1, int(line[5]) if line.size() > 5 and not line[5].is_empty() else 0, line[2]])
			"2": per_group[dex][vg].egg.append(line[2])
			"4": per_group[dex][vg].tm.append(line[2])
	var learn := {}  # species key -> {"learnset": [...], "egg_moves": [...], "tmhm": [...], "group": vg}
	var wanted_ids := {}
	for dex in dex_of:
		var key: String = dex_of[dex]
		var groups: Dictionary = per_group.get(dex, {})
		var level_group := 0
		for vg in SV_GROUPS + FALLBACK_GROUPS:
			if groups.has(vg) and groups[vg].level.size() >= (1 if vg in SV_GROUPS else 4):
				level_group = vg
				break
		if level_group == 0:
			print("LEARN %s: no level-up data, kept as is" % key)
			continue
		var machine_groups: Array = SV_GROUPS if level_group in SV_GROUPS else [level_group]
		var levels: Array = groups[level_group].level.duplicate()
		levels.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
		var learnset: Array = []
		var seen := {}
		for item in levels:
			var move := _key(String(rows[item[2]].identifier))
			if seen.has(move): continue
			seen[move] = true
			learnset.append({"level": maxi(1, int(item[0])), "move": move})
			wanted_ids[item[2]] = true
		var eggs := {}
		var tms := {}
		for vg in machine_groups:
			if not groups.has(vg): continue
			for id in groups[vg].egg: eggs[_key(String(rows[id].identifier))] = true; wanted_ids[id] = true
			for id in groups[vg].tm: tms[_key(String(rows[id].identifier))] = true; wanted_ids[id] = true
		var egg_list: Array = eggs.keys(); egg_list.sort()
		var tm_list: Array = tms.keys(); tm_list.sort()
		learn[key] = {"learnset": learnset, "egg_moves": egg_list, "tmhm": tm_list, "group": level_group}

	# --- build the new moves
	var added := {}
	var skipped := {}
	var approx: Array = []
	for id in rows:
		var row: Dictionary = rows[id]
		var identifier := String(row.identifier)
		var key := _key(identifier)
		if moves.has(key): continue
		if stage == 1 and not wanted_ids.has(id): continue
		if int(row.pp) <= 1 or identifier.begins_with("max-") or identifier.begins_with("g-max-") or "--" in identifier:
			continue  # Z-moves and Max moves
		if SKIP.has(identifier) and not String(SKIP[identifier]).is_empty():
			skipped[key] = String(SKIP[identifier]); continue
		var effect_id := String(row.effect_id)
		var entry := _derive(row, metas.get(id, {}), changes.get(id, {}), flags.get(id, []))
		var rule: Dictionary = {}
		if effect_id.is_empty():
			if not OVERRIDES.has(identifier):
				skipped[key] = "no PokeAPI effect data"; continue
		elif RULES.has(effect_id):
			rule = RULES[effect_id]
		elif not effect_id in AUTO:
			skipped[key] = String(prose.get(effect_id, "unique mechanic")).replace("\n", " ")
			continue
		for source in [rule, OVERRIDES.get(identifier, {})]:
			for field in source:
				if field == "meta": (entry.meta as Dictionary).merge(source.meta, true)
				else: entry[field] = source[field]
		_simplify(entry)
		var m: Dictionary = entry.meta
		var effect := String(entry.effect)
		var stat_coded := false
		for token in ["SP_ATK", "SP_DEF", "ATTACK", "DEFENSE", "SPEED", "ACCURACY", "EVASION", "_ALL_"]:
			stat_coded = stat_coded or (token in effect and ("_UP" in effect or "_DOWN" in effect))
		if stat_coded:  # the effect code already changes this stat
			m.erase("stats"); m.erase("stat_target"); m.erase("stat_chance")
		if String(m.get("ailment", "")) in ["TRAP", "LEECH_SEED", "ATTRACT"] and String(entry.category) != "STATUS" or effect == "EFFECT_TRAP_TARGET":
			m.erase("ailment"); m.erase("ailment_chance")
		if String(entry.effect).is_empty():
			skipped[key] = "no matching engine effect"; continue
		if (entry.meta as Dictionary).is_empty(): entry.erase("meta")
		added[key] = entry
		categories[key] = entry.category

	# --- animation stand-ins: nearest animated engine move of the same type and kind
	var animated: Array = []
	for key in moves:
		if manifest.has("%s_player_gsc" % String(key).to_lower()): animated.append(String(key))
	var anim_targets: Array = added.keys()
	for key in moves:
		if not manifest.has("%s_player_gsc" % String(key).to_lower()): anim_targets.append(String(key))
	# A move aimed at its user (Charge, Protect variants, Wish...) must borrow an
	# animation that plays on the user, not one that strikes the opponent.
	var api_ids := {}
	for id in rows: api_ids[_norm(String(rows[id].identifier))] = id
	var self_target := func(move_key: String) -> bool:
		var n := _norm(move_key)
		var id := String(api_ids.get(String(ALIASES.get(n, n)), ""))
		return not id.is_empty() and String(rows[id].target_id) in SELF_TARGETS
	for key in anim_targets:
		var entry: Dictionary = added[key] if added.has(key) else moves[key]
		var entry_self: bool = self_target.call(String(key))
		var best := ""
		var best_score := 1.0e9
		for other in animated:
			var o: Dictionary = moves[other]
			var o_cat := String(o.get("category", "STATUS"))
			var score := absf(float(o.get("power", 0)) - float(entry.power))
			if o_cat != String(entry.category): score += 1000.0 if (o_cat == "STATUS") != (String(entry.category) == "STATUS") else 40.0
			if String(o.type) != String(entry.type):
				# No Fairy move has its own animation: prefer Psychic, then Normal
				# over whatever type happens to be closest in power (Fire...).
				score += float((RELATED_ANIM_TYPES.get(String(entry.type), {}) as Dictionary).get(String(o.type), 500.0))
			if bool(self_target.call(String(other))) != entry_self: score += 2000.0
			if score < best_score: best_score = score; best = other
		if not best.is_empty(): entry.anim = best

	# --- older engine moves: Gen 9 priority, contact/defrost flags, animation stand-ins
	var api_by_norm := {}
	for id in rows: api_by_norm[_norm(String(rows[id].identifier))] = id
	var touched := 0
	for key in moves:
		var move: Dictionary = moves[key]
		var n := _norm(String(key))
		var id := String(api_by_norm.get(String(ALIASES.get(n, n)), ""))
		var before := _encode(move)
		var m: Dictionary = move.get("meta", {})
		if not id.is_empty():
			var row: Dictionary = rows[id]
			if int(row.priority) != 0: move.priority = int(row.priority)
			var f: Array = flags.get(id, [])
			if 1 in f: m.contact = true
			elif String(move.get("category", "")) == "PHYSICAL": m.contact = false
			if 11 in f: m.thaws_user = true
			if String(row.target_id) == "11": m.spread = "opponents"
			elif String(row.target_id) == "9": m.spread = "adjacent"
		m.merge(ENGINE_META.get(String(key), {}), true)
		if not m.is_empty(): move.meta = m
		if _encode(move) != before: touched += 1
	print("ENGINE moves given priority/flags: %d" % touched)

	# --- report
	var keys: Array = added.keys(); keys.sort()
	for key in keys:
		var e: Dictionary = added[key]
		print("ADD %-18s %-26s %3d %-8s %3d %2d ch%-3d %-8s pri%d anim %-12s %s" % [key, e.effect, e.power, e.type, e.accuracy, e.pp, e.effect_chance, e.category, int(e.get("priority", 0)), e.get("anim", ""), _encode(e.get("meta", {}))])
	var skip_keys: Array = skipped.keys(); skip_keys.sort()
	for key in skip_keys: print("SKIP %-18s %s" % [key, skipped[key]])
	print("STAGE %d: moves added %d, skipped %d, engine total %d" % [stage, added.size(), skipped.size(), moves.size() + added.size()])

	# --- learnsets
	var species_text := text.substr(0, at)
	var learn_changes := 0
	var known := moves.duplicate()
	known.merge(added)
	var species_keys: Array = []
	if stage == 1: species_keys = learn.keys()
	else: species_keys = (db.species as Dictionary).keys()
	species_keys.sort()
	for skey in species_keys:
		var start := species_text.find("\"%s\": {\"id\": \"%s\"" % [skey, skey])
		if start < 0: print("LEARN %s: entry not found" % skey); continue
		var stop := species_text.find("{\"id\": \"", start + skey.length() + 8)
		if stop < 0: stop = species_text.length()
		var fields: Dictionary = {}
		if learn.has(skey):
			fields = learn[skey]
		else:
			# Older species keep their learnsets; only legacy spellings change.
			var entry: Dictionary = db.species[skey]
			var renamed := false
			var learnset: Array = []
			for item in entry.get("learnset", []):
				var move := _key(String(item.move))
				renamed = renamed or move != String(item.move)
				learnset.append({"level": int(item.level), "move": move})
			if renamed: fields.learnset = learnset
			for field in ["egg_moves", "tmhm"]:
				var list: Array = []
				var changed := false
				for move in entry.get(field, []):
					var k := _key(String(move)) if String(move) != "PSYCHIC_M" else String(move)
					changed = changed or k != String(move)
					list.append(k)
				if changed: fields[field] = list
		for field in ["learnset", "egg_moves", "tmhm"]:
			if not fields.has(field): continue
			var open := species_text.find("\"%s\": [" % field, start)
			if open < 0 or open > stop: print("LEARN %s: no %s" % [skey, field]); continue
			var close := species_text.find("]", open)
			var encoded := "\"%s\": %s" % [field, _encode(fields[field])]
			var delta := encoded.length() - (close + 1 - open)
			species_text = species_text.substr(0, open) + encoded + species_text.substr(close + 1)
			stop += delta
			learn_changes += 1
		if learn.has(skey):
			var real := 0
			var total := 0
			for item in fields.learnset:
				total += 1
				if known.has(String(item.move)): real += 1
			print("LEARN %-16s vg%-2d level %2d/%2d runnable, egg %d, tm %d" % [skey, int(fields.group), real, total, fields.egg_moves.size(), fields.tmhm.size()])
	print("LEARN fields rewritten: %d" % learn_changes)

	if write:
		var all_moves := moves.duplicate()
		all_moves.merge(added)
		var parts: Array = []
		for key in all_moves:
			var move: Dictionary = all_moves[key]
			var fields: Array = []
			for field in FIELD_ORDER:
				if not move.has(field): continue
				fields.append("\"%s\": %s" % [field, _encode(move[field])])
			parts.append("%s: {%s}" % [JSON.stringify(String(key)), ", ".join(fields)])
		species_text = species_text.replace("\"move_count\": %d," % moves.size(), "\"move_count\": %d," % all_moves.size())
		var out := species_text + marker + "{" + ", ".join(parts) + "}}"
		var out_file := FileAccess.open(DB, FileAccess.WRITE)
		out_file.store_string(out)
		out_file.close()
		var cat_keys: Array = categories.keys()
		cat_keys.sort()
		var lines: Array = []
		for key in cat_keys: lines.append("  %s: %s" % [JSON.stringify(String(key)), JSON.stringify(String(categories[key]))])
		out_file = FileAccess.open(CATEGORIES, FileAccess.WRITE)
		out_file.store_string("{\r\n" + ",\r\n".join(lines) + "\r\n}")
		out_file.close()
		print("WRITTEN %s and %s" % [DB, CATEGORIES])
	quit()
