"""Adds the species missing from PokeWilds' pokemon_db.json (mostly Gen 9) using PokeAPI CSVs,
PokeAPI front sprites and the Gen 9 follower pack. Writes a new pokemon_db.json and sprite files
into OUT (mirroring the project's res:// layout)."""
import csv, json, os, sys
from collections import defaultdict
from PIL import Image

DB = sys.argv[1]            # existing data/pokemon_db.json
CSV = sys.argv[2]           # pokeapi_csv folder
FRONTS = sys.argv[3]        # sprites-master/sprites/pokemon
FOLLOW = sys.argv[4]        # Gen 9 pack Followers folder
FMAP = sys.argv[5]          # followers_map.json (dex -> pack name)
OUT = sys.argv[6]           # output project root

def rows(name):
    return list(csv.DictReader(open(os.path.join(CSV, name), encoding='utf-8')))

db = json.load(open(DB, encoding='utf-8'))
sp = db['species']
have = {v['dex']: k for k, v in sp.items()}
species = {int(r['id']): r for r in rows('pokemon_species.csv')}
pokemon = {int(r['id']): r for r in rows('pokemon.csv') if r['is_default'] == '1'}
types = {r['id']: r['identifier'].upper() for r in rows('types.csv')}
ptypes = defaultdict(list)
for r in rows('pokemon_types.csv'):
    ptypes[int(r['pokemon_id'])].append((int(r['slot']), types[r['type_id']]))
stats = defaultdict(dict)
for r in rows('pokemon_stats.csv'):
    stats[int(r['pokemon_id'])][int(r['stat_id'])] = int(r['base_stat'])
moves = {r['id']: r['identifier'].upper().replace('-', '_') for r in rows('moves.csv')}
evo = {int(r['evolved_species_id']): r for r in rows('pokemon_evolution.csv')}
fmap = json.load(open(FMAP))

GROWTH = {'1': 'GROWTH_SLOW', '2': 'GROWTH_MEDIUM_FAST', '3': 'GROWTH_FAST', '4': 'GROWTH_MEDIUM_SLOW',
          '5': 'GROWTH_ERRATIC', '6': 'GROWTH_FLUCTUATING'}
GENDER = {'-1': 'GENDER_UNKNOWN', '0': 'GENDER_F0', '1': 'GENDER_F12_5', '2': 'GENDER_F25', '4': 'GENDER_F50',
          '6': 'GENDER_F75', '8': 'GENDER_F100'}
SWIMMERS = {'finizen', 'palafin', 'veluza', 'dondozo', 'tatsugiri', 'basculegion', 'wiglett', 'wugtrio'}

def sid(n):
    return species[n]['identifier'].replace('-', '_')

missing = [n for n in range(1, 1026) if n not in have and n in species
           and species[n]['identifier'].replace('-', '_') not in sp]  # e.g. PokeWilds already has ursaluna
# learnsets / machines / egg moves from the newest version group each species appears in
learn = defaultdict(list); tm = defaultdict(set); egg = defaultdict(set)
best_vg = {}
want = set(missing)
pm = [r for r in csv.DictReader(open(os.path.join(CSV, 'pokemon_moves.csv'))) if int(r['pokemon_id']) in want]
lvl_count = defaultdict(int)
for r in pm:
    if r['pokemon_move_method_id'] == '1':
        lvl_count[(int(r['pokemon_id']), int(r['version_group_id']))] += 1
for (p, vg), c in lvl_count.items():
    # newest version group that actually has a level-up list (later DLC groups only list tutors)
    if c >= 4 and vg > best_vg.get(p, 0):
        best_vg[p] = vg
for r in pm:
    p = int(r['pokemon_id'])
    if p not in best_vg:
        best_vg[p] = max(best_vg.get(p, 0), int(r['version_group_id']))
for r in pm:
    p = int(r['pokemon_id'])
    if int(r['version_group_id']) != best_vg[p]:
        continue
    m = moves.get(r['move_id'])
    if not m:
        continue
    meth = r['pokemon_move_method_id']
    if meth == '1':
        learn[p].append((int(r['level'] or 1), m))
    elif meth == '4':
        tm[p].add(m)
    elif meth == '2':
        egg[p].add(m)

