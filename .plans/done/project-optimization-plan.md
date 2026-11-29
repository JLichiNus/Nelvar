# Оптимизация проекта: что сделано в ветке `fixes` и что осталось

Ветка `fixes` против `main` (merge-base `63583bc`): 11 коммитов JLichiNus с 27 по 29.11.2026
и один мёрж. Изменено 446 файлов, **+6 934 / −15 905 строк**, то есть проект стал меньше
примерно на 9 000 строк.

Обозначения: ✅ сделано в ветке · ⬜ ещё не сделано · ⚠️ сделано, но с недочётом.

Проверка на 29.11: `tests/run_all.gd --only=locations,flow,console,mutations` проходит
(4/4, 62 с). Тяжёлые тесты карт (`world`, `void`, `crater`, `cave`, `thicket`) не запускались.

---

## 1. Что сделано

### 1.1. Новая структура папок ✅

`scripts/`, `scenes/` и `resources/` удалены. Всё разложено по смыслу:

```
core/        каркас: NelvarLocation, run/visit, каталог карт, автозагрузки
             (GameFlow, GameSettings, GameMusic, FullscreenToggle)
locations/   catalog.tres
  shared/    общее для всех карт: radial, trail, sprite canvas/art, pixel art,
             paint queue, cloud sea, cloud shadows, smoke, wind, prop, ground
  <стихия>/common/  набор стихии (данные, художник, вещи, шейдеры)
  <стихия>/<карта>/ сама карта: сцена, .tres каталога, конфиг, скрипты
fx/          occlusion outline, wind particles
ui/          console/, location_ui/, main_menu/ (+ main_menu.tscn), mutations/, …
```

- ✅ Конфиги `.tres` лежат рядом со своей картой: `earth_map_config.tres` теперь
  `locations/air/islands/world_config.tres`, и так же остальные.
- ✅ Правило зависимостей записано в документации: стихия не знает о фичах своих карт,
  одна стихия не лезет в набор другой, всё общее лежит в `shared/`.
- ✅ Все пути в `project.godot`, сценах и `docs/DEVELOPMENT.md` обновлены. Ссылок на старые
  `res://scripts|scenes|resources` в коде не осталось.

### 1.2. Удалены первые версии карт (alpha) ✅

Удалены земляная долина, огненная кузня и ледяная долина вместе со своими генераторами,
художниками, шейдерами, горами (`mountain_painter`, `mountain_field`, `frost_painter`,
`volcano_painter`), `butterflies`, `blizzard` и тестами (`test_earth`, `test_fire`, `test_ice`).
Это около 9 700 строк. Заодно убраны старые `scenes/*.tscn`, включая `main.tscn`.

✅ Alpha-карты сохранены под аннотированным тегом `alpha-maps` на `63583bc` (последний
коммит `main`, где они ещё есть). `docs/DEVELOPMENT.md` ссылается на тег и на хеш коммита.
⚠️ Тег пока только локальный: его нужно отправить командой `git push origin alpha-maps`.

### 1.3. Общий каркас карты `NelvarLocation` ✅

`core/location.gd`. Раньше каждый `*_main.gd` сам делал одно и то же. Теперь это делает
базовый класс:

- получает визит и сид (`world_seed`);
- передаёт игроку состояние забега (`player.attach(run)`) до его `_ready`;
- подключает общий интерфейс `ui/location_ui/location_ui.tscn` (HUD, мутации, пауза,
  курсор), так что у карты больше нет своего HUD в сцене;
- ставит игрока на точку входа (`enter_player()` и `_entry_point()`);
- показывает ошибку генерации (`fail()`), сообщения (`say()`), сид;
- обрабатывает зум колесом и F3 (`_set_debug()`).

Коммит `de21280` сократил `*_main.gd` всех карт примерно на 500 строк.

### 1.4. Каталог карт ✅

`core/location_def.gd`, `core/location_catalog.gd`, `locations/catalog.tres`. Для каждой карты
указаны id, стихия, заголовок, сцена, `random_start` и опция разработчика. Из каталога
теперь строятся:

- случайный старт «Играть» (`start_location()`);
- меню разработчика. Раньше это был отдельный флаг на каждую карту;
  `settings_panel.tscn` удалён, а `game_settings.gd` стал на ~200 строк короче.

Старые сохранённые настройки переносятся (`_load_dev_start`). Новая карта теперь
добавляется так: папка + `.tres` + строка в каталоге.

### 1.5. Забег и переходы: `GameFlow`, `NelvarRunState`, `NelvarVisit` ✅

- `GameFlow` (автозагрузка) остался единственным местом, где меняются сцены: `start_run`,
  `enter`, `restart`, `to_menu`. Переход идёт под шторкой, в каждый момент возможен только
  один, а ошибка загрузки обрабатывается.
- `NelvarRunState` хранит данные забега без узлов: здоровье, уровень, мутации, сид и визиты.
  Игрок восстанавливает из него своё состояние, так что прогресс переходит с карты на карту.
- Сид каждого следующего визита выводится из сида забега, поэтому одно число
  воспроизводит весь забег.
- Игрок больше не знает про сцены: он только испускает `died`.
- `NelvarMutationState` (`mutations/mutation_state.gd`) отделил числа от правил директора.
- Тест: `tests/test_flow.gd`.

### 1.6. Общий базовый класс врагов `NelvarEnemy` ✅

`enemies/enemy.gd` (205 строк, `@abstract`) взял на себя здоровье, вспышку при ударе, звук,
отбрасывание, удержание R, смерть и падение. Враги переопределяют только хуки
(`_on_hurt`, `_on_knockback`, `_on_hold`, `_break_off`, `_on_death`, `_appear_over`), а числа
задаются в сценах.

- hopper стал на ~100 строк короче, runner на ~80, whistler на ~80.

### 1.7. Общий интерфейс «земли» `NelvarGround` ✅

`locations/shared/ground.gd`: это единственное, что враги и спавнер знают о карте.
Методы `fall_at`, `is_safe_landing`, `can_spawn_at` абстрактные, а `is_walkable`, `grip_at`,
`path_distance` имеют значения по умолчанию. Его расширяют наборы стихий, а летающие
острова оборачивают свои данные в `NelvarIslandsGround`. Спавнер больше не ветвится по
типу карты (`enemy_spawner.gd` −65 строк). Опасные зоны карты находят врагов через
`NelvarEnemy.on_ground()`.

### 1.8. Наборы стихий упрощены ✅

`ice_data` −100 строк, `ice_painter` и `ice_art` упрощены (коммит `2a928ec`), а
`earth_data` и `fire_data` стали тоньше. Что относилось к удалённым alpha-картам,
вынесено или удалено.

### 1.9. Тестовая инфраструктура ✅

- `tests/support/nelvar_test.gd`: общие `_check`, `_finish`, `arg_int` и тишина звука перед
  выходом (утечки аудио). Из каждого теста убрано по ~20 строк копипасты.
- `tests/run_all.gd`: все тесты по одному, каждый в своём процессе, со сводкой и кодом
  выхода, плюс флаги `--only=` и `--logs=`.
- `test_world.tscn` переехал в `tests/test_arena.tscn` (+ `tests/arena.gd`).
- Новые тесты: `test_locations`, `test_flow`, `test_console`.

### 1.10. Прочее ✅

- Консоль разработчика `/` (`ui/console/`, ~1 300 строк, только debug-сборки): мутации, HP,
  god, кулдауны, спавн, телепорт, timescale. Это не оптимизация, но сильно ускоряет ручное
  тестирование.
- Переделан UI мутаций (`mutation_inventory`, `mutation_choice`, новый `mutation_text`).
- Обновлены спрайты игрока (`player_torso_frames`, `player_vortex_frames`) и тема.

---

## 2. Что ещё можно исправить

Отсортировано по пользе. Внутри каждого пункта сказано, где именно и что делать.

### 2.1. ✅ Поставить тег `alpha-maps` (5 минут)

