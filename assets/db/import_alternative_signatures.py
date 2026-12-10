import glob
import json
import os
import urllib.request


ROOT = os.path.dirname(__file__)
SOURCE = 'https://raw.githubusercontent.com/Kamalisk/arkhamdb-json-data/master/'
API = 'https://api.github.com/repos/Kamalisk/arkhamdb-json-data/contents/'


def fetch(url):
    request = urllib.request.Request(url, headers={'User-Agent': 'ArkhamDecks'})
    with urllib.request.urlopen(request) as response:
        return json.load(response)


requirements = []
for path in glob.glob(os.path.join(ROOT, 'json', 'cards', '**', '*.json'), recursive=True):
    for card in json.load(open(path, encoding='utf-8')):
        requirements.extend(
            code
            for part in (card.get('deck_requirements') or '').split(',')
            if part.strip().startswith('card:')
            for code in part.strip().split(':')[2:]
            if code.startswith(('90', '98'))
        )

pool = [
    card
    for folder in ('parallel', 'promotional')
    for item in fetch(API + 'pack/' + folder)
    if item['name'].endswith('.json') and 'encounter' not in item['name']
    for card in fetch(item['download_url'])
]

parallels = [card for card in pool if card.get('type_code') == 'investigator' and card.get('alternate_of')]
requirements.extend(
    code
    for card in parallels
    for part in (card.get('deck_requirements') or '').split(',')
    if part.strip().startswith('card:')
    for code in part.strip().split(':')[1:]
    if code.startswith(('90', '98'))
)

needed = set(requirements)
cards = {card['code']: card for card in parallels}
for card in pool:
    if card.get('code') in needed:
        cards[card['code']] = card

missing = needed - cards.keys()
if missing:
    raise ValueError(f'Missing alternative signatures: {sorted(missing)}')

output = os.path.join(ROOT, 'json', 'cards', 'alternates.json')
with open(output, 'w', encoding='utf-8') as file:
    json.dump([cards[code] for code in sorted(cards)], file, indent=4, ensure_ascii=False)
    file.write('\n')

for filename, key in (('packs.json', 'pack_code'), ('cycles.json', 'cycle_code')):
    path = os.path.join(ROOT, 'json', filename)
    existing = json.load(open(path, encoding='utf-8'))
    current = {item['code'] for item in existing}
    required = {card[key] for card in cards.values()} if key == 'pack_code' else {
        pack['cycle_code'] for pack in json.load(open(os.path.join(ROOT, 'json', 'packs.json'), encoding='utf-8'))
    }
    additions = [item for item in fetch(SOURCE + filename) if item['code'] in required - current]
    with open(path, 'w', encoding='utf-8') as file:
        json.dump(existing + additions, file, indent=4, ensure_ascii=False)
        file.write('\n')

print(f'Imported {len(cards)} alternative signatures and parallel investigators')
