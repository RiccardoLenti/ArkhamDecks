import sqlite3, json, os, glob, re, time, unicodedata

def card_uses(text):
    match = re.search(r"Uses \(([^)]*)\)", text or "")
    if match is None:
        return None

    words = [w for w in match.group(1).split() if re.fullmatch(r"[a-z]+", w)]
    if not words:
        return None

    return "charges" if words[0] == "charge" else words[0]


def search_name(card):
    name = " ".join(filter(None, [card.get("name"), card.get("subname")])).lower()
    plain = "".join(c for c in unicodedata.normalize("NFKD", name) if not unicodedata.combining(c))

    return name if plain == name else f"{name} {plain}"


def deck_requirements_string(requirements):
    if requirements is None:
        return None

    parts = []

    if requirements.get("size") is not None:
        parts.append(f"size:{requirements['size']}")

    for alternates in requirements.get("card", {}).values():
        parts.append("card:" + ":".join(alternates.values()))

    for random in requirements.get("random", []):
        parts.append(f"random:{random['target']}:{random['value']}")

    return ", ".join(parts)


DB_PATH = "app.db"
SCHEMA_PATH = "schema.sql"
JSON_DIR = "json"
PATCHES_PATH = "patches.json"
def json_or_none(value):
    return None if value is None else json.dumps(value)


CYCLE_NAMES = {
    "investigator": "Investigator Decks",
    "investigator_decks_ch2": "Investigator Decks (2026)",
}

if os.path.exists(DB_PATH):
    os.remove(DB_PATH)

conn = sqlite3.connect(DB_PATH)
cur = conn.cursor()



with open(SCHEMA_PATH, "r", encoding="utf-8") as f:
    cur.executescript(f.read())