def chain_base(n):
    while species[n]['evolves_from_species_id']:
        n = int(species[n]['evolves_from_species_id'])
    return n

def evo_entry(child):
    e = evo.get(child)
    lvl = e['minimum_level'] if e and e['minimum_level'] else ''
    if e and e['evolution_trigger_id'] == '2':
        return {'method': 'EVOLVE_TRADE', 'parameter': '-1', 'species': sid(child)}
    return {'method': 'EVOLVE_LEVEL', 'parameter': lvl or '30', 'species': sid(child)}

children = defaultdict(list)
for n, r in species.items():
    if r['evolves_from_species_id'] and n <= 1025:
        children[int(r['evolves_from_species_id'])].append(n)

def fit(img, size, bottom=True):
    img = img.convert('RGBA')
    bb = img.getbbox()
    if bb is None:
        return Image.new('RGBA', (size, size))
    img = img.crop(bb)
    s = min(1.0, size / max(img.width, img.height))
    if s < 1.0:
        img = img.resize((max(1, round(img.width * s)), max(1, round(img.height * s))), Image.LANCZOS)
    a = img.split()[3].point(lambda v: 255 if v >= 110 else 0)
    img.putalpha(a)
    out = Image.new('RGBA', (size, size))
    out.alpha_composite(img, ((size - img.width) // 2, size - img.height if bottom else (size - img.height) // 2))
    return out

def overworld(n, front):
    name = fmap.get(str(n))
    path = os.path.join(FOLLOW, name + '.png') if name else ''
    sheet = Image.new('RGBA', (96, 16))
    if path and os.path.exists(path):
        f = Image.open(path).convert('RGBA')
        fw, fh = f.width // 4, f.height // 4
        # PokeWilds order: side (left) x2, down x2, up x2.  Follower rows: down, left, right, up.
        picks = [(1, 0), (1, 2), (0, 0), (0, 2), (3, 0), (3, 2)]
        for i, (row, col) in enumerate(picks):
            fr = f.crop((col * fw, row * fh, (col + 1) * fw, (row + 1) * fh))
            sheet.alpha_composite(fit(fr, 16), (i * 16, 0))
    else:
        small = fit(front, 16)
        for i in range(6):
            sheet.alpha_composite(small.transpose(Image.FLIP_LEFT_RIGHT) if i in (1, 3, 5) else small, (i * 16, 0))
    return sheet

added = []
for n in missing:
    s = species[n]; p = pokemon[n]; key = sid(n)
    st = stats[n]
    ts = [t for _, t in sorted(ptypes[n])]
    kids = children.get(n, [])
    front_src = os.path.join(FRONTS, f'{n}.png')
    front = Image.open(front_src) if os.path.exists(front_src) else Image.new('RGBA', (96, 96))
    base = chain_base(n)
    cry_from = next((have[m] for m in [int(s['evolves_from_species_id'] or 0), base] if m in have), None)
    entry = {
        'id': key, 'name': s['identifier'].upper().replace('-', ' '), 'dex': n, 'dex_entry': '',
        'weight_kg': int(p['weight']) / 10.0, 'height_m': int(p['height']) / 10.0,
        'types': ts if len(ts) > 1 else ts * 1,
        'stats': [st[1], st[2], st[3], st[6], st[4], st[5]],
        'catch_rate': int(s['capture_rate']), 'base_exp': int(p['base_experience'] or 100),
        'growth_rate': GROWTH.get(s['growth_rate_id'], 'GROWTH_MEDIUM_FAST'),
        'special': [], 'forced_off': [], 'fully_evolved': not kids,
        'evolutions': [evo_entry(k) for k in kids],
        'learnset': [{'level': max(1, l), 'move': m} for l, m in sorted(learn[n])],
        'base_forms': [{'species': sid(base), 'weight': 100}],
        'spawn_biomes': ['NONE'] if s['is_legendary'] == '1' or s['is_mythical'] == '1' else ['TYPE'],
        'aggressive_biomes': [], 'disguise_tile': '', 'habitats': [], 'harvest': [],
        'habitat_tokens': ['TYPE'], 'harvest_tokens': ['TYPE'],
        'gender_ratio': GENDER.get(s['gender_rate'], 'GENDER_F50'),
        'egg_groups': ['EGG_NONE', 'EGG_NONE'] if s['is_legendary'] == '1' or s['is_mythical'] == '1' else ['EGG_FIELD', 'EGG_FIELD'],
        'egg_cycles': int(s['hatch_counter'] or 20), 'egg_moves': sorted(egg[n]), 'tmhm': sorted(tm[n]),
        'wild_held_items': [], 'base_happiness': int(s['base_happiness'] or 70),
        'overworld_behavior': {'swim_only': key in SWIMMERS, 'flee': False, 'lunge': False, 'aggression': 1,
                               'flip_walk_3': True, 'flip_walk_4': False, 'stationary': False, 'water_offset': 0},
        'growth_ticks': 9000,
        'front': f'res://assets/battle_front_frames/{key}/front.png',
        'back': f'res://assets/original_pokemon/{key}/back.png',
        'overworld': f'res://assets/original_pokemon/{key}/overworld.png',
        'overworld_shiny': f'res://assets/original_pokemon/{key}/overworld-shiny.png',
        'cry': sp[cry_from]['cry'] if cry_from else sp[have[(n % 898) + 1]]['cry'],
    }
    sp[key] = entry
    added.append(key)
    # Older species that evolve into a new one get the link too.
    prev = int(s['evolves_from_species_id'] or 0)
    if prev in have:
        pk = have[prev]
        if not any(e.get('species') == key for e in sp[pk]['evolutions']):
            sp[pk]['evolutions'].append(evo_entry(n))
            sp[pk]['fully_evolved'] = False
    # sprites
    d1 = os.path.join(OUT, 'assets/battle_front_frames', key); os.makedirs(d1, exist_ok=True)
    d2 = os.path.join(OUT, 'assets/original_pokemon', key); os.makedirs(d2, exist_ok=True)
    fit(front, 56).save(os.path.join(d1, 'front.png'))
    fit(front.convert('RGBA').transpose(Image.FLIP_LEFT_RIGHT), 48).save(os.path.join(d2, 'back.png'))
    ow = overworld(n, front)
    ow.save(os.path.join(d2, 'overworld.png')); ow.save(os.path.join(d2, 'overworld-shiny.png'))

# The PokeWilds battle engine only knows the moves in db['moves'] and silently drops the rest.
# Swap each unknown move for the closest known move of the same type (nearest power; status for status).
known = db['moves']
mrow = {r['identifier'].upper().replace('-', '_'): r for r in rows('moves.csv')}
by_type = defaultdict(list)
for k, v in known.items():
    by_type[v.get('type', 'NORMAL')].append(k)
def substitute(move):
    if move in known:
        return move
    r = mrow.get(move)
    if r is None:
        return None
    mtype = types.get(r['type_id'], 'NORMAL')
    power = int(r['power'] or 0)
    pool = by_type.get(mtype, [])
    if power > 0:
        pool = [k for k in pool if int(known[k].get('power', 0)) > 1]
        return min(pool, key=lambda k: abs(int(known[k]['power']) - power)) if pool else None
    pool = [k for k in pool if int(known[k].get('power', 0)) == 0]
    return sorted(pool)[0] if pool else None
mapped_total = 0
for key in added:
    e = sp[key]
    seen = set(); ls = []
    for l in e['learnset']:
        m = substitute(l['move'])
        if m and m not in seen:
            seen.add(m); ls.append({'level': l['level'], 'move': m})
            mapped_total += m != l['move']
    e['learnset'] = ls
    for fld in ('tmhm', 'egg_moves'):
        e[fld] = sorted({m for m in (substitute(x) for x in e[fld]) if m})
print('moves substituted', mapped_total)
db['species_count'] = len(sp)
os.makedirs(os.path.join(OUT, 'data'), exist_ok=True)
json.dump(db, open(os.path.join(OUT, 'data/pokemon_db.json'), 'w', encoding='utf-8'), ensure_ascii=False)
print('added', len(added), added[:5], added[-5:])
