#!/usr/bin/env python3
"""Puts the pictures saved by cutout_history.py back.   python tool/restore_history.py [history]

Copies <history>_original/ over <history>/ (the same sub-folders) and leaves everything else alone.
"""
import os, shutil, sys

root = os.path.normpath(sys.argv[1] if len(sys.argv) > 1 else 'history')
backup = root + '_original'
if not os.path.isdir(backup):
    sys.exit(f'No folder {backup}: nothing to restore.')
restored = 0
for folder, _, names in os.walk(backup):
    for name in names:
        source = os.path.join(folder, name)
        target = os.path.join(root, os.path.relpath(source, backup))
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copy2(source, target)
        restored += 1
print(restored, 'pictures restored from', backup)
