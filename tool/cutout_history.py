#!/usr/bin/env python3
"""Makes the background of the logos in history/ transparent, in place.

    python tool/cutout_history.py [history] [--holes]

The originals are copied to <history>_original/ first (outside history/, so the catalog build
does not see them).  Pictures that are already transparent or are photos are left alone.
--holes also clears enclosed areas of the background colour (inside the Audi rings, but also
white letters).
"""
import os, shutil, sys
from PIL import Image
from logos_from_1000logos import remove_background, save_png, trim

args = [x for x in sys.argv[1:] if not x.startswith('--')]
root = os.path.normpath(args[0] if args else 'history')
holes = '--holes' in sys.argv
changed = 0
broken = []
for folder, _, names in os.walk(root):
    for name in sorted(names):
        if not name.lower().endswith('.png'):
            continue
        path = os.path.join(folder, name)
        try:
            img = Image.open(path).convert('RGBA')
        except Exception as e:  # a half-downloaded file must not stop the rest
            broken.append(path)
            print('BROKEN, skipped:', path, '-', e)
            continue
        out = remove_background(img, holes)
        if out.getchannel('A').getbbox() is None:
            continue  # all of it was background: not a logo
        if out.getchannel('A').getextrema()[0] == img.getchannel('A').getextrema()[0]:
            continue  # nothing was cut out
        backup = os.path.join(root + '_original', os.path.relpath(path, root))
        os.makedirs(os.path.dirname(backup), exist_ok=True)
        if not os.path.exists(backup):
            shutil.copy2(path, backup)
        save_png(trim(out, cutout=False), path)
        changed += 1
print(changed, 'pictures made transparent')
if broken:
    print(len(broken), 'broken files: delete them and download those logos again')
