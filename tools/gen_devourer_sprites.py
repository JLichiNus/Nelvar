"""Генератор спрайтов Пожирателя душ — огненного Странника (GDD §2.3).

Призрак-демон: вместо ног — столб дыма и огня, тело парит над землёй. Костяной
череп с рогами, загнутыми назад; на груди рёбра и душа; правая рука с когтями
вытянута вперёд, левая отведена назад; огонь на плечах и затылке.

В отличие от Вихря (gen_player_sprites.py), модель объёмная: шары и цепочки шаров
в координатах персонажа. Каждый кадр рисуется в VIEWS ракурсах — модель
поворачивается вокруг вертикали и проецируется в вид игры (сверху под углом:
высота не сжимается, глубина по земле — в GROUND_SQUASH раз). Ближнее
закрывает дальнее по z-буферу, свет считается по нормалям шаров, потом всё как у
Вихря: 5-тоновая палитра, крупный пиксель TEXEL = 3 (пиксель спрайта = блок 2x2
дизайн-единиц), контур. Свечение (глаза, рёбра, душа) — точки на поверхности
модели: видны, только если их ничто не закрывает. Огонь рисуется на крупной
сетке поверх, языки клонятся назад от взгляда.

Координаты модели — дизайн-единицы (2 = пиксель спрайта): X — вперёд, Y — вверх
от земли, Z — вправо от персонажа. Ракурс v смотрит на земле под углом
360 / VIEWS * v от направления «вправо по экрану» по часовой стрелке (ракурс
VIEWS / 4 — вниз, к камере). Зеркал нет: поза несимметрична, свет всегда сверху
слева.

Тело — уголь, но живёт своим огнём: низ торса и рук, обращённый к столбу, и нижний
край силуэта освещены им (тёплые рампы), по углю идут трещины магмы, по предплечьям —
жилы, контур у пламени — багровый. По затылку и хребту — грива огня, у пламени есть
сердцевина. Поза задаёт и жар (ember: погасший столб, трещины, глаза) и снос пламени
назад (stream).

Анимация ожидания (idle) — несколько движений со своими фазами: тело парит,
голова и руки отстают, когти сжимаются, по столбу бежит волна и он закручивается
вбок, языки пламени мерцают, душа на груди перескакивает, глаза пульсируют,
искры поднимаются. Цикл замкнут. Полёт (move) — тот же цикл, наклонённый вперёд, со
столбом-хвостом и пламенем, которое сносит назад. Ещё атаки (см. POSES), отдача от
удара (hurt) и смерть (death: оседает в столб и гаснет).

Пишет по полосе на анимацию — player/soul_devourer/sprites/devourer_<имя>.png (строка —
ракурс, столбец — кадр) — и SpriteFrames devourer_frames.tres с анимациями <имя>_0 …
<имя>_<VIEWS-1>.

Запуск из корня проекта:
    python3 tools/gen_devourer_sprites.py
    python3 tools/gen_devourer_sprites.py --preview FILE   # ещё и лист ракурсов x8
    python3 tools/gen_devourer_sprites.py --preview-only FILE --anims=idle,move  # только лист
"""

import math
import sys
from dataclasses import dataclass, fields, replace
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "player" / "soul_devourer" / "sprites"
RES_DIR = "res://player/soul_devourer/sprites"

# Дизайн-сетка кадра и крупный пиксель.
DW, DH = 48, 56
K = 2
W, H = DW // K, DH // K
# Точка на земле под персонажем — в дизайн-единицах кадра.
CX, GROUND = 24.0, 53.0
VIEWS = 24
# Кадров и скорость каждой анимации; атаки не зациклены (NelvarSoulDevourerBody
# доигрывает их и возвращается к ожиданию).
FRAMES = {"idle": 12, "move": 12, "swipe_r": 5, "swipe_l": 5, "brand": 6, "dash": 5, "exodus": 8,
          "exodus_release": 8, "hurt": 4, "death": 12}
FPS = {"idle": 10.0, "move": 12.0, "swipe_r": 14.0, "swipe_l": 14.0, "brand": 12.0, "dash": 22.0,
       "exodus": 10.0, "exodus_release": 14.0, "hurt": 16.0, "death": 10.0}
LOOPS = {"idle", "move"}
# Глубина по земле на экране сжата: вид сверху под углом, как карты.
GROUND_SQUASH = 0.5
TAU = math.tau
LIGHT = np.array([-0.55, -0.75, 0.55])
LIGHT = LIGHT / np.linalg.norm(LIGHT)

# Тело — уголь с лиловым отливом: тёмное, читается за счёт собственного огня.
BODY_RAMP = [(22, 16, 26), (40, 28, 42), (64, 42, 58), (96, 60, 72), (134, 84, 86)]
# То же тело, освещённое снизу своим огнём: низ торса, рук и челюсти, край силуэта
# против света — раскалённый уголь.
WARM_RAMP = [(48, 18, 26), (92, 32, 34), (150, 56, 40), (204, 94, 50), (240, 148, 74)]
# Кость, освещённая огнём снизу.
WARM_BONE = [(110, 50, 38), (164, 84, 52), (214, 132, 74), (240, 182, 110), (252, 226, 170)]
# Череп, рога, рёбра, когти — старая кость.
BONE_RAMP = [(70, 52, 50), (112, 92, 80), (158, 138, 114), (204, 188, 158), (236, 228, 204)]
OUTLINE = (14, 8, 16)
OUTLINE_HOT = (58, 12, 18)
# Огонь от тёмно-красного края до белого жара.
EMBER = [(130, 32, 26), (206, 72, 30), (248, 136, 44), (255, 204, 96), (255, 244, 204)]
# Душа в груди — багровое пламя, как все души (tools/gen_devourer_attacks.py).
SOUL_CORE, SOUL_FIRE = (255, 128, 96), (232, 58, 46)
# Провалы: глазницы, грудь под рёбрами.
CAVITY = (12, 6, 12)

