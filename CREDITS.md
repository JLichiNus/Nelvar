# Credits

## Authors

Nelvar is made by

- **Arseniy Lykov** ([@JLichiNus](https://github.com/JLichiNus))
- **Alexander Zatuliveter** ([@AlexanderZatuliveter](https://github.com/AlexanderZatuliveter))

## Art, fonts and sound effects

Nearly all of the game's pixel art, its fonts and every sound effect are made
by Python scripts in [`tools/`](tools/) — procedural generators with fixed
seeds, written for Nelvar. Enemies and locations are drawn by the game's own
code, the locations from the run's seed while the game runs. See [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md) → Tools.

Licensed under [CC BY-NC 4.0](LICENCE-ASSETS).

## Music

The music was generated with [Suno](https://suno.com) on its free plan. These
tracks are owned by Suno and are used under Suno's terms for non-commercial
use; they are **not** covered by Nelvar's licences, and you may not reuse
them from this repository. They will be replaced with tracks the authors own.

| Track | File |
|---|---|
| Main menu theme | `assets/audio/music/main_menu.ogg` |
| Odd Meter Arpeggio | `assets/audio/music/game/odd_meter_arpeggio.mp3` |
| [Fractured Orbits](https://suno.com/song/7fa8f8cc-70ee-4bfd-89f0-7667a66128de) | `assets/audio/music/void/fractured_orbits.mp3` |

## Built with

- [Godot Engine](https://godotengine.org) 4.8 — MIT licence
- [NumPy](https://numpy.org) and [Pillow](https://python-pillow.org) — used
  by the asset generators only, not shipped with the game
