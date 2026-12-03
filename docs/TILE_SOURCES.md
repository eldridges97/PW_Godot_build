# Tile sources for the new world features (FREE ONLY, researched Dec 3, 2026)

The user will not buy packs. Everything below is free (itch.io "name your own price" = enter $0,
or free fan resources). Target: 16x16, Gen 3/4 handheld style (soft greens, bright colours, dark
outlines), meshing with data/gen3_overhaul.pwmod (FRLG/Emerald art + our Gen 4/5 trees/grass/flowers).
The game is private / personal use, but keep every credit in a CREDITS file anyway.

The user downloads the packs into `C:\Pokewilds-Godot-vFinal\incoming_art\<pack name>\`; Claude Code then
cuts, recolours (to the pack palette) and wires them in. Items marked BUILD have no good free pack:
make them from art we already have.

## 1. Closest style match: Pokemon fan-game resources (free)
| Resource | What it gives | Credit / terms |
|---|---|---|
| [Tiles - Emerald Outdoors](https://eeveeexpo.com/resources/1529) (glassbetelgeuse) | Emerald outdoor tiles with transparency + animated autotiles (water etc.). Likely ledges/cliffs, waterfalls, beach (page doesn't list tile types). | Credit Heartlessdragoon (rips), pokeemerald (animated tiles). |
| [Tiles - Banished Platinum Outdoor Tileset](https://eeveeexpo.com/resources/876) (Zygoat) | Gen 5-style trees/grass, tall grass autotiles, sea + beach tiles, still water. Page recommends HGSS Autotiles by DeepBluePacificWaves for water. | Credit Wesley FG, BiggusWeeabus, LotusKing. |
| [Emerald-inspired Cerulean Cave tiles](https://eeveeexpo.com/resources/1895) (Lord Lucario 35) | Emerald-style cave tileset. | Credit Lordlucario 35. |
| [Mt. Pyre Outdoor Maps](https://eeveeexpo.com/resources/936) (Lord Lucario 35) | Emerald mountain-top tiles. | Credit Lordlucario 35. |
| [Pokemon Recruitment Resource Pack](https://www.eeveeexpo.com/resources/1192) (Mega Greninja) | Gen 4 Forest and Cave tilesets. | Credit Mega Greninja, bombastik, karthi, Hystrucgon. |
These are RPG Maker / Essentials sheets: tiles are often 32x32 (2x). Halve with nearest-neighbour.

## 2. Free original-art packs, by feature

### Cliffs / plateaus (faces, corners, stairs, ramps)
- [Pixel 16 Woods](https://zedpixel.itch.io/pixel-16-woods-free-top-down-pixelart-asset-pack) (Zedpixel) - FREE: grass and
  dirt cliffs, dark grass, animated water + **animated waterfall**, 4 trees x 2 colours, 7 rocks x 3 colours,
  5 flowers x 7 colours, lily pads, **mushrooms**, bridge, and a **seasons pack**. Free for any use, may modify,
  no resale; credit appreciated.
- [FREE tileset 16x16](https://aarya-yt.itch.io/free-tileset-16x16) (aarya-yt) - FREE: water, cliffs, flowers, paths,
  fences. Pokemon-like look. Credit the itch.io page.
- [Cold Cave](https://farm-animal.itch.io/cold-cave) (farm-animal) - FREE zip (full version costs, skip it): cave cliffs,
  boulders, rocks, **stairs and ladders**, top-down, 2 colour variants. Free + commercial use; no redistribution.
- [Water-Cliff Tileset](https://hellchains.itch.io/water-cliff-tileset) (hellchains) - FREE: animated top-down set
  (page only confirms an animated grass tile; check the zip for cliffs/water). Credit optional.
- [16x16 Game Assets](https://opengameart.org/content/16x16-game-assets) (George Bailey, OpenGameArt) - FREE, CC-BY 4.0:
  cliffs, cave walls and small cave entrances, grass, trees, animated water. Brighter Sword of Mana greens;
  the cliffs are darker - recolour.
- Ramps: none found free. BUILD ramps by cutting a cliff face diagonally and blending with the stairs tiles.

### Animated waterfalls, crater rims, hot springs
- Waterfalls: Pixel 16 Woods (animated), AxulArt (below), and Emerald Outdoors autotiles.
- [AxulArt's Beach and Caves Tileset](https://axulart.itch.io/axularts-beach-and-caves-tileset) - FREE, CC BY 4.0
  (credit AxulArt): cave, mountain and deep-water tiles, beach, animated water, **animated waterfall**, algae.
- Crater rims: BUILD from our volcano/mountain cliff pieces + lava edge (existing lava art and glow).
- Hot springs: BUILD - shallow-water overlay on a stone ring (rock tiles from Pixel 16 Woods / AxulArt),
  light blue-green tint, steam as GPUParticles2D, warm glow like the lava light.

### Coast: tide pools, sea stacks, coral, shallow water, sandbars
- AxulArt Beach and Caves (beach, water, algae), Banished Platinum (sea + beach), Emerald Outdoors (shore).
- [Water world tileset 16x16](https://opengameart.org/content/waterworld-tileset-16x16) (coem) - FREE, **CC0**,
  144 water tiles (contents not listed on the page - check for reef/rock pieces).
- Shallow water: we already have it (translucent sand-to-water overlay, SHALLOW_QUARTERS).
- BUILD tide pools (small water pockets on sand/rock using the shallow overlay, animated by the tide),
  sea stacks (boulder art on a water footprint with a shore ring), sandbars (sand cells in shallow water
  that the tide covers), coral (small sprites recoloured from rocks/plants; no free 16x16 coral found).

### Riverbanks that flood in spring
- BUILD: reuse the tide system on river-edge cells in spring (draw the shallow-water overlay over the bank,
  block walking at peak flood). No art needed beyond what we have.

### Bamboo, giant mushrooms, meadow flowers, fruit trees
- Meadow flowers: Pixel 16 Woods (5 flowers x 7 colours) + our flower2/3/4 bobbing clumps.
- Mushrooms: Pixel 16 Woods mushrooms (small). Giant mushrooms: BUILD 2x3-tile mushroom trees using the
  tree_large1 footprint (cap recoloured from our tree crown art).
- [Pixel Plants](https://shaade.itch.io/plantstrees) (shaade) - FREE pack: a tree in 2 variants, bush, flower, grass.
- Bamboo: no free 16x16 top-down set found. BUILD tall bamboo stalks (1x3 tiles, green with dark outline,
  sway like the tall grass).
- Fruit trees: no free 16x16 set found. BUILD: recolour our Gen 4/5 tree crown and add fruit dots
  (Gen 4 berry-tree look); use creature_seasons.gd for flower -> fruit -> bare states.

### Caves: walls, floor, edges, entrances, ladders, crystals
- Cold Cave free zip (cliffs, stairs, ladders), AxulArt (cave tiles), 16x16 Game Assets (cave walls +
  entrances), Emerald Cerulean Cave + Gen 4 Cave (Eevee Expo).
- Crystals: BUILD small 16x16 / 16x32 crystal clusters (recoloured rocks) with a coloured glow light
  (same code as the lava / Fire-type glow in world_environment_system.gd).

## 3. Wiring notes (for Claude Code)
- Tiles are drawn by name from assets/source_0_8_11/tiles/<name>.png; the art pack maps res:// paths to files
  in data/gen3_overhaul.pwmod (zip: mod.json resources -> files/*.png). New features need new tile names,
  render specs and generator rules.
- Seasonal art: assets/creature_seasons/<season>/<tile>.png + add the name to creature_seasons.gd TILES.
- Recolour imported art to the existing pack's palette so it doesn't clash (darker outlines, soft greens).
- Keep a CREDITS file: AxulArt, Zedpixel, aarya-yt, farm-animal, hellchains, George Bailey, coem, shaade,
  Heartlessdragoon/pokeemerald/glassbetelgeuse, Zygoat + Wesley FG/BiggusWeeabus/LotusKing, Lord Lucario 35,
  Mega Greninja + bombastik/karthi/Hystrucgon (only those actually used).

## 4. Inventory of the downloaded packs (Dec 3, Claude Code)

All archives unpacked next to themselves in `incoming_art/` (kept out of git: raw downloads; the
game only gets the cut tiles). Grid sheets were made with `tools_creature/art/contact_sheet.gd`.
"2x" = 16 px art doubled to 32 px (share of clean 2x2 blocks, `tools_creature/art/check_2x.gd`);
those are halved by taking every other pixel, which gives the original pixels back.

| Pack | Tile size | Contents | Style fit |
|---|---|---|---|
| Emerald Outdoors (`Outside E.png`, 422 rows) | 32 (2x, 97%) | Rows 0-43 ground/paths/flowers; 40-60 trees (incl. pink trees); 60-70 ponds, hedges; **70-97 cliffs in 4 rock colours (mauve = our mountain1, olive, pale, red), each with cave mouth and boulders**; 224-226 rock-ringed pond; rest buildings. Autotiles: waterfall + crest + bottom (4 frames), water rock (8 frames), beach/shallow/sand shore, seaweed, currents, 3 animated flowers. `Underwater.png` = Dive seabed (not needed). | Exact (same palette as our pack) |
| Cerulean Cave (Lord Lucario 35) | 32 (2x, 94%) | Emerald cave walls, cave ponds, ladder, holes, boulders; olive and sand cave floors; cave-forest trees. | Exact |
| Mt. Pyre Outdoors | 32 (2x, 90%) | Big rock outcrop, cave mouth, cliff texture, tall grass. | Exact |
| Gen 4 Recruitment pack | 32 (2x, 98-100%) | Only `Graphics/Tilesets` matters (rest is UI). Cave: walls, mouths, carved stairs, stalagmites, boulders, rocks with gems, ladders, in brown / red-brown / grey versions. Forest: earth cliffs with cave mouths, Gen 4 trees, **mushrooms**, logs, stumps. | Close (Gen 4, darker greens: recolour) |
| AxulArt Beach and Caves | 16 | Beach, palms, cacti, deep water, **waterfall**, cave mouths, **pink coral**, seaweed. | Cooler/purpler palette: recolour |
| Pixel 16 Woods | 16 | Round blob cliffs, saturated greens, small mushrooms, flowers. | Poor (modern indie look) |
| 16x16 Game Assets (OGA) | 16 | Sword-of-Mana-like cliffs, cave walls/entrances, trees. | Fair, needs recolour |
| Waterworld (OGA, CC0) | 16 | Water edge tiles. | Fair |
| Hellchains Water-Cliff | 16 / 32 | Small animated grass/water/cliff set (6 frames). | Fair |
| aarya FREE tileset | 16 | Water, cliffs, flowers, paths. | Not checked in detail yet |
| Shaade plants | 64x64 sprites | 5 plants. | Too large/painterly |
| Cold Cave | 16 | Cave cliffs, stairs, ladders. Licence forbids redistribution and use in an "AI project": last resort only. | - |

Our pack already has cave tiles (cave1_*/cave2_*: walls, floor, entrance, door, ramp, stairs),
ledges, ramps (ledge_grass_ramp, cave1_ramp1) and flower2-5, so those don't need new art.

## 5. Picks and what was made (tools_creature/art/import_world_tiles.gd)

Batch 1 (done):
- **Rock colours for plateaus and canyons**: our mountain1_* cliff set (11 pieces) and ledges3*
  recoloured by palette rank to Emerald's other rock colours: `mountain_olive*` / `ledges3olive*`
  (desert, savanna, mesas), `mountain_pale*` (chalk / pale cliffs), `mountain_red*` (volcano,
  badlands, canyons). Same shapes, so every cliff rule works with any colour.
- **Waterfall**: `falls1`, `falls1_top`, `falls1_bottom` (Emerald autotiles, 4 frames,
  64x16 strips), blues mapped to our sea.
- **Rock in the sea**: `sea_rock1` (Emerald water rock, 4 of its 8 frames, open water cut out so it sits on our sea), for sea stacks.

Batch 2 (done):
- **Hot spring**: `hot_spring1`, the Emerald rock-ringed pond (4.5 tiles wide, so one 80x64 pool
  object, not a tileable set), water tinted warm blue-green. Steam is built into it (4-frame strip, puffs drawn by import_world_tiles.gd); glow still to come.
- **Caves**: Cerulean `cave_ladder1` (16x32), `cave_steps1`, `cave_hole1`, `cave_hole_ladder1`,
  boulders and spikes; Gen 4 `cave_stalagmite1/2` (16x32) and `cave_crystal_green/purple/red/yellow`
  (rocks with gems; glow comes with the feature). All rock recoloured to our cave1 browns.
- **Mushrooms**: Gen 4 `mushroom_cluster1/2` (16x32) and `mushroom_small1`.
- **Coast**: AxulArt `coral1/2` (one coral of its two-coral tile, centred), `seaweed1/2`. Its sand patch and pool lost their shading when
  recoloured, so sandbars and tide pools are built from our own shore tiles and shallow overlay.

Still to BUILD with their features: darker ash rock, crater rims, hot-spring glow, flooding banks, bamboo,
giant mushrooms, fruit trees, crystal glow. Credits: `project/assets/source_0_8_11/tiles/CREDITS_world_tiles.md`.