# Материалы модели. Череп и когти — на тон светлее тела, рога — на тон темнее черепа.
BODY, BONE, COLUMN, HORN = 1, 2, 3, 4
MATERIALS = (BODY, BONE, COLUMN, HORN)
TONE_SHIFT = {BODY: 0, BONE: 1, COLUMN: 0, HORN: 0}
# Толщина столба у пояса и у кончика.
COLUMN_R0, COLUMN_R1 = 5.0, 1.4

_YS, _XS = np.mgrid[0:DH, 0:DW]
_XS = _XS + 0.5
_YS = _YS + 0.5


def sample3(pts, t):
    """Катмулл-Ром по точкам (любой размерности)."""
    n = len(pts) - 1
    f = min(max(t, 0.0), 1.0) * n
    i = min(int(f), n - 1)
    u = f - i
    p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, n)]
    return tuple(0.5 * ((2 * b) + (-a + c) * u + (2 * a - 5 * b + 4 * c - d) * u * u
                        + (-a + 3 * b - 3 * c + d) * u ** 3) for a, b, c, d in zip(p0, p1, p2, p3))


def wave(p, shift, amp=1.0):
    """Гармоника цикла: замкнута по p, сдвинута по фазе на shift."""
    return amp * math.sin(TAU * (p - shift))


