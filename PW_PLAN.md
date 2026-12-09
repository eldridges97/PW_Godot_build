# Creature Game on the PokeWilds Godot port: plan and notes (Nov 14)

Base: C:/Pokewilds-Godot-vFinal/project (Godot 4.7.2, gl_compatibility). Old game kept at
Documents/creature-game as a parts bin. Launchers: "Open PokeWilds in Godot.bat" (opens the editor
directly; Godot will NOT draw if first started inside a remote desktop session; start it at the PC).

## How PokeWilds is put together (what matters for us)
- World: SourceWorldGenerator.generate_validated() -> SourceIslandGenerator builds one finite island up
  front (radius presets 30000-56000 px). Result is a Dictionary of tiles (cell -> tile record) kept in
  source_tiles; source_chunk_tile_layer.gd streams/draws only the cells near the camera.
  -> Endless plan: generate cells on demand per chunk (our world_gen logic, mapped to PokeWilds tile
     names) and insert them into source_tiles before the renderer reaches them. Saves must store only
     edited cells + seed. Landmark/interior placement must become per-chunk.
- Tiles are individual PNGs: assets/source_0_8_11/tiles/*.png (grass1, sand1, tree_large1, water1..6,
  shore_sheet4, mountain1_*, ledges3*, fence1_*, flower1-5 ...), plus folders autotiles/, buildings/,
  cave1/, gsc/ ... Meshing comes from these purpose-made edge pieces.
- Visual packs: data/gen3_overhaul.pwmod is a zip: mod.json {resources: {res://path: files/x.png},
  species: {...}, palettes}. 484 tile replacements + menus/battle/player/music. A "Gen 4 overhaul"
  pack built the same way (same file names and sizes) is the cleanest way to reskin.
- Species: data/pokemon_db.json {species: {id: {...}}, moves}. Sprites: battle_front_frames/<id>/front.png
  (56x56), original_pokemon/<id>/back.png (48x48), overworld.png (96x16 = side x2, down x2, up x2).

## Done today
- All 1,025 species: pokemon_db.json had 897 dex numbers (Gen 1-8 + Hisui bits). Added the missing 127
  (Gen 9, Shellos, Type: Null, Wyrdeer...) with stats, types, SV learnsets/TMs/egg moves, evolutions
  (also linked from older species, e.g. Stantler -> Wyrdeer), gender, growth, catch rate.
  Sprites: fronts from PokeAPI, back = mirrored front, overworld from the Gen 9 follower pack.
  Legendaries/mythicals get spawn_biomes NONE (to be placed by the legendary system later).
  Backup of the original DB: data/pokemon_db_original.json. Script: tools_creature/import_missing_species.py
- NOT yet tested in game (needs Godot running at the PC). Risks: new move names unknown to the battle
  engine (it already lists many moves outside its 299-move table, so it seems to cope), cries reuse a
  related species' cry.

## Next
1. At the PC: open with the launcher, let it import, press F5, check a new species (e.g. wild spawn or
   debug) works. Fix anything the battle engine rejects.
2. Endless world (phase 2): study source_island_generator/_build_result tile records, write a chunk
   generator that emits the same records, hook it where source_tiles is filled and where the renderer
   asks for cells.
3. Visual pack (phase 4): build "gen4_overhaul.pwmod" from our Gen 4/5 trees, tall grass, flowers, rocks,
   Emerald volcano/desert art at PokeWilds tile names/sizes; animated sway via their animation hooks.

## Update (Nov 14 afternoon)
- Endless world: PokeWilds ALREADY has unlimited adjacent areas. Flying or surfing off the map edge asks
  "Going further will take you to a new area" and generates (or reloads) the neighbouring island on a
  world grid (main.gd _travel_adjacent_world, adjacent_worlds dict saved per grid cell). A seamless
  single endless map would mean rewriting the many whole-world passes (tides, interactables, minimap,
  landmarks, saves) - parked; first see how the island grid feels. Possible upgrade: smaller/faster areas
  (new areas take 1.5-5 min to generate).
- Visuals: the built-in Gen 3 overhaul (FRLG/Emerald art, made to mesh with PokeWilds' tiles) is now ON
  by default (game_options.gd DEFAULTS gen3_overhaul true). Added our Gen 4/5 art into that pack:
  grass2_over = Gen 4/5 leafy tall grass, flower2/3/4 = our bobbing flower clumps (yellow, blue, pink),
  rock1 = Gen 4/5 boulder. PACK_HASH in gen3_overhaul.gd updated. Original pack: C:/Pokewilds-Godot-vFinal/
  gen3_overhaul_original.pwmod.bak.
- Trees: tree_large1 is a 2x2 tree drawn from a 32x32 picture; our Gen 4/5 trees are 32x48, so they need
  a drawing-code change (taller sprite) - do it when testing is possible.
- Big trees: tree_large1 / tree_large1_color in the pack are now a 32x56 Gen 4/5 tree (green, hue-shifted from
  the Banished Platinum autumn tree, grass baked under the 2x2 footprint because the base layer draws it).
  source_world_data.gd _render_spec_for_name: tall tree_large1 textures get draw_offset.y = 32 - height so the
  trunk stays on the footprint and the crown rises 24 px above. UNTESTED: check depth/overlap in forests.
- Pack hash now c5ecb55f... (gen3_overhaul.gd). Rebuild steps: edit zip entries, keep mod.json resources map,
  update PACK_HASH; the game re-copies the cache automatically when the hash changes.

## Update (Nov 14, 1:30 PM)
- Moves: PokeWilds drops any learnset move not in db.moves (299 Gen 1-2 era moves). The import now swaps
  each unknown move for the closest known move of the same type (nearest power; status for status) and
  picks the newest version group that has a real level-up list. All 127 new species have moves by Lv 10.
- Wild spawns: species only appear through the hand-made route lists (SourceRouteData.ALLOWED_POKEMON).
  Added EXTRA_POKEMON: every non-legendary, non-UB, non-Paradox, non-fossil base species that wasn't in
  any list (~210) gets one home route by type; swimmers go to water routes. allowed_pokemon() repeats the
  original list so classic spawns stay >= 50%. Evolved forms come from PokeWilds' level-based evolution.
  Not added (later systems): legendaries/mythicals, Ultra Beasts, Paradox, fossils.
- Back sprites: Gen 9 has no back sprites in the PokeAPI pack, so the mirrored fronts stay.
- Hooks for our features (no code yet):
  * Seasons: PokeWilds has none. Best hook is the Gen 3 texture-proxy system (gen3_texture.gd .use()):
    swap tile textures per season the same way the overhaul swaps them, plus a season clock in
    game_clock.gd / world_environment_system.gd and spawn tweaks in pokemon_ecology.gd.
  * Full-size Gen 9 walking sprites: wild/follower sprites are Sprite2D with 16x16 frames built in
    pokemon_data._overworld_layout(); switch to 64x64 follower sheets scaled 0.5 there and in the
    Sprite2D frame setup (world_base ~1060-1780).
  * Volcano/coastal-cliff looks: PokeWilds already has volcano and cliff tiles (ledges3volcano, scliff
    autotiles); restyle through the pack.

## Update (Nov 14, afternoon)
- Spawn safety: source_island_generator.gd spawn loop now skips any species name missing from the database
  and turns Espurr's "meowstic" evolution into meowstic_male / meowstic_female (50/50, gender set).
  Every species reachable from the route lists (including evolutions) was checked against the DB.
- Ursaluna: PokeWilds shipped it as an Ursaring copy (dex 217, Ursaring art). Now dex 901, Ground/Normal,
  real stats, real Gen 9 front/back/overworld art; Ursaring evolves into it with a MOON_STONE.
- Pokedex: data/pokedex_roster.json only listed the original 386 entries. It now lists one entry for every
  dex number 1-1025 (forms: deoxys_normal, burmy_plant, rotom, meowstic_male, aegislash_shield, etc.),
  in dex order, keeping the original megas/forms. Regional forms were not added.
- Note: wild route spawns roll level-based evolutions, then (outside beach/ruins/some routes) only keep
  species that can't evolve further - same as the original game, so new lines mostly show up fully evolved.

## Update (Nov 14, evening) - Gen 4/5 look pass 1
- Battle sprites: all 1,100 species/forms use Black/White-style front, back and shiny art from
  C:/sprites-master (gen-v/black-white), built by project/tools_creature/import_gen5_battle.gd (EditorScript,
  run with Ctrl+Shift+X) into assets/gen5_battle/<species>/. Fronts 96x96 at 1x, backs 1x on a 128x112
  canvas. main.gd _set_double_battle_layout: player rect (10,11,128x112), enemy rect (202,-32,96x96).
- pokemon_data.gd: PROTECTED_FIELDS keep real types/stats/evolutions/art when the Gen 3 pack's species
  patches apply (the pack had fan rebalances, e.g. Charmander->Torchic with a Fire Stone). Pack still adds
  learnsets, egg moves and dex text.
- Battle background: assets/creature_battle/bg_{grass,sand,water}.png (from the old build), picked by
  battle_field.terrain in main.gd _update_creature_battle_bg().
- Overworld (pack rebuild, hash 0568ea72...): water2/4/5 = old build animated water (4-frame strips),
  sand1-3 = old sand, shore_sheet4 / shore1inner_sheet2 = old foam shoreline, grass2_over (Gen 4 leafy) and
  grass3_over (fern) sway, flower2-5 bob (4 frames). Code: source_world_data water strip frames + flower/grass
  frames; chunk/resident layers animate grass "over" on the flower clock (now 4 frames, both layers).
- GOTCHA: the Godot editor keeps its own copy of any script it has opened; editing that file on disk does not
  update it (and saving in the editor would overwrite the disk). Close scripts in the editor before changing
  them externally. New PNGs only import when the editor window gets focus - focus it before pressing F5.
- Next: battle HUD boxes (gsc/*healthbar1.png overlays are 160x144 at 1.25x), Gen 4 trainer back sprite,
  green ground tiles, bigger overworld Pokemon, trees sway.
- Pass 2: battle HUD panels (assets/creature_battle/hud_*.png, lv_*.png assigned in
  _configure_wide_single_battle_layout), Red/Leaf use FRLG trainer backs (trainer_back_*.png via
  _trainer_battle_texture), other models doubled on the 128x112 canvas. Big trees are 4-frame 32x56 sway
  strips (pack hash 3c388308...), animated on the flower clock via _is_swaying_grass (also covers tree_large1).
- Known: small beach trees sit on a teal ground square (base tile under them is green1) - needs a world-gen
  or render tweak. Battle command box/menus are still Game Boy style.
- Pass 3: beach trees get sand under them (resident _tree_on_sand: green1/grass4+tree upper, or tree5,
  with 3+ sandy cells among the 12 nearest). High-tide water overlay alpha 0.5 -> 0.85 (our darker water
  over sand looked grey at 0.5).

## Update (Nov 14, night) - look & feel pass 3
- Controls: WASD move, E = A, Q = B/run (input_router.gd); arrows/Z/X still work.
- Test overlay: scripts/creature_debug.gd (F1 panel, F3 FPS). Flags are static vars read by world.gd
  overrides (_request_random_encounter, _maybe_spawn_night_ghost, _is_walkable, _begin_wild_encounter,
  night events/roaming ghosts in _process). Teleport by biome, time, season, weather, heal, random battle.
- Tree depth: tree_canopy_overlay.gd (z 106) redraws every nearby tree's crown (all but its bottom 16px) over
  actors/bushes, so things north of a tree go behind it. Beach trees draw sand under them
  (resident _tree_on_sand). High tide overlay alpha 0.85.
- Player: FRLG trainers at native size (16x24 frames) for red/leaf/brendan/may in assets/creature_player/,
  picked in main._player_appearance_texture; player_controller._fit_tall_frame lifts tall frames.
- Overworld Pokemon: 1,054 species use HGSS-size (32x32) sheets from the Gen 9 pack followers, built by
  tools_creature/import_followers.gd into assets/gen9_followers/<species>/ (side, up, down x2). Sheets with
  height > 16 and width = 6*height get the big-sprite path + feet offset (pokemon_data._overworld_layout);
  follower/field-helper offsets read the meta. Regional forms keep their old sprites.
- Seasons: scripts/creature_seasons.gd (node under World). 3 in-game days per season, worlds start in spring.
  Swaps 32 ground/grass/bush/tree/flower textures through the Gen 3 pack proxies to
  assets/creature_seasons/<season>/ (generated by recolouring; summer = pack art). Weather odds follow the
  season (random_world_weather.gd: winter snow anywhere but desert/volcano/beach, autumn wind, spring rain).
- Battle weather: main._apply_overworld_weather_to_battle - rain/snow/sand/heat on the overworld becomes
  RAIN/SNOW/SANDSTORM/SUN for the whole wild battle.
- GOTCHA: when the debugger stops on an error it focuses the editor - keys typed then go into the script.
  Always screenshot before typing after F5.

## Seasons pass 2 (12-day seasons, 2-day transitions) — done, tested
- creature_seasons.gd: 12 days per season (~77 min real time); the last 2 days blend into the next season in 8 steps (every 1/4 day). Leaves, snow and blossoms change pixel by pixel (stable noise), snow-free ground fades smoothly. Messages: "The leaves are starting to turn.", "There's a chill in the air...", "The snow is starting to melt.", "The blossoms are fading...".
- random_world_weather.gd: light snow (1/3 flakes) in late autumn and during the thaw; rain returns at the thaw; falling leaves over forests/savanna in autumn and ramping in late summer. Light snow does not set battle weather (main.gd).
- Test overlay: season line shows "SUMMER day 12 > AUTUMN 50%"; buttons "+1 day" and "To change" (jumps to the start of the next transition). Note: "Day" jumps to the next morning.
- Verified in game: summer>autumn 50%, autumn>winter snow patches, winter>spring 25% melt. Debugger count unchanged (402).

## Flower life cycle — done, tested
- Art (assets/creature_seasons/*/flower2-5.png): autumn = dried brown flowers keeping a hint of their colour; winter = buried (plain snow, same as winter green1); spring = fresh flowers on spring grass.
- Summer>autumn: flowers fade smoothly to brown. Autumn>winter: snow settles on the ground first, the dried flowers are buried last. Winter>spring: ground thaws first, new shoots come up after.
- Each winter (once per year, record "creature_flowers" in source_interior_mutations) every flower re-seeds under the snow: 45% same spot, 40% move 1-2 tiles, 15% die; 14% also spread a new flower nearby; 40% change colour. Stored as TILE_NAMES edits so they persist in saves.
- Tested: 476 flowers, 432 tiles changed in ~10 s; a pink flower dried, was buried, and came back blue two tiles away. Debugger 402.

