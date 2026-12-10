# Pixel art brief — Creature Game overworld

Paste this whole document into the image AI (ChatGPT, Gemini, etc.), then attach the reference images listed in section 7. Ask for one batch at a time (section 6).

---

## 1. What the game is

- A top-down creature-catching adventure game in the spirit of the Nintendo DS era: Pokémon Diamond/Pearl/Platinum, HeartGold/SoulSilver and Black/White.
- The world is an open, generated island world: meadows, forests, jungles, swamps, beaches, reefs, mountains and snow.
- We are moving the whole look from GBA-era (Gen 3) pixel art to **DS-era (Gen 4–5) pixel art with a 2.5D feel**. Objects are seen from a 3/4 angle, so you see their top and their front. Trees and cliffs have depth, and things feel lush and a little fantastical.
- **Everything must be original art.** Use the references for mood and technique only. Do not copy or trace any Nintendo/Game Freak asset or any reference image.

## 2. The look

- **Camera:** top-down 3/4 view, like the DS Pokémon overworld, looking down at about 45°. Trees are mostly crown: a big dome filling the top 80% of the sprite, with the top of the canopy visible. Only a short stub of trunk shows below it. No tall bare trunks and no side-on "storybook" trees. Rocks show a lit top and a shaded front.
- **Light:** always from the **top-left**. Highlights go on top-left edges, shade on bottom-right.
- **Outlines:** no black outlines. Use a darker shade of the object's own colour (dark green around leaves, dark brown around bark). Inner details have no outline.
- **Shading:** 4–6 shades per material, stepped (not smooth gradients). Leaves are drawn as clumps: round leaf masses, each lit top-left with a few bright leaf-tip pixels. They are not single-pixel noise.
- **Colour:** saturated but natural, warm greens, never neon. Fantasy touches are welcome where they fit: glowing pods, bioluminescent plants, blossom trees.
- **Clean pixels:** no anti-aliasing, no blur, no soft brushes, no dithering noise, no gradients, no semi-transparent pixels. Every pixel is fully opaque or fully transparent.
- **No ground:** the background must be **transparent**. Draw no grass square, ground tile or cast shadow under the object; the game adds its own soft shadow.

## 3. Hard technical rules

These matter more than anything else.