class Scene:
    """Один кадр в одном ракурсе: z-буфер на дизайн-сетке и пиксели свечения и огня."""

    def __init__(self, view):
        angle = TAU * view / VIEWS
        self.c, self.s = math.cos(angle), math.sin(angle)
        self.depth = np.full((DH, DW), -np.inf)
        self.val = np.zeros((DH, DW))
        self.mat = np.zeros((DH, DW), int)
        self.colt = np.zeros((DH, DW))
        self.far = np.zeros((DH, DW), bool)
        # Нормаль по экрану вниз (+1 — смотрит в землю): туда светит свой огонь.
        self.down = np.zeros((DH, DW))
        self.glow = {}     # (x, y) крупной сетки -> цвет поверх тела
        self.ember = 1.0   # жар столба (Pose.ember)
        self.under = 1.0   # насколько огонь освещает низ тела (0 — никак)
        self.rim = 1.0     # доля пикселей края в отсвете
        self.fire = {}     # (x, y) крупной сетки -> цвет вне тела, без контура
        # Глубина середины торса: всё, что сильно дальше, на тон темнее.
        self.core = self.project((0.0, 24.0, 0.0))[2]

    def project(self, point):
        """Точка модели -> (x, y) дизайн-сетки кадра и глубина (больше — ближе к камере)."""
        x, y, z = point
        east = x * self.c - z * self.s
        south = x * self.s + z * self.c
        return CX + east, GROUND - y + GROUND_SQUASH * south, 0.87 * south + 0.5 * y

    def sphere(self, center, r, mat, colt=0.0):
        sx, sy, d = self.project(center)
        dx, dy = _XS - sx, _YS - sy
        q = r * r - dx * dx - dy * dy
        hit = q > 0
        if not hit.any():
            return
        dz = np.sqrt(np.where(hit, q, 0.0))
        depth = d + dz
        win = hit & (depth > self.depth)
        lam = (dx * LIGHT[0] + dy * LIGHT[1] + dz * LIGHT[2]) / r
        self.depth[win] = depth[win]
        self.val[win] = lam[win]
        self.mat[win] = mat
        self.colt[win] = colt
        self.far[win] = d < self.core - 3.5
        self.down[win] = dy[win] / r

    def chain(self, pts, r0, r1, mat, steps=24, column=False):
        """Цепочка шаров по кривой, радиус r0 -> r1. column: запоминает долю пути."""
        for i in range(steps + 1):
            t = i / steps
            self.sphere(sample3(pts, t), r0 + (r1 - r0) * t, mat, t if column else 0.0)

    def glow_at(self, point, color, tol=1.4):
        """Светящаяся точка на поверхности: рисуется, если её ничто не закрывает."""
        sx, sy, d = self.project(point)
        xi, yi = int(sx), int(sy)
        if 0 <= xi < DW and 0 <= yi < DH and self.depth[yi, xi] <= d + tol:
            self.glow[(int(sx // K), int(sy // K))] = color

    def flame(self, point, height, lean, phase, wide=0.0):
        """Язык пламени от точки: вверх по экрану, кончик клонится назад от взгляда.

        height — высота в пикселях, lean — наибольший сдвиг кончика в пикселях,
        phase — колыхание (0..1, по кругу), wide — доля высоты, на которой язык в два
        пикселя толщиной (сердцевина белее края).
        """
        if height < 0.5:
            return
        sx, sy, _ = self.project(point)
        bx, by = sx / K, sy / K
        rows = max(int(round(height)), 1)
        for j in range(rows):
            t = j / rows
            sway = math.sin(TAU * (phase + t * 0.5)) * 0.8 * t
            x = bx - self.c * lean * t * t + sway
            color = EMBER[4] if t < 0.18 else EMBER[3] if t < 0.42 else EMBER[2] if t < 0.72 else EMBER[1]
            self._fire(int(math.floor(x)), int(math.floor(by - j)), color)
            if t < wide:
                side = 1 if self.c <= 0 else -1
                edge = EMBER[max(EMBER.index(color) - 1, 0)]
                self._fire(int(math.floor(x)) + side, int(math.floor(by - j)), edge)

    def spark(self, point, color):
        sx, sy, _ = self.project(point)
        self._fire(int(sx // K), int(sy // K), color)

    def _fire(self, xi, yi, color):
        if 0 <= xi < W and 0 <= yi < H:
            self.fire[(xi, yi)] = color

    def render(self, p):
        """Крупная сетка: пиксель закрашен, если покрыта половина блока; материал — того,
        что покрывает больше (при равенстве — ближнего); тон — по среднему свету."""
        cover = (self.mat > 0).reshape(H, K, W, K).sum(axis=(1, 3))
        union = cover >= 2
        tones = np.zeros((H, W), int)
        mats = np.zeros((H, W), int)
        warm = np.zeros((H, W), bool)
        for y in range(H):
            for x in range(W):
                if not union[y, x]:
                    continue
                block = (slice(y * K, y * K + K), slice(x * K, x * K + K))
                m = self.mat[block].ravel()
                depth = self.depth[block].ravel()
                counts = {k: int((m == k).sum()) for k in MATERIALS}
                best = max(MATERIALS, key=lambda k: (counts[k], depth[m == k].max() if counts[k] else -1e9))
                own = m == best
                mats[y, x] = best
                light = self.val[block].ravel()[own].mean()
                tone = 1 if light < 0.25 else 2 if light < 0.6 else 3
                if self.far[block].ravel()[own].mean() > 0.5:
                    tone -= 1
                tones[y, x] = tone
                # Низ, обращённый к огню столба, — в его свете.
                warm[y, x] = best == BODY and self.under > 0.5 and self.down[block].ravel()[own].mean() > 0.78
                if best == COLUMN:
                    self._burn(x, y, self.colt[block].ravel()[own].mean(), p)

        def inside(x, y):
            return 0 <= x < W and 0 <= y < H and union[y, x]

        img = Image.new("RGBA", (W, H))
        px = img.load()
        for y in range(H):
            for x in range(W):
                if not union[y, x]:
                    continue
                tone = tones[y, x] + TONE_SHIFT[mats[y, x]]
                if not inside(x, y + 1):
                    tone -= 1
                if not inside(x, y - 1):
                    tone += 1
                bone = mats[y, x] in (BONE, HORN)
                lit = warm[y, x]
                # Нижний край силуэта горит отсветом пламени столба.
                if self.rim > 0.5 and mats[y, x] == BODY and not inside(x, y + 1):
                    lit = True
                    tone = max(tone, 2)
                if lit:
                    ramp = WARM_BONE if bone else WARM_RAMP
                else:
                    ramp = BONE_RAMP if bone else BODY_RAMP
                px[x, y] = ramp[min(max(tone, 0), 4)] + (255,)
        for y in range(H):
            for x in range(W):
                if union[y, x] or (x, y) in self.fire:
                    continue
                if any(inside(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    # Контур у огня — запёкшийся багровый, иначе чёрный.
                    near_fire = any((x + dx, y + dy) in self.fire for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
                    px[x, y] = (OUTLINE_HOT if near_fire else OUTLINE) + (255,)
        for (x, y), color in self.fire.items():
            if not union[y, x]:
                px[x, y] = color + (255,)
        for (x, y), color in self.glow.items():
            if 0 <= x < W and 0 <= y < H and union[y, x]:
                px[x, y] = color + (255,)
        return img

    def _burn(self, x, y, t, p):
        """Столб разгорается книзу (t — доля пути от пояса); полосы жара бегут вниз;
        ember — сколько в нём осталось огня."""
        heat = (t * 1.3 + 0.12 + 0.22 * math.sin(TAU * (p * 2 - t * 1.5) + x * 0.9)) * self.ember
        for edge, color in ((0.98, EMBER[4]), (0.84, EMBER[3]), (0.68, EMBER[2]),
                            (0.52, EMBER[1]), (0.40, EMBER[0])):
            if heat > edge:
                self.glow.setdefault((x, y), color)
                return


# ------------------------------------------------------------- модель


@dataclass
class Pose:
    """Поза модели. Торс, плечи и голова заданы в покое и поворачиваются вокруг пояса
    (upper()); локти, кисти и столб — сразу в координатах модели."""
    lift: float = 0.0             # всё тело выше (+) или ниже
    lean: float = 0.0             # наклон торса вперёд вокруг пояса, рад
    yaw: float = 0.0              # поворот торса вокруг вертикали: + уводит правое плечо назад
    head: tuple = (0.0, 0.0, 0.0)  # сдвиг головы от покоя
    elbow_r: tuple = (6.0, 23.0, 7.2)
    hand_r: tuple = (14.0, 15.5, 6.0)
    claw_r: tuple = (0.0, -1.0, 0.0)    # куда смотрят когти
    spread_r: tuple = (1.0, 0.0, 0.0)   # куда они разводятся
    grip_r: float = 0.5                 # 0 — разжаты, 1 — сжаты
    burn_r: float = 0.0                 # пламя на когтях
    elbow_l: tuple = (-5.0, 22.0, -7.2)
    hand_l: tuple = (-12.0, 15.0, -6.5)
    claw_l: tuple = (0.0, -1.0, 0.0)
    spread_l: tuple = (-1.0, 0.0, 0.0)
    burn_l: float = 0.0
    column: tuple = ((0.0, 19.0, 0.0), (-1.5, 13.5, 0.0), (-3.5, 9.0, 0.0), (-6.0, 5.5, 0.0), (-8.5, 3.0, 0.0))
    heat: float = 0.5             # пульс глаз и души
    soul: float = 0.0             # 1 — душа в груди пылает
    fire: float = 1.0             # высота языков пламени
    ember: float = 1.0            # жар: 1 — горит, 0 — погас (смерть): столб, трещины, глаза
    stream: float = 0.0           # пламя сносит назад (полёт вперёд), в пикселях у кончика


def _mix(a, b, t):
    if isinstance(a, tuple):
        return tuple(_mix(x, y, t) for x, y in zip(a, b))
    return a + (b - a) * t


def blend(a, b, t):
    return Pose(**{f.name: _mix(getattr(a, f.name), getattr(b, f.name), t) for f in fields(Pose)})


def _add(a, b, k=1.0):
    return tuple(x + k * y for x, y in zip(a, b))


def _unit(v):
    n = math.sqrt(sum(x * x for x in v)) or 1.0
    return tuple(x / n for x in v)


def upper(pose, point):
    """Точка торса в покое -> точка модели: подъём, поворот и наклон вокруг пояса."""
    x, y, z = point
    pivot = 19.0 + pose.lift
    y += pose.lift
    cy, sy = math.cos(pose.yaw), math.sin(pose.yaw)
    x, z = x * cy - z * sy, x * sy + z * cy
    cl, sl = math.cos(pose.lean), math.sin(pose.lean)
    dy = y - pivot
    return (x * cl + dy * sl, pivot - x * sl + dy * cl, z)


def _claw(sc, pose, hand, claw, spread, side, grip, count):
    """Когти от кисти: count=2 — два, сжимаются по grip; count=1 — один, неподвижный."""
    d, s = _unit(claw), _unit(spread)
    n = _unit((d[1] * s[2] - d[2] * s[1], d[2] * s[0] - d[0] * s[2], d[0] * s[1] - d[1] * s[0]))
    base = _add(_add(hand, d, 1.5), s, 1.0)
    if count == 1:
        sc.chain([base, _add(_add(base, s, 0.5), d, 2.5)], 1.0, 1.0, BONE, steps=6)
        return
    for dz, k in ((-1.2, -0.3), (1.2, 0.8)):
        root = _add(base, n, dz * side)
        tip = _add(_add(root, s, k * (1 + grip)), d, 2.4 + 1.6 * grip)
        sc.chain([root, tip], 1.0, 1.0, BONE, steps=6)


def figure(view, pose, p):
    """Пожиратель в позе `pose`; p — фаза мерцания огня (0..1, по кругу)."""
    sc = Scene(view)
    sc.ember = pose.ember
    sc.under = pose.ember
    sc.rim = min(pose.ember * 1.2, 1.0)
    up = lambda point: upper(pose, point)
    head = lambda point: up(_add(point, pose.head))

    # Столб огня от пояса.
    column = list(pose.column)
    sc.chain(column, COLUMN_R0, COLUMN_R1, COLUMN, column=True)

    # Торс: грудь, живот, горб; плечи.
    sc.sphere(up((1.0, 24.5, 0.0)), 5.6, BODY)
    sc.sphere(up((-0.5, 21.0, 0.0)), 4.4, BODY)
    sc.sphere(up((-2.0, 27.0, 0.0)), 4.8, BODY)
    for side in (1, -1):
        sc.sphere(up((0.5, 28.5, 5.2 * side)), 3.6, BODY)
    # Шея, череп с челюстью, рога назад от затылка.
    sc.chain([up((1.5, 29.0, 0.0)), head((4.0, 32.0, 0.0))], 2.0, 2.0, BODY, steps=6)
    sc.sphere(head((5.0, 34.5, 0.0)), 3.2, BONE)
    sc.sphere(head((7.2, 32.3, 0.0)), 2.0, BONE)
    for side in (1, -1):
        sc.chain([head((4.0, 37.0, 2.0 * side)), head((3.0, 40.0, 3.2 * side)),
                  head((0.0, 41.5, 4.2 * side)), head((-4.0, 41.0, 4.6 * side))], 1.4, 0.8, HORN)

    # Правая рука — два когтя, левая — один.
    sc.chain([up((1.5, 27.5, 6.2)), pose.elbow_r, pose.hand_r], 2.4, 1.9, BODY)
    sc.sphere(pose.hand_r, 2.6, BODY)
    _claw(sc, pose, pose.hand_r, pose.claw_r, pose.spread_r, 1, pose.grip_r, 2)
    sc.chain([up((-0.5, 27.5, -6.2)), pose.elbow_l, pose.hand_l], 2.2, 1.8, BODY)
    sc.sphere(pose.hand_l, 2.4, BODY)
    _claw(sc, pose, pose.hand_l, pose.claw_l, pose.spread_l, -1, 0.0, 1)

    # Грудь: два ребра по передней стороне и душа под ними, перескакивает в провале.
    for y_rib, tone in ((27.5, 3), (24.5, 2)):
        for k in range(9):
            a = (k / 8 - 0.5) * 1.9
            sc.glow_at(up((1.0 + 5.6 * math.cos(a), y_rib, 5.6 * math.sin(a))), BONE_RAMP[tone], tol=1.2)
    if pose.soul > 0.5:
        # Душа рвётся наружу: провал под рёбрами горит целиком.
        for dy, dz in ((0, 0), (0, 1.2), (0, -1.2), (1.6, 0), (-1.6, 0), (1.6, 1.2), (-1.6, -1.2)):
            sc.glow_at(up((6.5, 22.5 + dy, dz)), SOUL_CORE if abs(dy) + abs(dz) < 1.5 else SOUL_FIRE)
    else:
        side = 1.2 if pose.heat < 0.5 else -1.2
        sc.glow_at(up((6.5, 22.5, side)), SOUL_CORE if pose.heat > 0.7 else SOUL_FIRE)
        sc.glow_at(up((6.5, 22.5, -side)), CAVITY)
    _veins(sc, pose, up, p)
    # Глазницы и глаза; погасший — тлеют.
    if pose.ember > 0.35:
        eye = EMBER[4] if pose.heat > 0.4 else EMBER[3]
    else:
        eye = EMBER[1] if pose.ember > 0.1 else CAVITY
    for side in (1, -1):
        sc.glow_at(head((7.4, 33.4, 1.6 * side)), CAVITY)
        sc.glow_at(head((7.6, 35.0, 1.6 * side)), eye)

    # Языки пламени: по заднему краю столба, на плечах, грива по затылку и хребту, на
    # когтях. stream сносит их назад.
    fire = pose.fire
    drift = pose.stream
    for t, height, shift in ((0.3, 3.0, 0.0), (0.55, 3.5, 0.5), (0.8, 2.5, 0.25)):
        x, y, z = sample3(column, t)
        r = COLUMN_R0 + (COLUMN_R1 - COLUMN_R0) * t
        flicker = 1.0 + 0.4 * math.sin(TAU * (p * 2 + shift))
        sc.flame((x - r, y, z), height * flicker * fire, (2.2 + drift) * fire, p * 2 + shift, 0.3)
    for side, shift in ((1, 0.3), (-1, 0.65)):
        flicker = 1.0 + 0.4 * math.sin(TAU * (p * 2 + shift))
        sc.flame(up((-0.5, 32.0, 5.0 * side)), 3.5 * flicker * fire, (1.0 + drift) * fire, p * 2 + shift, 0.45)
    # Грива: от затылка по хребту, языки всё ниже.
    for point, height, shift in ((head((2.0, 39.0, 0.0)), 4.0, 0.7), (up((-2.5, 33.0, 0.0)), 3.5, 0.1),
                                 (up((-4.5, 29.5, 0.0)), 3.0, 0.45), (up((-5.0, 25.5, 0.0)), 2.0, 0.85)):
        flicker = 1.0 + 0.4 * math.sin(TAU * (p * 2 + shift))
        sc.flame(point, height * flicker * fire, (1.4 + drift) * fire, p * 2 + shift, 0.5)
    for hand, burn, shift in ((pose.hand_r, pose.burn_r, 0.15), (pose.hand_l, pose.burn_l, 0.55)):
        if burn > 0.05:
            flicker = 1.0 + 0.35 * math.sin(TAU * (p * 3 + shift))
            sc.flame(_add(hand, (0.0, 2.0, 0.0)), 4.0 * burn * flicker, 1.0 + drift, p * 3 + shift, 0.4)
    # Искры поднимаются от столба: каждая проходит путь за цикл.
    if pose.ember > 0.2:
        for k in range(3):
            t = (p + k / 3) % 1.0
            sc.spark((-4.0 - 3.0 * t - drift * 2 * t, 6.0 + 14 * t, 1.5 * (k - 1)),
                     EMBER[3] if t < 0.4 else EMBER[2] if t < 0.7 else EMBER[1])
    return sc.render(p)


# Трещины магмы по углю тела: (центр шара торса в покое, радиус, ломаная из
# (азимут от «вперёд» к «вправо», высота) в градусах на его поверхности). Пульсируют.
VEINS = [
    ((1.0, 24.5, 0.0), 5.6, [(-70, -35), (-50, -20), (-58, 0)]),
    ((-0.5, 21.0, 0.0), 4.4, [(30, -35), (10, -20), (-10, -32)]),
    ((-2.0, 27.0, 0.0), 4.8, [(150, 15), (170, -5), (200, 5), (215, 30)]),
    ((0.5, 28.5, 5.2), 3.6, [(40, 45), (85, 25)]),
]


def _veins(sc, pose, up, p):
    """Трещины магмы и раскалённые жилы рук: светятся, если их ничто не закрывает;
    жар бежит по ним волной, гаснут вместе с ember."""
    if pose.ember < 0.15:
        return
    for k, (center, r, path) in enumerate(VEINS):
        pulse = 0.5 + 0.5 * math.sin(TAU * (p + k * 0.23))
        heat = pose.ember * (0.55 + 0.45 * pulse) * (0.8 + 0.4 * pose.heat)
        color = EMBER[3] if heat > 1.05 else EMBER[2] if heat > 0.7 else EMBER[1]
        steps = 3 * (len(path) - 1)
        for i in range(steps + 1):
            a, b = sample3(path, i / steps)
            az, el = math.radians(a), math.radians(b)
            point = (center[0] + r * math.cos(el) * math.cos(az), center[1] + r * math.sin(el),
                     center[2] + r * math.cos(el) * math.sin(az))
            sc.glow_at(up(point), color, tol=1.0)
    # Жилы по предплечьям: от локтя к кисти, по внешней стороне.
    for k, (elbow, hand, side) in enumerate(((pose.elbow_r, pose.hand_r, 1), (pose.elbow_l, pose.hand_l, -1))):
        pulse = 0.5 + 0.5 * math.sin(TAU * (p * 2 + 0.4 * k))
        color = EMBER[2] if pulse * pose.ember > 0.5 else EMBER[1]
        for t in (0.3, 0.55, 0.8):
            x, y, z = _add(elbow, _add(hand, elbow, -1), t)
            sc.glow_at((x, y + 1.6, z + 0.8 * side), color, tol=1.0)


def idle_pose(p):
    """Ожидание: тело парит; голова и руки отстают, когти сжимаются, по столбу бежит волна
    и он закручивается вбок."""
    body = wave(p, 0.0, 1.3)
    head = wave(p, 0.10, 1.4)
    hand = wave(p, 0.22, 2.0)
    hand_x = wave(p, 0.35, 0.8)
    column = []
    for k, (x, y) in enumerate([(0, 19), (-1.5, 13.5), (-3.5, 9), (-6, 5.5), (-8.5, 3)]):
        t = k / 4
        column.append((x + wave(p, 0.18 * k, 1.6 * t), y - body * (1 - t), wave(p, 0.18 * k + 0.25, 1.4 * t)))
    return Pose(
        lift=-body, head=(0.0, body - head, 0.0),
        elbow_r=(6.0, 23.0 - body * 0.6, 7.2), hand_r=(14.0 + hand_x, 15.5 - hand, 6.0),
        grip_r=0.5 + 0.5 * math.cos(TAU * (p - 0.3)),
        elbow_l=(-5.0, 22.0 - body * 0.7, -7.2), hand_l=(-12.0 + hand_x, 15.0 - hand, -6.5),
        column=tuple(column), heat=0.5 + 0.5 * math.cos(TAU * p))


REST = idle_pose(0.0)


def _mirror(pose):
    """Та же поза зеркально: правая рука делает то, что делала левая, и наоборот."""
    flip = lambda v: (v[0], v[1], -v[2])
    return replace(pose, yaw=-pose.yaw, head=flip(pose.head),
                   elbow_r=flip(pose.elbow_l), hand_r=flip(pose.hand_l), claw_r=flip(pose.claw_l),
                   spread_r=flip(pose.spread_l), burn_r=pose.burn_l,
                   elbow_l=flip(pose.elbow_r), hand_l=flip(pose.hand_r), claw_l=flip(pose.claw_r),
                   spread_l=flip(pose.spread_r), burn_l=pose.burn_r,
                   column=tuple(flip(c) for c in pose.column))


def _streamed(pose, back, wobble):
    """Столб вытянут назад на back и колышется на wobble."""
    pts = []
    for k, (x, y, z) in enumerate(pose.column):
        t = k / 4
        pts.append((x - back * t, y + back * 0.25 * t, z + wobble * t))
    return replace(pose, column=tuple(pts))


# Взмах пламени (ЛКМ): правая лапа бьёт справа налево — замах лист рисует от +Z к -Z
# (sweep -1 у NelvarFlameSwipe), левая — зеркально (sweep +1). Удар идёт сразу: первый
# кадр — уже размах сбоку, второй — лапа впереди, третий — проводка через корпус.
SWIPE_KEYS = [
    replace(REST, yaw=0.45, lean=0.05, elbow_r=(-1.0, 28.0, 11.0), hand_r=(2.0, 28.0, 15.5),
            claw_r=(0.4, 0.3, 1.0), spread_r=(1.0, 0.0, 0.0), grip_r=0.0, burn_r=1.0, heat=1.0),
    replace(REST, yaw=0.0, lean=0.22, head=(1.0, -0.5, 0.0), elbow_r=(8.0, 26.0, 7.0),
            hand_r=(16.5, 24.0, 2.0), claw_r=(1.0, 0.0, -0.6), spread_r=(0.0, 0.0, 1.0),
            grip_r=0.2, burn_r=1.0, heat=1.0),
    replace(REST, yaw=-0.5, lean=0.18, head=(0.5, -0.5, 0.0), elbow_r=(8.0, 23.0, 1.0),
            hand_r=(9.0, 19.0, -10.0), claw_r=(0.0, -0.4, -1.0), spread_r=(1.0, 0.0, 0.0),
            grip_r=0.8, burn_r=0.6, heat=0.8),
]


def swipe_r_pose(i):
    keys = SWIPE_KEYS
    return [keys[0], keys[1], keys[2], blend(keys[2], REST, 0.5), blend(keys[2], REST, 0.85)][i]


# Клеймо (ПКМ): лапы взлетают над головой, когти раскрыты и горят — призыв печати.
BRAND_UP = replace(REST, lean=-0.18, lift=1.0, head=(-0.5, 0.8, 0.0),
                   elbow_r=(4.0, 32.5, 9.0), hand_r=(7.0, 37.0, 10.5), claw_r=(0.4, 1.0, 0.4),
                   spread_r=(1.0, 0.0, 0.0), grip_r=0.0, burn_r=1.0,
                   elbow_l=(3.0, 32.5, -9.0), hand_l=(6.0, 37.0, -10.5), claw_l=(0.4, 1.0, -0.4),
                   spread_l=(1.0, 0.0, 0.0), burn_l=1.0, heat=1.0, fire=1.4)


def brand_pose(i):
    up = BRAND_UP
    high = replace(up, hand_r=_add(up.hand_r, (0, 0.8, 0)), hand_l=_add(up.hand_l, (0, 0.8, 0)), fire=1.6)
    return [blend(REST, up, 0.55), up, high, up, blend(up, REST, 0.45), blend(up, REST, 0.8)][i]


# Рывок сквозь пепел (Shift): ныряет вперёд, лапы отброшены назад вдоль тела, столб
# вытянут хвостом кометы, пламя рвётся назад.
DASH = _streamed(replace(REST, lean=0.6, lift=1.5, head=(1.5, -1.0, 0.0),
                         elbow_r=(-2.0, 25.0, 8.0), hand_r=(-8.5, 22.5, 7.0), claw_r=(-1.0, -0.2, 0.0),
                         spread_r=(0.0, 1.0, 0.0), grip_r=1.0,
                         elbow_l=(-3.0, 24.5, -8.0), hand_l=(-9.5, 22.0, -7.0), claw_l=(-1.0, -0.2, 0.0),
                         spread_l=(0.0, 1.0, 0.0), heat=1.0, fire=1.6), 11.0, 0.0)


def dash_pose(i):
    return [blend(REST, DASH, 0.6), DASH, _streamed(DASH, 1.5, 1.2), blend(DASH, REST, 0.5),
            blend(DASH, REST, 0.85)][i]


# Исход (R), замах: сворачивается в клубок — голова к груди, лапы обнимают её, столб
# подтянут под тело; душа в груди разгорается, тело дрожит.
CURL = replace(REST, lean=0.75, lift=-3.0, head=(-2.5, -3.0, 0.0),
               elbow_r=(10.0, 20.5, 6.5), hand_r=(10.5, 18.0, -2.5), claw_r=(-0.3, 0.2, -1.0),
               spread_r=(0.0, 1.0, 0.0), grip_r=1.0,
               elbow_l=(9.5, 21.5, -6.5), hand_l=(10.0, 19.5, 2.5), claw_l=(-0.3, 0.2, 1.0),
               spread_l=(0.0, 1.0, 0.0),
               column=((0.0, 16.0, 0.0), (0.5, 10.5, 0.0), (3.0, 7.0, 0.0), (6.5, 6.0, 0.0), (9.0, 7.5, 0.0)),
               heat=1.0, fire=0.6)


def exodus_pose(i):
    if i < 5:
        t = (i + 1) / 5
        return blend(REST, CURL, 1 - (1 - t) ** 2)
    shake = (0.35, -0.35, 0.35)[i - 5]
    return replace(CURL, lift=CURL.lift + shake * 0.6, head=_add(CURL.head, (shake, 0, 0)),
                   soul=1.0 if i == 7 else 0.0, heat=1.0)


# Исход, выплеск: раскрывается разом — лапы в стороны и вверх, голова запрокинута,
# грудь вперёд, душа пылает; потом оседает обратно.
OPEN = replace(REST, lean=-0.32, lift=2.0, head=(-1.5, 0.8, 0.0),
               elbow_r=(1.5, 30.0, 11.0), hand_r=(1.0, 33.0, 16.0), claw_r=(0.0, 0.5, 1.0),
               spread_r=(1.0, 0.0, 0.0), grip_r=0.0, burn_r=0.8,
               elbow_l=(0.5, 30.0, -11.0), hand_l=(0.0, 33.0, -16.0), claw_l=(0.0, 0.5, -1.0),
               spread_l=(1.0, 0.0, 0.0), burn_l=0.8,
               column=((0.0, 21.0, 0.0), (-0.5, 15.0, 0.0), (-1.5, 10.0, 0.0), (-2.5, 5.5, 0.0), (-3.0, 1.5, 0.0)),
               soul=1.0, heat=1.0, fire=1.9)


def exodus_release_pose(i):
    return [OPEN, replace(OPEN, lift=2.5), OPEN, replace(blend(OPEN, REST, 0.25), soul=0.0),
            blend(OPEN, REST, 0.5), blend(OPEN, REST, 0.7), blend(OPEN, REST, 0.85), blend(OPEN, REST, 0.95)][i]


# Полёт (move): тот же цикл, что ожидание, но тело клонится вперёд, лапы отведены
# назад, столб вытянут хвостом и хлещет из стороны в сторону, пламя сносит назад.
def move_pose(p):
    base = idle_pose(p)
    lash = wave(p, 0.0, 1.0)
    column = []
    for k, (x, y, z) in enumerate(base.column):
        t = k / 4
        column.append((x - 6.0 * t, y + 1.5 * t + 1.2 * t * wave(p, 0.2 * k, 1.0), z + 3.0 * t * lash))
    bob = wave(p, 0.15, 0.8)
    return replace(base, lean=0.32 + 0.04 * bob, lift=base.lift + 1.0, head=_add(base.head, (1.2, -0.6, 0.0)),
                   elbow_r=(3.0, 23.5 - bob * 0.5, 8.0), hand_r=(7.5 + bob, 17.5 - bob, 8.5),
                   elbow_l=(-6.0, 22.5 - bob * 0.5, -7.8), hand_l=(-13.5 - bob, 17.5 + bob, -7.5),
                   column=tuple(column), fire=1.25, stream=2.0)


# Удар по Пожирателю (hurt): его отбрасывает — торс назад, голова запрокинута, лапы
# вскинуты, пламя вспыхивает; потом собирается обратно.
HURT = replace(REST, lean=-0.4, lift=1.5, yaw=0.25, head=(-2.0, 0.6, 0.0),
               elbow_r=(2.0, 27.0, 10.0), hand_r=(5.0, 29.0, 13.5), claw_r=(0.4, 1.0, 0.5), grip_r=0.0,
               elbow_l=(-6.0, 26.0, -9.5), hand_l=(-10.0, 28.5, -12.0), claw_l=(-0.4, 1.0, -0.5),
               column=_streamed(REST, -3.0, 2.0).column, heat=1.0, fire=1.8)


def hurt_pose(i):
    return [blend(REST, HURT, 0.85), HURT, blend(HURT, REST, 0.45), blend(HURT, REST, 0.8)][i]


# Смерть (death): судорога, потом он оседает в собственный столб — тот укорачивается,
# пламя опадает, трещины и глаза гаснут; остаётся остывший уголь.
SPASM = replace(HURT, lean=-0.55, lift=3.0, head=(-2.5, 1.2, 0.0), fire=2.1, soul=1.0)
SLUMP = replace(REST, lean=1.05, lift=-9.0, yaw=-0.2, head=(-1.0, -3.5, 0.0),
                elbow_r=(7.0, 9.0, 7.5), hand_r=(10.0, 3.0, 8.0), claw_r=(0.6, -1.0, 0.0), grip_r=1.0,
                elbow_l=(4.0, 8.0, -8.5), hand_l=(6.0, 2.0, -9.5), claw_l=(0.6, -1.0, 0.0),
                column=((0.0, 10.0, 0.0), (-1.0, 7.5, 0.0), (-2.5, 5.0, 0.0), (-4.0, 3.0, 0.0), (-5.0, 1.5, 0.0)),
                heat=0.0, fire=0.0, ember=0.0)


def death_pose(i):
    if i < 3:
        shake = (0.0, 0.8, -0.8)[i]
        return replace(blend(REST, SPASM, (0.7, 1.0, 1.0)[i]), head=_add(SPASM.head, (shake, 0, 0)))
    t = (i - 2) / 9
    pose = blend(SPASM, SLUMP, 1 - (1 - t) ** 2)
    return replace(pose, soul=0.0, ember=max(1.0 - t * 1.25, 0.0), fire=max(SPASM.fire * (1 - t * 1.4), 0.0))


# Кадры анимаций: позы по номеру кадра; мерцание огня идёт своим ходом.
POSES = {
    "idle": idle_pose,
    "move": move_pose,
    "hurt": hurt_pose,
    "death": death_pose,
    "swipe_r": swipe_r_pose,
    "swipe_l": lambda i: _mirror(swipe_r_pose(i)),
    "brand": brand_pose,
    "dash": dash_pose,
    "exodus": exodus_pose,
    "exodus_release": exodus_release_pose,
}


def frame(name, view, i):
    n = FRAMES[name]
    if name in LOOPS:
        return figure(view, POSES[name](i / n), i / n)
    return figure(view, POSES[name](i), (i * 0.27) % 1.0)


# ------------------------------------------------------------- вывод


def sheet(name):
    """Строка — ракурс, столбец — кадр."""
    frames = FRAMES[name]
    img = Image.new("RGBA", (W * frames, H * VIEWS))
    for view in range(VIEWS):
        for i in range(frames):
            img.paste(frame(name, view, i), (i * W, view * H))
    return img


def write_frames_tres(names):
    lines = []
    subs = []
    anims = []
    for k, name in enumerate(names):
        lines.append('[ext_resource type="Texture2D" path="%s/devourer_%s.png" id="%d_%s"]'
                     % (RES_DIR, name, k + 1, name))
        for view in range(VIEWS):
            frames = []
            for i in range(FRAMES[name]):
                sub = "AtlasTexture_%s_%d_%d" % (name, view, i)
                subs += ['[sub_resource type="AtlasTexture" id="%s"]' % sub,
                         'atlas = ExtResource("%d_%s")' % (k + 1, name),
                         "region = Rect2(%d, %d, %d, %d)" % (i * W, view * H, W, H), ""]
                frames.append('{\n"duration": 1.0,\n"texture": SubResource("%s")\n}' % sub)
            anims.append('{\n"frames": [%s],\n"loop": %s,\n"name": &"%s_%d",\n"speed": %.1f\n}'
                         % (",\n".join(frames), "true" if name in LOOPS else "false", name, view, FPS[name]))
    total = len(names) + sum(FRAMES[name] for name in names) * VIEWS + 1
    text = ['[gd_resource type="SpriteFrames" load_steps=%d format=3]' % total, ""]
    text += lines + [""] + subs + ["[resource]", "animations = [%s]" % ", ".join(anims)]
    (OUT_DIR / "devourer_frames.tres").write_text("\n".join(text) + "\n")


def write_preview(path, views=(0, 3, 6, 9, 12, 18), names=None):
    """Все кадры каждой анимации в нескольких ракурсах, крупно, на траве: строка — ракурс
    анимации, анимации друг под другом."""
    names = names or list(FRAMES)
    cols = max(FRAMES[name] for name in names)
    rows = [(name, view) for name in names for view in views]
    img = Image.new("RGBA", ((W + 2) * cols, (H + 2) * len(rows)), (112, 136, 92, 255))
    for r, (name, view) in enumerate(rows):
        for i in range(FRAMES[name]):
            img.alpha_composite(frame(name, view, i), (i * (W + 2) + 1, r * (H + 2) + 1))
    img.resize((img.width * 4, img.height * 4), Image.NEAREST).save(path)


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    if "--preview-only" in sys.argv:
        only = [a.split("=", 1)[1] for a in sys.argv if a.startswith("--anims=")]
        write_preview(sys.argv[sys.argv.index("--preview-only") + 1], names=only[0].split(",") if only else None)
        return
    for name in FRAMES:
        sheet(name).save(OUT_DIR / ("devourer_%s.png" % name))
    write_frames_tres(list(FRAMES))
    if "--preview" in sys.argv:
        write_preview(sys.argv[sys.argv.index("--preview") + 1])
    print("wrote", OUT_DIR)


if __name__ == "__main__":
    main()