## Fixes + terrain pass (task #11) — done, tested
- Flower bob after regrowth: resident animations now keep a snapshot {base, upper, color} instead of the live map tile (source_resident_tile_layer.gd _install).
- Broken ledge tile: 8 ledge pieces had no Gen 4 art (ledge1_left/right, ledge1_corner_bl/br, ledge_grass_inside_tl/tr, ledge_grass_ramp(_color)); added to the pack, built from ledge_grass_left/right + ledge1_down_color; seasonal versions added and listed in creature_seasons.gd TILES.
- Overlay shows "Here:" and "Ahead:" tile names.
- Soft grass edges: base stream slot 10 draws a wavy grass rim (3-4 px, rounded outer/inner corners, darker outline, faint shadow) on sand/desert/dirt(green9-12)/path cells next to grass (green1,5-8, flowers, tall grass, green_savanna*). Rim art comes from the current green1 (or green_savanna1) so it follows the seasons; cache cleared on TileSheet.generation.
- Gen 4 grass colours: pack palette swap on all tiles: #70c0a0>#87cc6e, #40b080>#5cb849, #a0d0c0>#b8e0a4, #18a068>#269922; bushes darker (#80c060>#5aa83c etc.), tall grass (grass*_over) darker. All seasonal art regenerated from the new summer art (/tmp/claude-0/regen scripts). PACK_HASH d4406f26...
- Tested: new world, edges and colours in summer and winter; Debugger 402.

