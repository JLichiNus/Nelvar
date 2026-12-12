"""Генератор текстур атак Застывшего (GDD §2.5): ледяные серпы его клинков.

Как у Пожирателя (tools/gen_devourer_attacks.py, тот же холст и шум): всё на пиксельной
сетке с TEXEL = 3 world-единицы, спрайты в игре не вращаются, поэтому направленный серп
нарисован во всех ракурсах — строка листа = угол. Лёд не светится, как огонь, а режет: тон
пикселя — «блеск» формы, нарезанный на ледяную рампу. У серпа бритвенная белая кромка по
внешнему краю, гранёное тело (грани — ступени шума по углу), внутрь он тает морозной
дымкой; от кромки отлетают осколки-ромбики и вспыхивают искры.

Пишет в attacks/frostbound/:
  blade_slash_sheet.png  Удар клинком: 8 кадров x (24 угла x 2 направления замаха)
  blade_spin_sheet.png   Круговой разрез: 8 кадров, серп обходит полный круг
  blade_hit.png          разрез клинком по врагу: 8 кадров x 2 направления замаха

Запуск из корня проекта:
    python3 tools/gen_frostbound_attacks.py
    python3 tools/gen_frostbound_attacks.py --preview DIR   # ещё и увеличенные превью
"""

import math
import sys
from pathlib import Path

import numpy as np

from gen_devourer_attacks import Canvas, ease_in, ease_out, fbm, grid, noise, rng, sheet

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "attacks" / "frostbound"
TAU = math.tau
ANGLES = 24
FRAMES = 8

# Лёд: от холодной синевы к белой кромке. Тёмных тонов нет: на светлом снегу они читаются
# как грязь, а не как тень.
ICE = [(58, 104, 196), (88, 146, 230), (132, 190, 248), (182, 224, 255), (224, 245, 255), (255, 255, 255)]
EDGES = (0.12, 0.27, 0.42, 0.58, 0.78, 0.97)

# Удар клинком: внешний край серпа — дальность удара (NelvarBladeArc: slash_reach / TEXEL).
SLASH_OUTER = 48.0
SLASH_HALF = math.radians(66)
SLASH_SIZE = 108
# Круговой разрез: радиус разреза / TEXEL.
SPIN_OUTER = 54.0
SPIN_SIZE = 120


def crescent(c, size, outer, half, aim, sweep, t, seed, full=False):
    """Серп от угла −half до +half (вокруг aim, в сторону sweep) в момент t (0..1) замаха."""
    xs, ys = grid(size, size)
    dx, dy = xs - size / 2, ys - size / 2
    r = np.hypot(dx, dy)
    th = np.arctan2(dy, dx) - aim
    if full:
        th = th % TAU * sweep % TAU if sweep > 0 else (-th) % TAU
        lo, hi = 0.0, TAU
    else:
        th = ((th + math.pi) % TAU - math.pi) * sweep
        lo, hi = -half, half
    span_all = hi - lo
    head_share, tail_delay = (0.4, 0.12) if not full else (0.55, 0.15)
    head = lo + span_all * ease_out(t / head_share)
    tail = lo + span_all * ease_in((t - tail_delay) / 0.78)
    span = max(head - tail, 1e-3)
    u = np.clip((th - tail) / span, 0.0, 1.0)
    inside = (th >= tail - 0.04) & (th <= head + 0.03)
    along = np.clip((th - lo) / span_all, 0.0, 1.0)
    env = np.sin(math.pi * along) ** 0.5 if not full else 0.55 + 0.45 * along
    fade = max(t - 0.5, 0.0) * 1.7

    width = 4.0 + 15.0 * env
    depth = outer - r                      # 0 на кромке, растёт внутрь
    body = 1.0 - depth / width             # 1 на кромке, 0 у внутреннего края
    # Грани: ступени шума по углу и радиусу — лёд колется плоскостями.
    facets = np.floor(noise(th * 7.0 + seed, r * 0.12, 0.0, seed=seed) * 4.0) / 4.0
    frost = fbm(th * 10.0 - t * 5.0, r * 0.3, t * 2.0, seed=seed + 5)
    blade = (depth >= -0.3) & (body > 0.0)
    shine = 0.3 + body * (0.35 + 0.4 * u ** 1.2) + (facets - 0.5) * 0.2 - fade
    level = np.where(blade, shine, -1.0)
    # Морозная дымка внутрь от серпа: рваная, тусклая.
    haze = (body <= 0.0) & (body > -0.6) & (frost > 0.56)
    level = np.where(haze, np.maximum(level, (frost - 0.56) * 1.0 * u + 0.3 - fade * 1.5), level)
    # Бритвенная кромка и желобок клинка.
    edge = np.abs(depth - 0.5) < 0.9
    level = np.where(edge & (u > 0.04) & blade, np.maximum(level, 0.86 + 0.25 * u - fade * 0.7), level)
    groove = np.abs(depth - width * 0.5) < 0.7
    level = np.where(groove & blade & (u > 0.25), np.maximum(level, 0.55 + 0.25 * u - fade), level)
    # Свежая голова — белая.
    near_head = (head - th) < math.radians(7 if not full else 10)
    level = np.where(near_head & blade, level + 0.4 * (1.0 - fade), level)
    c.heat(level, EDGES, mask=inside & (r > outer * 0.45), dither=0.07)

    # Осколки: ромбики срываются с кромки и летят наружу, кружась; искры-крестики.
    g = rng(seed * 31 + int(aim * 100) + (sweep > 0))
    for k in range(26 if not full else 40):
        start = g.uniform(0.0, 1.0)
        a0 = lo + span_all * start
        born = start * head_share
        age = t - born
        if age < 0 or age > 0.55:
            continue
        rr = outer - g.uniform(0.0, 4.0) + age * g.uniform(14.0, 34.0)
        a = (a0 * sweep if not full else a0 * sweep) + aim + age * g.uniform(-0.3, 0.3) * sweep
        x = size / 2 + rr * math.cos(a)
        y = size / 2 + rr * math.sin(a) + age * 6.0
        tone = 5 if age < 0.1 else 4 if age < 0.22 else 3 if age < 0.38 else 2
        if k % 3 == 0:
            c.put(x, y, tone)
            c.put(x + 1, y, max(tone - 2, 0))
            c.put(x - 1, y, max(tone - 2, 0))
            c.put(x, y - 1, max(tone - 1, 0))
            c.put(x, y + 1, max(tone - 2, 0))
        else:
            c.put(x, y, tone)
            c.put(x + math.cos(a + 1.2 * k), y + math.sin(a + 1.2 * k), max(tone - 1, 0))
    return c


