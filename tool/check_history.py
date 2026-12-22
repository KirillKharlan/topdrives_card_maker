#!/usr/bin/env python3
"""Finds broken (half-written) pictures in history/.   python tool/check_history.py [history] [--repair] [--delete]

--repair puts back a broken picture from <history>_original/ when the backup made by
         cutout_history.py has an intact copy of it.
--delete removes the pictures that are still broken, so that those logos can be downloaded again.
"""
import os, shutil, sys
from PIL import Image

args = [x for x in sys.argv[1:] if not x.startswith('--')]
root = os.path.normpath(args[0] if args else 'history')
bad = []
for folder, _, names in os.walk(root):
    for name in sorted(names):
        if name.lower().endswith(('.png', '.jpg', '.jpeg', '.webp')):
            path = os.path.join(folder, name)
            try:
                with Image.open(path) as im:
                    im.load()
            except Exception:
                bad.append(path)
                print('BROKEN:', path, f'({os.path.getsize(path)} bytes)')
def intact(path):
    try:
        with Image.open(path) as im:
            im.load()
        return True
    except Exception:
        return False


if '--repair' in sys.argv:
    for path in list(bad):
        backup = os.path.join(root + '_original', os.path.relpath(path, root))
        if os.path.isfile(backup) and intact(backup):
            shutil.copy2(backup, path)
            bad.remove(path)
            print('REPAIRED from the backup:', path)
        else:
            print('no intact backup for:', path)
if '--delete' in sys.argv:
    for path in bad:
        os.remove(path)
print(len(bad), 'broken files left' if '--repair' in sys.argv else 'broken files', '(deleted)' if '--delete' in sys.argv and bad else '')