## Gen 4 text (task #12, Nov 14-15)
- New proportional Gen 4 style font (assets/source_text_font.fnt/.png, white variant too): glyphs carry their own colours (grey ink #505058 + light shadow); scripts/creature_ui.gd sets every control using the font to white font colour and resets dark node modulates (BattleStatus had modulate 0.08), re-checked every 0.2 s on everything under main except World. Digits fixed-width (6 px) and U+2007 figure space added.
- Text box border (assets/pokewilds_dialogue_border.png) redrawn Gen 4 style; all panels using _classic_dialogue_style / ClassicDialogue pick it up.
- Battle sub-menus (party, items, double targets) pad columns by measured width (main.gd _pad_px / _figures).
- Battle commands: rounded coloured buttons (FIGHT red, POKeMON green, BAG amber, RUN blue), white font, chosen one bright, others dimmed (main.gd _style_gen4_battle_commands).

## Old-build weather + shallow water + faster seasons (Nov 15)
- scripts/random_world_weather.gd replaced by a port of creature-game/weather.gd + main.gd weather_at: noise fronts (FastNoiseLite 0.004, x/y/time) choose rain, storm (lightning flash + bolt + thunder), snow, blizzard, sandstorm, fog, petals (spring woods), ashfall (volcano), leaves (autumn; late summer turning). Ambience: fireflies, aurora, shooting stars, heat shimmer, sunbeams + motes, bird flocks, cloud shadows, puddles on sand/paths/dirt after rain, stars on calm water at night. Drawn at 1/4 scale (old 4x camera). Seasons: winter snow everywhere but desert/beach/volcano; first light snow in late autumn; thaw rain. Native graveyard fog / volcano smoke kept. `state` still feeds battle weather (rain/storm>RAIN, snow/blizzard>SNOW unless light, sandstorm>SANDSTORM). Overlay: one "Weather:" cycle button; info line shows weather + strength.
- Shallow water (from the old build): sand cells next to water draw the old sand_shore autotile quarters (assets/creature_water/shallow_shore.png: sand pixels cleared, pale band translucent, animated on the shore clock) instead of the shore_sheet foam; water cells next to sand show the sand through (overlay, 50/34/18 % steps over ~10 px). source_resident_tile_layer.gd _draw_shallow_shore / _shallow_water_spec.
- Faster seasons: each seasonal tile has one live ImageTexture updated in place (same GPU texture); TileSheet.refresh() re-copies only that tile's sheet pixels; tree_large1_color derived copy and grass rims (refresh_fringes) updated in place. Full rebuild only on the first apply. Blending spread over frames (3 ms budget); scattered-pixel blends use cached masks + blit_rect_mask.
- Seasonal wild Pokemon (world.gd _day_night_eligible_pokemon): favoured types x2, out-of-season types ~35 %.
- Tested (pw32/33): rain, storm, blizzard, fog, petals, shallow water, season blends at 57-60 FPS, battle text and coloured buttons. Debugger 402.

## Eggs, text flash, battle cursor, regional followers (Nov 15, pw34-pw36) — tested Nov 15 evening
- scripts/creature_eggs.gd (node next to creature_seasons in world.gd _process): wild eggs use assets/pokemon_egg_sheet.png recoloured per species (shell = main colour of the species' front sprite, spots = a second colour) and shiver (frames 2,0,3,0,2,0,3,0,1,0 at 10 fps, every 3-6 s per egg).
- pokemon_ecology.gd: eggs much rarer - LAY_EGG_SECONDS 46000/60 (was 7200/60), 1 egg per couple (was 2), unclaimed eggs vanish after 5 days (was 9).
- Rain puddles moved to their own layer (z -15) under eggs, items, Pokemon and the player.
- Battle commands: old arrow cursor hidden; the chosen button gets a white border, others dimmed. HUD name/level/HP labels raised 2 px off the bars.
- Regional forms (15: alolan grimer/muk/marowak/raichu, galarian darumaka/darmanitan(+zen)/farfetch'd/mr mime/yamask, hisuian growlithe/arcanine/typhlosion/samurott/decidueye) use assets/gen9_followers/<key>/overworld(_shiny).png.
- creature_ui.gd: re-checks text every frame (process_priority 100000 so it runs last) and only sets a colour when it differs.
  GOTCHA (pw34): it also ran on RenderingServer.frame_pre_draw and re-added colour overrides to every control every frame -> the game froze on a cream window at start and took the editor with it (0 % CPU, deadlock). Removed in pw36.
  GOTCHA: Task Manager runs elevated, so computer-use clicks/keys cannot reach it; a hung game must be closed by the user.
  GOTCHA: Windows Remote Desktop: Godot windows go blank/frozen (no NVIDIA OpenGL on the RDP display). Test only at the PC (or Parsec / Chrome Remote Desktop).

## Evening Nov 15 (pw37-pw39) — tested
- main.gd parse error from pw34 (`var chosen := command_button == ...`, untyped loop var) fixed to `var chosen: bool`. The editor had converted main.gd to tabs; edits now go on the tab version.
- Battle HUD: names keep the Gen 4 font; levels, HP figures and status use the original small lettering (source_text_font_gray.fnt, drawn 0.38 grey). Player Lv/level/gender moved to the name row (+10, -8); enemy gender +5. The earlier "lift 2 px" removed (it clipped the enemy name).
- Test overlay: "Eggs" button lays 4 eggs (bulbasaur, charmander, squirtle, pikachu) around the player. Verified: species colours (teal, orange, pale blue, yellow) and the shiver; puddles draw under them.
- Grey squares near ledges were mountain1/2/3/6 rock floor tiles with hard edges on grass; they now get the soft grass rim (FRINGE_RECEIVERS in source_resident_tile_layer.gd).
- Volcano: the Game Boy smoke dither overlay is off (world_environment_system.gd weather_for_context -> "clear"), tint softened to (1.0, 0.86, 0.80); ash haze comes from random_world_weather.gd.
- creature_eggs.gd: const renamed SpeciesData, float division -> Debugger back to 402.
- Commits of main.gd can come back stale: always re-stage and md5 check; recommit from a new folder if different.

## Faster loading + save fixes (Nov 15 night, pw40-pw41) — tested
- "Creature timing:" lines in Output show each loading step (world_base_m74_3_9_14.gd, source_island_generator.gd, source_world_generator.gd).
- New S world: ~110 s -> ~65 s from GO! to playing. Island shaping 26 s -> 16 s:
  - source_libgdx_math.gd float32() uses Vector2(value, 0).x (exact 32-bit rounding, no byte-array allocation).
  - source_island_generator.gd: QA OS.get_environment() calls cached (_env()).
- Loading-screen slices raised to 40 ms: resident tiles (was 10), resident collision (was 6), biome_megas.choose_cell_async while loading/restoring (was 6), save restore (was 4). Dig sites at world creation run in one pass (spread=false; was 1 ms/frame, 13 s).
- Loading a save: ~55 s. Save restore step 12 s.
- Bug fixed: flowers re-seeded during save loading (seasons ran while restore_crafting_save_state had cleared the mutations). creature_seasons.gd waits for restoring_saved_tiles == false and gameplay_enabled; the year is also kept in event_progress["creature_flowers_year"]. Verified: no re-seed on load; season/position restored.
- Sandstorm: streaks drawn 4 px tall at 1/4 scale (1 screen pixel), slightly stronger haze. Verified visible.
- Still slow: base tile layer ~13 s (resident build, CPU), island surface ~13 s (thread). Possible next: profile _redraw_cells (fringe/shallow specs).
- Optional: lava art (bright yellow diamonds).

## pw42 (Nov 15 night) — tested
- source_resident_tile_layer.gd _install: atlas sources keyed by the parts Array itself (was str(parts) per tile); tile_sheet.gd place(): quick [texture id, region] lookup before the text key. Resident build of the ground layer now ~7.4 s, of which installing tiles 0.9 s. Remaining "base tiles" time (~5 s) is set-up before the build (configure/_prepare_tide_sources etc.), not measured further.
- Lava: the GB dithered torch lights on lava cells (world_environment_system.gd) made lava bright yellow with diamonds. Lava now gets a soft radial GradientTexture2D glow, colour (1.0, 0.42, 0.18), energy 0.45. Verified: lava shows its red-orange pack art with sparkles. Debugger 402.

## pw43-pw46 (Nov 15 evening) — NOT YET TESTED (user asked to batch testing)
- Tide messages off (world_base _update_tide_state: `if false and ...`).
- Arrival hitch (~10 s after loading in): creature_seasons.install_live(world_elapsed_seconds) runs in
  world_base before the tile streams are built; `live` is now static and proxies point at the live textures
  from the start, so the first season apply only repaints in place (no TileSheet.generation rebuild).
  Output prints "Creature timing: season art X>Y applied in N ms (full rebuild: false/true)".
- Weather spawns (world.gd _day_night_eligible_pokemon): WEATHER_FAVOURED/SCARCE per kind (rain: Water/
  Electric/Bug, storm: Electric/Water/Flying, snow/blizzard: Ice..., sandstorm: Rock/Ground/Steel, fog:
  Ghost/Psychic/Dark, petals, leaves, ashfall: Fire/Rock/Dragon); clear spring/summer days favour Fire/Grass/
  Normal. Favoured +1 copy (+2 in strong weather), stacked with the season bonus; scarce hide 65%.
- Legendaries: rare_biome_legendaries.gd extended from 8 to ~80 legendaries/mythicals, each with biome(s)
  and CONDITIONS (weather/time/season), e.g. Lugia beach+storm+night, Kyogre beach+rain, Groudon desert/
  volcano+clear summer day, Rayquaza mountain+storm, Giratina graveyard+fog+night, lake trio by season.
  1/9000 per step each (original 8 keep 1/12500, Arceus 1/10000). Level 70 (Cosmog 25, Meltan 30, Kubfu 35,
  Phione 40, Manaphy 50). Message "You sense a powerful presence nearby...". Pokedex shows biome list.
  Not included (own systems): Mewtwo, Mew, Regis, Regigigas.
- Autosave: scripts/creature_autosave.gd (child of main). Every 5 min while walking around (not battle/menu/
  coop/loading) calls main._save_current_game_for_quit() silently (meta creature_quiet_save). Window close
  (auto_accept_quit off) saves, then quits. Output: "Creature autosave: saved".

## pw47 — Legendary sites and events (Nov 15 night) — NOT YET TESTED
- scripts/creature_legends.gd (node "CreatureLegends" under World, made in world.gd _process).
  * plan_sites(world) runs in world_base before the tile streams (after install_live): per island
    (seed = world_seed + spawn_cell) each legendary has SITE_PERMILLE 55 (5.5%) chance of a site; the site
    cell is found in the island terrain by site type (sea_cape tip of a headland, crater near lava, peak,
    lake/river shore, grove, meadow, dune, snowfield, ruins, graveyard, oasis, savanna; gracidea = meadow
    dressed with pink flower4; dark_isle = cape dressed with green12; moon_isle = cape). Sites >= 24 cells
    apart. Stored in world meta "creature_legend_sites". Output: "Creature legends: N site(s) ...".
  * Events: a site's event day comes about once per EVENT_DAYS (45) days (hash of seed/species/day); the
    day before, an omen message with a direction ("...to the northeast") within 80 cells and light weather
    near the site. Event days: weather takeover within 48 cells (random_world_weather `special`: maelstrom,
    hurricane, thunderfront, ashstorm, drought, rainbow, whiteout, aurora, new_moon, full_moon, starfall,
    mist, bloom, duststorm, gale, eclipse, jetstream), arrival message, legend appears at the site when
    within 18 cells (stays within 3 cells of the site; leaves when the event window ends).
  * Caught = never again (rare_legendaries_captured). Fainted/whiteout (world.gd complete_battle_event) =
    failed_day: returns at a natural event >= 7 days later, or the day after an offering: drop 3 of its item
    within 3 cells of the site (e.g. Kyogre MYSTIC WATER, Lugia BIG PEARL, Darkrai DARK ENERGY, Shaymin HONEY).
  * Held back (never spawn): Dialga, Palkia, Giratina, Arceus. Mew/Mewtwo/Regis keep their own systems.
  * rare_biome_legendaries.gd on_step disabled (old step spawns); table kept for Pokedex/ANCIENTPOWDER/caught.
    Pokedex habitat shows the site name (e.g. "REMOTE SEA CAPE").
  * Test overlay: "Legend site: start event + go" cycles this island's sites, forces today's event and
    teleports next to it (night/day events still need the right time: use Day/Night buttons).

## pw48-pw52 (Nov 15 night) — mostly untested
- F1 panel scrolls (ScrollContainer); "Fly on/off" button flies with a stand-in Pidgeot (main.gd
  _stop_fainted_active_field_move skips records with creature_debug_flyer). Fly tested OK.
- Zoom message removed (main.gd). Autosave-on-close tested OK.
- 24-minute day (1 in-game hour = 1 real minute; day 6:00-20:00, night 20:00-6:00, dawn/dusk 1 hour):
  WORLD_DAY_SECONDS 1440 / NIGHT_START_FRACTION 14/24 (world_base, world_environment_system), weather
  DAY_SECONDS/NIGHT_START, creature_seasons and creature_legends DAY_SECONDS 1440. Seasons now ~4.8 h real.
- tree_canopy_overlay.gd: also while flying, and covers the whole visible area at any zoom.
- F1 Here/Ahead show the art source: [live] seasonal, [pack], [base].
- Megas: biome_megas.gd prepare_load/install return early (no wild Megas).
- TODO (next session):
  * Ledge end pieces (ledge1_left/right) show summer pack art in winter. Use the F1 [live]/[pack] tag.
  * World generation seams: half a beach cut off by a snow biome; a volcano cut off by the mansion.
    Look at source_island_generator blotch ordering / landmark placement (mansion box vs volcano).
  * Forest maze layout (straight tree rows) is original GenForest2 - ask the user what to change.

## pw53-pw54 (Nov 15 late) — untested
- world_environment_system.gd: lava glow covers the visible area at any zoom (every other lava cell, max 80);
  Fire-type wild Pokemon on screen (max 24) + follower / field helper glow at night (soft radial light).
- input_router.gd: TAB is "start" (menu) instead of Enter.

## HANDOFF TO CLAUDE CODE (Dec 1)
Work moved from the cloud chat (files shuttled via a bridge) to Claude Code running in this folder.

### Before anything else
- Put the project under git (git init in C:\Pokewilds-Godot-vFinal, commit everything as the baseline).
- Check scripts parse before asking the user to play: run Godot headless on the project
  (Godot_v4.7.2-stable_win64.exe in C:\Users\Spencer\Documents\Godot) to catch parse errors.
  Baseline: Debugger shows 402 warnings/errors on a normal run.

### Gotchas learned
- The Godot editor keeps its own copy of opened scripts and may save over external edits; it also
  converted main.gd to tabs. After an external edit, close that script's tab in the editor.
- GDScript: `var x := <untyped value>` fails to parse ("Cannot infer type") - type it explicitly.
- Windows Remote Desktop blanks/freezes Godot windows (no NVIDIA OpenGL). Test at the PC.
- world_base_m74_3_9_14.gd, source_island_generator.gd, source_world_generator.gd use CRLF line endings.
- Output panel lines "Creature timing:" show loading phases; "Creature legends:" lists an island's sites.
- F1 test panel: teleport by biome, Day/Night/+3h/+1 day/To change, forced season/weather, Eggs, Random
  battle, "Legend site: start event + go", "Fly on/off", Here/Ahead tile names with [live]/[pack]/[base].

### Agenda (user's priorities)
1. NOW: Seamless endless world. User's choice: seamless ARCHIPELAGO first (keep current island sizes),
   later MAJOR LANDMASSES shaped like mainline regions with islands in between.
   Today: main.gd _prompt_adjacent_world / _travel_adjacent_world (~line 13072) asks "Going further will
   take you to a new area", saves the island state in adjacent_worlds[grid_key] and rebuilds the World
   node for the neighbour (world grid, seeds per cell). Generation ~45 s + build ~20 s.
   Idea for phase 1: pre-generate the neighbour (thread) when the player nears an edge, build it in the
   background, then swap without prompt/loading (edges are open sea, so the swap can be hidden).
   Watch static/shared state: TileSheet (static pages/quick), creature_seasons static live, SourceTile
   resident_changed_cells, source_world_data._texture_cache, world meta creature_legend_sites.
2. Test session for everything marked untested above (24-min day, weather spawns, legend sites/events,
   autosave 5-min, lava/Fire glow, TAB, no Megas, canopy while flying/zoomed, no tide/zoom messages).
3. World-gen bugs: half a beach cut off by a snow biome; a volcano cut off by the mansion; ledge end pieces
   (ledge1_left/right) show summer pack art in winter.
4. Creation Trio + Arceus special encounter; quests to unlock some legendary conditions; Megas only in
   extreme circumstances.
5. Ultra Beasts / Paradox / fossils; regional forms in the wild + Pokedex; real moves + cries for new
   species; Gen 4 style bag/party menus; remaining load time (~25 s); standalone .exe export (later).

## Seamless archipelago phase 1 (Dec 1, Claude Code) — NOT YET TESTED IN GAME
- Git: repo at C:\Pokewilds-Godot-vFinal, baseline commit cadd2c5e. Headless check:
  Godot_v4.7.2-stable_win64_console.exe --headless --path project --script res://tools_creature/probe/probe_parse.gd
- scripts/creature_archipelago.gd (child of main, `main.archipelago`): every grid cell has a fixed island
  seed/size derived from the home seed (grid 0,0) - visited cells keep the seed saved in adjacent_worlds.
  8 s after arriving on an overworld island it generates the nearest uncached neighbour on a low-priority
  thread into the world cache (one at a time; size-1 island took 29 s, main loop kept running).
  Closing the game mid-job kills the process after the save (generator can't be interrupted).
- world_base _prepare_exact_world: loads from cache whenever a cache exists (first visits too).
- main.gd: no "Going further..." prompt; crossing the edge (FLY/SURF) shows scrolling open sea
  (world_travel_view.gd, "Flying on..."/"Sailing on..." after 3 s) instead of the loading screen, waits
  for an in-flight background job, fades out on arrival. Failed island -> next attempt uses another seed.
  Coop travel keeps the old loading screen.
- F1: "To nearest map edge (flying)"; info line "Island x,y  making ... ready W E N S: +-+-".
- Still a pause on crossing: the island BUILD (~20 s, main thread) is hidden behind the sea view.
  Next: cut/stream the build (base/upper tile resident builds, collision, pokemon spawn), then true
  side-by-side islands.
- Dec 1 fixes after first test (frame drop, grey ocean, slow crossing):
  * Background generation now runs in a separate headless Godot process (scripts/creature_island_job.gd,
    started by creature_archipelago.gd with OS.create_process; killed on quit, partial cache deleted).
    Measured: a generator THREAD in the game made main-thread script work 50-75% slower (shared object/
    memory locks). Exported builds (no project folder) fall back to the thread.
  * Grey sea at the map edge / crossing view: world_boundary_water drew water1 (unreplaced GB art);
    now water2 (the open-sea tile, pack art).
  * Crossing build: main sets world meta creature_arrival {direction, fraction}; base/upper tile streams
    and collision build only cells within 48 of the arrival cell (world_base arrival_cell) before play,
    then the rest at 3 ms (tiles) / 2 ms (collision) per frame (progressive_pending on the tile layer).
    Pokemon spawn slices 3 -> 40 ms (build only). Headless size-1: ~16.5 s -> ~6 s before play,
    far cells done ~20 s later. Probe: tools_creature/probe/probe_build.gd.
- Dec 1 (later): horizon preview dropped - measured on 8 islands the coast is 27-57 cells inside the map
  edge while the camera sees at most ~22 x 12 cells (zoom 0.45), so no land is ever on screen at a crossing.
  Crossing pause cut instead:
  * Preload: within 48 cells of an edge the player is heading for (after the 8 s settle), the cached
    neighbour is loaded + converted (SourceExactWorldAdapter) on a thread (~4 s); main hands it to the
    world as meta creature_prepared, world_base skips cache load + adapter. Dropped beyond 140 cells.
  * First visits: interiors, Pokemon (4 ms slices) and dig sites (spread) finish after control returns
    (world_base _finish_exact_island, flag arrival_finishing). Next crossing and autosave wait for it.
    Revisited islands keep the full build before play (state restore needs it).
  * Headless size-3 crossing: control back ~3.0 s after the edge; island finished ~5.8 s later.
    Probe: tools_creature/probe/probe_cross3.gd.
- Dec 1 (late): the real crossing pause (8.9 s ground + 4.1 s upper in the user's game) was a FULL
  synchronous rebuild of the new island on its first frame: new resident layers started with
  sheet_generation 0 while TileSheet.generation was already > 0 (Gen 3 pack / season full rebuilds), so
  _process thought the art had changed. configure() now starts at the current generation. Windowed
  test with generation bumped: 12.7 s without the fix, 3.0 s with it. Likely also the "arrival hitch
  ~10 s after loading in" (pw43). Also: crossings keep the real clock for season art + legend sites;
  setup timing lines; "long frame N ms during crossing" lines for anything over 0.3 s.
- Dec 1 (late 2): 3 FPS for ~1 min after a crossing + clouds where ocean should be: the far cells were
  placed in dictionary order (scattered), so every frame dirtied hundreds of 16x16 map blocks, each
  rebuilt by the engine. Now block by block, nearest the arrival first (block_order in
  source_resident_tile_layer.gd, also used by collision), 5 ms/frame. Windowed: 34-42 FPS for 3 s,
  then 54-61; far ground done ~18 s, upper ~9 s (was 3-5 FPS, 61+ s).
  A background island can fail the generator's own validator ("mansion exterior overwritten or
  missing", 3 attempts) -> that grid cell now gets a new seed at once (salt; not saved).
- Dec 1: "mansion exterior overwritten or missing" (7 of 9 rejected generation attempts in the log) was
  the mansion KEY: when it was placed in the deep forest before the mansion was built on the same spot,
  _merge_exterior_preserving_mansion_key kept it on top of a mansion tile (the roof, unreachable) and
  every retry repeated it. Now the mansion tile wins and the key moves to the nearest open grass cell
  outside (no RNG, other islands unchanged). Seeds 277345626:3, 1309710359:1, 708631221:2,
  1085202968:2 now pass at attempt 0. Probe: tools_creature/probe/probe_mansion.gd -- <seed> <size>.
  Still open from item 3: beach cut by snow, volcano cut off by the mansion, winter ledge ends.
- Dec 1: world-gen look fixes (item 3):
  * Ledge ends summer in winter: colour=true corner caps were redirected to ledge1_corner_bl/br_color
    (source_exact/global, original art, not in the pack or seasons). With the Gen 3 pack on, the plain
    caps (pack Gen 4 art, seasonal) are used now (source_world_data.gd).
  * "Beach cut off by snow": mtn_snow1 blotch size 7*maxd/distance was unlimited when the picked tile
    was the mountain centre (distance 0) -> the WHOLE mountain became snow (97% on big islands), a
    blocky white slab over desert/forest/beach. Capped at maxd/16 -> snow cap round the volcano,
    green/rock slopes. Islands without that case generate identically (1113284043:4 unchanged).
  * "Volcano cut off by mansion": mansion site now rejected if its footprint (sampled every 2 cells)
    contains mountain/volcano tiles (_box_hits_mountain).
  * Maps: tools_creature/probe/probe_maps.gd (cache), probe_genmap.gd -- <seed> <size> (fresh),
    probe_montage.gd. 7 seeds sizes 0-4 pass validation at attempt 0.
  * Still possible: mountain terraces meeting the sea with a straight (rock/grass) cliff edge.
  * Beaches below sea cliffs: _add_beaches_below_mountain_cliffs (right after the mountain overlay in
    generate_surface) grows a sand strip (beach2 route, biome beach) 2-7 cells out from every mountain
    tile facing open sea; width from position (sin waves), no RNG. The later ledgify(mountain4 -> sand4)
    pass gives the mountain edge ledges. Islands whose mountain doesn't touch the sea are unchanged.

## Test pass (Dec 1, Claude Code drove the game; saves backed up and restored)
- PASS: 24-min day (1440 s in all 5 scripts), TAB opens menu, no wild Megas (both entry points return),
  no tide / zoom messages, night + fireflies, lava glow (red-orange, no diamonds), canopy while flying
  and at full zoom-out (crowns to the screen edge, flying player above trees), legend event (Ho-Oh +
  rainbow weather + message), ashfall at the volcano, autosave (silent, 5 min), background islands
  (3 generated, 37-45 s each), no script errors in the whole session.
- Weather spawns (probe_weather_spawns.gd, 2000 rolls): rain/storm/snow/sandstorm/ashfall shift types
  as designed. FIXED: daytime fog never produced Ghost/Psychic/Dark - the day/night rule removed
  night-only species first; thick fog now lets them out (Gastly 0% -> 19%).
- Not confirmed: Fire-type glow at night (no Fire type on screen). Minor: volcano battles use the
  grass battle background.

## Gen 9 battle mechanics (Dec 1)
- Moves: tools_creature/gen9_moves.gd (-- C:/pokeapi_csv [--write]) updates the 299 engine moves in
  data/pokemon_db.json to Gen 9 type/pp/power/accuracy/effect chance from the local PokeAPI CSV
  (C:/pokeapi_csv/moves.csv), adds "category"; blank Gen 9 power/accuracy keep the engine value, effect
  codes unchanged. 74 moves changed (e.g. Tackle 40/100, Thunderbolt 90, Leech Life 80, Outrage 120,
  Hi Jump Kick 130, Charm/Sweet Kiss/Moonlight Fairy) incl. data errors (Wood Hammer was Electric,
  Astonish 75 PP, Meteor Mash 100 PP, Air Slash 100 power, Hidden Power 1 power -> 60).
  Physical/special was already per move (source_move_categories.json) and matched Gen 9.
- Engine (battle_engine.gd / source_battle_rules.gd): Gen 5-9 damage formula (no 997 cap), roll
  85-100%, crit x1.5 at 1/24 (high-crit moves 1/8, Focus Energy +2 stages - it did nothing before,
  Super Luck +1, Frost Breath etc. always), crits ignore only own attack drops / target defense boosts,
  burn halves attack and does 1/16 per turn, paralysis halves speed and 25% full para (was 50%),
  sleep 1-3 turns, confusion 1/3 physical typeless, trapping 1/8 per turn, Self-Destruct no longer
  halves defense, no 999 stat cap. Probe: tools_creature/probe/probe_gen9_battle.gd (all match).
- Not done: real Gen 3-9 moves for the new species (they still use the nearest Gen 1-2 move).

## Gen 3-9 moves, stage 1: real moves for the 127 new species (Dec 1-2, Claude Code)
- Tool: project/tools_creature/import_moves.gd (GDScript port; Python is not installed):
  `Godot --headless --path project --script res://tools_creature/import_moves.gd -- --stage 1|2 [--write]`
  (dry run without --write). Reads C:/pokeapi-master/data/v2/csv (moves, move_meta, stat changes, flags,
  effect prose, pokemon_moves). Splices only the "moves" section and the learnset/egg_moves/tmhm arrays.
- Each new move: Gen 9 power/acc/PP/type/category/priority, the closest engine effect code
  (EFFECT_BURN_HIT 10%, EFFECT_SP_DEF_DOWN_2_HIT, EFFECT_MULTI_HIT...) and a "meta" dict for the rest
  (stat changes on self/target with chance, drain %, recoil %, recoil_max_hp, flinch, extra ailments,
  hits, crit stage, never_miss, contact, power_rule, protect_kind...). "anim" = an animated engine move of
  the same type/kind whose animation + sound main.gd reuses (_battle_source_key).
- Stage 1 added the 242 moves the 127 species learn (SV level-up/TM/egg; Type: Null from SwSh) and wrote
  their real learnsets back (126 from Scarlet/Violet). 58 of their moves are skipped (list in stage 2).
- Engine (battle_engine.gd): per-move "priority" (Gen 9: Protect +4, Extreme Speed +2, Fake Out +3,
  Avalanche -4...), generic meta effects, Gen 5+ 2-5 hit odds (35/35/15/15), secondary self boosts now roll
  their chance (Metal Claw raised Attack every time), AncientPower-type raises all five, stages clamp at +-6,
  snow x1.5 Def for Ice / sand x1.5 SpD for Rock, hail damage. New effects: Taunt, Yawn, Wish, Ingrain,
  Aqua Ring, Refresh, Soak/Magic Powder/Reflect Type/Trick-or-Treat/Forest's Curse (battle-only types),
  Topsy-Turvy, stage swaps, Acupressure, Laser Focus, Heal Pulse, Aurora Veil, Hail, Snowscape, Octolock,
  Strength Sap, Defog, Tar Shot, Charge, protect variants (King's Shield, Spiky Shield, Baneful Bunker,
  Obstruct, Silk Trap, Burning Bulwark), charge-turn moves with stat boosts (Meteor Beam, Electro Shot,
  Geomancy, Freeze Shock, Ice Burn), Dive/Bounce/Phantom Force, Endeavor, Final Gambit, Metal Burst,
  Comeuppance, U-turn/Volt Switch/Flip Turn (player switches; main.gd "SWITCH_OUT"), Dragon Tail/Circle
  Throw, Fake Out/First Impression (first turn), Gigaton Hammer/Blood Moon (not twice in a row), power
  rules (Facade, Hex, Venoshock, Brine, Acrobatics, Knock Off, Avalanche, Assurance, Payback, Bolt Beak,
  Stomping Tantrum, Gyro/Electro Ball, Grass Knot, Heavy Slam, Stored Power, Punishment, Trump Card,
  Weather Ball, Rage Fist, Hard Press), Psyshock/Body Press/Foul Play/Shell Side Arm stats, Freeze-Dry,
  Flying Press, Thousand Arrows, Collision Course, Hydro Steam, Fickle Beam, Salt Cure, Syrup Bomb,
  Burn Up/Double Shock, Triple Axel/Triple Kick (growing power, accuracy per hit), Population Bomb.
- Probe: project/tools_creature/probe/probe_moves_battle.gd (300 uses per move; hit rate, damage vs
  formula, effect/flinch/stat chances, stages; targeted checks; learnsets). Stage 1: all 242 match; the only
  flags are moves that fail by design in the generic setup (Aurora Veil without snow, Double Shock without
  Electric type, Fillet Away at half HP, Poltergeist without an item, Flower Trick always crits).

## Gen 3-9 moves, stage 2: every move the engine can run (Dec 2, Claude Code) — tested in game, see below
- import_moves.gd --stage 2 added 185 more moves: 427 new in all, engine 299 -> 726 moves. PokeAPI lists
  919 moves; the other 72 are Z-moves and Max moves (left out on purpose).
- Older species: their database learnsets already had the modern lists; the engine dropped Gen 3+ moves
  it did not know and the built-in Gen 3 pack replaced 472 species' learnsets with PokeWilds' Gen 1-2 lists.
  Now gen3_overhaul.gd strips learnset/egg_moves/tmhm from the pack's species patches (user mods still
  apply theirs), and legacy spellings were renamed to the engine's keys (SOLAR_BEAM -> SOLARBEAM 290x,
  THUNDER_PUNCH -> THUNDERPUNCH 202x, SELF_DESTRUCT, ANCIENT_POWER, HIGH_JUMP_KICK -> HI_JUMP_KICK...).
  Checked headless with the pack applied: Bulbasaur gets Seed Bomb/Worry Seed... Pikachu Nuzzle/Feint/
  Electro Ball, Gengar Hex/Payback/Shadow Punch, Scizor Bullet Punch/X-Scissor.
- Probe (all 726 moves, 300 uses each, + 48 targeted checks that all pass): everything matches Gen 9. The
  27 flags are expected:
  moves that need a condition the generic setup lacks (Belly Drum at half HP, Disable/Encore/Mimic/Sketch/
  Spite without a last move, Refresh/Venom Drench/Nightmare without status, Heal Pulse on full HP,
  Synchronoise/Burn Up/Double Shock without the type, Aurora Veil without snow, Poltergeist without an
  item) and always-crit moves (no non-crit sample). Present 70% = 89.5% x 80% damage branch.
- SKIPPED (121, stay in learnsets but the engine drops them; never added half-working):
  hazards/side effects: Stealth Rock, Stone Axe, Toxic Spikes, Sticky Web, Court Change, Tailwind,
  Trick Room, Gravity, Magic Room, Wonder Room, Wide/Quick Guard, Crafty Shield, Mat Block, Lucky Chant,
  terrains (Electric/Grassy/Misty/Psychic Terrain, Steel Roller); needs the opponent's chosen move or turn
  order: Sucker Punch, Thunderclap, Upper Hand, Focus Punch, Beak Blast, Shell Trap, Me First, After You,
  Quash, Instruct, Copycat, Electrify, Ion Deluge, Plasma Fists, Powder; abilities: Skill Swap, Role Play,
  Entrainment, Simple Beam, Worry Seed, Gastro Acid, Core Enforcer, Doodle; items: Trick, Switcheroo,
  Fling, Natural Gift, Recycle, Bestow, Embargo, Belch, Stuff Cheeks, Teatime, Corrosive Gas; party/ally
  or doubles: Healing Wish, Lunar Dance, Revival Blessing, Last Respects, Retaliate, Assist, Shed Tail,
  Chilly Reception, Helping Hand, Follow Me, Rage Powder, Spotlight, Ally Switch, Aromatic Mist, Coaching,
  Dragon Cheer, Gear Up, Magnetic Flux, Flower Shield, Rototiller; other unique: Stockpile/Spit Up/
  Swallow, Uproar, Torment, Imprison, Heal Block, Psychic Noise, Throat Chop, Grudge, Snatch, Magic Coat,
  Miracle Eye, Magnet Rise, Telekinesis, Sky Drop, Fairy Lock, Mud/Water Sport, Camouflage, Secret
  Power, Nature Power, Power Trick/Split, Guard Split, Speed Swap, Power Shift, Psycho Shift, Purify,
  Spectral Thief, Last Resort, Glaive Rush, Burning Jealousy, Lash Out, Alluring Voice; Starmobile
  torques; Let's Go partner moves (Pika Papow, Veevee Volley, Baddy Bad, Glitzy Glow, Freezy Frost,
  Sappy Seed, Sparkly Swirl, Zippy Zap). Full list: import_moves.gd dry run ("SKIP" lines).
- Simplified on purpose (documented, not silent): Knock Off removes items only from wild/enemy Pokemon;
  U-turn/Volt Switch/Flip Turn/Parting Shot switch only the player's Pokemon (trainer opponents stay in,
  no switching in double battles); Dragon Tail/Circle Throw by the player end a wild battle like Roar;
  Pluck/Bug Bite/Incinerate do not touch berries; Judgment/Techno Blast/Multi-Attack stay Normal, Aura
  Wheel Electric, Ivy Cudgel Grass, Raging Bull Normal, Tera Blast Normal (no plates/forms/Terastal);
  terrain extras (Grassy Glide priority, Rising Voltage, Expanding Force, Psyblade, Misty Explosion,
  Terrain Pulse, Ice Spinner) are off because battle "terrain" here is the biome; Smack Down does not
  ground; Thousand Arrows ignores the Flying immunity but not Levitate; Wish heals the user (not the
  slot); Rage Fist counts hits since switching in; Echoed Voice counts the user's own uses; Mind Blown/
  Steel Beam/Chloroblast cost HP only when they hit; pledges/Fusion moves/Round have no combo bonus;
  Hail still exists next to Snowscape (snow: Ice-types x1.5 Def; hail: 1/16 to non-Ice).
- Gen 2 leftovers fixed on the way: secondary self boosts always applied (now their chance), AncientPower/
  Silver Wind raised one stat (now all five), stages over +6 were refused (now clamp), Gen 2 multi-hit
  odds, recoil could round to 0 (now min 1). Stomp got its 30% flinch. Moves now carry Gen 9 priority and
  contact flags (contact abilities no longer trigger on Earthquake etc.).
- To test in game: wild Gen 9 species use their real moves (e.g. Sprigatito Leafage/Hone Claws/Magical
  Leaf); level-up learn prompts for new moves; U-turn party menu ("went back!"); Fake Out only on turn 1;
  King's Shield/Spiky Shield; Taunt/Yawn messages; Hail/Snowscape (no weather tint for them yet);
  animations borrowed from same-type moves (e.g. X-Scissor uses Leech Life; see "anim"); old saves'
  Pokemon keep their moves; the Gen 3 option no longer changes learnsets. Close battle_engine.gd,
  source_battle_rules.gd, main.gd and gen3_overhaul.gd tabs in the editor before saving there.

## Gen 3-9 moves: in-game test pass (Dec 2, Claude Code)
Played in the editor (Pokewilds DEBUG) with the saves backed up and restored afterwards; Debugger stayed at
the 402 startup warnings, no runtime errors in any battle.
- Works: old save loads with party moves (Machop Low Kick/Leer/Focus Energy); wild Gen 9 species use their
  own moves (Pecharunt Astonish, Arboliva Seed Bomb/Razor Leaf, Lokix Obstruct/Burning Bulwark); move menu
  TYPE/PP right (Raging Bolt Charge 20, Discharge 15...); level-up learn screen (Machoke L60 Cross Chop,
  Fighting/Physical 100/80%/PP 5, forget Moonblast, "1, 2 and... poof"); evolution; U-turn/Volt Switch/Flip
  Turn open "Choose next POKEMON", a KO ends the battle without a switch (foe U-turn not seen in game);
  Fake Out only on turn 1 (both sides); Charge; Taunt ("fell for the taunt"); Yawn (drowsy, asleep next
  turn); Wish; Aqua Ring (heals each turn); Hail (1/16 to non-Ice, Ice-types unhurt); Snowscape replaces
  Hail; Silk Trap (-1 Spe), Baneful Bunker (poison), King's Shield (-1 Atk), Obstruct (-2 Def); borrowed
  animations play (Volt Switch thunder, U-turn/X-Scissor/Flip Turn bubbles, Moonblast psychic waves).
- Fixed:
  - Protect, Endure and every shield ignored the consecutive-use penalty (Kingambit shielded 4 turns in a
    row). battle_engine.gd now gives 1/3, 1/9... in a row; another move, a failure or a turn without a move
    (asleep, flinched) resets it (keyed on active_turns). In game: 2nd King's Shield held, 3rd failed, Spiky
    Shield right after held; foe Obstruct then Burning Bulwark failed. Probe check "Protect chain".
  - Stand-in animations: self moves borrowed foe-targeted ones (Charge used Thunder Wave on the foe;
    Taunt/Yawn/Hail used Swords Dance on the user, now Whirlwind on the foe). import_moves.gd now penalises
    a self/foe target mismatch; Fairy moves borrow Psychic (no Fairy anims in Gen 2): Moonblast/Play Rough
    -> PSYCHIC, Spirit Break -> PSYBEAM, Fairy Wind/Disarming Voice -> CONFUSION. 80 "anim" fields changed.
  - Two-word species showed "RAGING_BOLT"; display names now use spaces (pokemon_state/pokemon_data).
- Test tools (F1 panel, creature_debug.gd): Gen 9 battle (random dex 906+ at L30), Foe: <scripted foe>
  start + ">" cycle (Fake Out Meowscarada, Protects Kingambit, Taunt/Yawn Sylveon, Snow Cetitan, U-turn
  Lokix), Lead test moves (cycles 4 sets of new moves), Lead: next lv learns, Add Gen 9 mon L40, Lead +10 lv.
- Not fixed (cosmetic, noted): move names lose punctuation ("U TURN", "KINGS SHIELD"); in the Gen 3 HUD
  skin names of 7+ letters touch the "Lv" glyph and PSN/SLP overlaps the name; a fainted foe's sprite is
  shown again during the "fainted!"/EXP text (not touched by the move work, likely older); no weather tint
  for Hail/Snowscape (expected).

## Battle screen: whole foe, HUD bars and names (Dec 2, Claude Code)
- Tall foes (Lokix, Arboliva, Cetitan, Wailord...) lost their heads: the single-battle foe rests at y -26
  (96x96 Gen 5 fronts). main.gd _fit_enemy_front() redraws such a frame so the whole Pokemon shows: moved down
  up to 8px while its feet stay above the player's HUD box (y 60), else shrunk about its feet (nearest).
  Small Pokemon are untouched; cached per frame; doubles keep their own layout.
- Gen 4 style HUD panels: the bars are drawn behind the panel art and were off their windows, so the player's
  HP bar and EXP bar were hidden (3px low) and the enemy HP fill 1px high. EXP now fills left to right inside
  the 48px window (was 66px from a fixed right edge, the GSC way). HP figures moved up off the EXP bar.
- Names stop before "Lv" (squeezed if long: RAGING BOLT, IRON TREADS); a status (PSN/SLP...) replaces "Lv"
  and the level, Gen 3/4 style, instead of overlapping the name and HP bar. Enemy Lv row 1px lower.
- tools_creature/probe/preview_battle_screen.gd renders the battle screen to PNGs without loading a world
  (needs a window, not --headless): `--script res://tools_creature/probe/preview_battle_screen.gd -- OUT_DIR`.

## Phone test fixes (Dec 2, afternoon)

From the first phone test (S24 Ultra):
- Frame rate / heat: the exported game generated neighbour islands on a
  thread inside the game process all the time; now only within 72 cells of
  that edge (creature_archipelago.gd THREAD_EDGE_CELLS). Tree canopy keeps
  its trees instead of rescanning the screen each step; puddles and water
  stars cache their spots; rain is one draw_multiline; cloud shadows two
  rings; idle Flash/co-op lights disabled; at most 32 lava and 12 Fire-type
  glows. Probes: tools_creature/probe/probe_perf*.gd (desktop timings swing
  a lot; zoom must be enabled in GameOptions for zoom tests).
- Pokemon/eggs over tree crowns: actors use a depth relative to the player
  row, the canopy had one fixed depth (106). Each crown row is now its own
  canvas item at that row's depth (tree_canopy_overlay.gd).
- Black typing text: dark_mode.gd restored the old near-black tint on each
  redraw. Dark mode font keeps a dark shadow; HUD and command buttons keep
  their look.
- Hidden GHOST / Mew intro frames now go through _fit_enemy_front.
- Babies never breed (PokemonEcology.BABY_SPECIES). Mega Gengar only on ~1
  island in 25 (SourceForestBoss.ISLAND_ODDS). Final starters keep their
  final stage 1 time in 8 at generation (new islands only; cached islands
  keep theirs).
- Battle ball: Gen 4/5 style art drawn by tools_creature/art/make_gen4_ball.gd
  (assets/creature_battle/ball_gen4*.png), recoloured per ball as before.

## Phone test fixes (Dec 2, evening)

- Superseded above: the exported game no longer generates neighbour islands
  during play at all; the sea crossing generates them (creature_archipelago).
- Wild rarity at every spawn (PokemonEcology.rare_wild_species, applied in
  world_base _add_wild_pokemon and to saved wild records): final starters
  1 in 8, Eeveelutions/Annihilape 1 in 32 (else earlier stage), Rotom 1 in
  32, Glaceon only SNOW/MOUNTAIN, Leafeon only forests; Dondozo/Wailmer/
  Wailord only OCEAN/BEACH (moved to beach2_water in source_route_data).
- Regi cave exterior was upside down (Java Y-up rows): mirrored on load in
  SourceExactWorldAdapter._normalize_regi_exterior_for_godot (cached islands
  too). New islands keep it 64+ cells from the mansion
  (_add_required_regi_after_source_world, REGI_MANSION_GAP).
- Lava / Fire-type glows: one additive canvas item (glow_canvas) instead of a
  PointLight2D each; no cap, no popping. Lava cells rescanned only on a new
  player cell.
- Arrival: far tile cells wait for arrival_finishing, then build in smaller
  slices on mobile and a fifth of the slice after a long frame; Pokemon
  spawning during play does the same (_play_slice).
- Test tools: hold the touch CONTROLS button; Reveal whole map; FPS counter
  shows script/physics ms, worst frame, draw calls and objects.
- Zoomed-out flying on PC: ~2.6 ms/frame, no system dominates; the phone
  numbers from the FPS counter are needed (CPU vs GPU).

## Future: several islands in one area

Requested: L/XL worlds can sometimes be an archipelago in one loaded area:
several smaller islands, some joined by sand spits, others separated by
ocean (reached by Surf or Fly). Not every world; one large landmass stays
possible. Needs the generator to place several blotch origins with their own
mountains/biomes, keep required landmarks (mansion, Regi, ruins) reachable,
and the validator to accept water-separated land.

## Future: world generation rewrite (requested Dec 2)

Today: one generator recipe for every island. 13 land biomes (FOREST,
DEEP_FOREST, SAVANNA, DESERT, OASIS, MOUNTAIN, SNOW, BEACH, WOODED_LAKE,
RIVER, GRAVEYARD, VOLCANO, RUINS) plus OCEAN, and every island gets the
mansion (Mewtwo), a Regi cave, a volcano, a desert... Legend sites
(creature_legends.gd) already pick terrain spots with a small chance each.

Wanted:
- Island archetypes picked per island from the seed, never the same one
  twice in a row: one large landmass, archipelago (several islands, some
  joined by sand spits, others by sea only), atoll/lagoon, volcanic island,
  frozen island, jungle island, desert island, mixed "classic" island.
- A biome budget per archetype (2-5 biomes), not every biome every time.
- Landmarks optional, from a weighted pool (mansion, Regi caves, ruins,
  graveyard...), with a rotation so each still turns up within a few islands.
- Small feature islets around the main land: a lone small volcano, a rock
  spire/mountain, a sandbar beach, an iceberg, or scaled combos of these.
  Each with exclusive wild Pokemon (e.g. icebergs: Spheal line, Bergmite,
  Cetoddle, Snom; volcanic islet: Larvesta, Turtonator, Salandit; sandbar:
  Crabrawler, Sandygast, Wiglett).
- New biomes: swamp/marsh, jungle, taiga/tundra, flower field, badlands/
  canyon, mushroom grove, crystal cave, coral reef shallows, bamboo grove,
  hot springs, iceberg sea.
- Legendary/mythical places built like the mansion and Regi cave (a real
  structure or islet with its own encounter), e.g. Faraway-Island-style
  jungle islet for Mew, a sky pillar for Rayquaza, a sea cavern for Kyogre,
  a magma cave for Groudon, an ice cave for Articuno, a power plant for
  Zapdos, a volcano summit for Moltres, a bell tower for Ho-Oh, a whirl
  islet for Lugia, a triangle islet for Deoxys, moon islets for Cresselia/
  Darkrai. Rare (a few percent per island), hinted by NPC rumours or a found
  map item, some tied to weather/time (existing legend events).

Recommendations:
- Generate from noise layers (height, moisture, temperature) and a biome
  table instead of the Java blotch loops. Blotches are most of the 22 s
  island build on PC (2+ minutes on phones); noise is far cheaper, makes
  multi-island areas natural (an ocean threshold over several island
  masks), and lets each archetype be a set of parameters.
- Keep old saved islands on the old generator (version tag in the cache).
- Build a generator test probe that renders the overview map for many seeds
  so variety and reachability can be checked quickly.
- Do it in stages: 1) archetypes + biome budget + optional landmarks on the
  current generator, 2) feature islets and icebergs, 3) new biomes with
  their Pokemon tables, 4) legendary places, 5) noise generator.

