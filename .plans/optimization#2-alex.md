# Оптимизация №2 — часть Alex: карты и тесты

Выделено из `.plans/optimization#2.md` (аудит 30.11.2026, HEAD `b27cea1`). Номера пунктов те же,
что в общем файле, замеры — там же, в разделе 8. Вторая половина работы — в
`.plans/optimization#2-ars.md`.

**Область:** `locations/**` (все карты, `locations/shared`, босс Пустоты) и `tests/**`
(кроме новых тестов из 3.6, их пишет Ars).

Обозначения: **[П]** подтверждено, **[?]** предположение. Приоритет: 🔴 высокий · 🟠 средний · 🟢 низкий.

Уже сделано (01.12.2026): весь раздел 1 (баги 1.1–1.7) и 2.1 (загрузка карт) целиком: остатки
(стволы чащи, BFS пещеры, `Image` в мелких художниках) и генерация под занавесом (`prepare()`,
коммит `d58cc83`). Из 2.1 открыт один вопрос: повторный переход в Пустоту (см. ниже).

---

## Общие места с Ars

| файл / пункт | кто ещё трогает | как договориться |
|---|---|---|
| `core/game_settings.gd` | Ars (2.3: отложенное сохранение ползунка) | 3.1 добавляет только флаг `persist` и проверку в `_save()`. Сделать первым и смержить, Ars ставит таймер поверх |
| `tests/run_all.gd` | Ars (3.6: новые тесты в список) | 3.3 (таймаут) смержить раньше, Ars добавляет строки в список после |
| `tests/support/nelvar_test.gd` | новые тесты Ars из 3.6 | после 3.2 `_finish` падает при `_checks == 0`, предупредить Ars |
| `.gdshaderinc` (4.3) | 7 шейдеров в `ui/`, 1 в `fx/` | Alex создаёт файл и переводит шейдеры карт, Ars потом подключает свои |
| пути `ui/main_menu/elements/*.tres` в `.tres` карт | Ars (4.2: реальности переезжают в `core/realities/`) | Ars делает переезд одним коммитом и сразу мержит; Alex подтягивает до правок `.tres` карт |
| `current_scene` в тестах | Ars (4.5: `player_attacks` без `current_scene`) | после правки Ars установку `current_scene` в тестах можно убрать |
| 5.2 (Nearest по умолчанию, 89 мест) | оба | делает Ars последним, когда обе ветки смержены |
| `core/game_flow.gd`, `core/location.gd` (область Ars) | Alex уже поменял в `d58cc83`: загрузка сцены и `prepare()` на потоке под занавесом, `prepared`, `scene_value()` | уже в ветке, Ars в курсе. Если для Пустоты → Пустоты понадобится снова трогать `GameFlow`, договориться с Ars заранее |

---

## Порядок работ

1. **Тестовая инфраструктура** (полдня): 3.1, 3.2, 3.3, `arg_int` во всех тестах (3.5).
2. **Решение по механикам чащи** (4.1): вернуть или удалить. Вместе с ним закрывается
   часть 3.2.
3. **Время тестов** (3.4).
4. **Мелочи кадра на картах** (2.3, часть карт).
5. **Структура карт** (4.2, 4.3 между стихиями и Воздух, 4.5 большие файлы карт).
6. **Мёртвый код** карт и тестов (4.4) — заодно с соседними правками.
7. ~~По желанию: остатки 2.1.~~ Сделано 01.12, см. общий файл.
8. По желанию: повторный переход Пустота → Пустота (~2 с против 0.4–0.6 с у первого).

---

## 2. Производительность

### 2.1. Загрузка карт — сделано 01.12 (подробности и замеры в `.plans/optimization#2.md`, 2.1)

Остатки из прошлой версии этого файла закрыты: `value_noise` в стволах чащи вписан, BFS пещеры
заменён на отрезки строк + union-find, обрыв острова и `thicket_painter` пишут байты. Сверху
`GameFlow` грузит сцену и запускает `static func prepare()` карты на потоке, пока опускается
занавес. Пещера до первого кадра 789–872 → 529–563 мс.

Что осталось:

- **Пустота → Пустота**: повторный переход занимает ~1.9–2.1 с, первый 0.4–0.6 с. Так было и до
  правок, причину не искали. Начать с замера стадий перехода (`_load_ahead`, `instantiate`,
  `_build`, `PaintQueue`) на втором заходе. Если причина в `GameFlow`, предупредить Ars.
- Новая карта или новый генератор: делать `static func prepare(scene, world_seed)` и брать
  `prepared` в `_build()`, как пять нынешних карт. Иначе генератор снова идёт после занавеса.

