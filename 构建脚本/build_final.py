#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
构建流程（自研）：
  1) 从 cn_10.25.ttf 把 ASCII 0x20-0x7E 的 glyf/hmtx/gvar 换成 latin_小米150.ttf 的
  2) 轴改 150..330..700：base 烘焙 + 两端 tuple，写 avar（扫描实测标定）
输出 build/fused.ttf / build/final.ttf / build/build_report.md
"""
import os, sys, copy, time, statistics
from fontTools.ttLib import TTFont, newTable
from fontTools.ttLib.tables._g_l_y_f import GlyphCoordinates
from fontTools.ttLib.tables.TupleVariation import TupleVariation
from fontTools.ttLib.tables._f_v_a_r import NamedInstance
from PIL import Image, ImageDraw, ImageFont
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.dirname(HERE)
SRC = os.path.join(BASE, 'src')
BLD = os.path.join(BASE, 'build')
CN = os.path.join(SRC, 'cn_10.25.ttf')
LA = os.path.join(SRC, 'latin_小米150.ttf')
FUSED = os.path.join(BLD, 'fused.ttf')
FINAL = os.path.join(BLD, 'final.ttf')

WEIGHTS = [150, 200, 250, 305, 330, 380, 450, 520, 630, 700]
CHARS = '国中永的壹'
PX = 200
NEW_MIN, NEW_DEF, NEW_MAX = 150.0, 330.0, 700.0
S_MAX = (843.75 - 400.0) / 500.0   # 新 t'=+1 对应旧轴原始位置 w≈843.75

def ink(fontpath, w=None, chars=CHARS, px=PX):
    f = ImageFont.truetype(fontpath, px)
    if w is not None:
        f.set_variation_by_axes([float(w)])
    tot = 0
    for ch in chars:
        im = Image.new('L', (px*2, px*2), 0)
        ImageDraw.Draw(im).text((px//2, px//4), ch, font=f, fill=255)
        tot += int((np.asarray(im) > 127).sum())
    return tot

def t_norm(w):
    """新轴标准化：w -> t' in [-1,1]"""
    if w < NEW_DEF:
        return (w - NEW_DEF) / (NEW_DEF - NEW_MIN)
    return (w - NEW_DEF) / (NEW_MAX - NEW_DEF)

def w_of_t(t):
    return NEW_DEF + t*(NEW_DEF - NEW_MIN) if t < 0 else NEW_DEF + t*(NEW_MAX - NEW_DEF)

# ---------------------------------------------------------------- step 1 fused
def step_fused():
    t0 = time.time()
    cn = TTFont(CN)
    la = TTFont(LA)
    ccn = cn.getBestCmap(); cla = la.getBestCmap()
    gcn = cn['glyf']; gla = la['glyf']
    hcn = cn['hmtx'].metrics; hla = la['hmtx'].metrics
    vcn = cn['vmtx'].metrics if 'vmtx' in cn else None
    vla = la['vmtx'].metrics if 'vmtx' in la else None
    gv_cn = cn['gvar'].variations; gv_la = la['gvar'].variations
    n = 0; miss = 0; ascii_names = []
    for cp in range(0x20, 0x7F):
        gn_cn = ccn.get(cp); gn_la = cla.get(cp)
        if not gn_cn or not gn_la:
            miss += 1; continue
        gcn[gn_cn] = copy.deepcopy(gla[gn_la])
        hcn[gn_cn] = hla[gn_la]
        if vcn is not None and vla is not None:
            vcn[gn_cn] = vla[gn_la]
        if gn_la in gv_la:
            gv_cn[gn_cn] = copy.deepcopy(gv_la[gn_la])
        n += 1
        ascii_names.append(gn_cn)
    cn.save(FUSED)
    cn.close(); la.close()
    with open(os.path.join(BLD, 'ascii_glyphs.txt'), 'w', encoding='utf-8') as fp:
        fp.write('\n'.join(ascii_names))
    print('fused saved %.1fs graft=%d miss=%d' % (time.time()-t0, n, miss), flush=True)
    return n, miss

# ---------------------------------------------------------------- helpers for rebake
def to_arr(coords, m):
    out = np.zeros((m, 2), dtype=np.float64)
    if hasattr(coords, 'items'):
        for k, v in coords.items():
            if k < m and v is not None:
                out[k] = v
    else:
        for k, v in enumerate(coords):
            if k >= m:
                break
            if v is not None:
                out[k] = v
    return out