## Phone test fixes (Dec 2, night)

- Void while flying right after a crossing: the far tile cells were built in
  a fixed order around the arrival point (and waited for the arrival to
  finish). Now SourceResidentTileLayer._build_rest picks, every frame, the
  unbuilt block nearest the camera; blocks on screen (plus one block margin)
  are built at once, off-screen blocks fill in only in short frames once the
  arrival is done. PC: frame during the far build 17 ms -> 6 ms
  (probe_cross6); flying at full zoom-out shows unbuilt cells only for a few
  frames after a long hitch (probe_void).
- Pokemon drawn over savanna tree crowns: tree_canopy_overlay skipped
  savanna trees; it now lifts their crowns too (probe_savanna_shot).

## World generation rewrite, stages 1-4 (Dec 2)

Done on the current (Java-faithful) generator; the noise generator (stage 5)
is still to do. Islands already in the world cache keep their layout (they
have no recipe and load as "classic"); only new islands use these.

- scripts/island_recipe.gd: each seed picks an island type (classic 20,
  volcanic 12, frozen 12, desert 10, jungle 12, lakeland 10, archipelago 16
  weights) from its own random stream. The type sets desert/volcano on or
  off and their size, snow cap (cap / wide / none / ash), lake chance,
  channels, islets, climate (frozen = always winter art, tropical = always
  summer), and rolls the mansion, Regi cave, desert ruins and oasis per type.
  Also rolls a swamp region and a haunted-forest region. The recipe is saved
  in the island cache; the validator only expects what the recipe asks for.
  The game says "This is a VOLCANIC ISLAND." etc. on arrival.