1. **True pixel art at the exact size given** (16, 32 or 48 pixels). The grid is 16×16 pixels per tile.
2. Deliver each sprite **scaled up exactly 8× with nearest-neighbour**, so each game pixel is a crisp 8×8 square. Example: a 32×56 tree is delivered as a 256×448 PNG.
3. **Background: flat pure magenta `#FF00FF`.** No gradient, glow or halo. (This works best: image AIs' "transparent" backgrounds are usually fake.)
4. **One object per image**, or a sheet with objects on a clear grid with empty space between cells. Nothing may touch or overlap.
5. **Animation frames** go side by side, left to right, all the same size. The object stays in the same place in every frame; only the moving parts move.
6. Keep each sprite to **at most about 24 colours**.
7. A tree's trunk base sits at the **bottom centre** of its canvas.

## 4. Game palette to match

Stay close to these colours (hex). New colours are fine if they sit well beside these.

- **Meadow grass (dark → light):** `2f6b35 3f8640 52a04a 68b654 86cc66 aee084`
- **Tall grass:** `1f4f2c 2c6a36 3c8a40 56a84c 7cc462 a6dc7e`
- **Cliff rock:** `40362f 61534a 837364 a69580 c9b9a0`
- **Sand:** `b89860 cdb070 dec484 ecd69c f6e6bc`
- **Water (deep → foam):** `2a5aa0 3a78c0 4c94d4 68b4e0 8cd0e8 bce8f0`
- **Small stones:** `4a4a52 6e6e78 9696a0 c4c4cc`

## 5. Sizes

| Kind | Size (game pixels) | Notes |
|---|---|---|
| Big tree | 32 wide × 56 tall | the main forest and jungle trees |
| Small tree | 16 × 32 | |
| Bush, flower, plant, mushroom | 16 × 16 | |
| Large plant or prop | 32 × 32 | |
| Water plant | 16 × 16 | can be a 4-frame sway animation (64 × 16 sheet) |

## 6. Batches

Ask for one batch at a time. A few variants of each item are better than one.

### Batch 1 — Jungle trees (highest priority)

These replace an old tropical palm-frond tree that is used far too much.

1. Rainforest giant (32×56): tall trunk with buttress roots at the base and a broad layered canopy. 3 variants.
2. Vine-hung jungle tree (32×56): canopy dripping with hanging vines and a few flowers. 2 variants.
3. Tree fern (16×32): slender trunk with a crown of feathery fronds.
4. Banana / plantain plant (16×32): big paddle leaves, some torn.
5. Giant-leaf plant, monstera or elephant-ear style (16×16 and 32×32).
6. Bamboo clump (16×32).
7. Jungle flowers (16×16): heliconia and orchid clusters, several colours.

### Batch 2 — Swamp / marsh

The mood is a misty, murky marsh with a little magic.

1. Weeping willow (32×56): long drooping curtains of leaves.
2. Mangrove (32×48): tangle of arching stilt roots standing in water. Draw the lowest roots fading as if going into water.
3. Bald cypress (32×56): flared trunk, feathery canopy, with "knees" (small root stumps) beside it as separate 16×16 sprites.
4. Pale dead tree (16×32 and 32×48): bleached grey-white, twisted bare branches.
5. Glowing-pod vine tree (32×48): dark canopy with hanging glowing pods (soft yellow-green, cyan or pink).
6. Twisted root tree (32×48): roots arching above ground in loops.
7. Red-cap mushroom clusters (16×16): 3 sizes. Also shelf fungus (16×16).
8. Cattails / reeds clump (16×16): 4-frame sway.
9. Lily pads and lotus (16×16): pads alone, pads with a pink lotus, pads with a white lotus.
10. Hanging moss / vines (16×16): a piece that hangs from a branch edge.

### Batch 3 — Forest and meadow

1. Bushes (16×16): round leafy bush, berry bush (red and blue), flowering bush.
2. Ferns (16×16): 2 shapes.
3. Flowers (16×16): one flower shape in 6 colours (red, yellow, white, pink, blue, purple), small clusters of 3–5 blooms with leaves. Plus a wildflower mix tile.
4. Mossy boulder (16×16 and 32×32).
5. Fallen log with moss and a mushroom (32×16).
6. Tree stump, plain and mossy (16×16).
7. Blossom tree (32×56): pink spring blossom canopy.
8. Autumn maple (32×56): red-orange canopy.

### Batch 4 — Underwater (seen from above through clear shallow water)

1. Branching coral (16×16): pink, orange and purple.
2. Brain coral (16×16).
3. Sea fan (16×16): purple and red.
4. Anemone (16×16): 4-frame sway, tentacles waving.
5. Kelp strand (16×32): 4-frame sway.
6. Sea urchin (16×16).
7. Glowing sea plant (16×16): bioluminescent blue-green.
8. Rock with coral growing on it (32×32).
9. Starfish and shells (16×16).

### Later (not yet)

Menus, title screen, world-creation screen and loading screen. A separate brief will come.

## 7. References to attach

Attach the user's reference images for the batch you're asking about, and say "use these for mood and technique only, do not copy".

- **Jungle / trees:** vine-hung, baobab and dead tree sheets; plant, crop and palm sheets.
- **Swamp:** Great Marsh screenshots; swamp tilesets (willows, root trees, mushrooms, stilt houses, boardwalks).
- **Forest:** forest/pond tiles (bushy pines, red mushrooms, cattails, lotus pond); flower sheets.
- **Underwater:** reef scenes, anemones and urchins, kelp, glowing plants, the underwater tileset sheet.

## 8. Example prompt

> Create original pixel art for a top-down 3/4-view creature-catching game in the style of the Nintendo DS era (Gen 4–5 overworld), following the attached brief exactly. Draw **[item, e.g. "a rainforest giant tree with buttress roots"]** at exactly **[32×56]** game pixels. Light from the top-left, darker same-hue outlines (no black), 4–6 stepped shades per material, leaves drawn as rounded clumps. No anti-aliasing, no blur, no gradients, no ground, no shadow, transparent background. Deliver it scaled up exactly 8× with nearest-neighbour so every pixel is a crisp square. Give 3 variants side by side with space between them. Original art only; the attached references are for mood, not copying.

## 9. What happens after

The finished PNGs go back to Claude, who will:
- shrink them to true size and check the pixel grid;
- match colours to the game palette and fix stray pixels;
- make the autumn and winter versions;
- put them in the game.

So small imperfections are fine. Shape, style and readability matter most.