for path in glob.glob(os.path.join(JSON_DIR, "cards", "**/*.json"), recursive=True):
    with open(path, "r", encoding="utf-8") as f:
        cards = json.load(f)
        for card in cards:
            dup = card.get('duplicate_of')
            if dup is not None:
                cur.execute("""
                    INSERT INTO printings (
                        code, canonical_code, pack_code, quantity, position    
                    ) VALUES (?, ?, ?, ?, ?)
                """, (
                    card.get('code'),
                    card.get('duplicate_of'),
                    card.get('pack_code'),
                    card.get('quantity'),
                    card.get('position'))
                )

                continue


            # if we're here then it's not a duplicate
            cur.execute("""
                INSERT INTO cards (
                    code, name, subname, type_code, subtype_code, faction_code, faction2_code,
                    faction3_code, traits, tags, uses, text, flavor, cost, health,
                    sanity, enemy_fight, enemy_evade, enemy_damage, enemy_horror,
                    xp, slot, bonded_to, hidden, skill_intellect, skill_combat,
                    skill_agility, skill_willpower, skill_wild, deck_requirements, deck_options,
                    back_text, back_flavor, restrictions, is_unique, customization_text, deck_limit,
                    exceptional, permanent, alternate_of, victory, search_name, myriad, exile,
                    customization_change, customization_options
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?,
                          ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, (
                card.get("code"),
                card.get("name"),
                card.get("subname"),
                card.get("type_code"),
                card.get("subtype_code"),
                card.get("faction_code"),
                card.get("faction2_code"),
                card.get("faction3_code"),
                card.get("traits"),
                card.get("tags"),
                card_uses(card.get("text")),
                card.get("text"),
                card.get("flavor"),
                card.get("cost"),
                card.get("health"),
                card.get("sanity"),
                card.get("enemy_fight"),
                card.get("enemy_evade"),
                card.get("enemy_damage"),
                card.get("enemy_horror"),
                card.get("xp"),
                card.get("slot"),
                card.get("bonded_to"),
                1 if card.get("hidden") else 0,
                card.get("skill_intellect"),
                card.get("skill_combat"),
                card.get("skill_agility"),
                card.get("skill_willpower"),
                card.get("skill_wild"),
                card.get("deck_requirements"),
                json.dumps(card.get("deck_options")) if card.get("deck_options") is not None else None,
                card.get("back_text"),
                card.get("back_flavor"),
                card.get("restrictions"),
                1 if card.get("is_unique") else 0,
                card.get("customization_text"),
                card.get("deck_limit"),
                1 if card.get("exceptional") else 0,
                1 if card.get("permanent") else 0,
                card.get("alternate_of"),
                card.get("victory"),
                search_name(card),
                1 if "Myriad." in (card.get("text") or "") else 0,
                1 if card.get("exile") else 0,
                card.get("customization_change"),
                json_or_none(card.get("customization_options")),
            ))

            cur.execute("""
                INSERT INTO printings (
                    code, canonical_code, pack_code, quantity, position
                ) VALUES (?, ?, ?, ?, ?)
                """, (
                card.get("code"),
                card.get("code"),
                card.get("pack_code"),
                card.get("quantity"),
                card.get("position"))
            )

cycles_path = os.path.join(JSON_DIR, "cycles.json")
if os.path.exists(cycles_path):
    with open(cycles_path, "r", encoding="utf-8") as f:
        cycles = json.load(f)
        for cycle in cycles:
            cur.execute("""
                INSERT INTO cycles (code, name)
                VALUES (?, ?)
            """, (cycle.get("code"), CYCLE_NAMES.get(cycle.get("code"), cycle.get("name"))))
else:
    print("WARNING: cycles.json not found!")

packs_path = os.path.join(JSON_DIR, "packs.json")
if os.path.exists(packs_path):
    with open(packs_path, "r", encoding="utf-8") as f:
        packs = json.load(f)
        for pack in packs: 
            cur.execute("""
                INSERT INTO packs (code, cycle_code, name, chapter)
                VALUES (?, ?, ?, ?)
            """, (pack.get("code"), pack.get("cycle_code"), pack.get("name"), pack.get("chapter", 1)))

taboos_path = os.path.join(JSON_DIR, "taboos.json")
if os.path.exists(taboos_path):
    with open(taboos_path, 'r', encoding="utf-8") as f:
        taboos = json.load(f)
        for taboo_list in taboos:
            taboo_code = taboo_list.get("code")
            cur.execute("INSERT INTO taboos (code, date_start) VALUES (?, ?)",
                        (taboo_code, taboo_list.get("date_start")))
            for card in taboo_list.get("cards"):
                try:
                    cur.execute("""
                            INSERT INTO taboo_cards(taboo_list, code, xp, text,
                                                    replacement_text, deck_limit,
                                                    exceptional, replacement_back_text,
                                                    deck_options, deck_requirements,
                                                    customization_text, customization_change,
                                                    customization_options)
                            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                            (taboo_code, card.get("code"), card.get("xp"),
                             card.get("text"), card.get("replacement_text"),
                             card.get("deck_limit"),
                             None if card.get("exceptional") is None
                                 else (1 if card.get("exceptional") else 0),
                             card.get("replacement_back_text"),
                             json.dumps(card.get("deck_options"))
                                 if card.get("deck_options") is not None else None,
                             deck_requirements_string(card.get("deck_requirements")),
                             card.get("customization_text"),
                             card.get("customization_change"),
                             json_or_none(card.get("customization_options"))))
                except:
                    print(f"{taboo_code=} | {card.get('code')=}")

if os.path.exists(PATCHES_PATH):
    with open(PATCHES_PATH, "r", encoding="utf-8") as f:
        for patch in json.load(f):
            code = patch.pop("code")
            for column, value in patch.items():
                cur.execute(
                    f"UPDATE cards SET {column} = ? WHERE code = ?",
                    (json.dumps(value) if isinstance(value, (list, dict)) else value, code),
                )

cur.execute(f"PRAGMA user_version = {int(time.time())}")

conn.commit()
conn.close()