- scripts/island_features.gd:
  - archipelago: 2-4 wobbly sea channels cut the land (never through
    mountains); half get a sand spit across.
  - islets offshore: sandbar (sandbar1), rock (islet_peak1), small volcano
    (islet_volcano1), iceberg (iceberg1), each with its own Pokemon.
  - legend islets (rare per island): faraway (Mew), spear pillars (Dialga by
    day, Palkia by night), distortion (Giratina), origin shrine (Arceus).
    rare_biome_legendaries._legend_islet_step spawns them near the player.
  - swamp (route swamp1) and haunted forest (route graveyard_haunted1)
    regions painted over part of the forest at the end of generation, with
    the unused swamp/ and spooky/ art (aliases swamp_*, haunted_* in
    source_world_data.gd). Tile biomes stay wooded_lake / deep_forest so
    biome rules and the validator are unchanged.
- Test tools: debug menu "New islands: <type>" forces the type of new
  islands; probe_genmap.gd SEED SIZE OUT TYPE [regions] [islet,islet...];
  probe_region_shot.gd screenshots both regions.

## World generation, Dec 2 (later)

- 11 more legend islets (Rayquaza, Kyogre, Groudon, birds, Ho-Oh, Lugia,
  Cresselia, Darkrai, Deoxys); about one island in five has any.
- Regions: fairy forest, flower meadow, ruined city, dunes (desert islands).
- Landmark rotation per 2x2 block of grid islands (creature_archipelago
  landmark_rotation -> island_recipe landmark_hints; the job process gets
  them as a third argument).
- Speed: SourceTile caches its flags per name combination and the
  generator's thread does not record tile changes. Island build on PC
  27 s -> 20 s, output identical (probe_tilebench, probe_genmap md5).
  Profile: mountain skeleton ~4.3 s, endpoint forest/desert blotches ~9 s
  (forest painter 2.5 s, beach 1.35 s), ocean fill 2 s, shores 1.3 s.
- Noise generator (stage 5): not started. Would change how every new island
  looks and needs new placement for all landmarks; decide before doing it.

## World generation, Dec 2 (art + optional mountains)

- Swamp, haunted forest and ruined city tiles restyled from the Gen 3 pack
  (tools_creature/art/make_biome_tiles.gd gradient-maps pack tiles into
  assets/source_0_8_11/tiles/creature/). Still original art: giant mushroom
  (tree_fairy2), city boxes/trash cans, bones, savanna.
- Mountains are optional per recipe (classic 65%, desert 60%, lakeland 60%,
  archipelago 55%, jungle 50%; volcanic/frozen always). Without a mountain
  the generator fills the centre with a forest blotch and drops volcano and
  snow. Snow cap: classic 50%, archipelago 35%, lakeland 30% of mountains.
  Roughly 69% of islands have mountains, about 24% snow.

## Experimental: noise-shaped islands (Dec 2, branch claude/noise-worldgen-e48bff, NOT on master)

New file `project/scripts/island_noise_generator.gd` (extends the blotch
generator and replaces only `generate_surface`). Instead of the mountain
skeleton + recursive blotches, the layout comes from FastNoiseLite seeded by
the island's random stream:
- **Coastline**: a domain-warped fractal heightmap minus a radial falloff.
  Only the main landmass is kept (the archipelago also keeps side islands of
  900+ cells, and its sea channels/islets still come from island_features.gd).
- **Mountain** (when the recipe has one): the highest inland ground (top
  8-17% of land by type), opened to remove thin strands. Terrace levels come
  from the height, capped by the distance to the mountain's edge, then run
  through the original level smoothing and ledge code. The summit gets the
  volcano (recipe volcano) or snow/ash/green per recipe `snow`.
- **Biomes**: moisture and temperature noise (plus a dry side and a warm side
  per island). Desert is the driest share of the lowland, then wooded lake
  (wettest), savanna (dry), tundra (frozen islands: the coldest 45%), forest
  and deep forest (deep inland and moist). There are shore sand bands and
  stretches of rocky tidal beach. Every tile is still made by the original
  tile makers, so decorations, routes, spawns and the forest maze are
  unchanged.
- **Rivers**: the zero lines of a smooth noise, kept a fixed width (distance
  estimate |n|/|grad n|). In the desert they are dry sand beds.
- **Landmarks**: ruins at the deepest desert spot, oasis/fossil lab deep in
  the desert clear of the ruins, mansion at the deepest deep-forest spot with
  a dry, mountain-free footprint, Regi cave deep in the deep forest as far
  from the mansion as fits. The old fallbacks still apply.
- Regions, islets, graveyards, shores, spawns and the validator are unchanged.

**Switching**: recipe key `shape` (`"noise"` or `"blotch"`). New islands take
`IslandRecipe.DEFAULT_SHAPE` (`"noise"` on this branch). The environment
variable `POKEWILDS_ISLAND_SHAPE=blotch|noise` or `IslandRecipe.force_shape`
override it. `source_world_generator.gd` picks the generator from the recipe.
Cached islands are never regenerated, so old islands load as they were. To
go back to the old generator for good, set DEFAULT_SHAPE to `"blotch"` (or
leave this branch unmerged).

Results (headless, PC): all 7 types validate on attempt 0, also with every
landmark forced on and with all regions + legendary islets forced. Build time
for a size-1 island is 10-14 s (the blotch generator takes ~17.5 s). Size 0
takes ~7 s and size 4 ~22 s. Not yet looked at in game or on the phone.

