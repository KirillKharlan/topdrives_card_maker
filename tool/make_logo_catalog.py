#!/usr/bin/env python3
"""Builds assets/brand_logos/ (the pictures and catalog.json) for the in-app brand logo catalog.

    python tool/make_logo_catalog.py [--dataset DIR] [--history DIR] [--out assets/brand_logos]

--dataset  a checkout or unzip of github.com/filippofilip95/car-logos-dataset (code and metadata MIT;
           the logos are trademarks of their owners, used here only to identify the brand).
           Without it the zip is downloaded from GitHub.
--history  a folder with OLDER logos of the brands, one picture per version, named
               <slug>_<from>-<to>.png          bmw_1963-1997.png
               <slug>_<from>-.png              bmw_2020-.png        (still in use)
               <slug>_-<to>.png                bmw_-1997.png        (start year not known)
               <slug>_<from>-<to>_<note>.png   bmw_1963-1997_roundel.png
           <slug> is the slug of the brand in the dataset (see assets/brand_logos/catalog.json); an unknown slug
           makes a new brand. png, jpg and webp are fine. The years are the years the logo was introduced and replaced.
Every picture is scaled to fit 256 x 256 and saved as png. Needs Pillow.
"""
import argparse, io, json, os, re, shutil, sys, tempfile, urllib.request, zipfile
from PIL import Image

SIZE = 256
DATASET_ZIP = 'https://codeload.github.com/filippofilip95/car-logos-dataset/zip/refs/heads/master'
HISTORY_RE = re.compile(r'^(?P<slug>[a-z0-9][a-z0-9\-]*)_(?P<from>\d{4})?-(?P<to>\d{4})?(?:_(?P<note>.+))?$')

def fit(img):
    img = img.convert('RGBA')
    img.thumbnail((SIZE, SIZE), Image.LANCZOS)
    return img

def save_png(img, path):
    img = fit(img)
    # logos are flat colours: a 256-colour palette (with transparency) is a quarter of the size
    img.quantize(colors=256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE).save(path, 'PNG', optimize=True)

def get_dataset(path):
    if path:
        return path
    tmp = tempfile.mkdtemp()
    print('downloading the dataset ...')
    with urllib.request.urlopen(DATASET_ZIP) as r:
        zipfile.ZipFile(io.BytesIO(r.read())).extractall(tmp)
    return os.path.join(tmp, os.listdir(tmp)[0])

def version_key(v):
    # dated versions by their start (or end) year, versions without any date at the end
    if v['from'] is not None: return (0, v['from'])
    if v['to'] is not None: return (0, v['to'] - 1)
    return (1, 0)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--dataset'); ap.add_argument('--history'); ap.add_argument('--out', default='assets/brand_logos')
    a = ap.parse_args()
    ds = get_dataset(a.dataset)
    data = json.load(open(os.path.join(ds, 'logos', 'data.json'), encoding='utf-8'))
    if os.path.isdir(a.out): shutil.rmtree(a.out)
    os.makedirs(a.out)
    brands = {}
    for b in data:
        slug = b['slug']
        src = os.path.join(ds, 'logos', 'thumb', slug + '.png')
        if not os.path.exists(src):
            print('no picture for', slug); continue
        save_png(Image.open(src), os.path.join(a.out, slug + '.png'))
        brands[slug] = {'slug': slug, 'name': b['name'], 'country': b.get('country') or '', 'founded': b.get('founded'),
                        'versions': [{'file': slug + '.png', 'from': None, 'to': None, 'note': ''}]}
    added = 0
    if a.history:
        # pictures may lie in the folder itself or in subfolders (one per brand)
        found = sorted(os.path.join(d, n) for d, _, names in os.walk(a.history) for n in names)
        for path in found:
            fn = os.path.basename(path)
            stem, ext = os.path.splitext(fn)
            if ext.lower() not in ('.png', '.jpg', '.jpeg', '.webp'): continue
            m = HISTORY_RE.match(stem.lower())
            if not m: print('skipped (name does not fit <slug>_<from>-<to>):', fn); continue
            slug = m['slug']; f = int(m['from']) if m['from'] else None; t = int(m['to']) if m['to'] else None
            if f and t and f > t: print('skipped (from is after to):', fn); continue
            if slug not in brands:
                brands[slug] = {'slug': slug, 'name': slug.replace('-', ' ').title(), 'country': '', 'founded': None, 'versions': []}
            name = f"{slug}__{f or ''}-{t or ''}" + (f"_{re.sub(r'[^a-z0-9]+', '-', m['note'])}" if m['note'] else '') + '.png'
            try:
                save_png(Image.open(path), os.path.join(a.out, name))
            except Exception as e:  # a half-downloaded file
                print('BROKEN, skipped:', path, '-', e)
                continue
            brands[slug]['versions'].append({'file': name, 'from': f, 'to': t, 'note': (m['note'] or '').replace('-', ' ').replace('_', ' ')})
            added += 1
    out = []
    for b in sorted(brands.values(), key=lambda b: b['name'].lower()):
        b['versions'].sort(key=version_key)
        out.append(b)
    json.dump({'version': 1, 'brands': out}, open(os.path.join(a.out, 'catalog.json'), 'w', encoding='utf-8'),
              ensure_ascii=False, separators=(',', ':'))
    size = sum(os.path.getsize(os.path.join(a.out, f)) for f in os.listdir(a.out))
    print(f'{len(out)} brands, {sum(len(b["versions"]) for b in out)} pictures ({added} from the history folder), {size // 1024} KB')

if __name__ == '__main__':
    main()
