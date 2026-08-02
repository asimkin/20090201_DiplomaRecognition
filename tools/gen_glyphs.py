#!/usr/bin/env python3
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT = os.path.join(ROOT, 'RoadNumbers2.0.ttf')
OUT = os.path.join(ROOT, 'src', 'ImgGlyphsFontData.inc')
CHARSET = '1234567890ABCEHKMOPTXY'
EM = 96  # Delphi Font.Size=72pt -> 72*96/72 = 96px @ 96dpi
# RoadNumbers2.0.ttf has hhea ascender=498 while digit cap-top=641 units,
# so PIL (which anchors by the ascender) places digit tops ~(641-498)/1000*EM
# px ABOVE the anchor. CANVAS/MARGIN must leave >= (641-498)/1000*EM + pad
# above the anchor, otherwise the top of every digit (incl. the '7' bar) is
# clipped. Use generous canvas/margin and crop by ink bbox.
CANVAS = 2 * EM
MARGIN = EM // 2

font = ImageFont.truetype(FONT, EM)
glyphs = []
for ch in CHARSET:
    img = Image.new('L', (CANVAS, CANVAS), 255)
    d = ImageDraw.Draw(img)
    d.text((MARGIN, MARGIN), ch, font=font, fill=0)
    a = np.array(img)
    ys, xs = np.where(a < 255)
    assert len(ys) > 0, f'no ink for {ch}'
    top, bottom = int(ys.min()), int(ys.max())
    left, right = int(xs.min()), int(xs.max())
    crop = a[top:bottom + 1, left:right + 1]
    glyphs.append((ch, crop))
    print(f'{ch}: H={crop.shape[0]} W={crop.shape[1]} max={crop.max()}')

maxsz = max(int(g[1].shape[0]) * int(g[1].shape[1]) for g in glyphs)
print('max H*W =', maxsz)
assert maxsz <= 16384

with open(OUT, 'w') as f:
    f.write('// Данные глифов, отрендеренных из RoadNumbers2.0.ttf (72pt/96px em),\n')
    f.write('// сведённые к прямоугольнику чернил (фон 255).\n')
    f.write('// Сгенерировано: gen_glyphs.py. Не редактировать вручную.\n')
    f.write('type\n')
    f.write('  TFontGlyph = record\n')
    f.write('    Symbol: Char;\n')
    f.write('    H: Word;\n')
    f.write('    W: Word;\n')
    f.write(f'    Data: array[0..{maxsz - 1}] of Byte;\n')
    f.write('  end;\n\n')
    f.write('const\n')
    f.write(f'  cFontGlyphCount = {len(glyphs)};\n')
    f.write('  cFontGlyphs: array[0..cFontGlyphCount - 1] of TFontGlyph = (\n')
    for idx, (ch, g) in enumerate(glyphs):
        h, w = g.shape
        f.write(f'    (Symbol: {ch!r}; H: {h}; W: {w}; Data: (\n')
        flat = g.reshape(-1)
        padded = np.full(maxsz, 255, dtype=np.uint8)
        padded[:len(flat)] = flat
        vals = [str(int(v)) for v in padded]
        lines = [', '.join(vals[i:i + 16]) for i in range(0, len(vals), 16)]
        for li, line in enumerate(lines):
            suffix = ',' if li < len(lines) - 1 else ''
            f.write('      ' + line + suffix + '\n')
        f.write('    )),\n' if idx < len(glyphs) - 1 else '    ))\n')
    f.write('  );\n')

print('written', OUT)