Проверять так же: `tests/art_prints.gd` (отпечатки байт-в-байт) и `tests/bench.gd --only=load`.

### 2.3. 🟢 Кадр: мелочи на картах [П]

- Чаща:
  - `thicket_light.gd:132-159` каждый кадр пересобирает массивы ям и бликов (`filter` с лямбдой, `slice`) и шлёт 6 uniform'ов без изменений;
  - `thicket_main.gd:358` каждый кадр делает `art.dews.duplicate()`;
  - `falling.gd:166-167` дважды вызывает `queue_redraw` каждый физический кадр, даже без желудей; `_dithered_ellipse` даёт ~250 `draw_rect`;
  - `ants._draw` даёт ~1 500 `draw_rect` за кадр без отсечения по экрану.
- Общее (`locations/shared`):
  - `cloud_sea.gd:115` каждый кадр шлёт константу `hole_amount` на 3 слоя;
  - `smoke.gd:141` каждый кадр делает `wisps + plumes` и рисует без отсечения.
- Пещера и вулкан:
  - `cave_main.gd:480-481` каждый кадр копирует и сортирует гейзеры;
  - `cave_data.gd:329` `icy_at` создаёт словарь на вызов; `ice_at` вызывается 3 раза за физический кадр;
  - `geysers.gd` (обе карты), `floaters.gd:26`, `fire_critters.gd:115` вызывают `queue_redraw` каждый кадр впустую;
  - `ice_depths.gd:196` каждый кадр ставит неизменный `texel_size`;
  - `crater_island.gd:81-86`: 4 uniform'а на льдину за кадр, хотя у устойчивых льдин `sink/warn/hot` всегда 0. `time` можно сделать глобальным uniform'ом;
  - `lava_splashes.gd:147-163` [?]: до 40×80 вызовов `lava_depth` за один кадр раз в 7–12 с, возможен рывок.
- Пустота:
  - `void_hazard.gd:47-49` перерисовывает оба холста каждой опасности каждый кадр (у половины нет `_draw`);
  - `void_threads.gd:47-49` перерисовывает нити весь бой;
  - `void_rift.gd:370`, `void_trail.gd:310`: новый `RandomNumberGenerator` на каждый `_draw_glow`;
  - `the_one_body.gd:363-466`: 7+ словарей за кадр и `push_front` в историю;
  - `boss_sound.gd:119`: `get_nodes_in_group().size()` вместо `get_node_count_in_group()`.

Попутно (раздел 8.2): у босса редкие пики 7–8.5 мс в фазах I, II и IV при среднем ~1 мс.
Вероятно, это создание опасностей и их текстур.

---

## 3. Тесты

### 3.1. 🔴 Тесты работают с настоящими настройками игрока [П]

Автозагрузка `GameSettings` в каждом тесте читает `user://settings.cfg`
(`game_settings.gd:107-133`). По умолчанию там включены `pause_on_focus_loss` и
`background_fps = 30`. В окне при потере фокуса кадры режутся до 30 (или 10), а меню паузы
открывается само (`pause_menu.gd:209-214`). При этом `create_timer()` в тестах идёт дальше
(process_always).

Проверено 30.11: падения `test_thicket` в окне это **не** объясняет. Тест прошёл в окне 4 раза
из 4, в том числе с ограничением 30 FPS. Для этого настройки подменялись через отдельный
`XDG_DATA_HOME`, настоящий cfg не трогался. Скорее всего, раньше в окне падали проверки мухоловок
по времени (запас ~70 мс: `test_thicket.gd:573-576` против `TRIGGER_TIME + SNAP_TIME`). Сейчас они
не выполняются, см. 3.2. Если мухоловки вернутся, эти падения, вероятно, тоже вернутся.

Сама проблема остаётся: тест зависит от настроек конкретного игрока. Кроме того,
`test_locations.gd:116-157` пишет в настоящий cfg и восстанавливает его, только если дошёл до
конца. Если тест упал, у игрока остаётся чужой `dev_start`.

**Исправить:** в `tests/support/nelvar_test.gd` до запуска теста:

- поставить `GameSettings` значения по умолчанию в памяти (`pause_on_focus_loss=false`,
  `background_fps=0`, `max_fps=0`);
- отключить `_save()`, например флагом `GameSettings.persist = false`.

Другой вариант: путь к cfg через аргумент `--settings=`.

### 3.2. 🔴 Тесты, которые проходят, ничего не проверив [П]

