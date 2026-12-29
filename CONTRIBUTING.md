# Contributing to Nelvar

Thanks for your interest! Nelvar is a small two-person project; bug reports,
ideas and pull requests are welcome.

## Reporting a bug

Open an issue with the **Bug report** template. The most useful thing you can
give is the run's **seed**: press **F12** in a run (or open Settings →
«Интерфейс») and copy it. A run can then be replayed with
`godot --path . -- --seed=<seed>`.

## Setting up

1. Install [Godot 4.8](https://godotengine.org/download) (standard build).
2. Clone the repository and import it once:
   `godot --headless --import --path .` (or open `project.godot` in the editor).
3. For the asset generators: Python 3 and `pip install -r tools/requirements.txt`.

Run the import again after adding assets or a new `class_name`: `--script`
runs only see a new class once it is imported.

## Where things are written

| document | what it holds |
|---|---|
| [`docs/VISION.md`](docs/VISION.md) | what the game should be and why; nothing contradicts it |
| [`docs/GDD.md`](docs/GDD.md) | rules, mechanics and numbers |
| [`docs/ENEMIES.md`](docs/ENEMIES.md) | the enemies of each location |
| `docs/LORE.md` | the world and its laws; encrypted to keep the story unspoiled, only the authors can read it |
| [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md) | how the code works, section by section |

The design documents are in Russian, `DEVELOPMENT.md` is in English. When you
change how something behaves, update its description in `DEVELOPMENT.md` (and
the numbers in `GDD.md`, if they are there).

## Code style

- GDScript, indented with **tabs**. Classes are named `class_name Nelvar<Name>`.
- Comments on declarations are `##` (Godot doc comments), inside code `#`.
- Code and comments are in English; the text the player sees is in Russian.
- Every new `.gd` file gets a `.gd.uid` from Godot on import — commit both.

## Art and sound

The pixel art, fonts, icons and sound effects are made by the Python
generators in [`tools/`](tools/) (the list is in `DEVELOPMENT.md` → Tools).
**Don't edit the generated PNG and WAV files by hand**: change the generator,
run it from the project root, then import. The seeds are fixed, so a rerun of
an unchanged generator gives the same files.

## Tests

```sh
godot --headless --path . --script tests/run_all.gd                  # all, ~100 s
godot --headless --path . --script tests/run_all.gd -- --only=flow,cave
godot --headless --path . --script tests/test_flow.gd                # one
```

Exit code 0 means everything passed; CI runs the same on every pull request.
A new test extends `tests/support/nelvar_test.gd` (or `enemy_test.gd` for a
single enemy), gets a line in `TESTS` of `tests/run_all.gd` and a line in
`DEVELOPMENT.md` → Tests.

A script of your own that runs the game (screenshots, measurements) must set
`load("res://core/game_settings.gd").persist = false` in `_init()`, or it will
overwrite your real settings.

## Pull requests

- Work in a branch; changes reach `main` through a pull request.
- Commit messages are in English, lower case, past tense:
  `fixed …`, `added …`, `updated …`.
- Before opening the PR, run the tests and update the docs.
- Balance and numbers, removing content (enemies, mutations, locations,
  assets) and changes to `VISION.md` or `LORE.md` are decided by the authors —
  open an issue to discuss them first.

## Licence

By contributing you agree that your code is released under the
[MIT licence](LICENCE) and your art, sound and design text under
[CC BY-NC 4.0](LICENCE-ASSETS).