def slash_frame(aim, sweep, f):
    c = Canvas(SLASH_SIZE, SLASH_SIZE, ICE)
    return crescent(c, SLASH_SIZE, SLASH_OUTER, SLASH_HALF, aim, sweep, (f + 0.5) / FRAMES, seed=17)


def spin_frame(f):
    c = Canvas(SPIN_SIZE, SPIN_SIZE, ICE)
    return crescent(c, SPIN_SIZE, SPIN_OUTER, math.pi, -math.pi / 2, 1, (f + 0.5) / FRAMES, seed=23, full=True)


def gen_slash():
    rows = []
    for view in range(ANGLES):
        aim = TAU * view / ANGLES
        for sweep in (1, -1):
            rows.append([slash_frame(aim, sweep, f).image() for f in range(FRAMES)])
    return sheet(rows, FRAMES)


def gen_spin():
    return sheet([[spin_frame(f).image() for f in range(FRAMES)]], FRAMES)


HIT_SIZE = 32


def hit_frame(sweep, f):
    """Разрез по врагу: белая черта наискось вспыхивает и раскалывается на осколки."""
    c = Canvas(HIT_SIZE, HIT_SIZE, ICE)
    t = (f + 0.5) / FRAMES
    xs, ys = grid(HIT_SIZE, HIT_SIZE)
    cx = cy = HIT_SIZE / 2
    direction = np.array([math.cos(math.radians(-35 * sweep)), math.sin(math.radians(-35 * sweep))])
    normal = np.array([-direction[1], direction[0]])
    along = (xs - cx) * direction[0] + (ys - cy) * direction[1]
    across = (xs - cx) * normal[0] + (ys - cy) * normal[1]
    grow = ease_out(t / 0.3)
    length = 13.0 * grow
    thick = 2.2 * (1.0 - ease_in((t - 0.25) / 0.6)) * (1.0 - np.clip(np.abs(along) / max(length, 0.1), 0, 1) ** 2)
    level = np.where((np.abs(along) <= length) & (np.abs(across) <= thick + 0.3),
                     1.0 - np.abs(across) / (thick + 1.0) - max(t - 0.4, 0) * 1.2, -1.0)
    c.heat(level, EDGES)
    g = rng(77 + (sweep > 0))
    for k in range(10):
        s = g.uniform(-1, 1)
        age = t - 0.15
        if age < 0:
            continue
        side = 1 if k % 2 else -1
        x = cx + direction[0] * s * 11 + normal[0] * side * age * g.uniform(8, 18)
        y = cy + direction[1] * s * 11 + normal[1] * side * age * g.uniform(8, 18) + age * age * 20
        c.put(x, y, 5 if age < 0.15 else 4 if age < 0.35 else 2)
    return c


def gen_hit():
    return sheet([[hit_frame(s, f).image() for f in range(FRAMES)] for s in (1, -1)], FRAMES)


def main():
    out = {
        "blade_slash_sheet.png": gen_slash(),
        "blade_spin_sheet.png": gen_spin(),
        "blade_hit.png": gen_hit(),
    }
    OUT.mkdir(parents=True, exist_ok=True)
    for name, img in out.items():
        img.save(OUT / name, optimize=True)
        print("wrote", name)
    if len(sys.argv) > 2 and sys.argv[1] == "--preview":
        from PIL import Image
        folder = Path(sys.argv[2])
        folder.mkdir(parents=True, exist_ok=True)
        slash = out["blade_slash_sheet.png"]
        rows = [slash.crop((0, SLASH_SIZE * r, SLASH_SIZE * FRAMES, SLASH_SIZE * (r + 1))) for r in (0, 12, 13, 19)]
        rows.append(out["blade_spin_sheet.png"].resize((SLASH_SIZE * FRAMES, SLASH_SIZE)))
        img = Image.new("RGBA", (SLASH_SIZE * FRAMES, SLASH_SIZE * len(rows)), (40, 44, 56, 255))
        for i, row in enumerate(rows):
            img.alpha_composite(row, (0, i * SLASH_SIZE))
        img.resize((img.width * 2, img.height * 2), Image.Resampling.NEAREST).save(folder / "frostbound_attacks.png")


if __name__ == "__main__":
    main()