- `nelvar_test.gd:33-41`: `_finish()` печатает PASS даже при `_checks == 0`.
- `test_thicket` на фиксированном `SCENE_SEED` молча делает `return`, если подходящего места нет:
  `_check_loose` :451, `_check_resin` :547, `_check_flytrap` :563, `_check_puffball` :604/617,
  `_check_fade` :741. Мухоловки, рыхлая земля и смола выключены в конфиге (см. 4.1), так что
  три проверки сейчас **не выполняются вообще**.
- Тот же приём в `test_cave.gd:692-694` (`continue`) и `test_mutations.gd:201`.

**Исправить:** вместо голого `return` писать `_check(false, "no X on seed")`, как
`tested_shore` в `test_world.gd:150`. `_finish` должен падать при `_checks == 0`.

### 3.3. 🟠 `run_all.gd` без таймаута [П]

`run_all.gd:118`: `OS.execute(..., true)` без ограничения времени. Ошибка разбора в `--script`
вешает Godot, это известная особенность из памяти проекта, и вместе с ним зависает весь прогон.

**Исправить:** `OS.create_process` + опрос + `OS.kill` по лимиту на тест.

### 3.4. 🟠 Время тестов уходит на фиксированные ожидания [П]

База (раздел 8.4): тяжёлые тесты 228 с — `void` 79 с, `crater` 46 с, `cave` 43 с, `thicket` 29 с,
`world` 27 с, `forest` 5 с.

- `test_thicket`: ~18 с явных `create_timer`. К ним добавляется `_heal()` (:759-761), который 9 раз ждёт по 1.1 с только ради окончания неуязвимости. Всего ~27 с простоя.
- `test_cave`: ~7.5 с плюс 5 × (`FALL_TIME` + 0.6–0.8).
- `test_crater`: ~5.8 с плюс ожидания `DESCENT`/`WARN_TIME`.

**Исправить:** в `_heal` сбрасывать `_invulnerability_left` напрямую, а длинные ожидания
гонять с `Engine.time_scale`, как `test_void.gd:137`.

### 3.5. 🟢 Дублирование и мусор в тестах [П]

- `arg_int()` (`nelvar_test.gd:54`) никто не использует. Пять тестов разбирают `--seeds=`
  вручную: cave :27, void :14, world :11, crater :26, thicket :33.
- `run_all.gd:73` и `DEVELOPMENT.md:735` передают `test_forest` параметр `--seed=20261120`, но тест
  аргументы не читает (12 сидов зашиты).
- `test_thicket.gd:23` `HOPPER` не используется.
- Перенести в `tests/support`:
  - `_place`/`_push` (`test_cave.gd:818-845` ≈ `test_thicket.gd:764-792`);
  - нажатие и отпускание направлений (void, world, forest, crater);
  - `_fresh_world`/`_add_player`/`_frames` (whistler ≈ runner).

---

## 4. Структура

### 4.1. 🔴 Выключенные механики чащи [П]

`thicket_hazard_stage.gd:7-9` вызывает только `_resin` и `_puffballs`. В `thicket_config.gd`
`flytrap_groups`, `loose_patches` и `resin_lobes` равны `Vector2i(0, 0)`, и ни `.tres`, ни тесты их
не переопределяют. В игре `data.flytraps`, `data.loose` и `data.resin` всегда пусты, но живут:

- весь `flytraps.gd` (216 строк);
- рыхлая земля, растрескивание и открытие ям в `thicket_main.gd:273-307`;
- задачи ловушек в `thicket_art.gd:73-79`, `paint_flytrap`, uniform `crack`;
- каналы loose/resin в `thicket_field._light`;
- проверки `loose_depth`/`flytrap_at` **каждый кадр** в `is_safe_spot`/`_in_hazard`;
- мёртвые `_loose`, `_flytraps`, `_trap_room`, `_add_trap`, `_garden` в генераторе (отмечены
  ещё в прошлом плане).

Корни тоже выключены (`roots_per_giant = (0, 0)`): стадия корней и `root_painter` работают только
в конфиге тестов.

**Решение:** для каждой механики выбрать «вернуть» или «удалить». Если удалить, уйдёт
~600 строк, и с ними обе проблемы 3.2. Если вернуть, тесты должны падать, когда механики нет.

### 4.2. 🟠 Файлы не на своём месте (часть карт) [П]

| что | где сейчас | куда |
|---|---|---|
| `shared/cloud_shadows.gdshader`; используется только вулканом | `locations/shared/` | `locations/fire/crater/` |
| `shared/prop.gd` типизирован `NelvarPropData.PropSpec`/`NelvarPropArt` из `air/islands`, что нарушает правило «общее не знает стихий». 18 файлов берут из него только константы | `locations/shared/` | константы (`WORLD_LAYER`, `rock_layer`, `footprint_polygon`…) в общий класс, сам узел камня или куста в `air/islands/` |

