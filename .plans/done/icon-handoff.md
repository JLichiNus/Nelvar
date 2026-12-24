---
name: icon-handoff
overview: "Передача между чатами: переделка иконок мутаций тела и правил во втором поколении (tools/icon_art.py) по процессу «10 вариантов — пользователь выбирает номер». Все 17 иконок переделаны."
status: done
isProject: false
---

# Передача: переделка иконок мутаций

Статус: **сделано** — все 17 иконок мутаций тела и правил переделаны во втором поколении (`tools/icon_art.py`), как раньше иконки способностей всех четырёх Странников. Документ оставлен как описание процесса и рендерера на будущее.

## Что переделываем

Мутации способностей показывают иконку своей способности и значок в углу ([ui/mutations/mutation_icon.gd](../../ui/mutations/mutation_icon.gd)). Их не трогаем. Свой рисунок есть у 17 мутаций, файлы `assets/textures/ui/mutation_<id>.png`:

| Слой | id |
|---|---|
| Тело (фон BG_BODY, лиловая плоть) | light_body, stone_skin, fury, swelling, short_breath, hunger, overgrowth, thick_blood, restlessness |
| Правила (фон BG_RULE, сланец) | hollow_vortex, rooting, storm_core, last_breath, greed, fragile_vessel, blood_price, forsaken |

- **Готово** (второе поколение, `ART_MUTATIONS` в gen_ui.py, палитра `BODY_ART`): light_body (перо и линии скорости, seed 2), stone_skin (выпад разбивается о плиту, 6), fury (треснувшее сердце с лучами, 7), swelling (шар лопается по швам, 8), short_breath (залп, один снаряд ушёл вкривь, 13), hunger (вихрь крови в тёмную глотку, 11), overgrowth (крест исцеления, 7), thick_blood (тёмная капля с ярким ободом, 20), restlessness (двойная спираль наискось, 1) — слой «Тело» готов целиком. Правила (палитра RULE_ART в gen_ui.py): hollow_vortex (смерч с тёмной трещиной, 11), rooting (купол корней над землёй, 9), storm_core (молния-стрела вверх, 4), last_breath (каменное сердце на фоне вспышки, 13), greed (стопка монет с огнём, 5), fragile_vessel (каменное сердце со светящейся трещиной, 4). blood_price (песочные часы с кровью, 1), forsaken (веер карт: твоя светлая, чужие в трещинах, 4) — **все 17 мутаций переделаны**, старые `mut_*`, `MUTATION_ICONS` и неиспользуемые помощники из gen_ui.py удалены. Заметка (на момент передачи): `focus.png`, `panel.png`, `toggle_on.png` расходились с генератором, полный прогон `gen_ui.py` без флагов их перезапишет. Снимок HUD в кратере не покажет greed/fragile_vessel: тамошний Странник их не берёт, `grant` вернёт false. Для правил в черновиках (variants4.py в scratchpad) палитра RULE: фон из BG_RULE с тёмной ступенью (4, 5, 8) внизу, рисунок фиолет → белый, камень — холодный сланец, обводка (10, 10, 20). Ярость — сердце, поэтому Разбуханию нужен другой образ. Мрачные черепа для Ярости пользователь отверг: в пикселях не вышло.
- Рисуют их функции из списка `ART_MUTATIONS` в [tools/gen_ui.py](../../tools/gen_ui.py). Пересборка: `python3 tools/gen_ui.py --mutation-icons [id...]`.
- Названия, стадии и описания — в [mutations/mutation_catalog.gd](../../mutations/mutation_catalog.gd), например `M.create(&"light_body", "Лёгкое тело", ...)`. Смысл слоёв — GDD §3 и §3.5 «Слои мутаций и каталог».
- Плитка мутации того же размера, что иконка способности: 24×24 арт-пикселя, сохраняется ×2 (48 px). Рисуется 1:1 в рамке; внизу поверх иконки идут точки стадий на тёмной полосе, так что нижние ~3 пикселя частично закрыты.

## Процесс, который нравится пользователю