def analyse(a_bake):
    """在 fused 上做 base 烘焙 + 写两端 tuple + fvar + instances（不写 avar）"""
    t0 = time.time()
    f = TTFont(FUSED, recalcBBoxes=False)
    glyf = f['glyf']
    hmtx = f['hmtx'].metrics
    var = f['gvar'].variations
    Dn_by_name = {}
    ascii_set = set()
    ap = os.path.join(BLD, 'ascii_glyphs.txt')
    if os.path.isfile(ap):
        with open(ap, encoding='utf-8') as fp:
            ascii_set = set(x for x in fp.read().split('\n') if x)
    for gname in f.getGlyphOrder():
        gl = glyf[gname]
        if gl.numberOfContours == 0:
            continue
        if gname in ascii_set:
            # 拉丁/数字来自 小米150：轴已是 150/330/700 默认 330，原样保留 base 与 tuple
            continue
        vlist = var.get(gname)
        if not vlist:
            continue
        n = len(gl.coordinates)
        m = n + 4
        Dn = Dp = None
        adv = hmtx.get(gname, (gl.xMax if hasattr(gl,'xMax') else 0, 0))[0]
        pts = [[q[0], q[1]] for q in gl.coordinates]
        orig_coords = pts + [[0, 0], [adv, 0], [0, 0], [adv, 0]]
        for tv in vlist:
            try:
                if len(tv.coordinates) == len(orig_coords) and any(c is None for c in tv.coordinates):
                    tv.calcInferredDeltas(orig_coords, gl.endPtsOfContours)
            except Exception as e:
                print('infer warn', gname, len(tv.coordinates), len(orig_coords), e)
            axes = tv.axes
            if isinstance(axes, dict):
                peak = axes['wght'][0] if isinstance(axes['wght'], tuple) else axes['wght']
            else:
                peak = axes[0][0] if axes else 0
            arr = to_arr(tv.coordinates, m)
            if peak < 0:
                Dn = arr
            else:
                Dp = arr
        if Dn is None: Dn = np.zeros((m, 2))
        if Dp is None: Dp = np.zeros((m, 2))
        base = np.array([[q[0], q[1]] for q in gl.coordinates], dtype=np.float64)
        newbase = np.round(base + a_bake*Dn[:n]).astype(np.int64)
        gl.coordinates = GlyphCoordinates(newbase.tolist())
        try: gl.recalcBounds(glyf)
        except Exception: pass
        neg = np.zeros((m, 2)); neg[:n] = (1.0 - a_bake) * Dn[:n]
        pos = np.zeros((m, 2)); pos[:n] = S_MAX * Dp[:n] - a_bake * Dn[:n]
        tvs = []
        if neg.any():
            tvs.append(TupleVariation({'wght': (-1.0, -1.0, 0.0)}, GlyphCoordinates(np.round(neg).astype(np.int64).tolist())))
        if pos.any():
            tvs.append(TupleVariation({'wght': (0.0, 1.0, 1.0)}, GlyphCoordinates(np.round(pos).astype(np.int64).tolist())))
        var[gname] = tvs
    ax = f['fvar'].axes[0]
    ax.minValue = NEW_MIN; ax.defaultValue = NEW_DEF; ax.maxValue = NEW_MAX
    f['OS/2'].usWeightClass = 330
    # instances 10
    nm = f['name']
    insts = []
    nid = 300
    for w in WEIGHTS:
        nm.setName('Wght %d' % w, nid, 3, 1, 0x409)
        nm.setName('Wght %d' % w, nid, 1, 0, 0)
        ni = NamedInstance()
        ni.coordinates = {'wght': float(w)}
        ni.subfamilyNameID = nid
        ni.postscriptNameID = 0xFFFF
        insts.append(ni)
        nid += 1
    f['fvar'].instances = insts
    # identity avar（先写恒等点，后续按实测改）
    av = newTable('avar')
    av.segments = {'wght': {-1.0: -1.0, -0.5: -0.5, 0.0: 0.0, 0.5: 0.5, 1.0: 1.0}}
    f['avar'] = av
    # 度量
    h = f['head']; hh = f['hhea']; o = f['OS/2']
    h.unitsPerEm = 1000
    hh.ascent = 1044; hh.descent = -282; hh.lineGap = 0
    o.sTypoAscender = 890; o.sTypoDescender = -110; o.sTypoLineGap = 326
    o.usWinAscent = 1044; o.usWinDescent = 282
    o.fsSelection = 64
    h.yMin = -269; h.yMax = 1023
    # name -> MiSansVF
    def setn(v, i):
        for rec in list(nm.names):
            if rec.nameID == i:
                nm.names.remove(rec)
        nm.setName(v, i, 3, 1, 0x409)
        nm.setName(v, i, 1, 0, 0)
    setn('MiSans', 1)
    setn('Regular', 2)
    setn('MiSans VF Regular', 3)
    setn('MiSans VF Regular', 4)
    setn('MiSansVF', 6)
    f.save(FINAL)
    f.close()
    print('built final %.1fs (a_bake=%.5f)' % (time.time()-t0, a_bake), flush=True)

def set_avar(points):
    """points: dict input_t -> output_t, 必含 -1,0,1"""
    f = TTFont(FINAL, recalcBBoxes=False)
    av = newTable('avar')
    av.segments = {'wght': dict(points)}
    f['avar'] = av
    # 重新固定 head 度量（save 会重算 bbox）
    h = f['head']
    h.yMin = -269; h.yMax = 1023
    f.save(FINAL)
    f.close()
    print('avar updated', sorted(points.items()), flush=True)