Отдельно: `ice/common` и `fire/common` (`NelvarIceData`, `NelvarIcePainter`, `NelvarIceHazards`,
`NelvarFireField`) сейчас имеют по одному потребителю. Это нормально, пока планируются вторые
карты стихий. Если нет, базу можно слить с картой.

### 4.3. 🟠 Дублирование кода (карты) [П]

**Между стихиями** (просится в `locations/shared/`):

- Узлы вещей: `ice_thing.gd`, `fire_thing.gd`, `earth_thing.gd` повторяют коллайдер,
  окклюдер, `set_gust` и наклон при рисовании; у льда и земли общие ещё и глаза. Нужен общий
  `NelvarThing`.
- Данные: `has_clearance`, `can_spawn_at` и сетка твёрдого из `finish()` скопированы 3 раза
  (`fire_data.gd:146-198`, `ice_data.gd:386-466`, `earth_data.gd:134-170`). Место им в `NelvarGround`.
- Тень: сделано в 2.1, `canvas.shadow()` принимает цвет. Остались однострочные обёртки
  `_shadow` в `ice_painter.gd:86` и `fire_painter.gd:93`, их можно убрать.
- Гейзеры: `ice/cave/geysers.gd` и `fire/crater/geysers.gd` (`Puff`/`Drop`, цикл, `_count`, `_bake`);
  `_bake` есть ещё в `shared/smoke.gd:99`.
- Сетка генератора `_add`/`_nearby`: `crater_layout.gd:25-40`, `cave_thing_stage.gd:27-42`, `thicket_layout.gd:405`.
- Поля `_pixel`/`_box`/`texture()`: `fire_field.gd:43-62`, `cave_field.gd:108-140`, `thicket_field.gd:103-115`.
- Разовый выброс частиц: `thicket_main._puff:376`, `falling._dust:291`, `ice_hazards.puff:223`.
- Шейдеры: `hash12`, `value_noise`, `bayer` скопированы в ~15 `.gdshader`. Вынести в один
  `.gdshaderinc` в `locations/shared/` (шейдеры `ui/` и `fx/` подключит Ars).

**Воздух:**

- `_inside`/`_on_edge` (`tree_painter` = `prop_painter`);
- `prop_painter._outline_silhouette` повторяет canvas;
- `NelvarGiantArt.ramp` повторяет `NelvarPixelArt.ramp`;
- `index_trails` вызывается дважды (`thicket_generator.gd:32` и `earth_data.finish:153`).

Все правки арта проверять `tests/art_prints.gd`.

### 4.4. 🟢 Мёртвый код карт и тестов (0 ссылок в репозитории) [П]

- **Чаща:**
  - `const Part` в `thicket_main.gd:28`;
  - в `thicket_data`: `count_trees`, `in_tunnel`, `root_part_at`, `SDF_SCALE`, `TREE_NAMES`;
  - `ants.ant_positions`, `puffballs.cloud_at`, `thicket_field.light_texel`;
  - `thicket_painter.ramp_at` и пустые `var x` / `x += 0` (:140, :147).
- **Воздух:** `world_data.EDGE_LAYER_NUMBER`.
- **Лёд и Огонь:**
  - `cave_main._update_holes` (комментарий говорит, что его вызывают тесты, но это не так);
  - `cave_data.main_halls`, `cave_data.passage_depth`;
  - `Thing.is_plant` в `ice_data` и `fire_data`;
  - `fire_art.FLOW_KEY`: ветка FLOW в `fire_molten.gdshader:41` никогда не работает.
- **Пустота:**
  - `NelvarVoidData.route_pieces()`, `NelvarVoidArena.boss_spawn_position()`;
  - `var outline` в `bubble_pop_fx.gd:13`.
- **Тесты:** `arg_int`, `HOPPER` (см. 3.5).
- **Используется только тестами** (оставить, но с пометкой):
  - `NelvarThicketField.build`;
  - одноразовые `paint_trunk`/`paint_fallen`/`paint_plate`.

### 4.5. 🟢 Большие файлы карт

- `the_one.gd` (864 строки): движение, «мозг», 8 атак и планировщик лабиринта. Атаки и
  `maze_plan` вынести в `the_one_attacks.gd`;
- `thicket_painter.gd` (984, после 2.1 вырос), `ice_painter.gd` (796), `cave_data.gd` (757). Из
  `cave_data` можно вынести сетку путей спавнера (Дейкстра, :647) в отдельный класс, как
  `NelvarThicketRoutes`.
- Устаревший комментарий: `the_one_body.gd:74`.
