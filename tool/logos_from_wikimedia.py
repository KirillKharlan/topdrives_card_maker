#!/usr/bin/env python3
"""Collects older brand logos from Wikidata and Wikimedia Commons.

    pip install Pillow
    python tool/logos_from_wikimedia.py bmw audi lada      (or --all)
    python tool/make_logo_catalog.py --history history/

Brand slugs are those of assets/brand_logos/catalog.json. Writes history/<slug>/<slug>_<from>-<to>.png
(<slug>_-_<n>.png when the years are unknown) and history/report.csv with the source and licence.
"""
import argparse, csv, io, json, os, re, time, urllib.error, urllib.parse, urllib.request
from PIL import Image
from logos_from_1000logos import save_png, trim

DATA = 'https://raw.githubusercontent.com/filippofilip95/car-logos-dataset/master/logos/data.json'
WIKIDATA = 'https://www.wikidata.org/w/api.php'
COMMONS = 'https://commons.wikimedia.org/w/api.php'
AGENT = 'TopDrivesCardMaker-logos/1.0 (personal project; python urllib)'
YEARS = re.compile(r'(?<!\d)((?:18|19|20)\d\d)(?:\s*[–—_-]\s*((?:18|19|20)\d\d|present|today))?(?!\d)', re.I)


def fetch(url):
    for attempt in range(4):
        try:
            request = urllib.request.Request(url, headers={'User-Agent': AGENT})
            with urllib.request.urlopen(request, timeout=30) as r:
                data = r.read()
            time.sleep(1)
            return data
        except urllib.error.HTTPError as e:
            if e.code not in (429, 503) or attempt == 3:
                raise
            time.sleep(20 * (attempt + 1))


def api(base, **params):
    params.update(format='json', formatversion=2)
    return json.loads(fetch(base + '?' + urllib.parse.urlencode(params)))


def year(claim, prop):
    try:
        return int(claim['qualifiers'][prop][0]['datavalue']['value']['time'][1:5])
    except (KeyError, IndexError):
        return None


def entity_of(brand):
    if brand.get('wikidataId'):
        return brand['wikidataId']
    hits = api(WIKIDATA, action='wbsearchentities', search=brand['name'], language='en', limit=7)['search']
    car = re.compile(r'car|auto|vehicle|motor|marque', re.I)
    return next((h['id'] for h in hits if car.search(h.get('description', ''))), None)


def candidates(qid, name):
    """{Commons file name: (from, to)} from the logo property and the logo categories."""
    claims = api(WIKIDATA, action='wbgetentities', ids=qid, props='claims')['entities'][qid].get('claims', {})
    files = {}
    for c in claims.get('P154', []):
        value = c['mainsnak'].get('datavalue', {}).get('value')
        if value:
            files[value.replace('_', ' ')] = (year(c, 'P580'), year(c, 'P582'))
    official = set(files)  # the Wikidata logo property needs no filtering
    categories = {f'{name} logos', f'Logos of {name}'}
    for c in claims.get('P373', []):
        own = c['mainsnak'].get('datavalue', {}).get('value')
        if own:
            categories |= {f'{own} logos', f'Logos of {own}'}
            subs = api(COMMONS, action='query', list='categorymembers', cmtitle=f'Category:{own}',
                       cmtype='subcat', cmlimit=100)['query']['categorymembers']
            categories |= {s['title'].split(':', 1)[1] for s in subs if 'logo' in s['title'].lower()}
    for category in sorted(categories):
        members = api(COMMONS, action='query', list='categorymembers', cmtitle=f'Category:{category}',
                      cmtype='file', cmlimit=60)['query']['categorymembers']
        for m in members:
            title = m['title'].split(':', 1)[1]
            if not re.search(r'\.(svg|png|jpe?g|webp)$', title, re.I):
                continue
            y = YEARS.search(title)
            end = y.group(2) if y else None
            files.setdefault(title, (int(y.group(1)), int(end) if end and end.isdigit() else None) if y else (None, None))
    return {t: y for t, y in files.items() if t in official or looks_like_logo(t, name)}, official


# subsidiaries, awards, photos of cars and collages: not a logo of the brand itself
STOP = re.compile(r'bkk|award|card|korea|sport|racing|dienst|history|museum|motor ?show|iaa|flickr|dealer|'
                  r'building|factory|badge|schriftzug|interior|steering|wheel|grill|bank|stadium|cup| at | on ', re.I)