### Island chains and bigger islets (Dec 2, same branch)

- New island type **"isles"** (label ISLAND CHAIN, noise generator only):
  2-7 separate landmasses of varying size on one map: one large island
  (two from five landmasses up), the rest medium and small. They are placed
  biggest first, each at the free spot nearest the centre, with 28-42 cells
  of open ocean guaranteed between them (no land is allowed in the band halfway between two landmasses). Every
  landmass gets its own biomes from the same moisture/temperature fields;
  mountain, volcano and snow follow the recipe. Landmarks spread out by
  themselves: the mansion takes the deepest deep forest, the Regi cave the
  deepest spot far from it (usually another landmass), and the ruins/oasis
  the deepest desert. The ocean is one connected sea, so Surf reaches every
  landmass.
- Chosen by its own roll: 10% of noise islands (`IslandRecipe.ISLES_PERCENT`),
  so every other type keeps the recipe it had for its seed, and blotch islands
  never get it. The recipe key `landmasses` (default 1) holds the count; the
  test tools can force it with type `isles`.
- **Bigger islets** (island_features.gd): sandbar, rock, volcano and iceberg
  islets have a 35% chance (`BIG_ISLET_PERCENT`) to be 1.8-2.8x their normal
  radius (falling back to normal size if there is no room). The roll uses its
  own random stream, so islands where no islet rolls big are unchanged.
  Legend islets keep their size.
- Results: island chains validate on attempt 0 for every count 2-7 (with
  every landmark forced on) and on 4 random seeds; 13-16.5 s for a size-1
  chain (after the speed-up: one forest maze per landmass instead of one
  over the whole map, and the map-wide ledge passes only visit the tiles
  they can change). Test tools can force the count with
  `IslandRecipe.force_landmasses`. The maps are larger: 310k-530k tiles against about 220k-290k for a single island
  (memory/speed on the phone still to be checked).

### Walkability check (Dec 2, same branch)

`project/tools_creature/probe/probe_walk.gd SEED SIZE TYPE [shape] [landmasses]`
generates an island (all landmarks forced on) and floods it on foot and with
CUT + RIDE (no Surf), reporting the share of land in the biggest area, how
many separate areas of 200+ cells there are, whether each landmark entrance
and the mountain top can be reached, and what walls in anything unreachable.
- Mountains are climbed with RIDE (it hops terrace edges both ways), and the
  deep forest is opened with CUT, as with the blotch generator.
- With CUT + RIDE, 14 islands of all 7 types reach every landmark and the
  summit; 96-100% of the land is one area. The few areas left over are the
  offshore islets (Surf) and the archipelago's channel islands (by design).
  On foot alone, noise islands are more connected than blotch ones (classic
  seed 101: 91% vs 42% of the land in one area).
- Rivers no longer cut land off: after the rivers, the noise generator lays a
  bridge (`bridge1`) on the shortest river crossing to any area of 40+ cells
  that CUT + RIDE cannot otherwise reach (usually under 40 cells per island).
  `POKEWILDS_QA_NO_BRIDGES=1` skips it.
- Island chains: each landmass is one area of its own (reached by sea).

## World generation plan (Dec 3, chosen by the user)

The noise generator (scripts/island_noise_generator.gd) is the main generator
since test-dec3. These are the user's picks, in build order. Each phase ships
on its own, validated with probe_walk.gd / all-landmarks-forced runs on every
island type before a build. Islands already cached keep their look.
Scrapped for now: places to find (ruins etc.), field-move gates, distance
difficulty, island themes, frozen lakes / autumn leaves, online play.

### Phase 1: rain shadow (no new art) - DONE Dec 3
- Built in island_noise_generator.gd `_apply_rain_shadow` (after the mountain mask, before the
  lowland biomes). Wind comes from the island's wet side (`_wet_dir`, the existing moisture
  gradient, so no new random calls and every seed keeps its shape), rounded to 8 directions.
  Two sweeps: mountain upwind of a cell (fades 0.965/cell) dries it by up to 0.45; mountain just
  downwind (0.92/cell) wets it by up to 0.20; both blurred (5 / 3 cells) against stripes.
  Constants SHADOW_* / WINDWARD_*. Islands without mountains are unchanged.
- Biome amounts stay the same (shares are by rank): seed 303 desert 11360 -> 11358 tiles,
  lakes 3774 -> 3712; only where they are changes. All 7 types + a 5-island chain validate
  on attempt 0; probe_walk CUT+RIDE main area 92-100%, every landmark reachable.
- Each island (later: each region) gets a prevailing wind direction from its seed.
- Moisture is lowered downwind of high ground: march from each cell upwind and
  subtract by how much mountain/terrace height was crossed. Upwind slopes get
  wetter.
- Biomes then follow the land: wet side forest/deep forest/swamp, dry side
  savanna/desert. Check that the biome shares per island type stay close to
  today's (SHAPES table) so islands don't all turn half desert.

### Phase 2: land shapes
- Lakes and ponds with islands in them; river deltas with marsh at the mouth.
- Volcanic calderas: crater lake inside a ring of mountain; hot springs nearby
  when the island has snow.
- Coast types per stretch of coast: atolls, sandbars, tide pools, rocky sea
  stacks, fjords on frozen islands, coral shallows (walkable shallow water).
- Plateaus at several heights: cliff steps joined by ledges and stairs
  (extends the mountain terrace levels to lowland).
- Waterfalls where rivers drop off a cliff step.
- Canyons and mesas on desert/savanna islands.
- Everything must keep the island walkable (probe_walk: CUT + RIDE, bridges).

Progress (Dec 3), all in island_noise_generator.gd, all 8 types validating on
attempt 0 with walkability unchanged:
- DONE mesas: one- and two-level buttes on desert (ledges3red) and savanna
  (ledges3olive) (_build_mesas).
- DONE sea stacks (sea_rock1, solid while surfing) and coral / seaweed reefs
  near the coast (_build_sea_features).
- DONE lakes with islands in the wooded-lake country (and ordinary forest),
  river deltas fanning out to 4x width (_build_lakes, _carve_rivers). No
  sandbars or marsh yet: the shore pass rings any land in water with sand,
  which filled the channels.
- DONE waterfalls: rivers that meet a mountain head on climb its terraces
  as streams, falling over straight ledges (_build_mountain_streams).
- DONE hot springs: hot_spring1 (5x4, steam animation) on the highest flat
  terraces, beside snow / volcanic rock first; two on volcanic and frozen
  islands (_build_hot_springs).
- DONE (Dec 4) sandbars and atolls (see "Next session" below).
- DONE (Dec 4) tide pools.
- DONE (Dec 4) canyons, fjords, low plateaus.
- TODO calderas (needs crater-rim art).
- Tools: tools_creature/probe/probe_feature_shot.gd (in-game screenshot of
  any tile name, own world cache). Needles: a tile name, "route:NAME", or
  "narrow:NAME" (a channel of that route away from the sea, e.g.
  narrow:wooded_lake_water1 for an inland river), or "cell:X,Y". Takes 3 more
  shots 14 frames apart (NAME_1..3.png) to check animation. It sometimes captures the
  title screen (seed 303 classic always does); rerun or use another seed.
- DONE (Dec 3, after phone/PC test): tide pools drawn as smooth, 50%
  see-through water with rounded edges and a light rim (source_resident_tile_layer
  _tide_spec / _make_tide, TIDE_ALPHA, TIDE_RIM); the square foam quads are gone.
  Rivers widened: half-width = type value * 1.4 + 1 (RIVER_WIDTH_SCALE/ADD,
  wobble 0.3), delta fan 1.5x; they were a sand bed with a broken 1-tile
  channel because the shore pass sands one cell each side. Only new worlds.
- DONE: coral1/2 and seaweed1/2 sway on the flower clock (4-frame 64x16
  strips made by import_world_tiles.gd _sway; source_world_data animate_flower,
  source_chunk_tile_layer animated identities, AND the list in
  source_resident_tile_layer _redraw_cells, which is what the game draws with).

#### Next session: start here
The user's last words: phase 2 is mostly done. Pick up in this order unless
the user says otherwise (ask which first):
1. Let the user test the tide pools / wide rivers / swaying reef on the
   phone (S24 Ultra) and PC in a NEW world; fix what they report.
2. Remaining phase 2, no new art needed:
   - DONE (Dec 4) sandbars: strips 6-7 tiles off the coast where a slow noise
     is high, pieces under 20 tiles dropped (_build_sandbars); not on volcanic
     or frozen. Atolls: sand rings (radius 7-9, palms tree6, one gap) around a
     coral lagoon, 20+ tiles out at sea: archipelago 3, isles 2, classic and
     lakeland 1 (_build_atolls). The generator prints "Creature: atoll at
     cell" / "sandbar of N tiles at cell" for probe_feature_shot cell:X,Y.
   - DONE (Dec 4) tide pools: walkable puddle-tile pools (5-17 tiles) inside
     beach sand 2-10 tiles from the sea, 70%+ of an ellipse must fit, brown
     rocks (rock1_color) on part of the rim, coral / seaweed in some
     (_build_tide_pools; puddles are land, so the shore pass leaves them).
     2-8 per island on the 8 test seeds (narrow beaches limit them); walk
     results unchanged. Logged as
     "Creature: tide pool of N tiles at cell".
   - DONE (Dec 4) canyons (desert/savanna): _carve_canyons inside _build_mesas
     sets a winding 3-wide floor to level 0 (pale sand1 wash, odd rock1_color)
     and rims 6 wide on both sides to level 1, so the mesa ledge pass draws
     red/olive cliffs facing in. Rims stop 4 cells short of each end, so the
     floor is open at both mouths (walk in and out on foot). Paths meander
     within ~70 degrees of a heading, stop at non-plain ground or mesas,
     30-90 cells; 1 per island, 2 with lots of clear ground. No bridges or
     water yet. Logged as "Creature: canyon of N cells at cell".
   - DONE (Dec 4) fjords (frozen only): _build_fjords, after the ocean fill.
     Up to 3 sea inlets (water half-width 3.3, so ~4-5 tiles of water stay
     after the shore pass sands each side), 25-60 cells long, 30+ apart,
     from the coast inland (mouth may cross 10 cells of beach, then plain
     tundra: snow / ice2, bare or tree4 / rock_ice2). Snow-cliff rims 5 wide
     (mesa levels + ledges3snow, base snow2) along both sides, stopping 4
     short of the head. Tried an ice shelf instead of the sand strip: hard
     square water edges, dropped. Logged as "Creature: fjord".
   - DONE (Dec 4) low plateaus: the mesa pass (_build_mesas) also raises
     plain green wooded-lake country (green1 / grass4, bare or tree2;
     _is_plain_green_ground) on its own noise (seed 17, PLATEAU_LOW 0.05 /
     HIGH 0.40), with a 3x3 clear margin (lakes break that country up), grey
     rock ledges, trees cleared just below the cliffs. ~300-760 raised cells
     per island. Climbed with RIDE like mesas; there are no stair tiles for
     rock cliffs (would need art).
3. DONE (Dec 4) calderas, with no new art: the mesa cliffs make the rim.
   island_noise_generator._build_calderas runs after _build_mesas. There
   is 1 per island on volcanic, classic, lakeland, jungle and desert
   islands. It needs plain open ground (forest, savanna, desert or
   wooded-lake; no water, river, mountain, ledge or item) for the whole
   disc.
   - A crater lake (radius 4.5-6, water2, route mountain1_water1) sits
     inside a ring 4 cells wide, raised one terrace level. Its cliffs come
     from _assign_mountain_ledges: red rock (ledges3red) on desert and
     volcanic islands, grey elsewhere. The ring top is cleared of trees, as
     are trees within 2 cells outside it. The shore pass gives the lake a
     sand rim. Climbed with RIDE.
   - Landmarks are placed after the terrain, so each caldera records its box
     in caldera_boxes. _box_on_land, _box_hits_mountain and
     _rect_contains_mountain treat those boxes like mountains (the desert
     ruins had been stamped over one).
   - Logged as "Creature: caldera at cell (x, y) (n lake cells, m ring
     cells)". Walk results unchanged.
4. DONE (Dec 4) phase 3 (rivers rise in spring); phase 4 meadows + orchards
   done, see below; bamboo / mushroom pockets and phase 5 land caves done.
Every step: probe_walk on the 8 types ("303 1 classic", "777 1 volcanic",
"5151 1 frozen", "4242 1 desert", "9191 1 jungle", "6262 1 lakeland",
"8383 1 archipelago", "5005 1 isles noise 5"); baseline cut+ride main
97 99 98 99 99 96 90 36 (Dec 4, after sandbars/atolls), all validation
attempt 0.

### Phase 3: rivers rise in spring
- Rivers get a flood band along their banks: bank tiles that become water
  (and block walking) in spring, back to ground in other seasons.
- Uses the seasonal tile swap the seasons system already does for art; the
  new part is collision changing with the season. Bridges must span the
  flooded width, and the walkability check runs on the spring layout.
