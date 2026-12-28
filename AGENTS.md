# Nelvar — шпаргалка для агентов

Пиксельный top-down экшен-рогалик на **Godot 4.8** (4.8.stable.official.6b1d9928d), GDScript.
Здесь только самое нужное в начале работы; подробности — в документах ниже.

Сокращение `^` означает корень проекта (`~/Projects/Nelvar/`): `^/AGENTS.md` — этот файл.

## Общение

- Отвечать пользователю по-русски.
- Тексты в игре — на русском. Код, комментарии и `docs/DEVELOPMENT.md` — на английском.
  Дизайн-документы (`VISION`, `GDD`, `LORE`, `ENEMIES`) — на русском.

## Где что написано

| документ | что в нём |
|---|---|
| `docs/VISION.md` | какой должна быть игра и почему; остальные документы ему не противоречат |
| `docs/GDD.md` | правила, механики и числа |
| `docs/ENEMIES.md` | враги по локациям |
| `docs/LORE.md` | мир и его законы |
| `docs/DEVELOPMENT.md` | устройство кода по разделам (Running, Player, The run, Locations, Enemies, Mutations, Sound, каждая локация, Tools, Tests) |

Читать нужный раздел, а не весь файл: `DEVELOPMENT.md` больше 2000 строк.
Меняешь поведение — обнови его описание в `DEVELOPMENT.md` (и числа в `GDD.md`, если они там есть).

## Запуск и тесты

`godot` ниже — путь к Godot 4.8 (на NixOS — см. раздел ниже).

```sh
godot --path .                                              # игра
godot --path . -- --seed=20261120                           # забег с заданным сидом
godot --headless --import --path .                          # импорт: после клона, новых ассетов, нового class_name
godot --headless --path . --script tests/run_all.gd         # все тесты, ~100 с, код выхода 0 = всё прошло
godot --headless --path . --script tests/run_all.gd -- --only=flow,cave
godot --headless --path . --script tests/test_flow.gd       # один тест
```

- Без папки `.godot/` (свежий клон) игра и тесты не запускаются: сначала `--import`.
- Новый `class_name` виден `--script`-запускам только после `--import`.
- Новый тест наследует `tests/support/nelvar_test.gd` (или `enemy_test.gd` для одного врага),
  получает строку в `TESTS` файла `tests/run_all.gd` и строку в `DEVELOPMENT.md` §Tests.
- Любой свой скрипт, запускающий игру (скриншоты, замеры), ставит в `_init()`
  `load("res://core/game_settings.gd").persist = false`, иначе он перезапишет настоящие
  настройки пользователя в `user://settings.cfg`. Тесты делают это сами.
- Всё, что запускаешь ты (тесты, скриншоты, замеры), не должно мешать пользователю: ни окна
  на его экране, ни звука из его колонок. `--headless` даёт и то и другое (в нём уже
  `--audio-driver Dummy`); без `--headless` добавляй `--audio-driver Dummy` сам.
- Скриншоты без окна на экране пользователя: `Xvfb :97 -screen 0 1280x800x24 &`, затем
  `DISPLAY=:97 WAYLAND_DISPLAY= godot --path . --display-driver x11 --audio-driver Dummy --script <скрипт>`.

## Просадки FPS и фризы

Каждый забег, запущенный не из экспортированной сборки, сам пишет лог кадров в `user://perf/`.
Пользователь поиграл и просит посмотреть, где тормозит, — читать
`python3 tools/frame_report.py` (`--list`, `--session=2`, `--from=60 --to=90`), подробности — в
`DEVELOPMENT.md` §Frame log.

## Арт и звуки

Процедурный арт, шрифт, иконки и звуки делают Python-генераторы в `tools/` (список — в
`DEVELOPMENT.md` §Tools). Сгенерированные PNG и WAV руками не правим: меняем генератор,
запускаем его из корня проекта, потом `--import`. Сиды фиксированы, повторный запуск даёт
те же файлы. Зависимости: `tools/requirements.txt` (numpy, Pillow).

## Код

- Отступы — табы. Классы — `class_name Nelvar<Имя>`.
- Комментарии к объявлениям — `##` (докстринги Godot), внутри кода — `#`.
- Новый файл `.gd` получает свой `.gd.uid` (Godot создаёт при импорте) — коммитить оба.

## Git

- Работа идёт в ветках, в `main` — через pull request.
- Сообщения коммитов — по-английски, строчными, в прошедшем времени: `fixed …`, `added …`, `updated …`.
- Коммит — только когда пользователь попросил. Попросил закоммитить — сразу Commit and Sync, как
  в VS Code: коммит, `git pull --rebase`, `git push` текущей ветки (не `main`).

## Что решает пользователь

Не делать самому, а спросить:

- баланс и числа из `GDD.md` (урон, здоровье, скорости, пороги);
- удаление контента: врагов, мутаций, локаций, ассетов;
- изменения в `VISION.md` и `LORE.md`;
- merge и любые действия с `main`;
- выбор между вариантами арта: показать варианты, пользователь выбирает.

## NixOS

Основной разработчик работает на NixOS. Godot 4.8 (сборка из Steam) запускается обёрткой
`~/.local/bin/godot-nelvar` (библиотеки из FHS-окружения steam-run, рендер на NVIDIA;
`NELVAR_GPU=intel` — на встроенной видеокарте). Везде выше `godot` = `~/.local/bin/godot-nelvar`.

Python для генераторов — через nix-shell, например:

```sh
nix-shell -p 'python3.withPackages(p: [p.numpy p.pillow])' --run 'python3 tools/gen_ui.py'
```

На других системах (Kubuntu и т.п.) — обычный Godot 4.8 и `pip install -r tools/requirements.txt`.