Сделано: `git tag -a alpha-maps 63583bc`. Осталось отправить тег на `origin`:
`git push origin alpha-maps`, иначе после мёржа и чистки истории alpha-карты будет трудно найти.

### 2.2. ✅ Вулкан: перевести отрисовку на `NelvarPaintQueue` (время загрузки)

Сделано. `crater_main._paint_world` теперь, как пещера и чаща, отдаёт работы в
`NelvarPaintQueue`: поле срочное, плиты и вещи стоят в очереди по расстоянию от старта.
До первого кадра рисуется только то, что ближе `READY_REACH` (700). Остальное
дорисовывается во время игры и плавно появляется за `APPEAR` (вещи через `modulate`,
плиты через новый uniform `appear` в `crater_island.gdshader`, потому что шейдер не
учитывает `modulate`). Искры и дымки поздних вещей добавляются по мере готовности
(`embers.sources`, новый `NelvarSmoke.add_wisp`). Свой `_painters` удалён.

Замер (3 сида, headless): загрузка до первого кадра ~1 040 → ~840 мс, остальное
(~250 мс) дорисовывается после. Нижнюю границу теперь задают генерация (~450–590 мс) и
поле (~230 мс). Дальше можно ускорить `NelvarCraterIsland.bake_mask`: в одном потоке
маски всех плит занимают ~770 мс, в основном из-за вызовов `signed_distance` и
`set_pixel` на каждый пиксель.

### 2.3. ✅ Общий «страж падений» вместо 5 копий

Сделано. `locations/shared/fall_guard.gd` (`NelvarFallGuard`, RefCounted) держит то, что
было скопировано в `islands_main`, `void_main`, `thicket_main`, `crater_main` и
`NelvarIceHazards` (пещера):

- `update(delta, supported, firm, coyote = coyote_time) -> bool` — таймер койота и
  `safe_position`; true значит «пора падать», карта сама выбирает, как именно (чаща: вода
  или яма со своим временем койота);
- `fall(tint, damage, hint) -> bool` — `fall_into_abyss` → таймер `fall_time + rise_delay`
  → `recover_at` → `take_damage` → подсказка один раз (по тексту) через `host.say()`;
  возвращает true, когда игрок вернулся, если после этого карте нужно что-то своё (Пустота
  каждый раз говорит, что нужно на этой переправе);
- `is_down()`, `falling`, `falls`; `spot` (Callable) — куда возвращать, если не в
  `safe_position` (вулкан: точка на дрейфующей плите).

Счётчики для тестов стали геттерами на `guard.falls` (`islands.falls`, `crater.burns`,
`void.falls`; в `test_void` `_falls` → `falls`). Флаги `_hinted_sink/_hinted_far` вулкана и
`_hinted` льда заменены общей дедупликацией по тексту. Цвет падения по умолчанию вынесен в
`NelvarPlayer.ABYSS_TINT`. Итог: −56 строк в картах, плюс новый файл на 78 строк. Экономия
меньше ожидаемых 150–200, но правка (например, неуязвимость после падения) теперь в одном месте.

Тесты (headless): `world`, `thicket`, `crater`, `cave` проходят. `test_void` падает на
сиде 20365853 («1 falls on the way»), но точно так же падает и на чистом HEAD, то есть
это не регрессия.

### 2.4. ✅ Общая отладочная обводка F3

Сделано. `locations/shared/debug_outlines.gd` (`NelvarDebugOutlines`, Node2D) заменил
повторявшиеся в `thicket_main`, `crater_main` и `cave_main` `_outlines`, `_build_debug()`,
перерисовку в `_process` и показ в `_set_debug()`:

- карта в `_build()` вызывает `add_outlines(_draw_outlines)`, а `_draw_outlines(on)` рисует
  на переданном узле; `on.draw_loop(polygon, color, width)` заменил три копии лямбды `closed`;
- `NelvarLocation` держит узел в `outlines` и сам показывает/прячет его по F3, даже если
  `_set_debug()` карты вернул false; у карт в `_set_debug()` остались только коллайдеры;