- DONE (Dec 4) scripts/creature_floods.gd picks the cells, and
  creature_seasons.gd (_check_flood) floods them when the season becomes
  spring and drains them when it ends:
  - Banks are the sand3 cells around river water (route wooded_lake_water1).
    A bank floods (becomes water2 with the river's route) only where every
    land cell around it is open ground. Along bushes, trees, cliffs and
    ledges the bank is the only footpath, so it stays.
  - Bare green grass behind a flooded bank becomes sand3, the new bank.
  - The flood is not saved. A game loaded in spring floods again from the
    generated tiles.
  - Cells are left alone if they are built on, have a saved edit or plant
    farm, are within 2 cells of the player, or have a Pokemon or egg on them.
    The last two retry every second.
  - The game works in 3 ms slices, 160 cells per batch, then refreshes the
    shores and streams.
  - Message: "The spring melt has the rivers rising!" (only on a season
    change, not when loading).
  - Frozen (always winter) and jungle (always summer) never flood.
- Bridges already stand on a sand causeway (the shore pass sands the river
  beside them), so the flood leaves them reaching dry land. The planner
  also carries a bridge on over any flooded bank at its end.
- Walk check on the spring layout: `POKEWILDS_PROBE_SPRING=1` for
  probe_walk. Cut+ride is unchanged on every calendar island. Foot is
  within 2% (classic 84, volcanic 83, desert 96, lakeland 84,
  archipelago 75, isles 32). The first version flooded every bank and cut
  foot to 18-64%.
- probe_feature_shot takes `season:N` (forces spring=0..winter=3 and waits
  600 frames). Example: `season:0 cell:62,-120` on 6262 lakeland.
- Possible later: wider floods (a second ring) and flooded-bank art.

### Phase 4: biome pockets
- Small patches inside a biome with their own spawn list: flower meadows
  (a "flower meadow" region already exists), bamboo groves, mushroom
  forests, berry orchards.
- Placed by a low-frequency pocket noise inside the right biome, a few per
  island, so each is something to find.
- DONE (Dec 4) flower meadows and berry orchards. island_features.gd
  apply_pockets runs after apply_regions in generate_complete:
  - Up to 3 meadows and 2 orchards per island, 40+ cells apart, each a
    wobbly blob of radius 5.5-7.5.
  - They only go on open country: forest1 / savanna2 / wooded_lake1 routes,
    or plain forest ground with no route. Ground means green, flower or tall
    grass, bare or with bushes or small trees, and it must reach 8 cells
    each way.
  - Meadows: green ground only (flower tiles look like squares on yellow
    savanna). Flowers thin out toward the edge. Route meadow1 (the meadow
    region's spawn list).
  - Orchards: a berry tree every 3rd row and column, with mixed berries
    (persim, cheri, pecha, chesto, rawst, aspear, lum). Trees keep their own
    ground. Bushes and small trees between the rows are cleared; tall grass
    stays.
  - New route orchard1 (source_route_data.gd): combee, cherubi, bounsweet,
    aipom, pikipek, applin, teddiursa, heracross, pinsir, munchlax, spinda,
    seedot, tropius.
  - Wild Pokemon standing in a pocket are swapped for the pocket's own.
  - None on frozen islands, and none on the desert test seed (its savanna
    turns to dunes).
  - Logged as "Creature: meadow|orchard pocket of N cells at cell (x, y)".
  - Walk results unchanged (cut+ride 97 99 98 99 99 96 90 36).
- DONE (Dec 4) bamboo groves and mushroom forests, with our own art:
  - tools_creature/art/make_bamboo.gd draws bamboo1, a 16x32 three-stalk
    clump like tree2. It is solid, cuttable (gives a LOG) and stays
    green all year.
  - tools_creature/art/make_mushrooms.gd makes cut-out copies of the
    fairy giant mushroom (mushroom_giant1, a 32x32 upper on a 2x2
    footprint whose hidden cells are mushroom_giant1_noSprite =
    clear1.png) and the mushroom patch (grass_mushroom1, a walkable,
    cuttable upper). The originals' teal ground showed as squares on
    grass.
  - All registered in source_world_data.gd (ASSET_ALIASES,
    FULL_SOURCE_TEXTURES, the rooted-tree offset list, the cuttable list).
  - Bamboo grove: 80% bamboo inside, 40% at the edge, with a 2-3 wide
    trail across. Green non-deep ground. Route bamboo_grove1 (pancham x3,
    bellsprout, scyther, treecko, nincada, tropius, ...).
  - Mushroom forest: a giant mushroom on every 3rd cell each way (90%),
    patches on 45% of the rest (tall grass too), and a trail. Allowed in
    deep forest. Route mushroom_forest1 (shroomish, paras, foongus,
    morelull, toedscool, breloom, phantump, grubbin).
  - Counts: meadow 3, mushroom 2, bamboo 2, orchard 2. Jungle has
    bamboo 3 and mushroom 3; lakeland has mushroom 3.
  - The kinds take turns, 30+ cells apart. Most islands end up with 1-2
    of each.
  - Walk results unchanged and every island validates on attempt 0.
- DONE (Dec 4) five more biomes from the candidate list. The art is
  recoloured pack tiles from make_biome_tiles.gd, which can now recolour
  only the green pixels or only the rest, and cut a flower's green ground
  away. Custom tiles don't follow the seasons: the seasons swap a fixed list
  of names. So ash, alpine ground and blossom trees look the same all year,
  and petals are an overlay on normal seasonal ground. island_biomes.gd
  runs last in generate_complete:
  - Ash fields: land within 12 steps of volcano/lava. Green ground becomes
    ash_ground1/2, tall grass becomes soot1, trees become ash_tree1 and
    bushes ash_rock1; ledges keep their upper. Route ash_field1 (numel,
    slugma, torkoal, trubbish, larvesta, salandit, sizzlipede, rolycoly,
    charcadet...), which counts as a volcano route type. About 850-1750
    cells on islands with a volcano.
  - Alpine meadows: mountain1 slopes within 9 steps of snow (snow1 route
    or ice/snow on the mountain); not on frozen islands. alpine_green1
    ground with 17% blue/white flowers, alpine_grass1 tall grass. Route
    alpine1 (swablu, skiddo, mareep, flabebe_red, snover, stantler,
    bergmite, cubchoo...).
  - Salt flats: up to 2 pans (radius 9-13, 40+ apart) in open desert. 30%
    of the ground is cracked; cacti and 1.5% of cells become salt_rock1.
    Route salt_flat1 (nacli x3, sandile, trapinch, helioptile, wattrel,
    hippopotas, baltoy, silicobra...), a desert route type.
  - Mangroves: up to 3 stretches (radius 11, 45+ apart) on wooded coasts of
    jungle, lakeland, archipelago, classic and isles islands.
    mangrove_tree1 stands in the sea, on 55% of cells next to the beach and
    20% of those two out, so nothing on land is blocked. The beach behind
    turns to swamp_mud1. Beach rocks become mangroves, because the rock
    sprite has sand baked in. Route mangrove1 (wingull, crabrawler,
    wooper, lotad, surskit, shellos, croagunk, mareanie, dewpider,
    chewtle, wiglett).
  - Cherry blossom groves: a new pocket kind (2 per island, green non-deep
    ground). Existing trees become blossom_tree1, and new ones go on a
    3-cell lattice (80%, off the trail). Half the open cells get the
    petals_flower1 overlay. Route blossom1 (cherubi, combee, flabebe_red,
    cottonee, petilil, spritzee, swirlix, skitty, togepi, comfey...).
  - Not done from the candidate list: badlands, glaciers, deep ocean
    trenches.

### Phase 5: caves
- Cave entrances in mountain and cliff faces (sea caves in coastal cliffs).
- Cave maps generated as interior layers, like the ruins and mansion
  (source_island_generator.gd _merge_interior_layer, world_base
  _build_generated_source_interiors): cellular-automaton chambers joined by
  tunnels, ladders between floors, deeper floors can be crystal caverns.
- Own spawn lists (cave, deep cave, sea cave). Legend sites may move inside.
- DONE (Dec 4) land caves. scripts/island_caves.gd runs after apply_pockets
  in generate_complete:
  - Up to 3 caves per island, 70+ cells apart. Cave k uses interior layers
    81+2k (first floor) and 80+2k (deep floor), so 80-85 are taken.
  - The mouth is a plain open cell on mountain, desert, sand or snow ground,
    just below a cliff rim (the three cells above it are ledges3 rim), with
    open ground below it. The cell gets the upper "cave_door1": our own
    16x32 boulder heap with a dark arch (tools_creature/art/make_cave_mouth.gd).
    It is not solid; stepping on it goes inside, and the exit puts you
    back on it.
  - Each floor is a 40x30 cellular-automaton cave (56% fill, 5 passes,
    thin walls opened, only the part reachable from the entrance kept,
    260+ floor cells). Walls use the cave1 edge pieces.
  - The ladder down (stairs_down_cave1 / stairs_up_cave1) is at the floor
    cell farthest from the entrance. The deep floor is carved out from it.
  - The first floor has boulders and rocks plus 1-2 items (hard stone,
    escape rope, moon stone...). The deep floor has crystals and rarer items
    (star piece, dusk/shiny/dawn stone, rare candy).
  - Routes: cave_rock1 (zubat, geodude, diglett, machop, aron, woobat,
    drilbur, onix...) at the surface level, and cave_deep1 (sableye, mawile,
    carbink, bronzor, larvitar, gible, golbat...) at +6 levels.
    world_base treats cave_ routes as floor 0, not as floor numbers.
  - Logged as "Creature: cave at cell (x, y) (layers a/b, n + m floor cells)".
  - Test seeds: 3 caves on most islands; jungle 9191 has 1 and isles has 2.
    Walk results are unchanged (cut+ride 97 99 98 99 99 96 90 36), and every
    island validates on attempt 0.
  - probe_feature_shot: `cave_door1 enter` shoots the first floor, and
    `deeper` takes the ladder down and shoots that floor.
- DONE (Dec 4) sea caves and cave legendaries:
  - The first cave on an island is a sea cave when a mouth has open sea
    within 8 cells (sea water has no route in the generator, so "no route"
    counts as sea). One floor (layer 81) whose far part holds a tide pool,
    about a fifth of the floor, grown from blobs 10+ steps from the exit.
    Route cave_sea1 (krabby, shellos, binacle, spheal, seel, slowpoke,
    tentacool, shellder, staryu, chinchou, clamperl...) at level +2. Items:
    big pearl, water stone, mystic water, dive ball. Found on all 8 test
    islands.
  - The pool is solid scenery: interiors have no surfing (surf start,
    movement and the surf sprite are overworld-only). Interior surfing could
    come later.
  - Interiors now draw shorelines: world_base _build_generated_source_interiors
    adds still sprites from shoreline_quads for tiles with shore_ocean.
    island_caves._shore marks them with N/S swapped for the interior y flip.
  - Cave legendaries: Lugia (sea_cave), Zygarde (deep_cave) and Diancie
    (crystal_cave) moved from their weather sites in creature_legends.gd.
    Each cave has a 35% chance to seat one (each species once per island) on
    the floor cell farthest from the way in: upper "legend_<species>",
    drawn from the first frame of its overworld sheet and centred.
  - Pressing A starts SPECIAL:legend_<species> (source_event_data
    event_spec, level from LEGENDS). Catching it sets
    rare_legendaries_captured and clears the seat. Fainting it leaves it
    there. Caught elsewhere already means "The presence here has faded".
  - probe_feature_shot adds `NAME#k` (the k-th match), `move:DX,DY`, and
    `seek:NAME` (stand by an interior upper and press A). Encounters are
    off while it runs.

### Phase 6: big landmasses shaped like regions, islands in between
- The world grid (creature_archipelago.gd) gets a world-scale layout: some
  groups of grid cells form one big landmass, with ordinary islands and
  island chains in the sea between them.
- Landmass shapes are generated with a region's character (a mountain spine,
  long coasts, bays, several biomes across it), not traced from any real
  game map.
- Land must continue across grid edges: sample the height/moisture noise in
  world coordinates, not per map, so neighbouring cells match at the seam.
- Crossing a grid edge on land (today edges are open sea and the build hides
  behind the sea view) needs the arrival-first streaming build to be fast
  enough on foot. Measure on the phone first.
- Biggest phase; design it while phases 1-4 are built.
- STEP 1 DONE (Dec 4): landmasses split by straits.
  * creature_archipelago.gd landmass_group: the grid is cut into 3x3 blocks;
    half of them hold one landmass of 2-3 neighbouring cells (pair, row of
    three or an L). Home (0,0) is never part of one. Pieces share a type
    (classic/volcanic/frozen/desert/jungle/lakeland) and size (3 or 4).
  * Each piece is a noise island with "arms": the land runs out as a broad
    band (with a mountain spine bump) to every side it shares, and stops at
    a strait. The strait coast follows a noise line seeded per shared edge,
    so both coasts run side by side; the strait is 10-28 cells wide and is
    crossed by Surf/Fly through the normal sea crossing.
  * Piece maps cover the whole noise grid (island_noise_generator.gd
    _fill_landmass_ocean) and joined sides end 3 cells past it, so pieces
    line up cell for cell; a crossing over a strait keeps the cell along the
    seam (main.gd "seam", world_base arrival_cell) instead of the fraction.
  * Climate runs across the whole landmass (moisture along a shared wind
    direction, north colder), using each piece's offset in the landmass.
  * Recipe: island_recipe.gd landmass_hints (seed -> hint), label
    "<TYPE> MAINLAND"; the background job gets the hint as base64.
  * Also fixed: grid cells (x,y) and (-x,-y) got the same seed (the same
    island twice). Visited islands keep their saved seed.
  * Tools: probe_landmass.gd (whole group map), probe_landmass_list.gd,
    probe_cross_landmass.gd (in-game strait crossing), POKEWILDS_PROBE_JOIN
    for probe_walk / probe_feature_shot.
  * PC: a size 3/4 piece takes 30-40 s to generate (size 1: 17 s), the same
    as the largest islands already in the game. Not measured on the phone.
- STEP 2 (needs phone timing first): land continuing across the edge on
  foot (no strait). (Ferries/bridges across straits: ruled out by the
  user, Dec 7.)
- DONE (Dec 4): the far coast across a strait. creature_far_coast.gd draws
  a 26 x 140 cell strip of the next piece's real tiles past the map edge
  (two extra resident tile layers, no collision) once the archipelago has
  preloaded that piece for the crossing. Needs the next piece cached: on
  the phone that means a piece visited before (no background generation
  there), otherwise the strait shows open water as before.

### Art needed (16x16, Gen 3/4 style; the user may gather packs)
- Recolours of existing tiles (make_biome_tiles.gd) are enough for new
  biome colours. New shapes need real tiles:
  * Phase 2: cliff faces at several heights with corners, stairs and ramps;
    animated waterfall; crater rim; hot spring; tide pools, sea stacks,
    coral, shallow water.
  * Phase 3: river bank / flooded bank tiles for each season.
  * Phase 4: bamboo, giant mushrooms, meadow flowers, fruit trees.
  * Phase 5: cave walls, floor, edges, entrance, ladders, crystals.
- Licences: CC0 or CC-BY (redistributable, credit noted in
  RIGHTS-REGISTER.csv). No NC packs (LICENSE-STATUS.txt item 2). Drop new
  packs in project/assets/incoming/ with their licence file.

### Glaciers, badlands, ocean trenches (DONE Dec 4, island_biomes.gd)
- Badlands: desert ground within 10 steps of red mesa / canyon / caldera
  ledges turns red (banded rows), cacti become red rock spires; route
  badlands1. Shows on any island with red mesas, not only deserts.
- Glaciers (frozen islands): two ice tongues from mountain edge cells 25+
  steps from the sea, flowing downhill to the coast and widening (1.5 to
  4.5 cells); trees and bushes on them are cleared (never blocks a path);
  route glacier1. Art: ice2 / snow1 recoloured blue.
- Ocean trenches: open sea 12+ cells from land along the zero line of a
  noise field becomes water_deep1 (route trench1, deep-sea Pokemon; fishing
  there uses trench1) with a water_deep2 rim. Art: the project's water2
  (the dotted sea the game shows; the pack's wavy one is not used) tinted
  darker, so it animates like the sea.
- Not seasonal (custom tiles never are).

### Biome candidates (offered Dec 3, not chosen yet)
Jungle (wet side of rain shadow), badlands/salt flats (dry side), glaciers,
ash fields around volcanoes, alpine meadows below the snow line, tidal flats /
mangroves / kelp, crystal caverns, cherry blossom groves, deep ocean trenches.

### Arrival smoothness (Dec 6, after the S24 test)
- The phone was choppy right after entering a new zone. Cause: in spring the
  new island's rivers rose during play, 160 cells a frame, and every flooded
  cell redraws its tile blocks (80-140 ms frames on PC). Now a new island or
  new game in spring is flooded before its tiles are drawn
  (creature_seasons.preflood, called from world_base before the base tiles;
  0.3-0.5 s more loading on PC). Saved islands still flood during play, now
  after the arrival has finished, with batches sized to ~5 ms (2 ms on
  phones), cells sorted block by block, and the flood plan on a worker thread.
- probe_arrival_frames.gd: 1 s windows of frame times for 30 s after a
  crossing. PC now: ~10 ms frames for the first 3 s (Pokemon, dig sites), then
  ~5 ms. Not yet measured on the phone.

### Four more biomes (Dec 6)
- Art: make_biome_tiles.gd recolours (maple_tree1/2 from tree6, leaves_flower1
  overlay from flower4, taiga_tree1 from the tree2 spruce, taiga_green1,
  mudflat1/2 from sand1). Run the importer after making tiles
  (Godot --headless --path . --import), or they draw see-through.
- Maple groves: a pocket kind (island_features POCKETS "maple": 2), laid out
  like blossom groves; route maple1.
- Conifer taiga: island_biomes _taiga. Plain forest (route "", forest1,
  wooded_lake1) within 22 steps of snow, off the mountain; needs 20+ trees
  or nothing changes. Trees -> taiga_tree1, open ground -> taiga_green1.
  Route taiga1. Deep forest is left alone (its trees are large trees).
- Kelp forests: up to 3 sea patches (radius 8) 2-7 cells from land.
  Seaweed blocks Surf, so it only stands on even cells of even rows (85%):
  every odd row/column stays open. Route kelp1, also used for fishing there.
- Tidal mudflats: up to 2 stretches (radius 9) on wide beaches of a real
  coast (green land 5-7 cells inland, so not sandbars). Wet mud (mudflat2)
  along the water, mudflat1 behind. Route mudflat1.
- These use their own random stream (island_biomes rng2), so earlier
  biomes keep their layout.

### Old world-gen bugs re-checked (Dec 6)
- All three from item 3 were already fixed on Dec 1 and the noise generator
  keeps them fixed:
  * Ledge ends in winter: with the Gen 3 pack on (default) corner caps use
    the seasonal art. Probes must call gen3_overhaul.apply(true) to see it.
  * Mansion vs volcano: _box_on_land rejects caldera and mountain cells.
  * Snow over beaches: no slabs on 6 seeds (classic, jungle, lakeland,
    archipelago, frozen x2) at size 2.

### Season change and crossing fixes (Dec 6, after the phone test)
- A season change during play froze the game for a moment, worst on phones:
  * Shore fringe textures were all regenerated in one frame (~100 ms PC):
    now a few per frame (creature_seasons fringe_queue / _run_fringes,
    source_resident_tile_layer refresh_fringe / fringe_keys).
  * Rivers draining (and rising) redrew blocks every frame for ~1.5 s PC
    (5-11 ms frames, one 100 ms): now one 16x16 block per step with a rest
    (FLOOD_BLOCK_REST_MSEC 40 PC / 140 phone). A Large island drains over
    ~17 s on PC (~1 min on a phone) at p95 0.7 ms frames.
  * Probe: tools_creature/probe/probe_season_switch.gd -- SEED SIZE FROM TO;
    SW_CROSS=1 then teleports to the nearest edge and crosses; SW_THREAD=1
    uses the phone's in-game generator thread. It turns the Gen 3 pack on
    (without it every switch looked like an 8 s full rebuild, a probe
    artifact: base and pack art differ in size).
- Teleporting to an edge and crossing crashed on the phone: the crossing
  could generate the destination while the phone's background thread was
  still generating another island (two generators share static state and
  memory). Crossings and new games now wait for that thread first
  (creature_archipelago finish_background).
- creature_seasons: get_meta(key, null) errors when the key is missing.

### Temperate trees (Dec 7)
- The plain forest tree (tree2/tree1) is a frond tree in the Gen 3 pack and
  read as palms. Jungle and desert islands keep it; elsewhere island_biomes
  _tree_species (last step, own rng "island_trees") turns it into stands
  picked by a FastNoiseLite (freq 0.06): conifers / oak / birch+poplar /
  maple, 12% mixed broadleaf, willows within 2 cells of water (35%),
  conifers (15% birch) on mountains, alpine, snow and frozen islands.
  Taiga: 40% taiga_tree1, rest spruce1/spruce2/pine1.
- New keys tree_oak1/2, tree_birch1/2, tree_poplar1, tree_willow1,
  tree_spruce1/2, tree_pine1 (source_world_data CREATURE_TREES): solid,
  drawn like tree2, CUT (1 LOG) and Headbutt like tree2. Planted trees
  that grow to tree2 show as tree_oak1 off jungle/desert islands.
- Art: tools_creature/art/make_trees.gd (16x32, pack style) writes summer
  art to tiles/creature, autumn/winter to creature_seasons/<season>/creature
  and pack-tile replacements to assets/creature_trees (tree6 = beach palm,
  tree4 = snowy spruce; their old autumn/spring/winter variants removed).
  Maples are green in summer, red/orange in autumn, bare in winter; the
  fallen-leaf overlay only shows in autumn. make_biome_tiles no longer
  makes the maples or the taiga tree.
- creature_seasons: tiles outside the pack get proxies of their own
  (own_proxies, _proxy); _summer_texture prefers ART_ROOT replacements.
  Summer>autumn on a Large island: worst frame 20 ms PC (as before).
- Islands already saved keep their old trees; new islands get the new ones.

### Big trees, stumps and fallen trees (Dec 7)
- tools_creature/art/make_big_trees.gd renders Gen 4 style 2x2 trees
  (tree_large1_oak1/2, maple1-3, birch1-3, spruce1-3) and the one-tile young
  trees for summer/autumn/winter; make_props.gd ray-marches stumps
  (stump_oak1, stump_mossy1, stump_birch1, stump_spruce1, stump_snapped1) and
  fallen trees (prop_log1-5, prop_stump1 2x2, prop_uprooted1 3x2).
  bake_trees.gd lays each season's green1 + shadow under the big ones and
  writes tiles/creature + creature_seasons. make_trees.gd only makes
  tree6/tree4 now.
- island_biomes _grow_big_trees (non-tropical): 2x2 blocks of young trees
  become big trees / logs / big stumps, 3x2 blocks uprooted trees, lone trees
  8% stumps, generator tree_large1 → spruce on frozen/taiga, 35% converted
  elsewhere. Willow/poplar no longer picked (art aliases to young oak/birch).
- Big trees and props are base tiles like tree_large1 (noSprite blockers,
  layer 11, solid); big trees and stumps are CUT-able, props are not.
- Not yet checked: CUT on the new big trees, taiga_green1 ground under baked
  green1, performance on phone.
- Conifer pieces get a `_taiga` copy baked on the taiga ground; islands pick
  it when the block stands on taiga.
- Palms: make_big_trees renders 8 palms as 3D fronds lit like the leaf
  clumps. palm1 = tree6 (summer + winter), palm2-8 = palm_tree2-8
  (CREATURE_PALMS): 5 coconut bunch, 6 dates, 7 twin clump, 8 triple clump
  (64 wide, still one cell). Fruit only shows where no front frond covers it;
  overlapping fronds get a soft dark edge. tree4 = young spruce winter art.
- Wind sway: tried and pulled (test-dec7). 8-frame strips shifting the crown
  1-2px read as rough on the phone; needs finer, per-leaf work. The strip
  builder stays in make_big_trees (SWAY_STRIPS = false); the game reads no
  strips. User wants: thin trees (birch, pine) sway whole, thick ones (oak,
  palm) leaves only, small ones may bend, extreme wind sways everything.
- Cherry blossom: blossom_tree1/2 redrawn by make_big_trees (_cherry, 32x40,
  centred like the palms): thick forked trunk, puffy pastel crown, twigs in
  the shade, petals on the ground; autumn orange, winter dusky with snow.
  Groves pick 1 or 2 by cell hash.
  Crown redone as many small blossom bunches with soft shading and single-
  flower speckle (the round puffs read as bubbles). Fallen petals
  (petals_flower1-3, make_petals.gd) are 1-2px pink bits, not the recoloured
  flower tile, which read as real flowers; groves pick one of 3 per cell.
- Fallen maple leaves (leaves_flower1-3, make_petals.gd) redone the same
  way: 1-3px leaf bits in the autumn maple colours; still autumn only (blank
  summer/winter art, spring falls back to summer).
- Tide-pool reflections never showed with the Gen 3 pack on: the pack paints
  puddle_sheet1's reflect swatch 70b8f0 instead of 9098f8, so the mask was
  empty (no palm or player reflection, no splash in low-tide pools).
  puddle_texture_for now treats 70b8f0 as reflecting and keeps its blue.
  Checked by planting a palm clump over a low-tide pool (seed 4242). Only
  palms reflect (tree5/tree6/CREATURE_PALMS); other trees never did.
- Kelp (seaweed1/2): brown corner pixels removed; make_water_plants.gd sinks
  it (blended toward the sea blue, part see-through, outline most).
- Lily pads and reeds (lily_flower1/2, reed_flower1/2, make_water_plants.gd,
  autumn/winter art): island_biomes _water_plants. Bodies of lake water
  (route wooded_lake_water1, 4-connected): every lake touching swamp1 land,
  half the ponds (<= 160 cells), a third of larger lakes. Reeds on water
  next to the shore, lilies up to 3 cells out, in noise patches. Passable
  ("flower" in the name), so Surf goes over them. New islands only.
- Coral sunk too (lighter than kelp so colours survive). Reef variety:
  make_reef.gd draws coral3-12 (staghorn, sea fan, brain, tube, plate in 7
  colours) and seaweed3-6 (ribbon kelp, giant kelp, seagrass, red weed) as
  sway strips. SourceWorldData.reef_coral / reef_weed pick them (60% by a
  4x4 patch, so beds of one kind); used by reefs, atolls, tide pools and
  kelp forests. Cold water / kelp forests get kelps, warm reefs seagrass
  and red weed.
- FPS overlay (F3): "script" is now real script time per frame (a first-
  priority node stamps the start). Godot's TIME_PROCESS is the slowest
  frame incl. drawing and the vsync wait (shown as "slowest frame+draw");
  it read 22 ms on the phone at 59 FPS. PC: ~0.8 ms script.
- Calderas already exist (Dec 4, mesa cliffs as the rim); the "TODO
  calderas" line above is stale. User kept them as they are.
- Mudflats left squares of sand (beach grass grass_sand1/2, sand under
  signs) and grass (beach palm tree5) inside the mud. Now grass_mud1/2
  (mudflat ground + grass2_over, in is_grass and the CUT/sway lists),
  sand1 with an upper -> mud with the same upper, tree5 -> mud + tree6;
  CUT on a palm keeps the mud. New islands only.
- Dec 7 phone feedback: (1) coast waves covered shoreline flowers (flowers
  are ground tiles; the shore rim is drawn on the upper stream). The upper
  stream now redraws just the petals (flower art minus its green1 ground)
  above the rim, under trees; flower frames come from one shared clock so
  both streams match. (2) Debug "Reveal whole map" took 1-2 min on the
  phone: the map picture now caches one small picture per distinct tile
  (same output, 35 s -> 3.7 s on PC for a size 4 island) and the reveal
  draws it at once with a bigger work slice (also while the map is open).
  (3) Frame drops zoomed out / in weather: the renderer CPU side was the
  limit (PC 4-5 ms a frame, GPU 0.4 ms; weather adds almost nothing).
  Animated terrain got its own slot (still tiles batch: draw calls 523 ->
  382 zoomed out), and every slot is split into 64x64-cell areas, hidden
  when off camera (render CPU 4.1 -> 0.6 ms, zoomed out 4.6 -> 1.1 ms; PC
  uncapped ~180 -> ~850 FPS). F3 now shows render cpu / gpu ms. Left: a
  short hitch when a background island job starts or finishes.
- Checked with a probe (CUT + Headbutt on every new tree, seed 4242): all
  cut and headbutt. Fixed: stumps could not be cut (no "tree" in the name;
  the CUT hit the tree in the next cell instead); cutting palm_tree6 or tree6
  turned tide-pool sand into sand1 ("tree6" substring); cherry trees could
  not be headbutted. Twin birch stems no longer poke out of the crown top.

## Later (asked for, not scheduled)
- Burnt / ashy volcanic trees: give them their own art. Today they are the
  regular dark tree and conifer sprites tinted grey (user, Dec 8).
- Tree sway fix (pinned by the user "for much later", Dec 7).
