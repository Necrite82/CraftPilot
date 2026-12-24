"""Build Data/Catalog/Places.lua: where a recipe has to be made (anvil, tanning rack, moonwell, ...).

    python3 tools/catalog/build_places.py --inputs DIR --classicdb FILE.sql.gz [--out Data/Catalog]

The client says which "spell focus" a recipe needs (SpellCastingRequirements, SpellFocusObject). Many of them are camp
features a player sets up; an item of the same name in the camp's range of items is that feature. For the ones that
stand in the world CMaNGOS classic-db knows the game objects of a focus, QuestieDB where they are. A place next to
NPCs of one faction only counts for that faction. The blueprint of a camp station drops from a boss (QuestieDB); the way
into that dungeon is AllTheThings'.
"""
import argparse
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
import gzip  # noqa: E402
import tarfile  # noqa: E402
import sources  # noqa: E402
from sources import import_trainers, num  # noqa: E402

CAMP_ITEMS = range(279938, 279991)
ALIAS = {'Alchemy Laboratory': 'Alchemy Lab'}
WORLD = (1, 3, 883)                    # anvil, forge, moonwell: worth a list of places
# In a dungeon: an NPC of that dungeon leads to its entrance.
DUNGEON = {623: 9156, 543: 9156, 1362: 15990}
SPELL_FOCUS = '8'
NEAR = 4                               # map units around a place whose NPCs decide the faction


def focus_objects(sql_gz):
    """{game object: focus} from classic-db's gameobject_template."""
    text = gzip.decompress(Path(sql_gz).read_bytes()).decode('utf-8', 'replace')
    m = re.search(r'CREATE TABLE `gameobject_template` \((.*?)\n\)', text, re.S)
    columns = [line.split()[0].strip('`') for line in m.group(1).splitlines() if line.strip().startswith('`')]
    out = {}
    for line in text.splitlines():
        if line.startswith('INSERT INTO `gameobject_template`'):
            for values in import_trainers.sql_rows(line[line.index('VALUES') + 6:]):
                row = dict(zip(columns, values))
                if str(row['type']) == SPELL_FOCUS:
                    out[int(row['entry'])] = int(row['data0'])
    return out


def spawns(questie, kind, eid, field):
    value = questie.entity(kind, eid).get(field)
    for area, coords in (value.items() if isinstance(value, dict) else ()):
        if area in questie.zones:
            for c in coords:
                if isinstance(c, (list, tuple)) and len(c) >= 2 and c[0] > 0 and c[1] > 0:
                    yield area, float(c[0]), float(c[1])


def places(questie, objects):
    people = {}
    for npc in questie.ids('Npc'):
        side = questie.npc_side(npc)
        if side in ('A', 'H'):
            for area, x, y in spawns(questie, 'Npc', npc, 7):
                people.setdefault(area, []).append((x, y, side))

    def side_of(area, x, y):
        near = {s for px, py, s in people.get(area, ()) if (px - x) ** 2 + (py - y) ** 2 <= NEAR ** 2}
        return near.pop() if len(near) == 1 else None

    names = {}
    for eid, focus in objects.items():
        if focus in WORLD and questie.has('Object', eid):
            names.setdefault(questie.entity('Object', eid).get(1), focus)
    out = {}
    for eid in questie.ids('Object'):
        name = questie.entity('Object', eid).get(1)
        # objects new in Forever are not in classic-db: known by their name
        focus = objects.get(eid) or (eid > 400000 and (names.get(name) or name == "Blacksmith's Anvil" and 1))
        if focus not in WORLD:
            continue
        for area, x, y in spawns(questie, 'Object', eid, 4):
            ui = questie.zones[area][0]
            if ui <= 0 or 'dungeon' in questie.zones[area][1].lower():
                continue
            rows = out.setdefault(focus, {}).setdefault(ui, [])
            if all((x - r[0]) ** 2 + (y - r[1]) ** 2 > 4 for r in rows):    # one entry for a smithy with three anvils
                rows.append((round(x, 1), round(y, 1), side_of(area, x, y)))
    return out


def entrances(att_tar):
    """{dungeon name: (UiMapID, x, y)} of the entrances in the open world, from AllTheThings' dungeon files."""
    texts, out = {}, {}
    with tarfile.open(att_tar) as tar:
        for member in tar:
            if member.name.startswith('dungeons & raids/') or member.name.endswith('constants/maps.lua'):
                texts[member.name] = tar.extractfile(member).read().decode('utf-8', 'replace')
    maps = {}
    for name, text in texts.items():
        if name.endswith('constants/maps.lua'):
            maps = {m[0]: int(m[1]) for m in re.findall(r'^\s*(\w+) = (\d+);', text, re.M)}
    for text in texts.values():
        root = re.search(r'instanceroot\(\d+, \{\s*-- ([^\n]+)', text)
        where = root and re.search(r'coord = \{ ([\d.]+), ([\d.]+), MAP\.(\w+) \}', text[root.end():root.end() + 1500])
        if where and 1411 <= maps.get(where[3], 0) <= 1458:
            out[root[1].strip()] = (maps[where[3]], float(where[1]), float(where[2]))
    return out