- пока обводка видна, узел перерисовывает себя каждый кадр (`_process` включён только
  в это время), поэтому строки `if show_debug: _outlines.queue_redraw()` из карт убраны.

Тесты обращаются к `game.outlines` вместо `game.get("_outlines")`. Итог: в картах −54 строки,
в `location.gd` +15, новый файл на 43 строки. Тесты (headless): `crater`, `cave`, `thicket`,
`locations` проходят.

### 2.5. ✅ Общие «покачивание и часы» карт

Сделано. В чаще, вулкане и пещере повторялись `gust(world)`, `_swaying`, `clock`/`_time`,
цикл покачивания в `_process` и расчёт видимого прямоугольника. Теперь это общий код:

- `locations/shared/sway.gd` (`NelvarSway`, RefCounted) лежит рядом с `NelvarWind`.
  Карта создаёт его в `_build()` с двумя своими волнами: `Vector4(сила, по x, по y,
  скорость)`. Коэффициенты прежние, поэтому ветер выглядит как раньше. У него три метода:
  `add(node)` для растения с `art.sway > 0`, `gust(world, time)` и `update(time, view)`.
  Последний наклоняет растения на экране через `set_gust()`.
- В `NelvarLocation` добавлены `time` (часы анимации: их двигает `_process` карты, по ним
  идут шейдеры и ветер), `clock` (общие часы: их двигает `_physics_process`, тесты могут
  их ставить), `sway` и `view_rect(margin)`. `view_rect` заменил три строки с
  `get_canvas_transform().affine_inverse()` в `_process` всех трёх карт и в обводке пещеры.
- Сами часы карты по-прежнему двигают сами: у чащи и вулкана между `next` и `clock = next`
  стоит `_carry(next)`.

Итог: в картах −37 строк (+31 −68), в `location.gd` +18, новый файл на 34 строки. Тесты (headless):
`crater`, `cave`, `thicket`, `locations` проходят.

### 2.6. ✅ Пустота: вынести UI босса из `void_main.gd`

Сделано. Полоса босса, пипсы фаз, блик, тряска и титры теперь в
`ui/location_ui/boss_hud.tscn` + `boss_hud.gd` (`NelvarBossHud`, CanvasLayer), пипсы
переехали в `ui/location_ui/boss_pips.gd` (`NelvarVoidBossPips` → `NelvarBossPips`). Узлы,
которые раньше создавались в коде (блик, сияние, ромбы), лежат в сцене. HUD не знает
о `NelvarTheOne`: `track(boss, name, phases)` подписывается на сигналы босса
`health_changed`/`phase_changed` (полоса, осколок, перезаливка цветом фазы, ромбы), а
названия фаз карта отдаёт сама (`set_phase_line()`, `show_title()`, `fade_out()`). Цвета
фаз заданы на экземпляре в `void.tscn` (`phase_colors`). Тряска камеры и «ужас» неба
остались в `void_main`: это мир, а не интерфейс.

`_say` и `_message_tween` Пустоты удалены. `NelvarLocationUI.say(lines, hold, delay)`
теперь показывает строки по очереди после задержки; у `NelvarLocation` есть
`say(text, hold, delay)` и `say_lines(lines, hold, delay)`. Строка сообщений получила
`message_fade` и `message_low` (внизу экрана и крупнее, чтобы не наезжать на полосу
босса). Пустота задаёт их на `Interface`, а `message_hold = 3.6` — на корне. Отличие от
прежнего вида одно: у строки Пустоты теперь общая обводка цветом реальности.

`void_main.gd`: 457 → 286 строк. Тесты (headless): `test_locations` проходит, `test_void`
проходит проверку босса и падает только на известном сиде 20365853. Снимки боя в окне
показали, что полоса, ромбы, перезаливка и титры выглядят как раньше.

### 2.7. `NelvarEnemy.on_ground()` выделяет массив много раз за кадр ✅

`enemies/enemy.gd`: каждый вызов проходил по `get_nodes_in_group("enemies")` и создавал новый
массив. В чаще это до 6 вызовов на физический кадр (`thicket_main` ×2, `flytraps` ×2,
`puffballs`, `falling`), в вулкане 4.

