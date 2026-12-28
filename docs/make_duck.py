"""오리 그림 만들기: docs/duck-stages.webp (사용자가 그린 예산 단계별 오리 네 마리)를 움직일 수 있는 조각으로 나눈다.

    python docs/make_duck.py      (Pillow, numpy, scipy 가 필요해요: pip install pillow numpy scipy)

- DuckCalm…    0~49%    머리, 몸, 팔 둘, 다리 둘, 감은 눈
- DuckFull…    50~79%   머리, 몸, 배를 두드리는 팔, 다리 둘 (걸어가는 쪽을 보게 좌우를 뒤집었다)
- DuckCalmMouth · DuckFullMouth   벌린 입 (머리 위에 겹친다. 위젯에서 영수증을 먹을 때)
- DuckTired…   80~100%  머리(땀은 지우고 따로), 몸, 다리 둘, 큰 땀, 작은 땀
- DuckFaint…   100% 넘음  머리, 몸, 팔, 가까운 발, 먼 다리
- DuckLock…    잠금 화면 위젯용. 아이폰이 한 가지 색으로 칠하므로 명암만 또렷하게 살린 통그림

한 마리의 조각은 모두 크기가 같아서 그대로 겹치면 원래 그림이 된다 (땀만 따로 작은 그림).
네 마리의 축척도 같다. 움직임은 Shared/Duck/DuckMotion.swift 가 계산하고 StandingDuck.swift 가 그린다.
자르는 선의 점은 그림을 2.5배로 키워서 읽은 자리다 (at() 이 원래 자리로 바꾼다).
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.interpolate import splev, splprep

DOCS = Path(__file__).resolve().parent
ASSETS = DOCS.parent / 'Shared' / 'DuckPictures.xcassets'
SCALE = 0.49          # 화면에서 58pt 로 그리므로 3배 화면보다 넉넉하게

sheet = np.asarray(Image.open(DOCS / 'duck-stages.webp').convert('RGBA')).astype(float)
H, W = sheet.shape[:2]
yy, xx = np.mgrid[0:H, 0:W].astype(float)
RGB = sheet[..., :3]
ALPHA = np.clip(sheet[..., 3] / 250, 0, 1)
# 오리 네 마리 밖에 흩어진 희미한 얼룩은 지운다
labels, _ = ndimage.label(ALPHA > 0.15)
sizes = np.bincount(labels.ravel()); sizes[0] = 0
near = ndimage.binary_dilation(np.isin(labels, np.flatnonzero(sizes > 5000)), iterations=2)
ALPHA = ALPHA * near


# ---------------------------------------------------------------- 도구

def at(origin, points):
    return [(origin[0] + x / 2.5, origin[1] + y / 2.5) for x, y in points]


def curve(points, closed=False, count=400):
    x, y = zip(*(points + points[:1] if closed else points))
    spline, _ = splprep([x, y], s=0, per=closed, k=min(3, len(points) - 1))
    return list(zip(*splev(np.linspace(0, 1, count), spline)))


def area(points, soft=0.0):
    """점으로 두른 자리 0...1"""
    s = 4
    image = Image.new('L', (W * s, H * s), 0)
    ImageDraw.Draw(image).polygon([(x * s + s / 2, y * s + s / 2) for x, y in points], fill=255)
    mask = np.asarray(image.resize((W, H), Image.BOX)).astype(float) / 255
    return ndimage.gaussian_filter(mask, soft) if soft else mask


def above(line):
    """선의 위쪽. 선의 양 끝에서 바깥으로는 곧게 나간다"""
    return area([(0, line[0][1])] + line + [(W, line[-1][1]), (W, 0), (0, 0)])


def fill(rgb, hole):
    """구멍을 둘레 색으로 매끄럽게 메운다"""
    rows, columns = np.nonzero(hole)
    box = np.s_[max(rows.min() - 3, 0):rows.max() + 4, max(columns.min() - 3, 0):columns.max() + 4]
    part, inside = rgb[box].copy(), hole[box]
    nearest = ndimage.distance_transform_edt(inside, return_distances=False, return_indices=True)
    part = part[nearest[0], nearest[1]]
    for _ in range(1500):
        mean = (np.roll(part, 1, 0) + np.roll(part, -1, 0) + np.roll(part, 1, 1) + np.roll(part, -1, 1)) / 4
        part[inside] = mean[inside]
    out = rgb.copy(); out[box] = part
    return out


def solid(alpha):
    return alpha > 0.98


def save(name, rgb, alpha, box, flip=False):
    """잘라서 줄이고 앱 그림으로 저장한다. 투명한 곳의 색이 번지지 않게 투명도를 곱한 채로 줄인다"""
    x0, y0, x1, y1 = box
    a, c = alpha[y0:y1, x0:x1].clip(0, 1), rgb[y0:y1, x0:x1]
    size = (round((x1 - x0) * SCALE), round((y1 - y0) * SCALE))
    shrink = lambda p: np.asarray(Image.fromarray(p.astype('float32')).resize(size, Image.LANCZOS))
    small = shrink(a * 255)
    color = np.dstack([shrink(c[..., i].clip(0, 255) * a) for i in range(3)])
    color = np.where(small[..., None] > 0.5, color / np.maximum(small[..., None] / 255, 1e-3), 0).clip(0, 255)
    small = small.clip(0, 255)
    image = Image.fromarray(np.dstack([color, small]).round().astype('uint8'), 'RGBA')
    if flip:
        image = image.transpose(Image.FLIP_LEFT_RIGHT)
    folder = ASSETS / f'{name}.imageset'; folder.mkdir(parents=True, exist_ok=True)
    image.save(folder / f'{name}.png', optimize=True)
    images = [{'idiom': 'universal', 'scale': '1x'}, {'idiom': 'universal', 'scale': '2x'},
              {'filename': f'{name}.png', 'idiom': 'universal', 'scale': '3x'}]
    (folder / 'Contents.json').write_text(
        json.dumps({'images': images, 'info': {'author': 'xcode', 'version': 1}}, indent=2), encoding='utf-8', newline='\n')


KEEP = 4      # 자른 선에서 이만큼은 뒤 조각에도 원래 색을 남겨서 이음새가 안 보이게 한다


def between(belly, spans):
    """배 아래 선에서 다리가 붙은 곳만 자르고, 다리가 없는 곳은 배의 가장자리까지 몸으로 남긴다"""
    xs, ys = [p[0] for p in belly], [p[1] for p in belly]
    away = np.min([np.maximum(np.maximum(x0 - xx[0], xx[0] - x1), 0) for x0, x1 in spans], axis=0)
    line = np.interp(xx[0], xs, ys) + np.clip(away - 3, 0, 6)
    return [(x, line[x]) for x in range(0, W)]


def legs(rgb, alpha, line, middle, spans, depth=26):
    """배 아래의 두 다리. 발을 뗄 때 틈이 안 보이게 배 뒤로 조금 늘린다"""
    color, out = rgb.copy(), alpha * (1 - above(line))
    for x0, x1 in spans:
        for x in range(int(x0), int(x1) + 1):
            y = int(round(line[x][1]))
            color[y - depth:y - KEEP, x] = rgb[y + 5, x]
            out[y - depth:y + 1, x] = np.maximum(out[y - depth:y + 1, x], alpha[y + 3, x])
    return color, out * (xx < middle), out * (xx >= middle)


def across(origin, *pairs):
    return [(origin[0] + a / 2.5, origin[0] + b / 2.5) for a, b in pairs]


def neck(rgb, alpha, chin, depth=26):
    """턱 아래 몸을 머리 뒤로 둥글게 늘린다 (고개를 갸웃할 때 틈이 안 보이게)"""
    color, out = rgb.copy(), alpha.copy()
    (x0, _), (x1, _) = chin[0], chin[-1]
    xs, ys = [p[0] for p in chin], [p[1] for p in chin]
    for x in range(int(x0) + 6, int(x1) - 5):
        y = int(round(np.interp(x, xs, ys)))
        k = 1 - ((x - (x0 + x1) / 2) / ((x1 - x0) / 2 - 6)) ** 2
        top = y - int(4 + depth * max(k, 0) ** 0.5)
        color[top:y - KEEP, x] = rgb[y + 3, x]; out[top:y + 2, x] = np.maximum(out[top:y + 2, x], alpha[y - 2:y + 3, x].max())
    return color, out


def stroke(paths, color, width):
    s = 4
    image = Image.new('L', (W * s, H * s), 0); draw = ImageDraw.Draw(image)
    for points in paths:
        points = [(x * s, y * s) for x, y in points]; r = width * s / 2
        draw.line(points, fill=255, width=int(width * s), joint='curve')
        for x, y in (points[0], points[-1]):
            draw.ellipse([x - r, y - r, x + r, y + r], fill=255)
    return np.asarray(image.resize((W, H), Image.LANCZOS)).astype(float) / 255, np.array(color, float)


# ---------------------------------------------------------------- 0~49% 순둥한 오리

O = (150, 30); BOX = (132, 38, 492, 608)
chin = curve(at(O, [(246, 771), (290, 780), (345, 785), (405, 787), (465, 784), (520, 778), (566, 769)]))
spans = across(O, (212, 368), (442, 600))
belly = between(curve(at(O, [(218, 1203), (262, 1222), (320, 1238), (405, 1247), (490, 1239), (550, 1222), (594, 1203)])), spans)
head = above(chin)
save('DuckCalmHead', RGB, ALPHA * head, BOX)
rest = ALPHA * (1 - head)
torso = rest * above(belly)
# 팔: 안쪽 선은 그림을 따라, 바깥은 넉넉히
inner = {
    'Left': [(247, 768), (254, 800), (252, 850), (244, 900), (249, 940), (255, 975), (250, 1008), (232, 1034), (205, 1048), (178, 1046), (152, 1034)],
    'Right': [(565, 768), (558, 800), (561, 850), (569, 900), (564, 940), (558, 975), (563, 1008), (580, 1034), (607, 1048), (636, 1046), (662, 1034)],
}
outer = {'Left': [(90, 1040), (90, 768)], 'Right': [(722, 1040), (722, 768)]}
# 팔 뒤의 몸: 어깨에서 엉덩이까지 옆선을 새로 잇는다
flank = {
    'Left': [(250, 772), (222, 838), (190, 920), (164, 990), (149, 1046)],
    'Right': [(562, 772), (590, 838), (622, 920), (648, 990), (663, 1046)],
}
body_rgb, body_alpha = RGB.copy(), torso.copy()
for side in ('Left', 'Right'):
    line = curve(at(O, inner[side]))
    shape = area(line + at(O, outer[side]))
    glow = area(line + at(O, outer[side]), soft=2.2)      # 몸에 진 팔 그늘도 팔과 함께 움직인다
    save('DuckCalmArm' + side, RGB, torso * np.maximum(shape, np.clip(glow * 1.6, 0, 1)), BOX)
    grown = ndimage.binary_dilation(shape > 0.02, iterations=5)
    behind = area(curve(at(O, flank[side])) + at(O, [(405, 1046), (405, 772)]))
    rim = grown & (behind > 0.4) & (ndimage.binary_erosion(behind > 0.4, iterations=2) == 0) & (np.abs(xx - at(O, [(405, 0)])[0][0]) > 20)
    body_rgb[rim] = (228, 190, 104)
    body_rgb = fill(body_rgb, grown & ~rim)
    # 팔 아래쪽부터는 엉덩이가 그대로 보인다
    body_alpha = np.where(grown & (yy < at(O, [(0, 1040)])[0][1]), behind, body_alpha)
body_rgb, body_alpha = neck(body_rgb, body_alpha, chin)
save('DuckCalmBody', body_rgb, body_alpha, BOX)
leg_rgb, left, right = legs(RGB, ALPHA, belly, 313, across(O, (228, 362), (448, 584)))
save('DuckCalmLegLeft', leg_rgb, left, BOX); save('DuckCalmLegRight', leg_rgb, right, BOX)
# 감은 눈: 뜬 눈을 메우고 둥근 줄을 긋는다
eyes = at(O, [(286, 446), (526, 446)])
hole = np.zeros((H, W), bool); cover = np.zeros((H, W))
for x, y in eyes:
    distance = np.hypot((xx - x) / 1.0, (yy - y) / 1.06)
    hole |= distance < 20.5; cover = np.maximum(cover, np.clip((25 - distance) / 3, 0, 1))
closed = fill(RGB, hole)
arcs = [[(x + 14.5 * np.cos(q), y + 7 - 13 * np.sin(q)) for q in np.linspace(0.25, np.pi - 0.25, 24)] for x, y in eyes]
ink, color = stroke(arcs, (74, 47, 38), 6.4)
save('DuckCalmBlink', closed * (1 - ink[..., None]) + color * ink[..., None], cover, BOX)

# ---------------------------------------------------------------- 50~79% 배가 볼록한 오리

O = (740, 40); BOX = (740, 38, 1100, 608)
chin = curve(at(O, [(320, 656), (380, 668), (440, 682), (500, 697), (560, 709), (610, 722), (640, 736), (667, 752)]))
spans = across(O, (206, 364), (462, 650))
belly = between(curve(at(O, [(213, 1211), (285, 1231), (360, 1240), (420, 1239), (466, 1228), (520, 1206), (580, 1192), (645, 1183)])), spans)
head = above(chin)
save('DuckFullHead', RGB, ALPHA * head, BOX, flip=True)
torso = ALPHA * (1 - head) * above(belly)
hand = curve(at(O, [(545, 700), (553, 745), (545, 780), (512, 803), (470, 817), (432, 838), (411, 868), (408, 902), (424, 930), (452, 946), (474, 953),
                    (484, 972), (512, 981), (550, 978), (592, 962), (628, 928), (652, 888), (667, 840), (669, 790), (660, 750), (636, 722), (590, 702)]), closed=True)
shape, glow = area(hand), area(hand, soft=4)
save('DuckFullArm', RGB, torso * np.maximum(shape, np.clip(glow * 1.5, 0, 1)), BOX, flip=True)
grown = ndimage.binary_dilation(shape > 0.02, iterations=14) & (torso > 0.02)
body_rgb = fill(RGB, grown & solid(ALPHA))
body_rgb, body_alpha = neck(body_rgb, torso, chin)
save('DuckFullBody', body_rgb, body_alpha, BOX, flip=True)
leg_rgb, left, right = legs(RGB, ALPHA, belly, at(O, [(428, 0)])[0][0], across(O, (222, 358), (474, 638)))
# 뒤집은 뒤의 왼쪽·오른쪽
save('DuckFullLegRight', leg_rgb, left, BOX, flip=True); save('DuckFullLegLeft', leg_rgb, right, BOX, flip=True)

# ---------------------------------------------------------------- 80~100% 힘든 오리

O = (120, 650); BOX = (126, 656, 486, 1226)
chin = curve(at(O, [(268, 737), (340, 748), (410, 754), (480, 756), (550, 753), (620, 746), (692, 736)]))
spans = across(O, (142, 306), (618, 782))
belly = between(curve(at(O, [(148, 1235), (215, 1274), (300, 1306), (385, 1323), (470, 1329), (550, 1323), (625, 1303), (705, 1272), (776, 1235)])), spans)
head = above(chin)
big = curve(at(O, [(247, 243), (252, 270), (249, 305), (243, 335), (228, 357), (207, 364), (188, 354), (176, 330), (180, 300), (199, 278), (226, 260)]), closed=True)
tiny = curve(at(O, [(733, 377), (747, 397), (762, 420), (772, 443), (766, 463), (747, 473), (728, 467), (718, 446), (722, 415), (727, 393)]), closed=True)
clean = RGB.copy(); clean_alpha = ALPHA.copy()
drops = {}
for name, line in (('Big', big), ('Small', tiny)):
    shape = area(line); drops[name] = ALPHA * shape
    grown = ndimage.binary_dilation(shape > 0.02, iterations=6 if name == 'Big' else 3)
    if name == 'Big':       # 땀에 가린 머리 옆선은 위아래 옆선을 부드럽게 잇고, 색은 반대쪽 가장자리에서 가져온다
        rows = np.arange(int(at(O, [(0, 150)])[0][1]), int(at(O, [(0, 470)])[0][1]))
        edge = lambda a: np.array([np.interp(0.5, *(lambda k: ([a[y, k - 1], a[y, k]], [k - 1, k]))(int(np.argmax(a[y] > 0.5)))) for y in rows])
        strip = lambda a: np.where((xx > BOX[0]) & (xx < BOX[2]), a, 0)
        left, right = edge(strip(ALPHA)), W - 1 - edge(strip(ALPHA)[:, ::-1])
        seen = ~grown[rows].any(axis=1) | (rows > at(O, [(0, 372)])[0][1])
        joined = np.polynomial.Polynomial.fit(rows[seen], left[seen], 7)(rows)
        for y, a, b in zip(rows, joined, right):
            if not grown[y].any():
                continue
            inside = xx[y] - a
            for c in range(3):
                color = np.interp(b - np.maximum(inside, 0), xx[y], RGB[y, :, c])
                clean[y] = np.where(grown[y][:, None] & (np.arange(3) == c), color[:, None], clean[y])
            clean_alpha[y] = np.where(grown[y], np.clip(inside + 0.5, 0, 1), clean_alpha[y])
    else:
        clean = fill(clean, grown)
save('DuckTiredHead', clean, clean_alpha * head, BOX)
for name, box in (('Big', (188, 744, 224, 798)), ('Small', (404, 798, 432, 842))):
    save('DuckSweat' + name, RGB, drops[name], box)
torso = ALPHA * (1 - head) * above(belly)
body_rgb, body_alpha = neck(RGB, torso, chin)
save('DuckTiredBody', body_rgb, body_alpha, BOX)
leg_rgb, left, right = legs(RGB, ALPHA, belly, 306, across(O, (158, 282), (644, 768)), depth=22)
save('DuckTiredLegLeft', leg_rgb, left, BOX); save('DuckTiredLegRight', leg_rgb, right, BOX)

# ---------------------------------------------------------------- 벌린 입 (위젯에서 영수증을 먹을 때)

# 다문 부리를 살색으로 메우고, 힘든 오리의 벌린 부리를 머리가 기운 만큼 돌려서 얹는다
wide_open = curve(at((120, 650), [(478, 444), (510, 452), (532, 474), (552, 500), (561, 522), (552, 544), (532, 556), (533, 590), (524, 612), (500, 619),
                                  (478, 617), (456, 619), (432, 611), (424, 590), (425, 556), (408, 552), (397, 528), (404, 500), (424, 474), (446, 452)]), closed=True)
beak, beak_from = area(wide_open), at((120, 650), [(478, 532)])[0]


def mouth(name, box, closed_line, center, scale, turn, flip=False):
    shut = ndimage.binary_dilation(area(curve(closed_line, closed=True)) > 0.02, iterations=5)
    skin = fill(RGB, shut)
    cover = ndimage.gaussian_filter(ndimage.binary_dilation(shut, iterations=2).astype(float), 1.2)
    c, s = np.cos(np.radians(turn)), np.sin(np.radians(turn))
    dx, dy = xx - center[0], yy - center[1]
    u, v = (c * dx + s * dy) / scale[0] + beak_from[0], (-s * dx + c * dy) / scale[1] + beak_from[1]
    take = lambda a: ndimage.map_coordinates(a, [v, u], order=1, mode='constant')
    on = take(beak)[..., None]
    save(name, skin * (1 - on) + np.dstack([take(RGB[..., i]) for i in range(3)]) * on, np.maximum(cover, on[..., 0]) * ALPHA, box, flip=flip)


mouth('DuckCalmMouth', (132, 38, 492, 608),
      at((150, 30), [(405, 478), (440, 490), (470, 515), (499, 552), (490, 578), (468, 588), (440, 616), (405, 630), (370, 616), (342, 588), (320, 578), (311, 552), (340, 515), (370, 490)]),
      at((150, 30), [(405, 566)])[0], (1.16, 1.0), 0)
mouth('DuckFullMouth', (740, 38, 1100, 608),
      at((740, 40), [(445, 407), (478, 422), (500, 455), (518, 488), (508, 510), (478, 516), (452, 536), (415, 540), (384, 526), (370, 495), (352, 470), (350, 448), (372, 430), (410, 414)]),
      at((740, 40), [(434, 482)])[0], (0.98, 0.94), 13, flip=True)

# ---------------------------------------------------------------- 100% 넘어 기절한 오리

O = (640, 820); BOX = (650, 834, 1232, 1100)
face = curve(at(O, [(699, 215), (682, 250), (660, 298), (643, 350), (622, 402), (594, 452), (560, 494), (532, 540), (515, 590), (512, 632), (512, 662)]))
head = area(at(O, [(699, -40), (-20, -40), (-20, 740), (512, 740)]) + face[::-1])
arm_line = curve(at(O, [(560, 491), (600, 483), (645, 500), (698, 533), (742, 566), (766, 604), (764, 648), (742, 676), (700, 684),
                        (690, 694), (650, 696), (596, 684), (548, 658), (517, 624), (510, 588), (522, 545), (541, 512)]), closed=True)
arm, arm_glow = area(arm_line), area(arm_line, soft=2.2)
sole_line = curve(at(O, [(1042, 372), (1044, 345), (1062, 328), (1086, 328), (1105, 340), (1122, 333), (1146, 334), (1163, 352), (1167, 390), (1168, 450),
                         (1167, 505), (1158, 532), (1134, 544), (1108, 536), (1085, 510), (1062, 478), (1036, 447), (1014, 424), (1007, 398), (1020, 376)]), closed=True)
sole, sole_glow = area(sole_line), area(sole_line, soft=2.2)
rump = curve(at(O, [(1222, 300), (1220, 350), (1219, 402), (1222, 440), (1218, 490), (1206, 545), (1182, 600), (1160, 625)]))
trunk = area(at(O, [(1222, -40), (-20, -40), (-20, 740), (1160, 740)]) + rump[::-1])
save('DuckFaintArm', RGB, ALPHA * np.maximum(arm, np.clip(arm_glow * 1.5, 0, 1)), BOX)
save('DuckFaintFoot', RGB, ALPHA * np.maximum(sole, np.clip(sole_glow * 1.4, 0, 1)), BOX)
inside = solid(ALPHA)
plain = fill(RGB, ndimage.binary_dilation(sole > 0.02, iterations=5) & inside)
plain = fill(plain, ndimage.binary_dilation(arm > 0.02, iterations=5) & inside)
# 바닥에 삐져나온 손끝은 머리와 몸에서 뺀다
floor = area(at(O, [(-20, -40), (1500, -40), (1500, 657), (520, 657), (470, 646), (420, 740), (-20, 740)]))
save('DuckFaintHead', plain, ALPHA * head * np.where(xx > at(O, [(440, 0)])[0][0], floor, 1), BOX)
# 몸은 머리 뒤로 조금 늘린다
body_rgb, body_alpha = plain.copy(), ALPHA * trunk * (1 - head) * np.where(xx < at(O, [(800, 0)])[0][0], floor, 1)
behind = area(curve(at(O, [(702, 214), (668, 250), (630, 310), (600, 380), (570, 450), (545, 520), (530, 600), (530, 656)])) + face[::-1])
under = (behind > 0.02) & (body_alpha < 0.5) & inside
source = ndimage.distance_transform_edt(~(solid(body_alpha) & (ndimage.binary_erosion(1 - head > 0.98, iterations=4))), return_distances=False, return_indices=True)
deep = under & (ndimage.distance_transform_edt(head > 0.5) > KEEP)      # 이음새 바로 곁은 원래 색 그대로
body_rgb[deep] = body_rgb[source[0][deep], source[1][deep]]
body_alpha = np.where(under, behind, body_alpha)
save('DuckFaintBody', body_rgb, body_alpha, BOX)
# 먼 다리는 엉덩이 뒤로 조금 늘린다
leg_rgb, leg_alpha = RGB.copy(), ALPHA * (1 - trunk) * (yy < 1068)
for y in range(int(at(O, [(0, 405)])[0][1]), int(at(O, [(0, 590)])[0][1])):
    x = int(np.interp(y, [p[1] for p in rump], [p[0] for p in rump])) + 4
    leg_rgb[y, x - 24:x - 4 - KEEP] = RGB[y, x]; leg_alpha[y, x - 24:x] = np.maximum(leg_alpha[y, x - 24:x], ALPHA[y, x])
save('DuckFaintLeg', leg_rgb, leg_alpha, BOX)

# ---------------------------------------------------------------- 잠금 화면 (한 가지 색)

LOCK = 47 * 3 / 562                 # 가장 큰 아이폰의 원형 위젯에서 오리 키 47pt


def piece(name):
    return Image.open(ASSETS / f'{name}.imageset' / f'{name}.png').convert('RGBA')


def lock(name, parts, drops=()):
    duck = Image.new('RGBA', piece(parts[0]).size)
    for part in parts:
        duck.alpha_composite(piece(part))
    size = [max(1, round(side / SCALE * LOCK)) for side in duck.size]
    a = np.asarray(duck.resize(size, Image.LANCZOS)).astype(float) / 255
    # 밝은 몸은 하얗게, 눈·부리·발은 어둡게
    light = np.clip(((a[..., :3] * [0.2126, 0.7152, 0.0722]).sum(-1) - 0.35) / 0.55, 0, 1) ** 1.6
    cover = a[..., 3]
    for drop, center, scale in drops:
        shape = piece(drop).getchannel('A')
        shape = shape.resize([max(1, round(side / SCALE * LOCK * scale)) for side in shape.size], Image.LANCZOS)
        spot = Image.new('L', size, 0)
        spot.paste(shape, (round(center[0] * LOCK - shape.width / 2), round(center[1] * LOCK - shape.height / 2)))
        spot = np.asarray(spot).astype(float) / 255
        rim = np.clip(ndimage.gaussian_filter(ndimage.grey_dilation(spot, size=(5, 5)), 0.5), 0, 1)
        light = light * (1 - rim * cover) + spot
        light = np.clip(light, 0, 1); cover = np.maximum(cover, spot)
    grey = np.dstack([light] * 3 + [cover])
    folder = ASSETS / f'{name}.imageset'; folder.mkdir(parents=True, exist_ok=True)
    Image.fromarray((np.clip(grey, 0, 1) * 255).round().astype('uint8')).save(folder / f'{name}.png', optimize=True)
    (folder / 'Contents.json').write_text(json.dumps({
        'images': [{'idiom': 'universal', 'scale': '1x'}, {'idiom': 'universal', 'scale': '2x'},
                   {'filename': f'{name}.png', 'idiom': 'universal', 'scale': '3x'}],
        'info': {'author': 'xcode', 'version': 1}}, indent=2) + '\n', encoding='utf-8', newline='\n')


CALM = ['DuckCalm' + part for part in ('LegLeft', 'LegRight', 'Body', 'ArmLeft', 'ArmRight', 'Head')]
FULL = ['DuckFull' + part for part in ('LegLeft', 'LegRight', 'Body', 'Arm', 'Head')]
lock('DuckLockCalm', CALM)
lock('DuckLockCalmOpen', CALM + ['DuckCalmMouth'])
lock('DuckLockFull', FULL)
lock('DuckLockFullOpen', FULL + ['DuckFullMouth'])
lock('DuckLockTired', ['DuckTired' + part for part in ('LegLeft', 'LegRight', 'Body', 'Head')],
     drops=[('DuckSweatBig', (62, 118), 1.5), ('DuckSweatSmall', (302, 172), 1.5)])
lock('DuckLockFaint', ['DuckFaint' + part for part in ('Leg', 'Body', 'Foot', 'Head', 'Arm')])