def boss(questie, areas, ways, npc):
    area = questie.npc(npc, 'zoneID') or 0
    # classic-db names Blackrock Depths by a sub-area without a name of its own
    zone = areas.get(area) or areas.get(area - 1) or ''
    text = f'boss = "{questie.npc(npc, "name")}", area = {area if areas.get(area) else area - 1}, zone = "{zone}"'
    if zone in ways:
        text += ', map = %d, x = %g, y = %g' % ways[zone]
    return text


HEADER = '''-- Where recipes have to be made. GENERATED by tools/catalog/build_places.py - do not edit by hand.
-- recipes = { [recipe] = kind of place }: the Forever client's own tables. kinds: name; camp = the camp item that
-- provides it, its blueprint drops from boss; near = an NPC of the dungeon it stands in; area, zone = that dungeon,
-- map, x, y = the way in (AllTheThings, MIT). spots = { [kind] = { [UiMapID] = { { x, y, side }, .. } } }:
-- game objects of CMaNGOS classic-db (GPL-3.0) at the positions of QuestieDB (GPL-3.0); side = only for that faction.
local _, CP = ...
CP.PLACES = {
'''


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--inputs', required=True)
    ap.add_argument('--classicdb', required=True)
    ap.add_argument('--out', default=str(ROOT / 'Data' / 'Catalog'))
    args = ap.parse_args()
    if not (Path(args.inputs) / 'SpellFocusObject.csv.gz').exists():
        print('No SpellFocusObject table in the inputs yet: Places.lua stays as it is')
        return
    client = sources.ClientTables(args.inputs)
    questie = sources.load_questiedb(args.inputs)
    out = Path(args.out)
    known = set()
    for path in out.glob('*.lua'):
        if path.name not in ('Camp.lua', 'Places.lua'):
            known |= {int(m) for m in re.findall(r'^    \[(\d+)\] = \{ name = "[^\n]*?mats = ',
                                                path.read_text(encoding='utf-8'), re.M)}
    recipes = {int(r['SpellID']): num(r['RequiresSpellFocus']) for r in client.rows('SpellCastingRequirements')
               if num(r['RequiresSpellFocus']) and int(r['SpellID']) in known}
    used = set(recipes.values())
    names = {int(r['ID']): r['Name_lang'] for r in client.rows('SpellFocusObject') if int(r['ID']) in used}
    items = client.by_id('ItemSparse')
    camp = {ALIAS.get(items[i]['Display_lang'], items[i]['Display_lang']): i for i in CAMP_ITEMS if i in items}

    areas = {int(r['ID']): r['AreaName_lang'] for r in client.rows('AreaTable')}
    ways = entrances(Path(args.inputs) / 'att-forever.tar.gz')
    blueprints = {r['Display_lang']: i for i, r in items.items() if r['Display_lang'].startswith('Blueprint: ')}
    lines = [HEADER, '  kinds = {\n']
    for kind in sorted(used):
        extra = f', camp = {camp[names[kind]]}' if names[kind] in camp else ''
        if kind in DUNGEON:
            extra += f', near = {DUNGEON[kind]}, ' + boss(questie, areas, ways, DUNGEON[kind])
        elif names[kind] in camp:
            drops = questie.item(blueprints.get('Blueprint: ' + items[camp[names[kind]]]['Display_lang'], 0), 'npcDrops')
            if drops:
                extra += ', ' + boss(questie, areas, ways, drops[0])
        lines.append(f'    [{kind}] = {{ name = "{names[kind]}"{extra} }},\n')
    lines.append('  },\n  recipes = {\n')
    for kind in sorted(used):
        spells = [f'[{s}]={kind}' for s in sorted(recipes) if recipes[s] == kind]
        for i in range(0, len(spells), 10):
            lines.append('    ' + ', '.join(spells[i:i + 10]) + ',\n')
    lines.append('  },\n  spots = {\n')
    spots = places(questie, focus_objects(args.classicdb))
    for kind in sorted(spots):
        lines.append(f'    [{kind}] = {{\n')
        for ui in sorted(spots[kind]):
            rows = ', '.join('{ %g, %g%s }' % (x, y, f', "{side}"' if side else '') for x, y, side in spots[kind][ui])
            lines.append(f'      [{ui}] = {{ {rows} }},\n')
        lines.append('    },\n')
    lines.append('  },\n}\n')
    (out / 'Places.lua').write_text(''.join(lines), encoding='utf-8', newline='\n')
    print(f'Places.lua: {len(recipes)} recipes, {len(used)} kinds, '
          + ', '.join(f'{names[k]} {sum(map(len, v.values()))}' for k, v in sorted(spots.items())))


if __name__ == '__main__':
    main()