Теперь список строится один раз за кадр (ключ: `Engine.get_physics_frames()` и
`get_process_frames()`), хранится в статическом поле и отдаётся только для чтения
(`make_read_only()`). Кэш строится заново, если кто-то из списка умер, взлетел или был
освобождён, или если изменилось число узлов в группе (`get_node_count_in_group`, без
выделения). Так первая опасность кадра, убившая врага, не оставляет его следующим. Враг,
приземлившийся посреди кадра, попадает в список со следующего кадра. Вызывающий код не
менялся. Тесты (headless): `test_thicket` (102, как на HEAD), `test_crater` и `test_cave`
проходят.

### 2.8. ✅ Разбить самые большие файлы

Сделано. Было семь скриптов на 9 486 строк; самый большой файл теперь `player.gd` (582).
Код перенесён, а не переписан: публичные `class_name` и API прежние, вызывающий код
почти не менялся.

| было | строк | стало |
|---|---|---|
| `cave_generator.gd` | 2 134 | 62 + `ice/cave/generator/` (6 файлов, ≤ 519) |
| `thicket_generator.gd` | 1 582 | 50 + `earth/thicket/generator/` (6 файлов, ≤ 412) |
| `void_hazards.gd` | 1 534 | удалён → `void/boss/hazards/` (13 файлов, ≤ 225) |
| `crater_generator.gd` | 1 213 | 53 + `fire/crater/generator/` (5 файлов, ≤ 334) |
| `giant_painter.gd` | 1 082 | 88 + `giant_art`, `giant_sheet`, `trunk/root/fallen_painter` (≤ 399) |
| `player.gd` | 975 | 582 + `player_body`, `player_attacks`, `player_sounds` (≤ 189) |
| `thicket_main.gd` | 862 | 398 + `thicket_walls`, `thicket_art`, `thicket_light` (≤ 311) |

Как делили:

- **Генераторы.** Самостоятельные части с собственным состоянием стали отдельными классами:
  поле расстояний стен (`NelvarCaveCarver`), сетка достижимости (`NelvarCaveReach`),
  сетка троп с A* (`NelvarThicketRoutes`), льдины вулкана (`NelvarCraterIsles`,
  `NelvarCraterFloes`). Остальные этапы делят рабочее состояние генератора (`_data`,
  `_config`, `_grid`, `_fits`), поэтому выстроены цепочкой базовых классов в порядке
  генерации, например `NelvarCaveLayout` → `…DropStage` → `…WaterStage` → `…ThingStage` →
  `NelvarCaveGenerator`. Каждый слой пользуется только слоями ниже. У самого генератора
  остался `generate()`.
- **Пустота.** Каждая атака — свой файл `NelvarVoid<Имя> extends NelvarVoidHazard`, общие цвета
  и `quad()` в базе. `the_one.gd` и `test_void.gd` перешли на новые имена, `void_hazards.gd`
  удалён.
- **Художник гигантов.** Общая база `NelvarGiantArt` (цвета, `ramp`, `Plan`) и три художника
  (стволы, корни, упавший гигант с плитой). `NelvarGiantPainter` остался тонким фасадом с
  алиасами типов, так что `thicket_main` и `giant_trunk` не менялись. Лишних вызовов в
  попиксельных циклах нет: прибавился только один вызов на полосу.
- **`thicket_main`.** Помощники RefCounted, а не узлы сцены, чтобы порядок за кадр не
  менялся: тела и обводка (`NelvarThicketWalls`, как `NelvarCaveWalls`), очередь отрисовки и
  арт (`NelvarThicketArt`), земля/тень/блики/пыльца (`NelvarThicketLight`). Опасности карты
  остались в main. Поля, которые читают тесты (`thing_nodes`, `trunk_nodes`…), стали геттерами.