1. Берём по одной или по несколько иконок, как скажет пользователь. На каждую иконку рисуем **10 вариантов**, если пользователь попросит — больше (для Молота было 30).
2. Сначала читаем описание мутации, рисуем, сами смотрим лист и **переделываем откровенно слабые варианты**, потом показываем.
3. Показываем один сводный лист: крупно ×8 и строку «как в игре» ×2 с текущей иконкой слева. Отправляем через SendUserFile и задаём вопрос через wrap_up. Пользователь отвечает номерами: «пассивка: 5, ЛКМ: 8…».
4. Выбранное переносим в gen_ui.py так, чтобы оно совпадало с вариантом **пиксель в пиксель**. Проверяем, что остальные PNG не изменились. Затем делаем `--import` и скриншот в игре.
5. Ничего не коммитим, пока пользователь не попросит.

Что нравится (лучшая иконка, по словам пользователя, — Ледяная гробница: веер стужи 110° с лучами инея и кристаллами по кромке):
- **один крупный жест на всю плитку**: серп, веер, спираль, волна дуг, ряд кристаллов;
- сильный контраст: светящийся рисунок на тёмном фоне, свет из-за рисунка;
- один цвет на стихию или слой.

Что не нравится и отбрасывается:
- всё, что читается как **лицо**: две тёмные точки и черта, «глаза» в шарах, кулаки с прорезями;
- мелкие враги-кляксы с глазами;
- перегруженные сцены из многих частей;
- кулаки на 24 px: с деталями выходят «роботы», силуэтом — пятно;
- шахматка дизеринга на больших плоских камнях. Камню давать тона ровно по ступеням 0, .25, .5, .75, 1.

## Рендерер второго поколения: `tools/icon_art.py`

- Рисуем векторно на `Art(center, outline=True, sparks=0)`:
  - `poly`, `circle`, `ellipse`, `crescent`, `stroke`, `trail`, `arc`, `ring`, `rays`, `flame`, `shard`, `arrowhead`;
  - значение `value` — число 0..1 или функция `(X, Y)`;
  - для `arc`/`trail` можно `fade(v0, v1)` по t.
- Материалы:
  - `GLOW` — рисунок по рампе `glyph`;
  - `STONE` — по рампе `rock`;
  - `SEP` — разделитель цветом обводки;
  - `BACK` — тёмная деталь фона.
- `render(art, Palette(outline, bg[7], glyph[6], rock[5]), seed)` даёт плитку 24×24. В ней фон со светом из `center`, ореол, виньетка, искры по `seed`, фаска и обводка.
- `PixelArt(pixels, dark, center, sparks)` кладёт старый пиксельный рисунок на новый фон (так сделан Взмах пламени).
- В gen_ui.py: палитры `AIR_ART`, `EMBER_ART`, `SOUL_ART`, `ICE_ART`, `EARTH_ART`, функции `art_*`, список `ART_ICONS = ((имя, функция, палитра, seed), ...)`, `make_art_icons(names)`, флаг `--art-icons [name...]`. Сохраняет `save_scaled(..., f"ability_{name}.png", ICON_SCALE)`.
- Помощники Ваятеля: `_rock_tone`, `_rock_spike`, `_glow_crack`.

Для мутаций понадобится:
- две палитры — тело и правила, на основе `BG_BODY`/`BG_RULE` и цветов `FLESH`, `BLOOD`, `LEAF`, `VIOLET`, `BONE`, `CLAY`;
- свой список, например `ART_MUTATIONS`, и сохранение с префиксом `mutation_`.

У рендерера одна рампа рисунка на плитку. Если мутации нужен второй цвет, его даёт `STONE` (рампа `rock`).

## Окружение (NixOS)

Python с numpy и Pillow:

```bash
nix-shell -p 'python3.withPackages(p: [p.numpy p.pillow])' --run "python3 ..."
```

После смены PNG:

```bash
~/.local/bin/godot-nelvar --headless --import --path .
```

Тесты по одному:

```bash
~/.local/bin/godot-nelvar --headless --path . --script tests/test_mutations.gd
```

```bash
~/.local/bin/godot-nelvar --headless --path . --script tests/test_ui.gd
```

