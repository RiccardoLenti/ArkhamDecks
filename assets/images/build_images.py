import argparse, os, shutil, sqlite3, time, urllib.request
from PIL import Image

DB_PATH    = "../db/app.db"
CACHE_DIR  = ".cache"
ART_DIR    = "art"
THUMB_DIR  = "thumb"
SOURCE     = "https://assets.arkham.build/{bucket}/{code}.webp"
USER_AGENT = "ArkhamDecks/0.1 (card art build script)"

# /optimized carries the FFG watermark on most cards, but not on investigator scans
OPTIMIZED  = "optimized"
THUMBNAILS = "thumbnails"

ART_WIDTH  = 480
THUMB_SIZE = 160
THUMB_ZOOM = 0.62
THUMB_BIAS = 0.10

# (left, top, right, bottom) as fractions of the source
INVESTIGATOR_BOX = (0.030, 0.170, 0.525, 0.975)

THUMB_CROPS = {
    "01001": (.42, .28, .72),
    "02003": (.54, .22, .62),
    "02004": (.42, .17, .62),
    "02005": (.32, .17, .65),
    "03004": (.26, .2, .6),
    "03005": (.56, .25, .6),
    "03006": (.44, .17, .6),
    "05002": (.26, .3, .65),
    "05005": (.64, .27, .6),
    "05006": (.58, .27, .6),
    "06003": (.24, .24, .6),
    "06004": (.4, .17, .6),
    "06005": (.3, .28, .6),
    "07001": (.72, .22, .6),
    "07005": (.37, .18, .6),
    "08001": (.32, .22, .6),
    "08004": (.42, .25, .65),
    "08007": (.43, .27, .6),
    "08010": (.36, .25, .6),
    "08016": (.3, .27, .6),
    "09001": (.5, .22, .6),
    "09004": (.32, .24, .6),
    "09008": (.3, .42, .6),
    "09011": (.56, .25, .65),
    "09015": (.52, .2, .6),
    "09018": (.54, .17, .6),
    "10001": (.6, .2, .6),
    "10004": (.54, .25, .6),
    "10009": (.48, .24, .65),
    "10012": (.38, .2, .6),
    "10015": (.4, .22, .62),
    "10016a": (.4, .22, .62),
    "10016b": (.4, .22, .62),
    "11001": (.54, .25, .6),
    "11007": (.47, .22, .62),
    "11008": (.47, .22, .62),
    "11011": (.77, .25, .42),
    "11014": (.62, .25, .6),
    "11017": (.56, .22, .65),
    "11068b": (.6, .22, .65),
    "12001": (.54, .28, .6),
    "12004": (.52, .22, .62),
    "12007": (.46, .22, .6),
    "12010": (.5, .17, .65),
    "12013": (.72, .2, .6),
    "60101": (.4, .27, .6),
    "60151": (.68, .22, .6),
    "60201": (.5, .27, .65),
    "60251": (.54, .27, .6),
    "60301": (.48, .22, .62),
    "60351": (.36, .17, .65),
    "60401": (.54, .25, .6),
    "60501": (.44, .27, .65),
    "60551": (.52, .22, .65),
    "89001": (.5, .22, .75),
    "90024": (.52, .22, .65),
    "90046": (.3, .19, .65),
    "90049": (.38, .17, .62),
    "90059": (.48, .2, .6),
    "90062": (.46, .25, .62),
    "90078": (.38, .25, .6),
    "90081": (.3, .2, .6),
    "90084": (.48, .2, .7),
    "90087": (.42, .15, .6),
}


def cards():
    conn = sqlite3.connect(DB_PATH)
    rows = conn.execute("SELECT code, type_code FROM cards ORDER BY code").fetchall()
    conn.close()
    return rows


def bucket(type_code):
    return OPTIMIZED if type_code == "investigator" else THUMBNAILS


def cached(code, type_code):
    return os.path.join(CACHE_DIR, bucket(type_code), f"{code}.webp")


def fetch(rows):
    for name in (OPTIMIZED, THUMBNAILS):
        os.makedirs(os.path.join(CACHE_DIR, name), exist_ok=True)
    for i, (code, type_code) in enumerate(rows, 1):
        dest = cached(code, type_code)
        if os.path.exists(dest):
            continue
        request = urllib.request.Request(
            SOURCE.format(bucket=bucket(type_code), code=code),
            headers={"User-Agent": USER_AGENT},
        )
        with urllib.request.urlopen(request, timeout=30) as response:
            data = response.read()
        with open(dest, "wb") as f:
            f.write(data)
        print(f"[{i}/{len(rows)}] {code}", flush=True)
        time.sleep(0.05)


def art_of(code):
    im = Image.open(cached(code, "investigator")).convert("RGB")
    box = INVESTIGATOR_BOX
    w, h = im.size
    return im.crop((int(box[0] * w), int(box[1] * h), int(box[2] * w), int(box[3] * h)))


def to_aspect(im, aspect):
    w, h = im.size
    if w / h > aspect:
        nw = int(h * aspect)
        return im.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
    return im.crop((0, 0, w, int(w / aspect)))


def thumb_of(code, art):
    if code in THUMB_CROPS:
        cx, cy, zoom = THUMB_CROPS[code]
        side = int(min(art.size) * zoom)
        left = max(0, min(art.width - side, int(cx * art.width - side / 2)))
        top = max(0, min(art.height - side, int(cy * art.height - side / 2)))
    else:
        side = int(min(art.size) * THUMB_ZOOM)
        left = (art.width - side) // 2
        top = int((art.height - side) * THUMB_BIAS)
    return art.crop((left, top, left + side, top + side)).resize((THUMB_SIZE, THUMB_SIZE), Image.LANCZOS)


def encode(rows, thumbs_only=False):
    os.makedirs(ART_DIR, exist_ok=True)
    os.makedirs(THUMB_DIR, exist_ok=True)
    for code, type_code in rows:
        if type_code != "investigator":
            if thumbs_only:
                continue
            shutil.copyfile(
                cached(code, type_code), os.path.join(ART_DIR, f"{code}.webp")
            )
            continue

        art = art_of(code)

        thumb_of(code, art).save(os.path.join(THUMB_DIR, f"{code}.webp"), "WEBP", quality=80, method=6)
        if thumbs_only:
            continue

        art = to_aspect(art, 1.0)
        if art.width > ART_WIDTH:
            art = art.resize((ART_WIDTH, int(art.height * ART_WIDTH / art.width)), Image.LANCZOS)

        art.save(os.path.join(ART_DIR, f"{code}.webp"), "WEBP", quality=72, method=6)


parser = argparse.ArgumentParser()
parser.add_argument("--fetch", action="store_true")
parser.add_argument("--encode", action="store_true")
parser.add_argument("--thumbs", action="store_true")
args = parser.parse_args()

rows = cards()
if args.fetch:
    fetch(rows)
if args.encode or args.thumbs:
    encode(rows, args.thumbs)