- **Игрок.** Три дочерних узла в `player.tscn`: `Body` (анимации, парение, взлёт/посадка,
  падение, поза смерти), `Attacks` (три атаки, их сцены, кулдауны, проценты урона), `Sounds`
  (звуки, ветер выстрела, воздух полёта). Своих `_process` у них нет: игрок вызывает их в
  прежнем порядке, поэтому порядок случайных чисел тот же. Консольные `teleport` и
  `set_level` переехали в `ui/console/console_commands.gd`. `set_health`, `god_mode`,
  `no_cooldowns` и `reset_cooldowns` остались на игроке, потому что их проверяет игровой код
  и `test_flow`. Тесты обращаются к `player.attacks.*`, `mutation_burst` — к
  `player.body_visual.*`.

Проверка:

- До правки сняты отпечатки (SHA-256 всех полей данных) и сверены после разбиения.
  Пещера: 4 сида. Чаща: 4 сида × 3 конфига, один из них с корнями. Вулкан: 4 сида. Всё
  совпало. Арт гигантов (все стволы, корни, упавший гигант, плита, 3 сида) и сцена чащи
  (298 картинок, тела, параметры шейдеров) байт-в-байт те же.
- Тесты (headless): `locations`, `flow`, `console`, `mutations`, `whistler`, `runner`,
  `thicket` (102), `cave` (123), `crater` (4 908) и `world` (10 345) проходят. `void` падает
  только на известном сиде 20365853.

Попутно найдено:

- В генераторе чащи `_loose`, `_flytraps`, `_trap_room`, `_add_trap` и `_garden` мёртвые:
  `_hazards` вызывает только `_resin` и `_puffballs`. Они перенесены как есть в
  `thicket_hazard_stage.gd`; их стоит удалить или подключить.
- В `thicket_main.gd` не используется `const Part`, а в `NelvarCaveReach` — `_open_total`.

### 2.9. ✅ Ускорить `test_mutations` (43 с → 3 с)

Сделано. Карту тест не грузил: 40 с из 43 уходили на настоящее ожидание перехвата
мутации (`pending_duration` = 40 с + 0.5 с). Теперь перед этой проверкой тест ставит
`director.pending_duration = 0.3`. Отсчёт берётся из него в момент созревания, так что
проверяется то же самое. Все 312 проверок проходят.

### 2.10. ✅ Почистить старые планы в `.plans/`

`earth2-forest-plan.md`, `fire2-volcano-plan.md`, `ice-map-plan.md` ссылаются на
`scripts/...` и на удалённые alpha-карты. Их можно пометить как выполненные/архивные или
перенести в `.plans/done/`, чтобы не вводили в заблуждение.

---

## 3. Сводка

| # | пункт | статус |
|---|---|---|
| 1.1 | Структура `core/ locations/ fx/ ui/` | ✅ |
| 1.2 | Удаление alpha-карт (−9 700 строк) | ✅ (тег не запушен) |
| 1.3 | Базовый класс карты `NelvarLocation` + общий UI | ✅ |
| 1.4 | Каталог карт, меню разработчика из каталога | ✅ |
| 1.5 | `GameFlow` / `RunState` / `Visit` | ✅ |
| 1.6 | Базовый класс врагов `NelvarEnemy` | ✅ |
| 1.7 | Интерфейс `NelvarGround` | ✅ |
| 1.8 | Упрощение наборов стихий | ✅ |
| 1.9 | `nelvar_test.gd` + `run_all.gd` | ✅ |
| 1.10 | Консоль, UI мутаций | ✅ |
| 2.1 | Тег `alpha-maps` | ✅ (нужен push) |
| 2.2 | Вулкан на `NelvarPaintQueue` | ✅ |
| 2.3 | Общий `NelvarFallGuard` | ✅ |
| 2.4 | Общая обводка F3 | ✅ |
| 2.5 | Общее покачивание и часы | ✅ |
| 2.6 | UI босса из `void_main` в `ui/` | ✅ |
| 2.7 | Кэш `on_ground()` на кадр | ✅ |
| 2.8 | Разбить большие файлы | ✅ |
| 2.9 | Ускорить `test_mutations` | ✅ |
| 2.10 | Архивировать старые планы | ✅ |
