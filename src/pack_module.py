#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""打包 09_新模块 -> dist/kaixiang_font_v1.0.0.zip（自研打包脚本）"""
import os, zipfile, hashlib, sys, time

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MOD = os.path.join(BASE, 'module')
BLD = os.path.join(BASE, 'build')
DIST = os.path.join(BASE, 'dist')
OUT = os.path.join(DIST, 'kaixiang_font_v1.0.0.zip')

FONT_SC = os.path.join(BLD, 'final.ttf')
FONT_LATIN = os.path.join(BLD, 'MiSansLatinVF.ttf')

def add(z, arc, path, mode):
    zi = zipfile.ZipInfo(arc, date_time=time.localtime(os.path.getmtime(path))[:6])
    zi.external_attr = (mode & 0xFFFF) << 16
    zi.compress_type = zipfile.ZIP_DEFLATED
    with open(path, 'rb') as f:
        z.writestr(zi, f.read())

def main():
    for p in (FONT_SC, FONT_LATIN):
        if not os.path.isfile(p):
            print('MISSING', p); return 1
    os.makedirs(DIST, exist_ok=True)
    if os.path.exists(OUT): os.remove(OUT)
    n = 0
    with zipfile.ZipFile(OUT, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for root, dirs, files in os.walk(MOD):
            dirs.sort(); files.sort()
            for fn in files:
                p = os.path.join(root, fn)
                arc = os.path.relpath(p, MOD).replace(os.sep, '/')
                mode = 0o755 if (arc.endswith('.sh') or 'update-binary' in arc) else 0o644
                add(z, arc, p, mode); n += 1
        add(z, 'assets/MiSansVF.ttf', FONT_SC, 0o644); n += 1
        add(z, 'assets/MiSansLatinVF.ttf', FONT_LATIN, 0o644); n += 1
    h = hashlib.sha256()
    with open(OUT, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''): h.update(b)
    print('entries', n)
    print('size', os.path.getsize(OUT))
    print('sha256', h.hexdigest())
    return 0

if __name__ == '__main__':
    sys.exit(main())