def plain(text):
    return re.sub(r'[^a-z0-9]', '', text.lower())


def looks_like_logo(title, brand):
    """By the name only, so that photos are not even downloaded."""
    stem, ext = os.path.splitext(title)
    first = plain(re.split(r'[\s\-]', brand)[0])
    # the name has to begin with the brand (numbers and "logo" before it are fine)
    if not re.sub(r'^(\d|logo|old|new)+', '', plain(stem)).startswith(first):
        return False
    # the brand itself is taken out first, so that "Cupra" is not stopped by "cup"
    if STOP.search(re.sub(re.escape(brand), ' ', stem, flags=re.I)):
        return False
    if ext.lower() == '.svg':
        return True
    if re.fullmatch(plain(brand) + r'((19|20)\d\d)?', plain(stem)):  # Audi.png, Audi1920.jpg
        return True
    return bool(re.search(r'logo|emblem', stem, re.I))


def plain_background(img):
    """Transparent, or one colour along almost the whole edge (a photo is not)."""
    img = img.convert('RGBA')
    img.thumbnail((200, 200))
    w, h = img.size
    px = img.load()
    edge = [px[x, y] for x in range(w) for y in (0, h - 1)] + [px[x, y] for y in range(h) for x in (0, w - 1)]
    if sum(p[3] < 16 for p in edge) > len(edge) * 0.5:
        return True
    base = max(set(edge), key=edge.count)
    return sum(max(abs(p[i] - base[i]) for i in range(3)) < 24 for p in edge) > len(edge) * 0.85


def picture(title):
    pages = api(COMMONS, action='query', titles=f'File:{title}', prop='imageinfo',
                iiprop='url|extmetadata', iiurlwidth=512)['query']['pages']
    info = pages[0]['imageinfo'][0]
    licence = info.get('extmetadata', {}).get('LicenseShortName', {}).get('value', '')
    data = fetch(info.get('thumburl') or info['url'])  # an SVG comes back as a PNG thumbnail
    return Image.open(io.BytesIO(data)), info.get('descriptionurl', ''), licence


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('brands', nargs='*')
    ap.add_argument('--all', action='store_true')
    ap.add_argument('--out', default='history')
    ap.add_argument('--cutout', action='store_true', help='also make the one-colour background transparent (check the result)')
    a = ap.parse_args()
    known = {b['slug']: b for b in json.loads(fetch(DATA))}
    slugs = list(known) if a.all else a.brands
    if not slugs:
        ap.error('name some brands, for example: bmw audi (or --all)')
    os.makedirs(a.out, exist_ok=True)
    report = os.path.join(a.out, 'report.csv')
    new = not os.path.exists(report)
    with open(report, 'a', newline='', encoding='utf-8-sig' if new else 'utf-8') as f:
        rows = csv.writer(f)
        if new:
            rows.writerow(['brand', 'file', 'commons name', 'page', 'licence', 'status'])
        for slug in slugs:
            try:
                brand = known.get(slug)
                qid = entity_of(brand) if brand else None
                if not qid:
                    rows.writerow([slug, '', '', '', '', 'brand or Wikidata item not found'])
                    print(slug, '- not found')
                    continue
                files, official = candidates(qid, brand['name'])
            except Exception as e:
                rows.writerow([slug, '', '', '', '', f'FAILED: {e}'])
                print(slug, '- failed:', e)
                continue
            used, saved = set(), 0
            for title, (start, end) in sorted(files.items(), key=lambda kv: (kv[1][0] or 9999, kv[0])):
                stem = f"{slug}_{start or ''}-{end or ''}"
                name, n = stem if start or end else f'{stem}_1', 2
                while name in used:
                    name, n = f'{stem}_{n}', n + 1
                try:
                    img, page, licence = picture(title)
                    if title not in official and not title.lower().endswith('.svg') and not plain_background(img):
                        rows.writerow([slug, '', title, page, licence, 'skipped: looks like a photo'])
                        continue
                    folder = os.path.join(a.out, slug)
                    os.makedirs(folder, exist_ok=True)
                    save_png(trim(img, a.cutout), os.path.join(folder, name + '.png'))
                    used.add(name)
                    saved += 1
                    rows.writerow([slug, name + '.png', title, page, licence, 'ok'])
                except Exception as e:
                    rows.writerow([slug, '', title, '', '', f'FAILED: {e}'])
            f.flush()
            print(f'{slug}: {saved} logos')


if __name__ == '__main__':
    main()
