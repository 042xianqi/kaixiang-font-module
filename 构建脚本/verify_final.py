#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""独立验证 final.ttf + MiSansLatinVF.ttf（刷入前硬门槛）"""
import os, sys, hashlib
from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw, ImageFont
import statistics

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BLD = os.path.join(BASE, 'build')
SRC = os.path.join(BASE, 'src')
FIN = os.path.join(BLD, 'final.ttf')
LAT = os.path.join(BLD, 'MiSansLatinVF.ttf')
CN = os.path.join(SRC, 'cn_10.25.ttf')
L150 = os.path.join(SRC, 'latin_小米150.ttf')

WEIGHTS = [150, 200, 250, 305, 330, 380, 450, 520, 630, 700]
CHARS = list('国中永的壹人大学园市通建展时问的工作生活管理信息统据络服质标场')
PASS = []
FAIL = []

def ok(name, cond, detail=''):
    (PASS if cond else FAIL).append((name, detail))
    print(('PASS ' if cond else 'FAIL ') + name + ('  ' + detail if detail else ''))

def inkpath(path, w, ch, px=180):
    f = ImageFont.truetype(path, px)
    if w is not None:
        try: f.set_variation_by_axes([w])
        except Exception: return None
    im = Image.new('L', (px * 2, px * 2), 0)
    ImageDraw.Draw(im).text((px // 2, px // 4), ch, font=f, fill=255)
    a = im.tobytes()
    return sum(1 for b in a if b > 127)

def allglyph(f):
    g = f['glyf']
    n = 0
    for name in f.getGlyphOrder():
        _ = g[name]
        n += 1
    return n

def main():
    ft = TTFont(FIN)
    fl = TTFont(LAT)
    fcn = TTFont(CN, lazy=True)
    f150 = TTFont(L150, lazy=True)

    # 1 结构
    n = allglyph(ft)
    ok('全字形解析', n > 40000, 'glyphs=%d' % n)
    ok('glyph 数 == cn(48744)', n == len(fcn.getGlyphOrder()), '%d vs %d' % (n, len(fcn.getGlyphOrder())))

    # 2 轴 / 实例
    ax = ft['fvar'].axes[0]
    ok('fvar 150/330/700', (ax.minValue, ax.defaultValue, ax.maxValue) == (150.0, 330.0, 700.0), str((ax.minValue, ax.defaultValue, ax.maxValue)))
    inst = [i.coordinates['wght'] for i in ft['fvar'].instances]
    ok('instances 10 档', [float(x) for x in inst] == [float(w) for w in WEIGHTS], str(inst))
    ok('usWeightClass=330', ft['OS/2'].usWeightClass == 330, str(ft['OS/2'].usWeightClass))
    ok('avar 存在', 'avar' in ft, ('segs=%d' % len(ft['avar'].segments['wght'])) if 'avar' in ft else '')

    # 3 name
    nm = ft['name']
    ok('nameID6=MiSansVF', nm.getDebugName(6) == 'MiSansVF', str(nm.getDebugName(6)))
    ok('nameID1=MiSans', nm.getDebugName(1) == 'MiSans', str(nm.getDebugName(1)))
    ok('Latin psname=MiSansLatinVF', fl['name'].getDebugName(6) == 'MiSansLatinVF', str(fl['name'].getDebugName(6)))

    # 4 度量
    h = ft['head']; hh = ft['hhea']; o = ft['OS/2']
    ok('head yMin/yMax -269/1023', (h.yMin, h.yMax) == (-269, 1023), '%d/%d' % (h.yMin, h.yMax))
    ok('hhea 1044/-282/0', (hh.ascent, hh.descent, hh.lineGap) == (1044, -282, 0), '%d/%d/%d' % (hh.ascent, hh.descent, hh.lineGap))
    ok('OS/2 typo/win/fsSel', (o.sTypoAscender, o.sTypoDescender, o.sTypoLineGap, o.usWinAscent, o.usWinDescent, o.fsSelection) == (890, -110, 326, 1044, 282, 64), str((o.sTypoAscender, o.sTypoDescender, o.sTypoLineGap, o.usWinAscent, o.usWinDescent, o.fsSelection)))

    # 5 ASCII 拓扑 ≡ latin_小米150（点/轮廓端点一致）
    cf = ft.getBestCmap(); cl = f150.getBestCmap()
    ccn = fcn.getBestCmap()
    gtf = ft['glyf']; glf = f150['glyf']; gcn = fcn['glyf']
    same = diff = miss = 0
    diffs = []
    for cp in range(0x20, 0x7F):
        g1 = cf.get(cp); g2 = cl.get(cp)
        if not g1 or not g2:
            miss += 1; continue
        a = gtf[g1]; b = glf[g2]
        okk = (a.numberOfContours == b.numberOfContours)
        try:
            if okk and a.numberOfContours > 0:
                okk = (list(a.endPtsOfContours) == list(b.endPtsOfContours))
                okk = okk and len(a.coordinates) == len(b.coordinates)
        except Exception:
            okk = False
        if okk: same += 1
        else:
            diff += 1; diffs.append(chr(cp))
    ok('ASCII 95 码位拓扑 ≡ latin_小米150', diff == 0 and miss == 0, 'same=%d diff=%d miss=%d %s' % (same, diff, miss, ''.join(diffs[:10])))
    changed = 0
    for cp in (ord('A'), ord('1'), ord('g'), ord('0'), ord('@')):
        g1 = cf.get(cp); g0 = ccn.get(cp)
        if g1 and g0:
            c1 = [tuple(x) for x in gtf[g1].coordinates]
            c0 = [tuple(x) for x in gcn[g0].coordinates]
            if c1 != c0: changed += 1
    ok('ASCII 字形来自小米150（≠cn 原字形）', changed >= 4, 'changed=%d/5' % changed)

    # 6 中文拓扑 ≡ cn 10.25（base 坐标已烘焙）
    csame = cdiff = 0
    for ch in '国中永的壹你好':
        g1 = cf.get(ord(ch)); g2 = ccn.get(ord(ch))
        if not g1 or not g2: continue
        a = gtf[g1]; b = gcn[g2]
        if a.numberOfContours == b.numberOfContours and list(a.endPtsOfContours) == list(b.endPtsOfContours) and len(a.coordinates) == len(b.coordinates):
            csame += 1
        else:
            cdiff += 1
    ok('中文拓扑 ≡ cn 10.25（7 字抽查）', cdiff == 0, 'same=%d diff=%d' % (csame, cdiff))


    # 7 墨量对比（vs 小米150 基准）
    rows = []
    bad = []
    for w in WEIGHTS:
        ds = []
        for ch in CHARS:
            a = inkpath(L150, min(w, 700), ch)
            b = inkpath(FIN, w, ch)
            if not a or not b: continue
            ds.append((b - a) * 100.0 / a)
        if not ds: continue
        mean = sum(ds) / len(ds)
        med = statistics.median(ds)
        mad = sum(abs(x) for x in ds) / len(ds)
        rows.append((w, mean, med, mad))
        print('  w=%-4d mean=%+6.2f%% median=%+6.2f%% MAD=%5.2f%%' % (w, mean, med, mad))
        if w >= 300 and mad > 2.0: bad.append(w)
    ok('墨量 300-700 档 MAD ≤ 2%', not bad, '超标: %s' % bad)
    # 默认档（无坐标）
    ddef = []
    for ch in CHARS:
        a = inkpath(L150, None, ch)   # latin 默认 330
        b = inkpath(FIN, None, ch)    # final 默认 330
        if not a or not b: continue
        ddef.append((b - a) * 100.0 / a)
    mad_def = sum(abs(x) for x in ddef) / len(ddef) if ddef else 999
    ok('默认档(无坐标) MAD ≤ 2%', mad_def <= 2.0, 'MAD=%.2f%% mean=%+.2f%%' % (mad_def, sum(ddef)/len(ddef)))

    # 8 报告
    with open(os.path.join(BLD, 'verify_report.md'), 'w', encoding='utf-8') as fp:
        fp.write('# final.ttf 独立验证报告\n\n')
        fp.write('- final.ttf: %d B  sha256=%s\n' % (os.path.getsize(FIN), hashlib.sha256(open(FIN,'rb').read()).hexdigest()))
        fp.write('- MiSansLatinVF.ttf: %d B  sha256=%s\n\n' % (os.path.getsize(LAT), hashlib.sha256(open(LAT,'rb').read()).hexdigest()))
        fp.write('## 墨量对比（%d 字样本, 180px, vs 小米150 基准）\n\n' % len(CHARS))
        fp.write('| wght | 平均偏差 | 中位偏差 | MAD |\n|---|---|---|---|\n')
        for w, mean, med, mad in rows:
            fp.write('| %d | %+.2f%% | %+.2f%% | %.2f%% |\n' % (w, mean, med, mad))
        fp.write('\n默认档(无坐标) MAD=%.2f%%\n\n' % mad_def)
        fp.write('## 断言\n\n')
        for nme, det in PASS: fp.write('- PASS %s %s\n' % (nme, det))
        for nme, det in FAIL: fp.write('- FAIL %s %s\n' % (nme, det))
    print('\nPASS %d  FAIL %d' % (len(PASS), len(FAIL)))
    return 0 if not FAIL else 1

if __name__ == '__main__':
    sys.exit(main())
