# -*- coding: utf-8 -*-
"""墨量测量（PIL ImageFont，无 freetype-py）：统计渲染后 L 图 >127 像素数。"""
import numpy as np
from PIL import Image, ImageDraw, ImageFont

DEFAULT_CHARS = '国中永的壹'
PX = 200


def ink_glyph(font, ch, px=PX):
    img = Image.new('L', (px * 2, px * 2), 0)
    ImageDraw.Draw(img).text((px // 2, px // 4), ch, font=font, fill=255)
    return int((np.asarray(img) > 127).sum())


def ink_at(font, chars=DEFAULT_CHARS, px=PX):
    return sum(ink_glyph(font, ch, px) for ch in chars)


def ink(path, w=None, chars=DEFAULT_CHARS, px=PX):
    f = ImageFont.truetype(path, px)
    if w is not None:
        f.set_variation_by_axes([float(w)])
    return ink_at(f, chars, px)
