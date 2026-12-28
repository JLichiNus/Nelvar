<p align="center">
  <img src="docs/images/logo.png" alt="Nelvar" width="435">
</p>

<p align="center">
  <b>A pixel-art top-down action roguelike where every mutation is a trade-off.</b>
</p>

<p align="center">
  <a href="https://github.com/JLichiNus/Nelvar/actions/workflows/tests.yml"><img src="https://github.com/JLichiNus/Nelvar/actions/workflows/tests.yml/badge.svg" alt="Tests"></a>
  <img src="https://img.shields.io/badge/Godot-4.8-478cbf?logo=godotengine&logoColor=white" alt="Godot 4.8">
  <a href="LICENCE"><img src="https://img.shields.io/badge/code-MIT-green" alt="Code: MIT"></a>
  <a href="LICENCE-ASSETS"><img src="https://img.shields.io/badge/assets-CC%20BY--NC%204.0-lightgrey" alt="Assets: CC BY-NC 4.0"></a>
</p>

<p align="center">
  <img src="docs/images/menu.png" alt="The main menu" width="800">
</p>

You play a **Wanderer** — a paradoxical being whose versions died in all four
elemental realities and went on existing anyway. Reality can't tolerate you: the
longer you stay and the more you do, the sooner it throws you out into the
next one, until there is nowhere left but the Void.

To survive, you mutate. But every mutation that gives you something takes
something away — and you share your body with three other versions of
yourself, who pick mutations for their own element, not yours.

> **Nelvar is not a game about endlessly accumulating power, but about
> surviving through constant adaptation.**

The game's text is in Russian.

## Screenshots

| | |
|---|---|
| ![The floating islands of air](docs/images/islands.png) | ![The giant forest of earth](docs/images/thicket.png) |
| **Air** — the Vortex on the floating islands | **Earth** — the Sculptor in the giant forest |
| ![The volcano's crater of fire](docs/images/crater.png) | ![The ice caves](docs/images/cave.png) |
| **Fire** — the Soul Devourer in the volcano's crater | **Ice** — the Frostbound in the ice caves |

## Features

- **Mutations with a cost.** Fifty-two mutations across three layers — body,
  abilities and rules — each with a gain and a drawback. Some reshape how you
  play: flight that no longer protects you, armour that only works while you
  stand still, power that awakens near death.
- **Four versions, one body.** Your own version picks its mutations, while the
  three versions of the other elements pick theirs. You see whose turn is next and
  plan around it, but over the run you control less and less.
- **Four Wanderers.** The Vortex kites with wind shots and flies over danger,
  the Soul Devourer dives into the crowd and pours out the souls it gathered,
  the Sculptor holds enemies with roots and pierces them with spikes, the
  Frostbound freezes them and shatters the frozen. Every enemy attack is shown
  before it lands.
- **Procedural worlds.** Floating islands joined by rivers of wind over a sea
  of clouds, a forest of giants, a volcano's crater with drifting crust and a
  maze of ice caves, each with its own enemies and a mini-boss to hunt down —
  layout and pixel art alike generated from a seed.
- **The Void and the Only One.** A final route across drifting debris of all
  four realities, and a four-phase boss whose attacks are about geometry rather
  than damage. Defeat it, and the Void needs a new form.

## Status

The whole run is playable: four Wanderers, the four elemental locations with
their enemies and mini-bosses, the mutation system, the Void and the final boss.
Balancing and new content go on. There are no release builds yet: for now the
game runs from source.

## Controls

| Key | Action |
|---|---|
| WASD / arrows | Move |
| Ctrl | Toggle running (or hold, see the settings) |
| LMB, RMB, Shift, R | The Wanderer's four abilities, see below |
| E | Choose a ripe mutation |
| 1 / 2 / 3 | Pick a mutation card |
| Mouse wheel | Zoom |
| Esc | Pause and mutation inventory |
| F12 | Info panel: the run's seed and the keys of your Wanderer |
| Alt+F12 | Developer mode: every console command and the «Разработчик» settings; the run does not count |

| Wanderer | LMB | RMB | Shift | R |
|---|---|---|---|---|
| Vortex | Wind shot | Wind wave | Flight | Compression |
| Soul Devourer | Flame swipe | Brand | Ash dash | Exodus |
| Sculptor | Hammer | Spike ridge | Roots | Palisade |
| Frostbound | Blade strike | Spin cut | Slide | Ice tomb |

## Running from source

1. Install [Godot 4.8](https://godotengine.org/download) (the standard build;
   no .NET needed).
2. Clone the repository and open `project.godot` in the editor — the first
   import takes a minute.
3. Press **F5**.

From the command line (`godot` is your Godot 4.8 executable):

```sh
godot --headless --import --path .        # once after cloning
godot --path .                            # play
godot --path . -- --seed=20261120         # replay a run from its seed
```

## Development

```sh
godot --headless --path . --script tests/run_all.gd              # all tests, ~100 s
godot --headless --path . --script tests/run_all.gd -- --only=flow,cave
```

The pixel art, fonts and sound effects are made by Python generators in
[`tools/`](tools/): change the generator, not the PNG or WAV, then run it from
the project root (`pip install -r tools/requirements.txt` first).

See [CONTRIBUTING.md](CONTRIBUTING.md) for how to work on the project.

## Documentation

The design documents are in Russian.

- [`docs/VISION.md`](docs/VISION.md) — what the game should be and why.
- [`docs/LORE.md`](docs/LORE.md) — the world of Nelvar.
- [`docs/GDD.md`](docs/GDD.md) — rules, mechanics and numbers.
- [`docs/ENEMIES.md`](docs/ENEMIES.md) — the enemies of each location.
- [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md) — how the code works:
  project structure, generators, sound, tests (in English).

## Authors

Made by **Arseniy Lykov** ([@JLichiNus](https://github.com/JLichiNus)) and
**Alexander Zatuliveter** ([@AlexanderZatuliveter](https://github.com/AlexanderZatuliveter)).
See [CREDITS.md](CREDITS.md).

## Licence

- **Code** — [MIT](LICENCE).
- **Art, fonts, sound effects, the asset generators in `tools/` and the
  design documents** — [CC BY-NC 4.0](LICENCE-ASSETS).
- **Music** — not covered by either; see [CREDITS.md](CREDITS.md#music).
