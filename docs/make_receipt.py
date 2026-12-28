"""위젯의 오리가 먹는 영수증 그림 만들기.

    python docs/make_receipt.py      (Pillow 가 필요해요: pip install pillow)

- DuckReceipt      홈 화면용. 살짝 휜 하얀 종이에 남회색 글줄
- DuckReceiptLock  잠금 화면용. 아이폰이 한 가지 색으로 칠하므로 글줄을 줄이고 까만 테두리로 하얀 오리와 나눈다

모양은 사용자가 준 움직이는 그림(2026-12-28)의 영수증을 보고 그렸다.
"""
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw

ASSETS = Path(__file__).resolve().parent.parent / 'Shared' / 'DuckPictures.xcassets'
W, H = 176, 264        # 그림판
LEFT, TOP, WIDE, TALL = 13, 5, 150, 252
BEND = 7               # 종이가 옆으로 휜 정도
S = 6                  # 크게 그렸다가 줄인다
OUT = (132, 198)


def bend(x, y):
    """종이 위의 점 (0...1) 을 휜 자리로"""
    return (LEFT + WIDE * x - BEND * math.sin(math.pi * (y * 1.15 - 0.05))) * S, (TOP + TALL * y) * S


def outline():
    points = [bend(i / 20, 0) for i in range(21)]
    points += [bend(1, i / 40 * 0.955) for i in range(41)]
    teeth = 7
    for i in range(teeth):
        points += [bend(1 - (i + 0.5) / teeth, 1), bend(1 - (i + 1) / teeth, 0.955)]
    points += [bend(0, (1 - i / 40) * 0.955) for i in range(41)]
    return points


def bar(draw, x0, x1, y, thick, color):
    points = [bend(x0 + (x1 - x0) * i / 12, y) for i in range(13)]
    draw.line(points, fill=color, width=round(thick * S), joint='curve')
    r = thick * S / 2
    for x, y in (points[0], points[-1]):
        draw.ellipse([x - r, y - r, x + r, y + r], fill=color)


def save(name, image):
    folder = ASSETS / f'{name}.imageset'
    folder.mkdir(parents=True, exist_ok=True)
    image.resize(OUT, Image.LANCZOS).save(folder / f'{name}.png', optimize=True)
    (folder / 'Contents.json').write_text(json.dumps({
        'images': [{'idiom': 'universal', 'scale': '1x'}, {'idiom': 'universal', 'scale': '2x'},
                   {'filename': f'{name}.png', 'idiom': 'universal', 'scale': '3x'}],
        'info': {'author': 'xcode', 'version': 1}}, indent=2) + '\n', encoding='utf-8', newline='\n')


def paper(top, bottom, rim=None):
    mask = Image.new('L', (W * S, H * S), 0)
    ImageDraw.Draw(mask).polygon(outline(), fill=255)
    fill = Image.new('RGBA', mask.size)
    draw = ImageDraw.Draw(fill)
    for y in range(mask.height):
        k = y / mask.height
        draw.line([(0, y), (mask.width, y)], fill=tuple(round(a + (b - a) * k) for a, b in zip(top, bottom)) + (255,))
    fill.putalpha(mask)
    if rim:
        points = outline()
        ImageDraw.Draw(fill).line(points + points[:2], fill=rim[0], width=round(rim[1] * S), joint='curve')
    return fill


color = paper((250, 251, 252), (223, 228, 232))
draw = ImageDraw.Draw(color)
dark, grey, pale = (62, 79, 95, 255), (122, 138, 150, 255), (184, 193, 200, 255)
bar(draw, 0.24, 0.76, 0.12, 12, dark)
for y, left, right in ((0.26, 0.34, 0.17), (0.36, 0.26, 0.21), (0.46, 0.38, 0.14), (0.56, 0.3, 0.2)):
    bar(draw, 0.16, 0.16 + left, y, 7, grey)
    bar(draw, 0.84 - right, 0.84, y, 7, grey)
bar(draw, 0.16, 0.84, 0.67, 3.5, pale)
bar(draw, 0.16, 0.38, 0.79, 10, dark)
bar(draw, 0.56, 0.84, 0.79, 10, dark)
save('DuckReceipt', color)

black = (0, 0, 0, 255)
lock = paper((255, 255, 255), (255, 255, 255), rim=(black, 10))
draw = ImageDraw.Draw(lock)
bar(draw, 0.24, 0.76, 0.17, 14, black)
for y, right in ((0.35, 0.78), (0.50, 0.62), (0.65, 0.78)):
    bar(draw, 0.22, right, y, 11, black)
save('DuckReceiptLock', lock)
print('ok')
