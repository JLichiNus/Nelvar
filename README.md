# Nelvar

**A pixel-art top-down action roguelike where every mutation is a trade-off.**

You play a **Wanderer** — a paradoxical being whose versions died in all four
elemental realities and went on existing anyway. Reality can't tolerate you: the
longer you stay and the more you do, the sooner it throws you out into the
next one, until there is nowhere left but the Void.

To survive, you mutate. But every mutation that gives you something takes
something away — and you share your body with three other versions of
yourself, who pick mutations for their own element, not yours.

> **Nelvar is not a game about endlessly accumulating power, but about
> surviving through constant adaptation.**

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
  of clouds, a forest of
  giants, a volcano's crater with drifting crust and a maze of ice caves, each
  with its own enemies and a mini-boss to hunt down — layout and pixel art alike
  generated from a seed.
- **The Void and the Only One.** A final route across drifting debris of all
  four realities, and a four-phase boss whose attacks are about geometry rather
  than damage. Defeat it, and the Void needs a new form.

## Status

The whole run is playable: four Wanderers, the four elemental locations with
their enemies and mini-bosses, the mutation system, the Void and the final boss.
Balancing and new content go on.

## Controls

| Key | Action |
|---|---|
| WASD / arrows | Move |
| Ctrl | Toggle running |
| LMB, RMB, Shift, R | The Wanderer's four abilities (the Vortex: wind shot, wind wave, flight, compression) |
| E | Choose a ripe mutation |
| 1 / 2 / 3 | Pick a mutation card |
| Mouse wheel | Zoom |
| Esc | Pause and mutation inventory |

## Running

Open `project.godot` in **Godot 4.8** and press **F5**. No other
dependencies are needed.

## Documentation

The design documents are in Russian.

- [`docs/VISION.md`](docs/VISION.md) — what the game should be and why.
- [`docs/LORE.md`](docs/LORE.md) — the world of Nelvar.
- [`docs/GDD.md`](docs/GDD.md) — rules, mechanics and numbers.
- [`docs/ENEMIES.md`](docs/ENEMIES.md) — the enemies of each location.
- [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md) — project structure,
  generators, sound pipeline, tests (in English).

## Licence

[MIT](LICENCE)
