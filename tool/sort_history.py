#!/usr/bin/env python3
"""Moves history/<slug>_<from>-<to>.png into history/<slug>/.    python tool/sort_history.py [history]"""
import os, sys

root = sys.argv[1] if len(sys.argv) > 1 else 'history'
moved = 0
for name in os.listdir(root):
    path = os.path.join(root, name)
    stem, ext = os.path.splitext(name)
    if not os.path.isfile(path) or ext.lower() not in ('.png', '.jpg', '.jpeg', '.webp') or '_' not in stem:
        continue
    folder = os.path.join(root, stem.split('_')[0].lower())
    os.makedirs(folder, exist_ok=True)
    target = os.path.join(folder, name)
    if os.path.exists(target):
        print('left in place, already there:', name)
        continue
    os.rename(path, target)
    moved += 1
print(moved, 'files moved')
