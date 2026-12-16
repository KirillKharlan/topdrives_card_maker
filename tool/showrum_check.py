#!/usr/bin/env python3
"""Checks a ShowRUm ZIP (made by the app) against the schemas and limits of the game, like its importer does.

    python tool/showrum_check.py export.zip [more.zip ...]

Needs: pip install jsonschema pillow
The schemas are in tool/showrum/ (card.schema.json, pack.schema.json; README-RU.txt is the document of the game).
"""
import io, json, os, re, sys, zipfile
from jsonschema import Draft202012Validator
from PIL import Image

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'showrum')
CARD = Draft202012Validator(json.load(open(os.path.join(HERE, 'card.schema.json'), encoding='utf-8')))
PACK = Draft202012Validator(json.load(open(os.path.join(HERE, 'pack.schema.json'), encoding='utf-8')))
MIB = 1024 * 1024

def check(path):
    problems, notes = [], []
    size = os.path.getsize(path)
    z = zipfile.ZipFile(path)
    names = z.namelist()
    infos = {i.filename: i for i in z.infolist()}
    if any(i.flag_bits & 1 for i in z.infolist()):
        problems.append('the ZIP is encrypted')
    if any(n.endswith('/') for n in names):
        notes.append('the ZIP has directory entries (allowed, but not needed)')
    if len(names) > 151:
        problems.append(f'{len(names)} files (at most 151)')
    unpacked = sum(i.file_size for i in z.infolist())
    if size > 100 * MIB: problems.append(f'the ZIP is {size / MIB:.1f} MiB (at most 100)')
    if unpacked > 200 * MIB: problems.append(f'{unpacked / MIB:.1f} MiB unpacked (at most 200)')
    roots = [n for n in ('pack.json', 'card.json') if n in names]
    if len(roots) != 1:
        problems.append('the root must have exactly one of pack.json and card.json')
        return problems, notes
    manifests = []
    if roots[0] == 'pack.json':
        pack = json.loads(z.read('pack.json'))
        for e in PACK.iter_errors(pack):
            problems.append(f'pack.json: {e.message}')
        manifests = list(pack.get('cards', []))
        if len(manifests) > 50: problems.append('more than 50 cards in the pack')
        listed = set(manifests)
    else:
        manifests = ['card.json']; listed = {'card.json'}
    used = {roots[0]} | set(manifests)
    seen = set()
    for m in manifests:
        if m not in names:
            problems.append(f'{m} is listed but missing'); continue
        raw = z.read(m)
        if len(raw) > 64 * 1024: problems.append(f'{m}: the manifest is bigger than 64 KiB')
        card = json.loads(raw.decode('utf-8'))
        for e in CARD.iter_errors(card):
            problems.append(f"{m}: {'/'.join(map(str, e.path)) or '(card)'}: {e.message}")
        key = (card.get('source'), card.get('externalId'))
        if key in seen: problems.append(f'{m}: the id {key} is used twice')
        seen.add(key)
        folder = m.rsplit('/', 1)[0] + '/' if '/' in m else ''
        card_bytes = len(raw)
        for field in ('photo', 'logo'):
            rel = card.get('assets', {}).get(field)
            if not rel: continue
            p = folder + rel
            used.add(p)
            if p not in names:
                problems.append(f'{m}: {rel} is missing'); continue
            data = z.read(p); card_bytes += len(data)
            try:
                im = Image.open(io.BytesIO(data)); im.load()
            except Exception as e:
                problems.append(f'{m}: {rel} can not be read as a picture ({e})'); continue
            w, h = im.size
            if getattr(im, 'is_animated', False): problems.append(f'{m}: {rel} is animated')
            if im.format == 'JPEG': problems.append(f'{m}: {rel} is a jpg, the importer of the game refuses it')
            if w > 4096 or h > 4096: problems.append(f'{m}: {rel} is {w}x{h}, more than 4096 px')
            if field == 'photo' and (w < 512 or h < 256): problems.append(f'{m}: the photo is {w}x{h}, less than 512x256')
            if field == 'logo' and w != h: problems.append(f'{m}: the logo is {w}x{h}, it must be square')
            if field == 'photo':
                ratio = w / h
                notes.append(f'{m}: photo {w}x{h} ({card["assets"].get("photoType")}), ratio {ratio:.2f}')
        if card_bytes > 20 * MIB: problems.append(f'{m}: {card_bytes / MIB:.1f} MiB unpacked (at most 20)')
    extra = [n for n in names if n not in used and not n.endswith('/')]
    if extra: problems.append('files that nothing refers to: ' + ', '.join(extra))
    notes.append(f'{len(manifests)} car(s), {size / 1024:.0f} KiB, {unpacked / 1024:.0f} KiB unpacked')
    return problems, notes

if __name__ == '__main__':
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    bad = 0
    for path in sys.argv[1:]:
        problems, notes = check(path)
        print(f'{path}: {"OK" if not problems else "PROBLEMS"}')
        for n in notes: print('  -', n)
        for p in problems: print('  !', p)
        bad += bool(problems)
    sys.exit(1 if bad else 0)
