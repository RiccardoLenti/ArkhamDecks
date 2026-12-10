import json
import os
import urllib.request


ROOT = os.path.dirname(__file__)
SOURCE = 'https://raw.githubusercontent.com/Kamalisk/arkhamdb-json-data/master/'
PACKS = {
    'core_ch2': ['core_2026'],
    'investigator_decks_ch2': ['tom', 'car', 'and', 'mar', 'mig'],
    'side_stories': ['blbe'],
}


def fetch(path):
    request = urllib.request.Request(SOURCE + path, headers={'User-Agent': 'ArkhamDecks'})
    with urllib.request.urlopen(request) as response:
        return json.load(response)


def dump(data, path):
    with open(path, 'w', encoding='utf-8') as file:
        json.dump(data, file, indent=4, ensure_ascii=False)
        file.write('\n')


for cycle, packs in PACKS.items():
    os.makedirs(os.path.join(ROOT, 'json', 'cards', cycle), exist_ok=True)
    for pack in packs:
        dump(fetch(f'pack/{cycle}/{pack}.json'), os.path.join(ROOT, 'json', 'cards', cycle, f'{pack}.json'))

wanted = {pack for packs in PACKS.values() for pack in packs}
upstream_packs = fetch('packs.json')
chapters = {pack['code']: pack.get('chapter', 1) for pack in upstream_packs}

packs_path = os.path.join(ROOT, 'json', 'packs.json')
packs = json.load(open(packs_path, encoding='utf-8'))
current = {pack['code'] for pack in packs}
packs += [pack for pack in upstream_packs if pack['code'] in wanted - current]
dump([{**pack, 'chapter': chapters.get(pack['code'], 1)} for pack in packs], packs_path)

cycles_path = os.path.join(ROOT, 'json', 'cycles.json')
cycles = json.load(open(cycles_path, encoding='utf-8'))
current = {cycle['code'] for cycle in cycles}
cycles += [cycle for cycle in fetch('cycles.json') if cycle['code'] in PACKS.keys() - current]
dump(sorted(cycles, key=lambda cycle: cycle['position']), cycles_path)

print(f'Imported {len(wanted)} packs')