- Скриншоты: `Xvfb :97 -screen 0 1280x800x24 &`, затем `DISPLAY=:97 WAYLAND_DISPLAY= ~/.local/bin/godot-nelvar --path . --display-driver x11 --audio-driver Dummy --script <скрипт.gd> -- <out.png>`. Скрипт — SceneTree, который в `_init()` ставит `load("res://core/game_settings.gd").persist = false`, строит сцену, ждёт кадры и делает `root.get_texture().get_image().save_png(...)`. Для мутаций удобно выдать их консольной командой `/mutation give <id> [стадия]` ([ui/console/console_commands.gd](../../ui/console/console_commands.gd)) и снять полосу мутаций HUD или экран выбора.
- Шрифт для подписей на листах: `/nix/store/71ypi9h92rrm0dnj3ag4vxpfmmrgxfaa-dejavu-fonts-2.37/share/fonts/truetype/DejaVuSans(-Bold).ttf`.
- Черновики и листы держать в scratchpad сессии, не в проекте.

## Черновой скрипт вариантов (шаблон)

```python
"""Запуск: python3 variants.py <корень проекта> <папка вывода>"""
import math, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT, OUT = Path(sys.argv[1]), Path(sys.argv[2])
sys.path.insert(0, str(ROOT / "tools"))
import icon_art as ia
from icon_art import Art, GLOW, STONE, SEP, BACK, fade

FONT = "/nix/store/71ypi9h92rrm0dnj3ag4vxpfmmrgxfaa-dejavu-fonts-2.37/share/fonts/truetype/DejaVuSans-Bold.ttf"
PAL = ia.Palette(outline=(24, 10, 26), bg=[...7 цветов...], glyph=[...6...], rock=[...5...])


def v01():
    """Короткое описание идеи — попадёт в разговор с пользователем."""
    a = Art(center=(12.0, 12.0), sparks=2)
    ...
    return a


def sheet(name, title, icons, cols=5):
    """Крупно ×8 с номерами, внизу строка ×2: текущая иконка и все варианты."""
    big, pad = 24 * 8, 24
    font, small = ImageFont.truetype(FONT, 26), ImageFont.truetype(FONT, 14)
    rows = (len(icons) + cols - 1) // cols
    per_line = 15
    W = max(pad + cols * (big + pad), pad + 76 + per_line * 64)
    H = 60 + rows * (big + pad + 36) + 40 + ((len(icons) + per_line - 1) // per_line) * 80
    img = Image.new("RGBA", (W, H), (24, 24, 30, 255))
    d = ImageDraw.Draw(img)
    d.text((pad, 16), title, fill=(235, 235, 240), font=font)
    for i, icon in enumerate(icons):
        x, y = pad + (i % cols) * (big + pad), 60 + (i // cols) * (big + pad + 36)
        d.text((x, y), str(i + 1), fill=(230, 230, 230), font=font)
        img.paste(icon.resize((big, big), Image.NEAREST), (x, y + 32))
    y0 = 60 + rows * (big + pad + 36) + 10
    d.text((pad, y0), "x2, как в игре: сейчас | варианты", fill=(180, 180, 190), font=small)
    y0 += 24
    img.paste(Image.open(ROOT / f"assets/textures/ui/mutation_{name}.png").convert("RGBA"), (pad, y0))
    for i, icon in enumerate(icons):
        x, y = pad + 76 + (i % per_line) * 64, y0 + (i // per_line) * 80
        img.paste(icon.resize((48, 48), Image.NEAREST), (x, y))
        d.text((x + 18, y + 52), str(i + 1), fill=(200, 200, 200), font=small)
    img.save(OUT / f"sheet_{name}.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    fns = [v01]  # ... v10
    icons = [ia.render(fn(), PAL, seed=i) for i, fn in enumerate(fns, 1)]
    for i, icon in enumerate(icons, 1):
        icon.save(OUT / f"light_body_{i:02d}.png")
    sheet("light_body", "Лёгкое тело", icons)
```

- Несколько листов складываются в один `all_sheets.png` вертикально, так пользователю удобнее.
- seed варианта равен его номеру. Тот же seed пишем в список gen_ui.py, иначе разойдутся искры фона.
- Сверка выбранного: `Image.open(asset).tobytes() == Image.open(draft).resize((48, 48), 0).tobytes()`.