def main():
    os.makedirs(BLD, exist_ok=True)
    step_fused()
    # 测量 cn（fused）墨量与目标
    tgt = {w: ink(LA, w) for w in WEIGHTS}
    print('target ink', tgt, flush=True)
    # 在 fused 上，原始轴 100..400..900：以旧 w 扫描找 s(a) 使墨量=target330
    def ink_fused_w(w):
        return ink(FUSED, w)
    # 二分找旧 w 使 ink == tgt[330]
    lo, hi = 100.0, 400.0
    for _ in range(14):
        mid = (lo+hi)/2
        if ink_fused_w(mid) > tgt[330]:
            hi = mid
        else:
            lo = mid
    w_a = (lo+hi)/2
    a_bake = (400.0 - w_a)/300.0 if w_a < 400 else -(w_a - 400.0)/500.0
    print('a_bake w=%.1f (ink=%d target=%d)' % (w_a, ink_fused_w(w_a), tgt[330]), flush=True)
    analyse(a_bake)
    # 现在 final 上扫描 t' -> ink，得到 t'(v)
    # 新轴 150..330..700
    scan = []
    for i in range(-100, 101, 5):
        tt = i/100.0
        w = w_of_t(tt)
        v = ink(FINAL, w)
        scan.append((tt, w, v))
    # 对每个目标 v 找 t'（线性插值）
    pts = {-1.0: -1.0, 0.0: 0.0, 1.0: 1.0}
    ok_all = True
    rows = []
    for w in WEIGHTS:
        tv = t_norm(w)
        want = tgt[w]
        if w == 330:
            pts[0.0] = 0.0
            rows.append((w, tv, 0.0, want, scan_ink(scan, 0.0)))
            continue
        found = None
        s = sorted(scan, key=lambda x: x[0])
        for i in range(len(s)-1):
            a1, b1 = s[i][2], s[i+1][2]
            if (a1 - want) * (b1 - want) <= 0 and a1 != b1:
                f0 = (want - a1)/(b1 - a1)
                tt = s[i][0] + f0*(s[i+1][0]-s[i][0])
                found = tt
                break
        if found is None:
            ok_all = False
            print('NO CROSS for', w, 'want', want, 'range', s[0][2], s[-1][2], flush=True)
            continue
        pts[tv] = found
        rows.append((w, tv, found, want, want))
    print('avar points', {k: round(v, 4) for k, v in pts.items()}, flush=True)
    set_avar(pts)
    # 验收
    lines = []
    real = {w: ink(FINAL, w) for w in WEIGHTS}
    dflt = ink(FINAL, None)
    for w in WEIGHTS:
        d = (real[w]-tgt[w])*100.0/tgt[w]
        lines.append((w, tgt[w], real[w], d))
        print('  w=%-4d target=%6d real=%6d dev=%+6.2f%%' % (w, tgt[w], real[w], d), flush=True)
    dd = (dflt - tgt[330])*100.0/tgt[330]
    print('  default(no coords) real=%d target=%d dev=%+0.2f%%' % (dflt, tgt[330], dd), flush=True)
    # 报告
    with open(os.path.join(BLD, 'build_report.md'), 'w', encoding='utf-8') as fp:
        fp.write('# final.ttf 构建报告（自研脚本 build_final.py）\n\n')
        fp.write('- 源：中文 cn_10.25.ttf（48,744 glyph，fvar 100/400/900）+ ASCII 0x20-0x7E 移植自 latin_小米150.ttf\n')
        fp.write('- 输出：build/final.ttf（fvar wght 150/330/700，usWeightClass 330，instances 10 档）\n')
        fp.write('- a_bake=%.5f（旧轴 w=%.1f，ink=%d = 目标 330 档 %d）\n' % (a_bake, w_a, ink_fused_w(w_a), tgt[330]))
        fp.write('- S_MAX=%.4f（新 t=+1 对应旧轴 w≈843.75）\n\n' % S_MAX)
        fp.write('## avar\n\n')
        for k in sorted(pts):
            fp.write('- %.4f -> %.4f\n' % (k, pts[k]))
        fp.write('\n## 墨量（%s, %dpx）\n\n| 权重 | 目标(小米150) | 实测 | 偏差 |\n|---|---|---|---|\n' % (CHARS, PX))
        for w, tg, rl, d in lines:
            fp.write('| %d | %d | %d | %+0.2f%% |\n' % (w, tg, rl, d))
        fp.write('\n默认档（无坐标）：实测 %d，目标 %d，偏差 %+0.2f%%\n' % (dflt, tgt[330], dd))
    print('DONE', flush=True)

def scan_ink(scan, t):
    for tt, w, v in scan:
        if abs(tt - t) < 1e-6:
            return v
    return 0

if __name__ == '__main__':
    main()
