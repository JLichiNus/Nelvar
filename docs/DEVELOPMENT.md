# Nelvar — Development notes

How the project is built: where things live, how the generators and the sound
pipeline work, and how to run the checks. Game rules and numbers are in
`GDD.md`; this document only points to them.

## Running

Open `project.godot` in **Godot 4.8** and press **F5**. No external
dependencies are required.

Each run gets a new random seed; the first map takes it as its own, printed to
Output and shown on the info panel (F12, or Settings → «Интерфейс»). The run's seed
also picks the first map and the seeds of the maps after it (see «The run»). To
reproduce a run, and its first map, from its seed, pass a command-line argument
after `--`:

```sh
godot --path . -- --seed=20261120
```

Here `godot` means the path to your Godot 4.8 executable.

Unless a start is chosen, «Играть» opens one of the maps marked `random_start` in the
catalog (the air islands, the volcano, the ice cave and the giant forest), picked by the
run's seed. A modified run (see «Console») chooses where it starts: `/start <map>` on the
Wanderer choice (`void`, `air_islands`, `fire_crater`, `ice_cave`, `earth_thicket`), for
that run only.
`tests/test_arena.tscn` is a flat arena for tuning combat without the generator (F6;
`tests/arena.gd` hands its player's death to `GameFlow` like a map's).
The first versions of the earth, fire and ice maps (a valley, a forge, an ice valley)
were removed; they are kept in git under the tag `alpha-maps` (commit `63583bc`).

Debug keys: **F3** shows occupied chunks, collision boundaries, trunk circles,
rock footprints and island IDs; **F4** (a modified run only) fills the
adaptation meter at once; **Alt+LMB** (a modified run only) puts the player where it is
clicked, as `/tp` does, without an attack (`NelvarPlayer._unhandled_input()`, `teleport()`).

### Console

**/** opens the console during a run and on the Wanderer choice (the slash
key itself, whatever the layout), in every build. It works like a game chat with commands:
the game stands still while it is open, the list above the line shows what
may be typed next (a mutation is also found by its Russian title), the rest
of the chosen word is greyed out in the line. **Tab** takes it, **↑↓** walk
the list or, on a bare "/", the history; **Enter** runs the command and
closes the console, **Esc** just closes it. Answers stay over the game for a
few seconds; the mouse wheel scrolls them back while the console is open.

**The mode.** `GameMode` (`core/game_mode.gd`, an autoload) says whether the run
is standard or modified; nothing is saved. A standard run finds the console locked:
only `/help`, `/modified` and `/clear` answer, any other command says it needs the
modified mode. `/modified` (`GameMode.set_modified()`) opens every command, the
start's own commands, **F4** and **Alt+LMB**, and the HUD shows a red dot in the lower left corner, under the health bar
(`ui/location_ui/hud/modified_mark.gd`). It stays modified until the main menu:
closing the Wanderer choice (`main_menu.gd`) and every way back to the menu
(`GameFlow`) call `GameMode.reset()`; «Ещё раз» and `/restart` keep it. Nothing that
records progress (achievements, unlocks, records — none yet) may record it without
asking `GameMode.counts()` first.
The settings' «Команды консоли без /modified» (`GameSettings.console_without_modified`,
off by default) skip the lock's question: the console sets the tree's `auto_unlock`, so
a standard run is offered and may type every command, and the first closed one that
parses emits the tree's `unlocking` before it runs; `NelvarConsoleCommands._unlock()`
makes the run modified then and warns in the log, so the mode, the red dot and
`counts()` work as after `/modified`.

**Alt+F12** (input action `developer_mode`, taken by `DevConsole`) runs `/modified` from
anywhere: a run, the pause, the main menu (the next run is then modified, unless the
Wanderer choice is closed first). While the run is modified the settings list one more
category, «Разработчик»; with the settings open the key goes straight to it. It holds
«Всегда разработчик» (`GameSettings.always_developer`, off by default: `GameMode` is
modified from the launch on and `reset()` leaves it so), «Показывать FPS», «Показывать
координаты», «Команды консоли без /modified» and a reminder of the debug keys. Its
settings are saved and go on working while the category is not listed.

**Before a run.** On the Wanderer choice the console has the start's commands, not
the run's: `/start <map>|random` and `/seed <n>|random` (`GameFlow.chosen_start` and
`GameFlow.chosen_seed`: the next run that starts takes them, once; closing the
Wanderer choice drops them).
The menu does not stop while the console is open there. A screen lets the console open
by putting a node in `DevConsole.MENU_GROUP` (the main menu: the Wanderer panel while
it is open); the console closes by itself once that place is gone (the panel closed,
a scene change began).

`/help` lists the commands open here, `/help <command>` shows every form of one:

- `/mutation give <id> [stage] [owner]`, `upgrade <id|all>`,
  `remove <id|all>`, `list`, `catalog`, `ripen [owner]`, `adapt <amount>`;
- `/hp add|remove|set <amount>`, `/hp full`, `/hp max <amount>` (base
  maximum); `remove` and `set` pass armor and invulnerability;
- `/god [on|off]`, `/zoom [on|off]` (wheel zoom with no limits), `/cooldowns reset|off|on`, `/level set|add <n>`;
- `/spawn <enemy> [count] [tempered]` (at the cursor, on the map's ground; `tempered` — with
  the tempered move, for a kind that has one), `/kill [enemy|boss]` (without an argument every
  enemy but the bosses: the One and a mini-boss; past any guard, `NelvarEnemy.slay()`), `/spawner on|off`, `/threat [1–4]` (the
  map's threat step: shown, or set for the enemies that come from now on and as the map's
  number for every living enemy but a mini-boss — from 3 the late moves; `/spawn` puts
  enemies with it).
  `rhino` is the Rhino Beetle, `jelly` the Sky Jelly, `giant` the Fire Giant and `beast` the Frozen Beast, in its fight at once with its bar
  and no lair (it neither caps the Rejection nor joins the objectives); `/miniboss kill` kills the map's mini-boss
  (or one called up) as if in the fight, reward and all, to try the way on without it; `/miniboss` alone says
  where it is and how far. `hopper` is the
  red hopper without an element, which no map brings; `hopper_earth`, `hopper_air`,
  `hopper_fire` (lava only in the crater) and `hopper_ice` are the maps' own;
- `/shed` — where the map's Линька is (GDD §3.6), how far, and whether it would open now;
  `/shed here` puts a new one by the player with the map's cast skin (`put_shed()` of the
  map: on the islands and the volcano always; in the forest on the bark of a giant within
  400; in the cave a block of ice on a south face within 240 above), else the circle alone just
  below the player; `/shed next` (also on the Wanderer choice) makes the next map placing a
  Линька have one whatever the roll (`NelvarShed.forced`, skipped by the Void, dropped in
  the main menu), `/shed next off` takes it back;
- `/mark` — the map's Version Marks (GDD §3.7): whose, where, how far, and whether a trial
  would start now (or how long the one going has left); `/mark <air|earth|fire|ice>` puts a
  new one of that version (the circle and its light) just below the player — the map's own
  version too, which no map puts (it brings no guests);
- `/nest` — the map's nests (GDD §3.8): whose, where, how far, how whole and whether the
  player is near enough for its kind to come more often; `/nest <enemy>` puts a new one of a
  kind of the map (its own look, from the map's `put_nest()`) just below the player;
  `/nest kill` breaks the nearest whole one, its reward counted;
- `/cache` — the map's Тайник (GDD §3.9): where it is and how far, whether it is found, its
  way in and whether it is open (else how much of its ice is left, or on the volcano how many
  of the real bubble's seams are still whole, or on the islands how many of the earth spouts
  by the vent are stopped, or in the giant forest whether the agaric has grown), on the volcano also each lava bubble as a link, real or empty, with
  the signs it has, on the islands each earth spout (running or stopped) and each plug stone
  (where it is and what it does, its pit), in the giant forest the giant, the bud, the hollow
  and each old puffball (rooted, loose, the fuse or a spur; how far from its place, whether it
  is burst) and whether a chain from the fuse would reach the bud now, how much its Источник holds (its two
  Линьки: `/shed`); `/cache here` puts a Источник just below the player (the map's look from
  `put_spring()`, else a warm ring); `/cache open` opens its way in (the cave: the ice thaws
  at once; the volcano: the real bubble's roof falls in at once; the islands: the hub's plate
  breaks loose at once; the giant forest: the agaric grows at once); `/cache solve` solves its puzzle
  (the cave: the prisms turned the right way, the light then melts the way in by itself; the
  volcano: the three seams burn through, it then hums and falls in as in play; the islands: the
  stones drop into the earth spouts, the vent hums and wakes as in play; the giant forest: the
  loose old puffballs roll back to their places, the fuse is left for the player); F3 shows the
  mouth and each prism's right turn, on the volcano each bubble's outline (the real one
  orange, gold once found; empty ones red), its seams (green while whole), where one stands
  for each, the shore seam's lava and the old shark's tether; `/cache next` makes the next map that has
  Тайники (the cave, the volcano, the islands and the giant forest) have one whatever the roll
  (`NelvarCache.forced`, kept past the maps without them, dropped in the main menu),
  `/cache next off` takes it back;
- `/tp` (to the cursor) or `/tp <x> <y>`, `/timescale <scale>` (kept until
  `/restart` or a new `/timescale`), `/stats [all]`, `/restart`, `/clear`. The places
  `/shed`, `/mark`, `/nest`, `/cache`, `/miniboss` and `/tp` print are links while the console is
  open: a click runs `/tp` there (a command marks one with `NelvarCommandTree.point()`;
  the setting «Показывать координаты» shows the player's under the FPS counter);
- `/rejection` — the Rejection now, with its tear (no rifts first); `/rejection
  <0–100>` — the meter straight to that level: 100 tears the reality (its 10 s of rifts,
  then the Rejection), less during the rifts heals it (they close). Only on an
  elemental map of a run.

Code: `ui/console/` — `dev_console.gd` (the `DevConsole` autoload: the look
and the keys), `command_tree.gd` (parsing and hints), `console_node.gd` (a
word or an argument of a command), `console_commands.gd` (the commands).
A command is a tree of `NelvarConsoleNode`; a node with a handler may end
the command, so a handler on a node with children makes the rest optional.
A command's first word says where it may be typed (`used_at()`, flags of
`NelvarCommandTree.Place`: RUN by default, MENU) and whether a standard run
may run it (`for_everyone()`); the tree's `place` and `unlocked` say where the
console is open and in which mode (`auto_unlock`: a closed command is let through and
emits `unlocking` first), and hints, `/help` and parsing know only the commands that fit.
The mutation director and the player have small console-only methods
(`grant`, `remove`, `ripen_now`; `set_health`, `set_level`,
`reset_cooldowns`, `teleport`, `god_mode`, `no_cooldowns`, `free_zoom`). Tests:
`tests/test_console.gd`.

## Player

`player/player.tscn` is drawn from two animated layers of a 3D model in 24 views
(`tools/gen_vortex_sprites.py`): the vortex plays the locomotion, the torso follows it or
plays an attack on top. The node origin is
at the feet, under a circular collider of `NelvarPlayer.BODY_RADIUS`; aiming
and attacks start from the body center (`AimPivot`).
`player.gd` keeps movement, flight, health and level; three child nodes hold
the rest: `Body` (`player_body.gd`: animations, hover, lift, fall and death
pose), `Attacks` (`player_attacks.gd`: the three attacks, their scenes,
cooldowns and damage percentages) and `Sounds` (`player_sounds.gd`). The
player calls them from its own `_process`/`_physics_process`. The attacks
(`NelvarWindProjectile`, `NelvarWindWave`, `NelvarWindCompression`) take the
player's numbers through a typed `setup()` and go into the scene the player
was placed in (its `owner`), so they stay in the world as the player moves.
LMB shots are in the `player_shots` group, where an enemy that sees shots coming (the
Butterfly) finds them.

Running (`toggle_run`, Ctrl) follows the setting «Бег» (`GameSettings.run_mode`): by
default a press while moving switches running on or off; set to «Удерживать», the player
runs while the key is held and moves (`_update_run_key()`). Either way stopping ends it,
and an attack ends it until the key is pressed again (`_run_cut`). Every camera shake
(`shake_camera()`, the Wanderers' kits, the Rejection's tear) is multiplied by
`GameSettings.camera_shake_scale()` («Тряска камеры»). The player and the effects reach
the settings through `game_settings.gd`'s static functions (`camera_shake_scale()`,
`flash_scale()`, `is_run_held()`), which look the autoload up: the tests compile these
scripts before the autoloads exist, so they cannot name `GameSettings`.

`NelvarPlayer.shove(push, duration)` is how an enemy pushes the player (rule 5 of
`ENEMIES.md`): the push rides on top of the player's own speed and dies down evenly over
`duration`, the player stays on the ground (a map's brink catches them as on foot) and
keeps control, so a step against it takes some of it away. For `SHOVE_GUARD` (1 s) after
it, another shove does nothing; it does nothing in the air, falling, dead or held. On
slippery ground (`traction` under 1, the ice maps) its `duration` is divided by the
traction, up to `SHOVE_ICE_STRETCH` (2.5) times, so the same push slides further, and the
guard grows by the same stretch; at traction 1 nothing changes. The
crater's splashes and the thicket's branches still add to `velocity` directly.

`NelvarPlayer.grab(carrier)` is how an enemy carries the player through the air (the
Pterodactyl). It is refused (`is_grabbable()` false) when dead, falling, held, in the air
or within `SHOVE_GUARD` of a shove: a grab is a jerk too. In the claws the carrier places
the player every physics frame with `carry_to(point, height)` (the ground point, and the
body and the `AimPivot` lifted by `height`, so shots leave from the body); the player
cannot move or fly but aims and attacks, and `is_airborne()` is true (lava, the volcano's
geysers, enemies and its floes leave them alone, nothing hurts them but the fall).
`release(fall_time, damage)` lets go: the body falls faster and faster to the ground,
then takes `damage` piercing the invulnerability and stands firm for `SHOVE_GUARD`.
`is_grabbed()` is true in the claws and during the fall, `grab_height()` is the body's
height. A carrier that is gone lets the player drop by itself (damage by height);
`fall_into_abyss`, `recover_at` and death end a grab unhurt.

`NelvarPlayer.tether(holder)` is how an enemy drags the player along the ground (the
Salamander's tongue). It is refused on the terms of `is_grabbable()` (and on a tongue
already); `is_grabbable()` is false on a tongue, and `shove()` does nothing there. On the
tongue the holder sets the speed every physics frame with `drag(velocity)`; the player's
own branch of `_physics_process` moves them at it (`move_and_slide`: rocks stop them),
facing the holder, and reads no movement keys; flight (`_try_speed_boost`) and the
Devourer's dash are refused, but aiming and attacks go on. The player stays on the ground
(`is_airborne()` false), so a map's lava burns them as always and enemies hurt them.
`untether()` lets go: the player keeps 0.3 of the pull and stands firm for `SHOVE_GUARD`;
`fall_into_abyss`, `recover_at`, death, `launch()` and a holder that is gone end it unhurt.
`is_tethered()`, `is_tethered_by(node)`.

`NelvarPlayer.ride(flow)` is how a wind current of the islands carries the player
(`NelvarWindCurrent`, see Wind currents): the map asks it every physics step the current
holds them, before the player moves (the map is stepped before its children). The first step
it is asked the body rises `ride_lift` and bobs, low stones stop blocking; the step it is not
asked any more the player is down again with `ride_keep` (0.5) of the speed. Meanwhile the
player's own branch of `_physics_process` moves them at `flow` plus their steering:
`ride_across` (0.5) of their speed across it, `ride_along` (0.25) of its speed more or less
along it (never back). `is_riding()` is true and so is `is_airborne()`: enemies on the ground,
lava and low stones leave them alone, shoves do nothing; aiming, attacks and abilities go on.
Dead, falling, held, grabbed or on a tongue they are not carried.

Their air is not in the sprites: curling puffs (`fx/wind_projectile_trail.gd`) trail the
shot, peel off the wave's back edge, run ahead of it as it slows, burst where it hits and
where it breaks up, and trail the compression's arcs, burst on its impact and ticks and
scatter when it lets go; `CompressionVortex` adds its speed lines, the swirl around the
target and the shock ring of the impact. The attacks' sheets (`tools/gen_attack_sprites.py`)
keep only the arcs' leading edges solid; behind them run streaks of wind.
`tests/vortex_shots.gd` (not a test) saves frame strips of the three attacks; it needs a
display, and a headless compositor keeps the window off the screen (the command is in the
script). Run it with `--fixed-fps 60`, or the slow screenshots stretch the time between frames.

Air's passive, **Невесомость** (GDD §2.2.3), is one export: `NelvarPlayer.falls_hurt`, true by
default and false in `player.tscn`. `NelvarFallGuard.fall()` (`locations/shared/fall_guard.gd`),
which every map's fall goes through, skips the damage when it is off.


The player reads its characteristics from `NelvarStats`
(`mutations/stats.gd`) instead of its own exports, so that mutations can change
them. The exports are only the base values.

### Wanderers

Every Wanderer one can play (GDD §2) is listed in `core/wanderers.gd` (`NelvarWanderers`);
what the menu tells of it — name, its colour (its name on the card; the
rest of the menu keeps the reality's accent), reality, scene, style, abilities with their keys and
descriptions — is its `core/wanderers/<id>.tres` (`NelvarWandererInfo`). Health, armour and
speed are not written there: the Wanderer choice reads them from the scene. Every map scene is made with the Air Wanderer at `Actors/Player`; the run
keeps which one it plays (`NelvarRunState.wanderer`), and `NelvarLocation._enter_tree()`
swaps that one's scene in before anything under `Actors` enters the tree (same name, place
and order; the spawner's `player` follows). «Играть» opens the Wanderer choice
(`ui/main_menu/wanderer_panel.tscn`, grown out of the button by `NelvarPanelMorph` like the
settings); while the menu is open the panel makes every Wanderer's body ahead, the last chosen first, its files
loaded on the engine's threads (`prepare()`, `_make_ahead()`): loaded in the press that first
showed it, each stopped the menu for 0.25-0.5 s on a weak PC. The bodies' shaders are compiled as
the menu opens (`GameFlow.warm_bodies()`). The slot chosen and «Начать» save the choice (`GameSettings.wanderer`, `[game] wanderer`,
written once the choice rests, as a slider's setting) and «Начать» starts
the run as it. The slot under the cursor lights up like the chosen one but is not chosen until
pressed (or focused with the keys); «Назад» and «Начать» are lit while in focus, which the mouse takes. `/restart` keeps the run's. A map opened on its own (F6, a test) plays Air unless its visit says otherwise.

`NelvarPlayer` is both what every Wanderer shares and Air's own kit. Another Wanderer is a
script extending it with a scene of its own, without Air's `Attacks`, `Sounds` and flight
timers (those fields stay null); it overrides the kit hooks: `_ready_abilities()`,
`_use_abilities()`, `_update_sounds()`, `_ability_stat_bases()`, `abilities()` (the HUD's
ability bar: an icon per id in `NelvarAbilityBar.ICONS`, hidden if one has none),
`ability_cooldown_left()`, `is_ability_active()`, `reset_cooldowns()`. Its `Body` extends
`NelvarWandererBody` (`player/wanderer_body.gd`: facing, lift, fall, death pose, `sprites()`
for effects that copy the silhouette); its `Mutations` node sets `player_version` to its
element.

The Soul Devourer (`player/soul_devourer/`, GDD §2.3) is such a Wanderer, the Fire version
its own. Its art comes from a 3D model (`tools/gen_devourer_sprites.py`:
spheres and chains of spheres turned and projected into the game's view, z-buffered, lit and
quantized like Air's art), so every animation exists in 24 views 15° apart (`idle_0` …
`idle_23`, view 0 facing right, clockwise). Its body (`soul_devourer_body.gd`) never mirrors:
it plays the view closest to the cursor (`view_for()`: the screen's vertical is ground depth
squashed by half, as the generator draws it), keeping the frame when the view changes. The
model takes a `Pose` (torso lean and twist about the waist, head, elbows, hands, claws, the
column, glow and flame size); idle is a cycle of poses, attacks are poses blended to and from
idle's first frame. Attack animations play over idle and return to it (`play_attack()`, with
Air's priority rule): `swipe_r` / `swipe_l` (the right or left paw, by the swipe's side; they
and `brand` follow the attack rate), `brand` (paws raised), `dash` (a dive, facing the dash's
way), `exodus` (curled up for the wind-up, holding its last frame) and `exodus_release` (thrown
open when the rays go, on `NelvarExodus.released`). Exodus's rays go evenly round the ground,
so on screen they end on an ellipse half as tall as wide. Besides the attacks: `move` (flying
forward — played when it moves within `MOVE_CONE` of where it looks, else idle; the two share
their cycle), `hurt` (a hit taken, priority 0: any attack cuts it) and `death` (sinks into its
column and goes out, holding the last frame while the body darkens). The model's coal is lit
by its own fire from below, with magma cracks and a fiery mane; a pose also sets how much fire
is left (`ember`) and how far the flames stream back (`stream`). The sprite's shader
(`devourer_flash.gdshader`) flashes it (`flash()`: a hit, a soul, Exodus — not `modulate`,
which the mutation flash uses) and heats its fire pixels with the souls (`set_heat()`).

**Its look around it** is `NelvarDevourerAura` (`devourer_aura.gd`, node `Aura`, set up by the
Devourer's `_ready_abilities()`; only looks): the light of its fire on the ground (a dithered
pool on the texel grid, added to the ground, laid before the map's `Actors`; it flares on
attacks and turns crimson winding Exodus up, with a ring of light running out on its
release), the souls circling its chest as wisps — one per five souls, on two layers of the
Devourer (`WispsBehind` before the body, `WispsFront` after it) — pulled in by Exodus's wind-up,
the sparks off its shoulders and mane and the trail of its column in flight, ash from its
chest while souls burn out, and how it takes a hit, a soul and its death.
`tests/devourer_shots.gd` (not a test) saves screenshots of all of it on the volcano.

**Souls** (`NelvarSoulDevourer.souls`, halves count) are not part of the run: `take_run()`
empties them, so every map starts with none. `NelvarSoulDevourer` keeps their rules (kill, half a soul for a feeding hit, the damage bonus,
a killed enemy's soul into the chest healing `SOUL_HEAL`, a hit knocking one out at most
once per `KNOCK_GAP` — it flies off and goes out, burnout) and emits `souls_changed` for the HUD (`NelvarSoulBar`).
Its attacks call `on_hit()` through `NelvarDevourerHits.strike()`; a soul in the world —
flying from a kill into the chest or knocked out and going out — is a `NelvarSoul`.

**Abilities** (`devourer_abilities.gd`, node `Abilities` — not `Attacks`, which NelvarPlayer
reads as Air's kit): cooldowns, damage percentages, the dash's motion (the Devourer moves its
body by `dash_velocity()`; the dash counts as airborne, so hazards and falls wait for its end)
and the camera shake. The swipe stuns what it hits
(`apply_hold`, once per `NelvarFlameSwipe.STUN_GAP` per enemy, kept in the enemy's meta) and
turns the Whistler's bubbles back on fire (`deflect(direction, &"fire")`); its other attacks
burst them. The attacks are in `attacks/soul_devourer/`, built in code with no
scenes: `NelvarFlameSwipe`, `NelvarBrand`, `NelvarAshTrail`, `NelvarExodus`. They find what
they hit with physics queries on layer 8 (enemies, the boss's hurtbox, bubbles —
`NelvarDevourerHits`), from the ground point under the Devourer (where enemies stand) while
drawn at its chest (`chest_lift()`); marks on the ground go right before the map's `Actors`
(`lay_on_ground()`). Sparks, ash and soul motes are `NelvarCinders` (`fx/cinders.gd`): texel
squares drawn by one node, freed when the last goes out; one-shot sheets (the swipe's cuts,
the dash's ignition, Exodus' flash and soul bursts) are `NelvarFlipbook` (`fx/flipbook.gd`).
The souls' HUD is `NelvarSoulBar` over the HP bar, as wide: cells of soul-fire drawn by
`soul_bar.gdshader` in art pixels, like the intolerance meter.

The Sculptor (`player/sculptor/`, GDD §2.4) is the Earth version's Wanderer, built the same way.
Its art is a 3D model too (`tools/gen_sculptor_sprites.py`: an earth elemental with no legs —
sandstone boulders held together by roots, hovering over its own shadow (baked into the sheets
at a low alpha, which the flash shader and the occlusion outline leave alone), big
fists, a small head sunk between the shoulders, a green-gold glow in the cracks and the root
bands; the Hammer is the two fists clasped), every animation in 24 views. The arms are placed by
two-bone inverse kinematics (`ik()`): a pose sets the fists, the elbows find themselves, and a
fist beyond the arm's reach leaves it on a stretched root. Every boulder is a group of its own
(`Figure`): a «loose» pose (the walk, a hit) moves each group away from the body
and bobs it on its own, a standing pose keeps them pressed together, and the death drops every
group onto the heap; dark seams are drawn where one boulder lies in front of another. The sheets are one per animation, a row per view; no `.tres` is
written: `NelvarSculptorBody.frames()` cuts the `SpriteFrames` from them the first time and keeps
them for the whole game. The body plays `idle` standing and `move` walking either way; attacks
over them with Air's priority rule: `hammer`, `spikes`, `roots`, `palisade` (the stance, holding
its last frame) and `palisade_release`; `hurt` (priority 0) and `death`. Its flash is
`player/sheet_flash.gdshader`. `tests/sculptor_shots.gd` (not a test) saves screenshots of all of it
in the thicket.

**Разлом** (GDD §2.4.2) has no HUD: the cracks are on the ground. `NelvarSculptorAbilities` keeps
them (`faults()`, oldest first, at most `fault_limit`; `lay_fault()` cuts a path where a wall hides
it from the blow). A crack is `NelvarFault` (`attacks/sculptor/fault/fault.gd`): points no farther
than `STEP` apart, wandering sideways, drawn in `_draw()` on the texel grid — a glowing core, a
dark rim and twigs — cell by cell while it opens and when it bursts, as one picture while it lies.
Working out its cells is the dear part: the Palisade's ring is made ahead (`prepare()`, then
`work()` for `RING_WORK` µs a physics frame of the stance) and only laid (`place()`) by the blow;
a wall that changed meanwhile has it made anew. Every ability first calls
`detonate(touch, kind)`: the cracks its shape touches (`touched_at()`) and, breadth first, every
crack crossing them (`meets()`) burst; from where each was touched the blast runs both ways
(`runs_from()`, round both halves of a ring), each step of the network `fault_step_delay` later,
and one `hit` dictionary is shared by the whole blast. Spikes (the ridge and the Palisade) are a
`NelvarSpikeRidge` run along the path (`erupt()`; the ridge itself is a two-point path now), the
hammer's is a `NelvarFaultWave` (`fault_wave.gd`: a pulse of debris and a hit band every `STEP`,
stunning by the hammer's rule), the roots `NelvarRootRow.spread()` the row along the crack (its
`distance_to()` counts those paths too). Only then the ability lays its own crack: an arc for the
hammer, the ridge's line, the Palisade's ring.

**Abilities** (`sculptor_abilities.gd`, node `Abilities`): cooldowns, damage percentages, the
windups of the hammer and the ridge (counted in its own `_physics_process`, so a blow lands
even when no key is read), the slowdown they and the stance give (`speed_scale()`, applied as
`ability_speed_scale`) and the camera shake. The attacks are in
`attacks/sculptor/`, built in code: `NelvarHammerBlow` (a screen-space sector from the ground
under the Sculptor, stuns once per `STUN_GAP` like the swipe, turns bubbles back with
`deflect(direction, &"earth")`), `NelvarSpikeRidge` (spikes one after another along a line,
each hitting what stands near it once per ridge), `NelvarRootRow` (one row at a time: every
physics frame it roots the ground enemies inside it with `NelvarEnemy.apply_root()`, hurts them
every `TICK` and coils `root_grip.png` round their feet; a new row withers the old one) and
`NelvarPalisade` (the stance with its ring, then a spike under every enemy in the ground ellipse
`radius × radius / 2`, each hitting it for `damage` (1500%); a mini-boss, found through its
`NelvarEnemyHurtbox` (`NelvarMiniBoss.of()`), is one enemy with one spike; five spikes of
`boss_damage` for the Only One). Things that grow out of the ground (spikes, tendrils) stand among the map's `Actors`
(`NelvarSculptorHits.stand()`), so they sort with the enemies by their feet; flat marks are laid
on the ground like the Devourer's. **Roots** are a rule of every enemy (`enemies/enemy.gd`):
`apply_root(duration)` keeps it from moving and from being pushed, and `_on_root()` lets it
break off what would carry it away — the Runner loses its dash and stops walking, the Hopper
cannot jump (it crouches and stands again); attacks from the spot (the Whistler's bubbles)
go on.

A body drawn as one sprite from sheets — the Sculptor's and the Frostbound's — is a
`NelvarSheetBody` (`player/sheet_body.gd`, abstract): it cuts the `SpriteFrames` from the sheets
once per game, turns to the cursor by views, plays idle and move, attacks over them by priority
(`held_attacks()` wait on their last frame), the hurt rock and the death; the flash is
`sheet_flash.gdshader`. A concrete body only tells its sheets, frame size, frames, rates and
priorities.

The Frostbound (`player/frostbound/`, GDD §2.5) is the Ice version's Wanderer, built the same way.
Its art is a 3D model too (`tools/gen_frostbound_sprites.py`, made with the Sculptor's projection
and light, but a model unit is half a sprite pixel: it stands as tall as the Devourer): a tall
faceted core for chest and head with eyes on a dark facet and a green stone in the chest,
shoulder crystals pointing up, no arms — a long ice blade hangs from each shoulder (a flattened
four-sided crystal, `blade()`) — and under the core a tail of aurora (`tail_points()`: crystal
segments from ice to green to violet, swaying with the pose) with sparks around it; nothing is
under it in the sheets (the game draws the shadow). Every animation in 24 views, frames 40 × 40
with the ground at row 36. The body (`NelvarFrostboundBody`) plays `idle` and a `move` for
each way it goes against where it looks (`move` ahead, `move_b` backing away, `move_l` /
`move_r` aside: a back lean or a roll in the model), leaning into them through `tilt`,
`tilt_b`, `tilt_l`, `tilt_r` (four held frames of the lean's steps: `NelvarSheetBody` keeps the
lean as a vector in the body's own frame, runs it toward the way it moves over `TILT_TIME`,
picks the side by its angle and the frame by its length, so quick taps never snap the body over
and a turn passes through the steps — any sheet body with a `tilt` sheet gets this, and the
sides if it has `move_b`), the attacks
`slash_r` / `slash_l` (the blades take turns), `spin` (the torso turns a full circle with the
blades out), `slide`, `tomb`, `hurt` and `death` (it falls into a heap). Everything is in the
body's sheets: no separate sprites. `tests/frostbound_shots.gd` (not a test) saves screenshots of
all of it in the ice cave.

**Стужа** (GDD §2.5.2) is a rule on the enemies, not on the Frostbound: `NelvarChill`
(`attacks/frostbound/chill.gd`) is a child node `Chill` of whoever was chilled (an enemy, or the
Only One through its hurtbox; never a bubble), made by `NelvarChill.of()`. It keeps the cold
(0..1), lets it wear off after `DECAY_DELAY`, sets the host's `cold_scale` (each enemy multiplies
its own walk, dash or jump by it; the Only One its walk) and tints the host's `modulate`; full
cold freezes — `apply_hold()` for the freeze and an ice block on the texel grid, one
picture painted per size of enemy — and a thaw guards it from cold for `GUARD`. The Only One is never frozen: a freeze keeps it at full
cold. Every blow of the Frostbound goes through `NelvarFrostboundHits.strike()`: a frozen target
takes `shatter_multiplier()` and thaws (`NelvarChill.shatter()`, `NelvarEnemy.release_hold()`),
one killed frozen bursts into a `NelvarShatter` (a ground ellipse hit after `DELAY`, which can
kill the next frozen one: the chain), the Only One at full cold takes
`boss_shatter_multiplier()`, any other is chilled by the blow's share times `chill_power()`.
The enemies' side: `cold_scale` and `release_hold()`.

**Abilities** (`frostbound_abilities.gd`, node `Abilities`): cooldowns, damage percentages, the
blade that strikes next (the slashes take turns), the Slide (the Frostbound carries its body by
`slide_velocity()`, like the Devourer's dash: `is_airborne()` keeps it unhurt and over hazards;
it drops back to its walking speed after it, and the crystals burst out from where it started to
where it stopped) and the camera shake. The attacks are in `attacks/frostbound/`:
`NelvarBladeArc` (the slash and the spin: a sector — or a circle for the spin — hit at once with
the Стужа rule, bubbles deflected, the living pushed along the swing or away, a cut flipbook on
each one hit; the ice crescent is a sheet played at the chest — `blade_slash_sheet.png`, a row
per angle and swing, like the Devourer's swipe, or `blade_spin_sheet.png` — scaled to the
reach), `NelvarSlideCrystals`
(a strip along the slide's segment, its depth counted double like every mark on the ground —
`in_strip()`; after `DELAY` it hurts and freezes everyone in it with `force`, pops bubbles; the
crystals are `LOOKS` pictures painted once a game, `paint_looks()`, as the Frostbound first
appears; they grow out of the ground, stand and sink back, blocking nothing; the frost under them
is `slide_frost.gdshader`) and `NelvarIceTomb` (`targets()` — who is in the ground cone toward the cursor, seen from
the Frostbound; with no enemy among them the ability does nothing; `cast()` hurts and freezes
them with `force`; the frost on the ground is one rectangle whose shader, `ice_tomb.gdshader`,
works out each texel, opens the cone from the Frostbound outward, then fades it). Nothing is
painted in GDScript at the moment of a cast, which dropped a frame on a weak PC; the shaders are
listed in `NelvarWandererInfo.shaders`, and `GameFlow` has them compiled under the run's first
curtain.
The player's `sure_footed` (set in its scene) makes slippery ground keep its
grip; on ice it is `ICE_SPEED` faster.

## The run

Everything about the Wanderer that must outlive a location — health, level and
kills, the mutations with the meter, the owners' queue and a waiting choice, the run's
seed and the visits made so far — is the run's state (`NelvarRunState`,
`core/run_state.gd`), plain data with no nodes. `GameFlow` holds the run going.

**`GameFlow`** (`core/game_flow.gd`, an autoload) is the only place scenes change:
`start_run()` («Играть»), `enter(id, entry)` (one map to the next), `restart()`
(`/restart`: a new run on the same map; the combat arena is made again), `finish_run(won)`
(a death, the end of the ending: the run's summary) and `to_menu()` (the pause menu, the
summary). A change draws a curtain (a `CanvasLayer` over
everything but the console, working during the pause), pauses the game under it, loads
and makes the next scene under the curtain, swaps scenes with `change_scene_to_node`,
then — the map being ready — activates it (its reality's music through `GameMusic`,
the watch over its player's death) and lifts the curtain from the next frame. A change
starts the new scene unpaused at normal speed (`/timescale`, the pause menu and the
Void's slow motion stay behind). One change at a time: a request during one returns
false, and so does a map with no scene; a scene that cannot be made under the curtain
leaves the old one (`change_failed`; the main menu then makes itself again; the pause
menu's and the summary's buttons work again, the one pressed has the focus back). The pause
menu and the console stay shut while a change goes on.

**A visit** (`NelvarVisit`, `core/visit.gd`) is what a map is given before it enters the
tree: its catalog entry, the run, the seed and the entry (`NelvarVisit.START`, the only
one so far). The first visit of a run takes the run's seed; the next ones mix the run's
seed, the map's id and the visit's number (`NelvarRunState.seed_for_visit`), and the run
remembers every visit, so one number reproduces the run. `--seed=N` is the run's seed;
the first map «Играть» opens is picked with `NelvarRunState.start_rng()` unless a
start is chosen (`/start`).

The map hands its player the run (`NelvarPlayer.attach()`, in the map's `_enter_tree`,
before the player is ready), so the player and its mutation director
(`NelvarPlayerProgress`, `NelvarMutationState`) restore and change the run's state in
place and the next map's player goes on where the last one stopped. The player knows
nothing of `GameFlow`: it only emits `died`. **Any death ends the run**: after
`GameFlow.DEATH_DELAY` (1.5 s, paused with the game) `finish_run(false)` shows the run's
summary; the Void's ending calls `finish_run(true)` when it is over.

**The run's summary** (`NelvarRunSummary`, `ui/run_summary/`, GDD §1.5). `finish_run()`
hides the map's interface (every `CanvasLayer` of layer 4 and up), keeps the next frame as
a picture (none headless), brings the curtain down and swaps in the summary with
`setup(run, won, frame)`; the run is then no longer going (`GameFlow.run` is null). What
it shows comes from the run: `NelvarRunState.time` and each visit's `time` (counted by
`GameFlow._process` while a map is played and its player alive), `player.kills`, and each
visit's `stages` — the mutations' stages as the visit ended (`close_visit()`, called by
`NelvarVisit.next()` and by `finish_run()`), so a map's tiles are the mutations whose
stage rose there. The route's gems and their dashed path are drawn in art pixels
(`NelvarRouteShard`, `NelvarRouteShard.Path`); the backdrop is
`summary_backdrop.gdshader`. «Ещё раз» is `start_run(null, run.wanderer)`; Esc and
«В меню» are `to_menu()`. `/restart` does nothing on the summary.
`tests/summary_shots.gd` saves pictures of it (needs a display; see its header).

### The Rejection

The reality of an elemental map grows intolerant of the Wanderer (GDD §1.2):
`NelvarRejection` (`core/rejection.gd`), which `NelvarLocation` makes on every map whose
catalog entry has `rejection` on (off on the Void), holds the rules — so much per
second, per kill (`NelvarPlayer.enemy_killed`), per mutation
(`NelvarMutationDirector.mutation_applied`) — and the level lives in the run
(`NelvarRejectionState`, `core/rejection_state.gd`, with the realities already left in
`passed`). At 100% the reality tears: for `RUPTURE_TIME` (10 s) the map's expulsion is on it
(`NelvarRejection.expulsion`, see «A map's own passage» below), by default `NelvarRifts`
(`fx/rejection/rifts.gd`) opens rifts on screen round the Wanderer, faster and wider
towards the end, each a `NelvarRift` (`rift.gd`, `rift.gdshader`: the Void behind it,
deep, and from halfway on an eye watching the Wanderer), and the screen's edges beat
violet and violet streaks rise from the ground (`rupture_vignette.gdshader`); a low hum
swells, the camera trembles harder and kicks at every rift, sparks fly
(`NelvarSparks`, `fx/rejection/sparks.gd`: art-pixel particles drawn by hand). The rifts
are only a sign: nothing falls in.

From 90% the next map is made ahead: `GameFlow.foresee(map)` loads it on a thread and
makes it in a `SubViewport` of its own (the screen's size and scale), as a preview —
`NelvarVisit.foresee()`: the same map, seed and number the run's next visit will have, on
a copy of the run. A preview map (`NelvarLocation` with `visit.preview`) has no Rejection,
its spawner is held (`NelvarEnemySpawner.held`: start() is kept for release()), its player
is off and unseen (its camera frames the view), its interface is stripped to the texts the
map writes (`NelvarLocationUI.strip()`; `awaken()` makes a whole one), it and the layers over
the world are off and hidden, and its nodes leave their groups, so nobody finds its player or
its enemies. Its physics step is off until `awaken()`, too: a map's own `_physics_process`
walks over all enemies in the tree, and a preview's would move and kill those of the map being
played (the Islands dropped them off their coasts). It is built beside the fight going on, so never in one go: a map's `_build()`
is a coroutine that calls `await breathe()` between its steps (a preview goes on in the
next frame once it has used `BUILD_SHARE_USEC` of this one), `await painted(queue)` for
its urgent art and `await aside(work)` for long sums (on a thread). Coming into the tree is
a frame of its own, `_build()` begins in the next. In a map built the
usual way none of the three ever stops, and all of it is there after its `_ready()`. **A
new step of `_build()` longer than a couple of milliseconds needs one of them**, or it is
a freeze in the middle of a fight. Until it is built (`built`, `build_finished`) the
preview's processing is off and `GameFlow.has_preview()` is false; if the tear covers the
screen first, the rest is built in one go (`hurry`). From its first frame until the Rejection
begins it stands still, its processing off (`NelvarLocation.stand_still()`), and
`GameFlow._tend_preview()` lays in what its painters finish (`paint_on()`, a map's own: it lays
in its queue without its `_process`). Its seas come into the tree with their views shut and
open one a frame (`NelvarCloudSea.waits`, `open()`): a view is dear to make.
Whatever runs in it before that must not look for "the player": the one in the tree is on
another map. Its painters are fewer and of low
priority and what they finish is laid in a little a frame (`NelvarPaintQueue.patient`). Its
sums go the same way: **a sum shared among cores goes through `NelvarPaintQueue.split()`, never
`WorkerThreadPool.add_group_task()` with all the painters** — while the next map is made beside
the game (`beside_game`) it takes only the few painters' share, else it took every core of a
weak PC and the game dropped frames. If the tear covers the screen first, the rest gets them all;
the art that is not urgent is painted while the game runs. On any map that late art is
painted the same gentle way, by `threads / LATE_PAINTERS` painters of low priority (all of
them would take the cores from the game: freezes on a weak or busy PC), what is nearest to
the player first: the map's `_process` tells the queue where they are (`lay_in(from)`). Its mini-boss, held out of the
tree, has its art painted on a thread meanwhile (`NelvarMiniBoss.warm_art()`), after the map's
own art and before the enemies' (`NelvarLocation._may_warm_enemies()`), one at a time; and the
scenes its Version Marks may want load with the map's (`NelvarGuestKinds.load_scenes()`).
Its view has no audio listener and draws only while the tear shows it (every third frame).
The shaders of every map's backdrops (its `NelvarCloudSea` layers, listed in
`NelvarLocationDef.backdrops`; `tests/test_locations.gd` checks the list) are compiled one by
one under the run's first curtain, while its map loads (`GameFlow._warm_shaders()`), and
held from then on: compiled during play they stopped the game for up to a third of a second
on a weak PC. A shader a map first needs in the middle of play is listed there too: the
crater's `lava_splashes.gdshader` used to compile inside the physics step of the first splash
(mostly the Fire Shark's first spit). One that draws a mesh goes to `mesh_shaders` instead (the
wind currents'): the engine compiles a shader for meshes apart, and one drawn on a rectangle
still stopped the game at the first mesh. What may come on any map (the hurt vignette, the
outline, the Rejection, the theme's frame) is in `GameFlow` (`PLAY_SHADERS`). A thing in a
light (Light2D, only in the Void) is drawn by yet another variant: a map with lights lists its
shaders a light may fall on in `lit_shaders`, and has the engine's plain and additive ones, the
canvas group's and the Wanderers' compiled lit too (`_warm_plain()`). The engine drops a
`CanvasItemMaterial`'s shader with the last material of its kind, so those are kept. **A new
shader needed in the middle of play goes to one of these lists.** To see such a stall, start
with a cold driver cache (`__GL_SHADER_DISK_CACHE=0` on NVIDIA). A map opened alone (F6) has them compiled before the next one comes into the
tree. The location cursor and the occlusion outlines ignore a scene
drawn off screen.

Then `GameFlow.reject(map)` carries the run on to `NelvarRunState.next_location()`: a map
of a reality this run has not been in, picked by the run's seed and the visit's number;
the Void once all four are done. No curtain: `NelvarRejectionTear`
(`fx/rejection/rejection_tear.gd` on `GameFlow`'s layer 3, over the world's layers, under
the HUD's 4) slows time to 10% (the Wanderer with it), then `NelvarCrackWeb`
(`crack_web.gd`) crawls winding, branching cracks out from the Wanderer and parts them;
they are drawn into a mask one texel per art pixel (thousands of segments, one mesh in one
draw call: `crack_web.gdshader` places its vertices), and `rejection_tear.gdshader` shows
the preview through them (black if it is not made yet: `/rejection` makes it then), the
old world pushed away and greyed, sparks off the tips and chips off the edges, the screen
shaking. Once it fills the screen the maps change and nothing is built: the preview itself
leaves its view (`relocating`: its `_exit_tree` stops nothing) and becomes the scene, and
`NelvarLocation.awaken()` wakes it — the run's visit, its groups back, its player on the
run (`NelvarPlayer.take_run()`), a fresh interface, the Rejection, the enemies let loose
(`NelvarEnemySpawner.release()`), over a few frames, the first wave last. Without a
preview (not made in time) the map is built as by `enter()`. The landing: a flash, a
shockwave over the new map, a burst of sparks, time picking up from 30%. Sounds:
`assets/audio/sfx/rejection_*.wav` (`tools/gen_rejection_sounds.py`). From the start of
the tear the player cannot be hurt (`NelvarPlayer.rejected`). The left reality's meter
goes into the run's sum, the next map starts with full health; everything else of the run
carries as with `enter()`.

**A map's own passage.** The way from one map to the next is expulsion → the Void's cracks →
landing, and each map may bring its own first and last part, two scripts in its
`NelvarLocationDef`; an empty field is the look described above. The two know nothing of each
other, so any map follows any other.

- `expulsion`, a script extending `NelvarExpulsion` (`fx/rejection/expulsion.gd`): how the map
  throws the Wanderer out. It is on the map from the start of the rupture, in place of the
  rifts, and draws its signs in its own `_process` by `rejection.rupture_progress()`. Then
  `GameFlow` slows the game to 10%, holds the Wanderer (`NelvarPlayer.held`) and waits for
  `throw_out()`; the tear follows over what it left on the screen, its slowing down skipped
  (2.65 s instead of 3.5). If `can_throw()` is false (by default: in the air, falling,
  caught) the tear alone takes the Wanderer. It may be freed at any time and puts back what
  it changed in its `_exit_tree()`. The last way, to the Void, is
  the same: the map left throws the Wanderer out its own way (`NelvarRejection.expulsion_of()`).
- `landing`, a script extending `NelvarLanding` (`fx/rejection/landing.gd`): how the Wanderer
  comes down on the map. `GameFlow._land()` calls `prepare()` while the tear covers the
  screen, `fall()` as the map shows in a flash (`NelvarRejectionTear.open_up()`), the
  Wanderer held and the game slow, and `hit()` with the tear's shockwave. It frees itself.

What every tearing reality shares, whatever its expulsion shows on the ground — the violet
edges and streaks, a loop that swells, the camera's tremble and its `kick()` — is
`NelvarRuptureSigns` (`fx/rejection/rupture_signs.gd`), a child the expulsion makes with a
loop of its own (`setup(rejection, stream)`).

What an expulsion with a picture of its own needs is in the base class too: a view of one
fragment per art pixel (`art_view()`, `backdrop()`, `shown()`), the map's parts not drawn under
it (`hide_part()`, `show_parts()`), a sound (`play()`); the Wanderer in the picture is
`NelvarThrownBody` (`fx/rejection/thrown_body.gd`), a copy of the body's sprites.

All four maps have one: `NelvarCraterExpulsion`, see [The volcano](#the-volcano-fire),
`NelvarCaveExpulsion`, see [The ice cave](#the-ice-cave-ice), `NelvarThicketExpulsion`, see
[The giant forest](#the-giant-forest-earth), and `NelvarIslandsExpulsion`, see
[The collapse](#the-collapse).

Both run in real time (`NelvarExpulsion.real_tween()`). To add one: the script in the map's
folder (`locations/fire/crater/crater_expulsion.gd`), the field in the map's `.tres`, its
shaders in `backdrops` / `mesh_shaders`. To see it: `/start` on the map, then `/rejection 100`
(with the rupture) or `/rejection` (at once); the next map is picked by the run's seed. The
next map is being made during the rupture, so an expulsion's art must be ready by then, not
painted in it. What the two scripts `preload` comes with the catalog, which `GameFlow` holds
from the run's first curtain on.

A map's mini-boss holds the reality (GDD §1.2, §4.17): `NelvarRejection.set_level` keeps
the level at `cap()` — the map's `rejection_cap()` (`NelvarLocation`: `BOSS_CAP` 90 while
its mini-boss lives, else `FULL`) — unless `past_cap` (the console's `force_level`), and
emits `capped` the first time it stops there (the meter pulses slowly while
`is_capped()`, the map may say why). The boss's death calls `boss_defeated()`:
`BOSS_SHARE` (10) at once; reaching `FULL` it tears `BOSS_RUPTURE_DELAY` (2 s) later. The
boss's reward kills come with `NelvarPlayer.kills_count_rejection` off, so they do not add
`PER_KILL`. The map is untyped here and GameFlow is asked only about the map being played
(`foresee` takes a `NelvarLocation`), so a test can drive the class with a stand-in map.

The meter is `NelvarIntoleranceBar` (`ui/location_ui/hud/intolerance_bar.gd` and its
shader), added by `NelvarLocationUI.show_rejection()` in the bottom right corner, a lying
bar with no caption and, left of it, a square per reality left; it lifts the adaptation
meter over itself (no caption either, but «E — мутация» while a mutation waits) (`NelvarMutationHud.set_adaptation_bottom()`). The HUD's bottom row: the
HP bar, the souls over it and the level line over them on the left
(`NelvarLocationUI._stack_left()`), the ability bar in the middle, the adaptation and the
intolerance meters on the right, the two columns as wide. The received mutations' tiles
are a column two wide down the left edge, under the info panel when that is shown, ending
over the bottom row in «+N» when they do not fit (`mutation_strip.gd`, `capacity()`). In
the top right corner, under the frames-per-second counter when that is on, `NelvarObjectives` (`ui/location_ui/hud/objectives.gd`, made by
`NelvarLocationUI.show_objectives()`) lists what is left to do to leave the map:
`NelvarLocation.objectives()` gives `{id, text, done}` lines (`rejection`, and `mini_boss`
on a map with one, named after its first fight), refreshed on `objectives_changed` and the
Rejection's signals; a line done is ticked, struck through, flashes and chimes
(`objective_done.wav`). Under a rule, quieter, stand `NelvarLocation.extras()`, what may be
done besides: `{id, text, count, total}` lines (`nests` broken, `marks` spent, of those on
the map; no line for none). The base class holds `nests` and `marks`; a map puts each in
with `keep_nest()` / `keep_mark()`, which tie its signal to `objectives_changed`. Линька and
Тайник are left out on purpose. The boss bar (`NelvarBossHud`, `boss_hud.tscn`) is part of every map's interface
(`NelvarLocationUI.boss_hud`), hidden until a mini-boss tracks it; while it is up the
mutations' toasts stand under it (`NelvarMutationHud.follow_boss_bar()`).

### A map on its own

A map opened on its own (F6, a test) makes `NelvarVisit.standalone()`: a run of its
own, seeded from an explicit seed (the tests), `--seed` or at random. Opened with F6 it
is the scene being played and adopts itself (`GameFlow.adopt()`): music, death to the
menu, `/restart`. A test that adds a map by hand is not adopted. Location-specific
settings of the player (the ice cave's `sight_mask`) are set by the location on its own
player, never kept in statics.

## Locations

Every map is a `NelvarLocation` (`core/location.gd`) and builds only its own world
in `_build()`. A location scene keeps the player at `Actors/Player` (with an
`EnemySpawner` beside it, if it has enemies) and instances the shared interface at
`Interface` (`ui/location_ui/location_ui.tscn`, `NelvarLocationUI`): the HUD
(health, abilities, level, damage vignette, info panel, the message line), the
mutations, the pause menu and the cursor. The location binds it to its player and
its reality in `_enter_tree`, before any widget is ready, so a new map needs no
HUD of its own.

Every map has an entry in the catalog: a `NelvarLocationDef` in its folder
(`core/location_def.gd`) with its id, reality (one of `core/realities/*.tres`:
accent for the pause menu, cursor, HUD colours; its id picks the music
playlist), title (the info panel's, before the seed), scene, whether «Играть» may
start there at random. `locations/catalog.tres`
(`NelvarLocationCatalog`, reached through `NelvarLocations.catalog()`) lists them all; the main menu asks it where «Играть» opens
(`start_location()`), and the console's `/start` offers its maps by id. The
developer menu that once chose the start in the settings is gone; settings files
that still hold its `[dev]` section lose it on the next save. A new map: its folder
with its scene and its `.tres`, a line in the catalog.

The scene's root points to its entry (`definition`) and sets `controls` (the info
panel's notes on the map for any Wanderer: what running does there), `wanderer_controls`
(notes for one Wanderer, by id: Air's flight over the lava) and `message_hold`. The keys
themselves are not the map's: `NelvarLocationUI.controls_text()` writes the moving keys,
the run's Wanderer's four abilities (its `NelvarWandererInfo`), the map's notes
(`NelvarLocation.controls_for()`) and the view's keys. Every key the interface writes —
the info panel, the ability bar under its squares, the adaptation meter, the Wanderer
choice — is the InputMap's (`NelvarInputLabels`, `ui/input_labels.gd`); an ability's
action is its `NelvarAbilityInfo.action`, and the four abilities of every Wanderer sit on
`NelvarInputLabels.ABILITY_ACTIONS` in the order of the ability bar. The `Interface` instance may set
`message_fade` and `message_low` (the line low and large, under a boss bar). The base class takes its visit (see «The run»;
`world_seed` is the visit's seed), puts the player at the visit's entry
(`enter_player()`, from the map's `_entry_point(entry)`; the map takes its safe point
and the like from the point it returns), shows a generation failure (`fail()`), says
messages (`say()`; `say_lines()` shows a map's story line by line after a delay), zooms on the wheel and calls `_set_debug(shown)` on F3. `tests/test_locations.gd`
checks the catalog, the chosen start and all of this on every map.

### Where a map lives

```
locations/
  catalog.tres              every map (NelvarLocationCatalog)
  shared/                   what every map uses: NelvarRadial (bent ovals), NelvarTrail,
                            the sprite canvas and art, NelvarPixelArt, the paint queue,
                            the cloud sea, smoke, NelvarWind and NelvarSway (the wind
                            plants lean in), NelvarObstacle (physics layers, footprints,
                            the F3 colour), NelvarGround (with the solid things' grid),
                            NelvarThing (a thing on an earth, fire or ice map: collider,
                            occluder, lean, a statue's eye), NelvarGroundField (the
                            ground shaders' map), NelvarGeyserSpray, NelvarPointGrid (a
                            generator's neighbour grid), pixel_noise.gdshaderinc (hash,
                            value noise, fbm and Bayer dither for every shader)
  <reality>/common/         a reality's own kit, shared by its maps: its data, painter,
                            things, shaders (earth, fire and ice have one)
  <reality>/<map>/          one map: its scene, its NelvarLocationDef (<reality>_<map>.tres),
                            its config, its scripts; a map's data and painter extend
                            the reality's (NelvarThicketData extends NelvarEarthData)
```

The maps now: `air/islands` (`air_islands`), `earth/thicket` (`earth_thicket`, the giant
forest), `fire/crater` (`fire_crater`, the volcano), `ice/cave` (`ice_cave`), `void`.
A reality's kit knows nothing of its maps' features beyond its enums (an enum can't grow
in a subclass, so a reality's `Kind` lists the kinds of all its maps), and one reality
never reaches into another's kit: what two realities share goes to `shared/`. Outside
`locations/`: `core/` (the location frame, the run and the visit, the catalog classes,
the autoloads `GameFlow`, `GameSettings` (also F11 and F12), `GameMusic`; the realities
in `core/realities/`; `NelvarViewRect`, the world on screen), `fx/` (the occlusion outline,
wind streaks, the wind projectile's trail, `NelvarPixelBurst`), `ui/` (`settings/` is the
settings panel and its widgets, shared by the main and pause menus (the pause menu makes its own in the first pause: most of its cost, and every map brings a menu); `location_ui/hud/`
the HUD widgets, with the look they share — `NelvarHudStyle` (`hud_style.gd`: square boxes
with a dark edge and a white frame, text at 2x or 3x edged dark) and `NelvarHudGauge`
(`hud_gauge.gd` and `hud_gauge.gdshader`: the living gauge of the HP bar and the adaptation
meter); `NelvarUiStyle` (`ui_style.gd`: the art pixel, the font's two sizes, the shared
palette, the theme's button plates lit in a reality's accent for the main menu, the
Wanderer choice, the pause menu and the summary, `phase()`/`ease_out()` of staggered
animations); `NelvarInputLabels`; `NelvarButtonSounds` (also `make_player()`, the menus'
hover and click players); `mutations/` the mutation HUD, its cards and texts in
`NelvarMutationText`), `player/`, `enemies/`, `attacks/`
(`NelvarWindSheet`: the sheets' rows and mirrors), `mutations/`.

## Enemies

The spawner (`enemies/enemy_spawner.gd`) brings several kinds: each spawn picks
an `NelvarEnemyKind` (scene, weight, own cap) among those below their cap, on
walkable ground around the player, away from trunks and rocks. Weights, caps
and behaviour are in `GDD.md` §4.
The spawner counts heads, not nodes (`NelvarEnemy.head_count()`, 1 by default): a
Snowball clump is three, so breaking it takes nobody over `max_alive` or its kind's cap.
On a map (`start(ground)`) `max_alive` is the crowd near the player (`near_count()`:
within `near_distance` and, where `ground.path_distance` measures, `near_walk` on foot);
everyone on the map is held under `max_alive * total_scale` (`free_room()`). Every
`RECYCLE_STEP` `recycle()` looks at the spawner's own enemies: one not near and off the
screen (grown by `recycle_view_margin`) for `recycle_time` in a row is freed without
`_die()` (no kill, no Rejection share); a mini-boss never is. While fewer than
`catch_up_share` of the crowd are near, the next spawn comes after `catch_up_interval`
(`next_interval()`). The kinds' own caps still count the whole map. In the test arena (no
ground) everyone counts and nothing is recycled.
The crowd grows with the threat step (below). The spawner passes the step to every enemy it
puts as the map's number (`NelvarEnemy.location_number`, `NelvarEnemySpawner.map_number()`:
`threat`, or with none the player's run, `NelvarRunState.map_number_of`); one put otherwise
asks the run. `NelvarEnemy.is_late()` (map number from `late_from`, 3 by default) opens the
enemies' late moves; a mini-boss's health grows with the same `map_number()`.
A pointed shot (the LMB wind shot) calls `take_shot(amount, from, direction)` when the
target has it (`NelvarEnemy` and `NelvarEnemyHurtbox` do: by default it is `take_damage`), so
an enemy can tell a shot from a blow. `is_overhead()` (false by default) says an enemy is out
of reach of blows at arm's length: the Devourer's flame swipe and ash trail pass it by
(`NelvarDevourerHits.is_overhead`).

**Threat steps** (`core/threat.gd`, `NelvarThreat`, `GDD.md` §6.2). The map sets its
spawner's `threat` from its visit (`NelvarThreat.of_visit()`: the visit's number + 1, at
most 4) before the spawner starts, and again when a preview is awakened. The scene's
numbers are step 2; the other steps scale the start count, `max_alive`, the interval and
each kind's own cap (`current_max_alive()`, `current_interval()`, `cap_of()`). `dress()` raises a new enemy's `max_health` before it enters the tree
(so «Отвергнутое»'s cards multiply on top of it) and, for a kind with `tempered_move`,
sets `NelvarEnemy.tempered` by the step's share — the roll is made only where it can come
out, so steps 1–2 spawn as before. A kind's `min_threat` holds heavies and pushers back
from the first map; with every kind held back nothing comes.
`threat = 0` keeps the scene's numbers (the test arena).

- **Прыгун** (`enemies/hopper/`) — a ball that hops about at random. Every map has
  its own element's hopper, a scene inherited from `hopper.tscn` with its colours and
  a `landing` (`NelvarHopperLanding`): what it leaves where it lands, now and then —
  resin that slows (`earth/`, the thicket), a gust funnel (`air/`, the islands: it
  hurts the player, bends LMB shots, the wave blows it onto enemies; its look goes by its age
  alone, painted once a frame of its life), a blot of lava
  (`fire/`, the crater: `NelvarLavaSplashes.add_blot` through
  `NelvarGround.landing_host`), a volley of 8 ice shards flying out along the
  frost mark's rays (`ice/`, the cave; a landing
  on thin ice cracks it, `NelvarIceHazards`). A landing jump comes once in
  `cooldown_min..max` s (4–7), only with the player within `player_range` (900) and
  fewer than `max_active` of the kind alive; it is chosen at the start of a longer
  windup (`effect_windup`), and from then a mark (`NelvarHopperMark`, or the blot's
  own cracks) shows where and how wide, follows a push and goes if the jump breaks
  off. On a late map a natural landing is followed, at `double_jump_chance` (0.4), by a
  second jump `double_jump_reach` (half) as long after a `double_jump_pause` (0.25 s) sit,
  with a dim mark down from the first landing (the element's own if the first was a landing
  jump); a push in the jump or the sit, compression and roots call it off;
  dead or freed in its air it takes the mark along (`_abandon_second`).
  The red `hopper.tscn` without a landing is left to the console and the tests;
  the test arena brings the four elemental ones. Slows go through
  `NelvarPlayer.slow_down()`: the strongest of a frame wins.
- **Свистун** (`enemies/whistler/`) — a hollow sack of dry reed rooted in the
  ground, with a tube for a mouth that turns after the player. While drawing
  breath it swells, quivers, air streams into the tube and it whistles higher.
  Its pink soap bubbles float above their shadow, which is their collider;
  turned back by the wave, a bubble takes the colours of the wind (`deflect`).
- **Муравьи** (`enemies/ants/`) — a column of red ants (`NelvarAnt`) on one trail of
  pheromone (`NelvarAntTrail`, lilac drops on the floor): the leader goes for the player
  round the trunks and lays it, the rest walk it point by point; when the leader is gone,
  the first to reach the trail's end leads. Near the player an ant leaves the trail for
  its own side of them, rears up (the silhouette: front raised, mandibles wide) and bites.
  A push (`_on_knockback`) smudges every trail round the ant (`smudge_all`) and loses it:
  it runs about, sniffs wider and wider for the live part of a trail (past its last
  smudge; the part behind is a dead end) and, finding none, starts its own. A column
  comes at one spot (`NelvarEnemyKind.group`, `group_spacing`): the spawner puts the
  group in a line away from the player and tells the first (`NelvarEnemy.gather`); the
  console's `/spawn ants N` does the same. An ant is a third of a kill
  (`NelvarEnemy.kill_share`; `NelvarPlayer.register_kill(share)` adds shares up).
- **Бегунок** (`enemies/runner/`) — a tiny fluffy bird on long legs. Winding
  up, it crouches, scratches the ground and chirps while a dashed orange arrow
  grows along the ground and turns light when it locks. A dash leaves a wind
  trail; a stunned Runner has stars over its head; it dies in a puff of
  feathers. A tempered one has a broad dark-red crest with an extra feather and,
  after a clean first dash with the player still in range and in the clear, plants
  its feet for a second, shorter windup (`second_windup_duration`, at least 0.35 s)
  and dashes again.
- **Бабочка** (`enemies/butterfly/`, the islands only) — the pusher: a violet butterfly
  that flies low, its collider and origin by its shadow (a capsule up to the body, so
  shots aimed at the body hit). It comes round to the land side of the player, away from
  the nearest brink (`NelvarGround.nearest_drop`; the islands answer with
  `NelvarWorldData.nearest_border`, asked five times a second), opens its wings wide and
  draws the air in while a lilac fan (`NelvarButterflyGust`, z −1 under the actors)
  grows on the ground toward the player, turns after them slowly and locks; the flap
  hurts a little and `shove()`s whoever is in it on the ground, and pushes enemies in it.
  Then it stalls low. From afar it dodges `player_shots` that would hit it; a wave in the
  windup sends it tumbling, compression breaks the windup off. Before it notices the
  player it sits on bushes (`NelvarGround.resting_spots`). It mostly flies over things: its
  mask is the world's big obstacles and the brinks, not the small rocks.
- **Комар** (`enemies/mosquito/`, the islands only) — the second chaser: a small dark
  mosquito that flies low like the Butterfly (the same capsule by its shadow; the way round
  trunks, keeping to the land and apart from its kind is `NelvarLowFlight`, shared with
  the Butterfly) and weaves across its way (`_weave()`, added to the velocity, not
  smoothed). With the player on the ground 60–130 off it winds up still while a thin strip
  (`NelvarMosquitoStabMark`, z −1) turns after the player and locks, then darts along it;
  a hit leaves it sated (`BLOATED`: slow, no attacks, digests in 12 s). Sated, `_absorb`
  turns any hit into `burst_after(0)` (a push in the same frame makes it 0.25 s, so a
  wave throws it first; a trunk or an enemy it runs into bursts it at once); the burst
  is a lethal hit of its own and leaves `NelvarMosquitoSplash`, which hurts every enemy
  within 70 on its first physics frame (never the player) and calls `burst_after` on
  sated ones. From afar it shoots a `NelvarMosquitoThorn` (an Area2D on the Enemies layer,
  like the Snowball's icicle: the shot breaks it, `deflect()` turns it) that, if it reaches
  the end of its way over land, sprouts into a spike: a `StaticBody2D` on
  `NelvarObstacle.LOW_OBSTACLE_LAYER` plus the area round it (hurts the player on foot, a
  ground enemy once), in the `mosquito_spikes` group (at most six, the oldest withers). It
  waits to sprout while the player or a ground enemy stands on the spot. Gusts of the
  `hopper_gusts` group within 26 of its shadow send it tumbling round them and lose it the
  player; it polls them every frame in free flight, every 0.1 s otherwise.
- **Огненная акула** (`enemies/shark/`, the volcano only) — the first enemy that lives in
  a drop: it swims in the crater's lava (`NelvarGround.swim_depth`), steering like the
  butterfly (`STEER_ANGLES`) toward lava deeper than `swim_margin` and never moving into
  shallower; where the lava does not lead to its target it goes deep (`DEEP`) and comes up
  nearer. Under the lava it `is_hidden()` (no collision layer, compression skips it, a
  shot over the fin hisses) and `is_airborne()` (the map's lava, geysers and splashes do
  not touch it); only lying on the shore after a bite is it on the ground (the floes carry
  it then), and a `fall()` into lava makes it dive unhurt. From afar it boils
  (`NelvarSharkBoil`), surfaces and spits a `NelvarMagmaSpit` that arcs to where the
  player stood; on the volcano the spit's mark is a blot of `NelvarLavaSplashes.add_blot`
  with its own damage, elsewhere it draws its own and hits by itself; the wave
  `deflect()`s it, LMB shots pass under it (`bend_shot`). A player by the lava is
  ambushed: a strip (`NelvarSharkLungeMark`, z −1) grows from the lava's edge, turns and
  locks, the shark lunges and bites at its end, lies on the shore and slides back. Its
  fin's wake, ripple rings and shadow are `NelvarSharkWake` (its `$Shadow`); the volcano
  lights its boils (`NelvarShark.flares()`). Before the player it circles its pool and
  bites Fire Hoppers by the lava. The console's `/spawn shark` brings it up in the lava
  nearest the cursor (within 300), or refuses where there is none.
- **Птица** (`enemies/pterodactyl/`, the volcano only) — the first enemy that carries the
  player (`NelvarPlayer.grab`). Its origin is its shadow on the ground, the body
  `_height` over it (80 hunting) and, in the stoop, off it by `_offset`; its collider is a
  circle on the body (shoot the bird, not the shadow), and in the air its mask is empty and
  `is_airborne()` true. The shadow (a shader) and the ring of the grab are `NelvarPterodactylShadow`
  (its `$Shadow`, z −1), the pass's lane `NelvarGroundLane` (top_level, z −1). It
  circles (`CIRCLE`), stoops (`STOOP`: the shadow follows the player at `stoop_follow` and
  locks), dives (`SWOOP`) and carries (`CARRY`) only along a way it checked beforehand with
  `NelvarGround.is_firm_drop` (`_plan_carry`: the dive's way, then turned, then the spot
  itself), so every drop, early ones too, lands on firm ground; only `_break_off` (its
  death) opens the claws early. Over `reach_height` it is `is_hidden()` (off the Enemies
  layer; `_absorb`, `apply_knockback`, `apply_hold`, `can_be_snared` refuse): it is hit
  only low, on the ground, the pass and the bottom of a dive.
  From further off it flies a pass along a locked lane and bites (`PASS_DESCEND`,
  `PASS`). It rests on firm spots (`LAND`, `REST`, `TAKEOFF`): on the ground (mask World
  and Edges, collider at its feet, in `on_ground()`), carried by floes; `fall()` into lava
  burns it (`lava_burn`) and it takes off. `is_resting()` makes it a Fire Shark's prey,
  and the shark's bite `startle()`s it into the air. Only one attack at a time among all
  Pterodactyls (`_flock`). Its art is `NelvarPterodactylArt`: a 3D skeleton of round
  cones posed per `Pose` and drawn at runtime into a depth buffer, lit by the bones'
  normals, in `DIRECTIONS` directions (the Visual's flip mirrors them). It turns to the
  way it goes (`_heading`, on the art's ground plane: the dive, the lane, the carry, the
  run, else the body's motion); the shadow's wings lie across that way. The console's
  `/spawn ptero` brings it.
- **Саламандра** (`enemies/salamander/`, the volcano only) — the first enemy that drags the
  player along the ground (`NelvarPlayer.tether`). It runs in dashes on free ground
  (`NelvarGround.can_spawn_at` 24 ahead; `_keep_off_drops` stops its own running short of a
  brink, a push still takes it over) and leaps channels no wider than `leap_gap` (`LEAP`,
  `is_airborne()` after the crouch). Hunting (`STALK`) it searches a little every
  physics step (`LOOK_BUDGET_USEC`, one for all the Salamanders together, their looking for
  a place to bask too): the spots round the player are tried nearest first — firm, the line
  to the player crossing lava by `NelvarGround.drop_span` (at least `min_lava_width`,
  starting within `lava_reach`) and clear of stones — and for one that fits a flood over a
  grid of `NAV_CELL` round itself (`_flood_some`, leaps included) goes on till it gets
  there, or shows it cannot; after `stalk_give_up` with none, any bare spot. It follows the flood's
  way (`_path`: its corners and leaps). There it aims (`AIM`: the lane `NelvarGroundLane`
  with the chevrons back, turning and locking), shoots (`SHOOT`: the tongue
  `NelvarSalamanderTongue`, top_level, z −1), and holds (`LATCH`) and pulls (`PULL`) a
  caught player with `drag()`; the map's lava does the rest. Dragged to the mouth the
  player is bitten and `untether()`ed (`RECOIL`). A miss sticks (`STUCK`, rolled in by
  `RETRACT`); three hits, a wave or compression `_snap()` the tongue (`STAGGER`). `fall()`
  into lava (`swim_depth` > 0) dives it (`DIVE`: `is_hidden()`, off the Enemies layer) and
  brings it out on the nearest free shore; off the edge it dies as any. Its art is
  `NelvarSalamanderArt`: a 3D model of balls (the spine bent in an S, legs, spots, eyes,
  collar, lit throat) drawn into a depth buffer in 16 directions, posed per `Pose`. The
  console's `/spawn salamander` brings it.
- **Паук-тенётник** (`enemies/spider/`, the giant forest only) — the first enemy the map
  puts, not the spawner (`head_count()` 0), and the first that catches other enemies. Its
  webs are their own nodes (`NelvarSpiderWeb`, top_level, z −1, painted once per look with
  the two roots they hang between): a player on foot in one is slowed (`slow_down`), an
  enemy in `on_ground()` is held by `NelvarEnemy.snare()` — the base keeps a web's hold
  beside compression's (`_snare_left`, `_squeeze_left`; `_hold_left` is the longer, so
  every enemy that stands still while `_hold_left > 0` is caught with no change of its
  own); a push (`apply_knockback`) tears it out of the web, and `can_be_snared()` keeps it
  from being caught again for `SNARE_GUARD`. A web tears from `NelvarWind.gusts_in` wider
  than a shot or from a `NelvarWindCompression` that is `squeezing()` over it. The spider
  sits in the crown (`PERCH`, `WAIT`: `is_hidden()`, off the Enemies layer like the shark)
  and comes down for a player in a web's `alarm()` (only in the shade: `crown_cover`, the
  thicket's data, `sun_at`) or for an enemy a web holds: `DESCEND` (the shadow
  `NelvarSpiderShadow` follows at `follow_speed`, leashed to `perch`, then locks),
  `DROP`, `HANG`, `CLIMB`. Its origin is the shadow, the body `_height` over it. The thread
  is `NelvarSpiderThread`, an Area2D on the Enemies layer while it hangs low: a shot's
  `take_damage` on it is `cut()` (`FALL`, `STUNNED`, `RUN` home on the ground, mask World
  and Edges), the wave's `deflect` does nothing. A wave swings it (`SWING`), compression
  holds it hanging. It mends a torn web (`SPIN`) when the player is far. Art:
  `NelvarSpiderArt`. `/spawn spider` brings it with a web of its own
  (`NelvarSpider.place_with_web`).
- **Гриб** (`enemies/mushroom/`, the giant forest only) — the second enemy the map puts
  (`head_count()` 0): asleep among the puffballs it is painted by the puffballs' own brush
  (`NelvarPuffballLook`, `locations/earth/common/puffball_look.gd`, `WHOLE`, on the map's
  pixel grid 4, not `FIGURE_TEXEL`; its poses are more `State`s of the same ball, kept per
  instance since the dither follows its spot), its position snapped to the grid, the
  `OcclusionOutline` off, `can_be_held()` false, a `Stem` StaticBody on LowObstacles blocking
  the way like a puffball (its own body is on Enemies only). States `DORMANT`, `WAKE`
  (0.9 s: squat, stretch, a puff of spores — rule 1), `AWAKE`, `AIM`, `PUFF`, `DEFLATED`,
  `STUNNED`, `SETTLE` (back to sleep after 10 s with the player past 600). The volley is
  `NelvarMushroomSprout` (`mushroom_sprout.gd`, added to the Mushroom's parent: it outlives
  it): the dashed ring from the shot (z −1), the spore over everything while it flies, then
  a toadstool (`NelvarMushroomArt`) whose `Hit` Area2D on the Enemies layer pops it on
  `take_damage`; a player walking into it or an enemy in `on_ground()` at it pops it too.
  Every cloud goes through `NelvarSporeClouds` (`locations/earth/common/spore_clouds.gd`):
  the puffballs' clouds moved there, each `Cloud` carries its own `swell`, `linger` and
  damage; it reads its own gusts (`NelvarWind.gusts_in(get_parent())`) and skips enemies in
  the `spore_proof` group (the Mushroom). The map makes one beside its `Spores`;
  `find_or_make()` gives the player's scene's one, or makes one with its own `NelvarSmoke`
  (a test, `/spawn mushroom` elsewhere). The first hit on a sleeper is the base's now
  (`NelvarEnemy.sleeper_scale`, `sleeper_stun`, `_asleep()`, `_on_sleeper_hit()`): the
  Mushroom is stunned, the mini-bosses only doubled as before.
- **Мини-боссы** (`enemies/mini_boss.gd`, `@abstract NelvarMiniBoss`; GDD §4.17) — one a
  map, put by the map in its lair (`NelvarLocation.set_mini_boss()`, which also hands it the
  map's number in the run, `location_number`); `head_count()` 0. Health
  `base_health × (1 + health_growth × (n − 1))` (`boss_health()`). It lives its own life
  until the player is within `notice_range` and `can_see` it, or hits it: `begin_fight()`
  (the title the first time, `call_stream`, the bar: `hud.track(self, name, phases, …,
  refill = false)` — one bar over all the health, a diamond per `phase_shares` entry,
  `show_phase()`), `fight_started`, the hook `_on_fight_begun()`. Further than `bar_range`
  for `bar_lost_time` the bar goes (`untrack()`, `fade_out`) and comes back near;
  `bar_shown` sets the spawner's `limit_scale` (`spawner_scale`, the share of `max_alive`).
  `_on_hurt` emits `health_changed`, walks the phases (`phase_changed`, `_enter_phase()`),
  then `_on_boss_hurt()`. Its death: `_count_kill()` registers `kill_share` (10) kills with
  `toward_rejection` off (`NelvarPlayer.register_kill` counts every whole kill of a share
  now; the Devourer's override takes the flag too), the player's
  `NelvarMutationDirector.ripen_now()`, the title, `defeated` (the map lifts the cap and
  marks the objective). The HUD is found through the parents (a node with `ui`), untyped.
  `apply_hold` fades in a row: a hold within `hold_memory` (10 s) of the last one's end lasts
  `hold_fade` (×0.5) of that one, and after `hold_stacks` (3) none (no `_on_hold` either)
  until the memory passes. The first hit on it asleep in its lair passes ×`sleeper_scale`
  (2) in `NelvarEnemy.take_damage`, before `_absorb`; a boss says when it sleeps by `_asleep()`.
  A long body is hit through `NelvarEnemyHurtbox` (`enemies/enemy_hurtbox.gd`): an Area2D on
  the Enemies layer that hands `take_damage`, `apply_knockback`, `apply_hold`,
  `guards_from` to its enemy, whose own body is then off the Enemies layer (layer 0), so
  nothing hits twice; compression still picks the enemy from the `enemies` group.
- **Жук-носорог** (`enemies/rhino_beetle/`, `NelvarRhinoBeetle`, the thicket's mini-boss)
  — a circle of 46 for its feet and a capsule hurtbox (180 × 44) along its 16-way facing,
  lifted with it in flight. States: `LAIR` (digs at `lair_spots`, faces `lair_faces`, walks
  between them; its dig sound carries 1100), `FIGHT` (turns at `turn_rate`, keeps
  `keep_range`, `_steer` probes the floor and the trunks), `DIG → TOSS` (`pebbles` 5, `pebbles_2` 8 in
  phase 2, or one acorn taken from `NelvarFalling.take_acorn` by its horn:
  `NelvarRhinoClod`, its shadow and ring follow the player and lock, it lands on its own:
  hurts the player and enemies, bursts puffballs, an acorn `lay_acorn`s again), `BACKSTEP →
  RAM → RECOVER` or `STUCK` (`NelvarRamMark`; the strip is raycast short of trunks; the ram
  stops at the player), `KICK_WINDUP → KICK` (the player behind for `kick_delay`, held as
  behind `behind_hold` degrees inside `behind_angle` as it turns; `NelvarKickMark`), `ROAR`
  (phase 2, deferred while it is on its back or flying), `TAKEOFF → FLIGHT → LANDED`
  (phase 2, or after `unreachable_time` out of reach in phase 1 with no blow;
  `NelvarLandingMark` follows at `landing_follow` and locks), `FLIPPED → ROLL` (then steady
  for `steady_time`). Armour in `_absorb`: ×`armor_scale` from the front arc (a blow with no
  point counts from the player beside it), ×`flipped_scale` on its back, whole with its
  elytra open; `guards_from` stops the LMB shot on the front. Pushes from the side add
  `tilt` (a wave `tilt_per_wave`, an oak's acorn `struck_from_above`), at `tilt_full` it
  flips; compression from the side flips it at once; in the air both drop it
  (`drop_damage`). It tears through webs (`can_be_snared()` false); the water takes
  `water_share` and puts it on the nearest shore. Its marks share `NelvarRhinoMark`
  (dashed cells with a dark twin, solid when locked, a flash on the strike). Art:
  `NelvarRhinoBeetleArt`, a small 3D rig of ellipsoids and round cones (belly, elytra on
  hinges, wings, pronotum and its horn, head and the great horn, six legs) ray-cast into a
  depth buffer per art texel and shaded, 24 poses × 9 painted directions (16 drawn, the
  rest mirrored), painted lazily and warmed on one `WorkerThreadPool` task. `/spawn rhino`.
- **Небесная медуза** (`enemies/sky_jelly/`, `NelvarSkyJelly`, the islands' mini-boss) — no
  collider (layer and mask 0, `is_airborne()`): its `global_position` is its shadow, the dome
  `height()` over it (`body_position()`), and a `NelvarEnemyHurtbox` rectangle (`hurt_size`)
  rides with the dome. Gas: four bubbles (`bubbles()`, `lit()`); the target height is
  `rise_height − step_height × out` (`target_height()`), at least `sky_floor` over the sky.
  Over `overhead_height` it is `is_overhead()`. `_absorb` passes nothing unless `is_deflated()`
  (`SINK`, `LOW`, the first `swell_low` of `SWELL`): a hit only glints (`_glint`) and wakes it.
  Shots do not burst bubbles: in `FIGHT`/`FOLLOW` it lets them go itself, one at a time
  (`_try_orb`, `orb()`, `orb_launched`): the lit one nearest the player becomes a
  `NelvarJellyOrb` (`jelly_orb.gd`, an `Area2D` on the Enemies layer, `orb_health`, homes in at
  `orb_speed` turning `orb_turn`, bursts on the player for `orb_damage`, no end of its own); the
  next one `orb_gap` (`orb_gap_2` in phase 2) after it is gone, the first `orb_first` into the
  fight or after a swell. The last one let go and gone (`SPENDING` states, not over the sky):
  `SINK → LOW → SWELL`. States: `GRAZE` (drifts over
  `lair_clearing`, sifts a bush with `NelvarProp.rustle()`), `WAKE`, `FIGHT` (holds an island,
  `_hold_island`; the player on another island for `leave_time`, it travels there),
  `RETURN` (pushed over the sky: back to firm land, no attacks), `LIFT → LASH → LASH_REST`
  (`NelvarJellyLashMark`, `lash_mark()`), `SQUEEZE → RAIN` (`NelvarJellyDropMark`s,
  `drop_marks()`, each landing leaves a `NelvarStingPuddle`, group `jelly_puddles`, at most 14;
  no gas spent),
  `HOVER → GRAB → CARRY` or `MISS` (`NelvarJellyGrabMark`, `grab_mark()`: the ring follows the
  player at `ring_speed` and locks, the way is toward `ground.nearest_drop` within
  `edge_reach`; `NelvarPlayer.grab`/`carry_to`/`release(drop_fall, 0)`, `release_hits` hits
  let go), `CRACK` and `FOLLOW` in phase 2. A push breaks a windup (`_steady_left`), compression
  takes it only deflated (`can_be_held()`, `apply_hold`) and breaks its attack. Phase 2 tears off `torn`
  `NelvarJellyTentacle`s (`jelly_tentacle.gd`, an enemy on its own: `CRAWL → RISE → LASH →
  REST`, a strip of its own, `head_count` 0, no kill; knocked faster than `fling_speed` it
  leaves the Edges mask and falls off; they die with the jelly, `torn_tentacles()`), and
  `FOLLOW` drops a trail of drops. The ropes are `NelvarJellyTentacles` (`jelly_tentacles.gd`,
  top level, eight `Rope`s from the rim to tips on the ground); their tips trace furrows in
  `furrows` (`NelvarJellyLair`). Art: `NelvarSkyJellyArt`, the dome painted from `SHAPES` per
  pose (pulse, squeeze, spent, low, swell, death) on a 108×80 canvas, cracks and six frames
  of sheen as separate images, painted and cached when the first jelly spawns; the bubbles
  are drawn live (`BubbleView`). `/spawn jelly`.
- **Огненный гигант** (`enemies/fire_giant/`, `NelvarFireGiant`, the volcano's mini-boss) — a
  circle of 56 on the World and Edges mask (layer 0) and a round hurtbox of 80 lifted
  `HURTBOX_LIFT`. Its attacks run on their own clock: `attack_tempo` (1/1.4) scales the attack
  cooldowns, `_gap_left` and, in the states of `_attacking()` (windups, holds, the fists
  stuck), the delta of `_physics_process`, so their marks (`_progress()`) fill 1.4× slower; the
  walk, the wave's roll, the projectiles and the leap keep real time. `heat` (0–`heat_max`) is spent by its attacks (`wave_heat`, `fist_heat`,
  `throw_heat`) and by damage (`hurt_heat` per `hurt_share` of its health, in
  `_on_boss_hurt`); at 0 it goes `COOLING → COOLED` (×`cooled_scale` in `_absorb`) and
  stands where it is for `cooled_time` (`_cooled_left`, held by the hold), turning to the
  player, fists only; then `_rekindle` → `STEAM` (heat back to the full, one lost boulder
  slot back, the steam ring). A push breaks a wind-up with a `STAGGER` and leaves it
  `steady_time` (6 s) steady. In phase 1 a giant lost in the lava wades (`_wading_out`)
  until it is on firm ground again. States also `HEAP`/`SCOOP`/`WAKE` (the lair;
  `_asleep()` on the heap), `FIGHT` (`_update_fight` picks fists, wave,
  volley, throw, pull, leap), `FISTS_UP → FISTS_STUCK` (`NelvarFistMark`, two circles of
  `fist_hot_radius` while hot; one blow: `_slam` sticks the fists for `fist_stuck`, spends
  heat),
  `VOLLEY_WINDUP → VOLLEY` (`_volley`: a fan of `NelvarGiantShard`, `giant_shard.gd`, plain
  Node2Ds with a fixed `NelvarLandingMark`; landing they hurt and leave blots in the group
  `giant_shards`),
  `WAVE_SETUP → WAVE_WINDUP → WAVE` (it stands so that the drop is behind the player;
  `NelvarWaveMark`, a `NelvarRamMark` with a thread mode; `NelvarPlayer.shove` along it),
  `THROW_WINDUP → THROW`, `PULL`, `ERUPT` (phase 2: it wades, `_wades()`),
  `LEAP_CROUCH → LEAP → LEAP_LAND` (after `unreachable_time`, a ringed `NelvarLandingMark`,
  only onto firm ground, `is_firm_drop`). `fall()` never hurts it: off the edge it is put
  on the nearest shore, in lava it wades out. Its walk leaves blots (`_update_steps`, the
  group `giant_trail`, at most `MAX_TRAIL_BLOTS`); its fists leave one. Lava comes through
  `lava_host()`: its own `splashes` or `ground.landing_host`. `flares()` lights it in the
  crater's glow. Thrown boulders are `NelvarGiantBoulder` (`giant_boulder.gd`, an enemy of
  300 HP that does not count as a kill): `prepare`/`launch` (its ring follows the player and
  locks), `REST` (on the World layer, an obstacle; a push rolls it, `fall()` within
  `PUSH_MEMORY` of a push costs the giant `boulder_share`, so does breaking it; sinking on
  its own costs nothing), `pull()` → `THREAD → ROLL` home (`boulder_home`), `crumble()` after
  `boulder_crumble`. Art: `NelvarFireGiantArt`, a 3D rig of ellipsoids and round cones like
  the beetle's (`LOOKS`: pose → drop, pitch, legs, arms, heap, held), 26 poses × 9 painted
  directions on a 112×128 canvas, with a mask beside each image (R seam, G height, B the
  chest's core, A the boulder slot) that `fire_giant.gdshader` reads: seams glow up to
  `fill` (the heat, the cooled time running out) at `glow`, flash white before the steam, a missing slot is
  a dark hollow, below `wade_line` the body is cut off at the lava. Seams are where two
  parts meet or one sits a little in front of the other (`SEAM_DEPTH`), and where a wave
  over each boulder (or a limb's stack of stones) changes sign. `/spawn giant`.
- **Вмёрзший** (`enemies/frozen_beast/`, `NelvarFrozenBeast`, the ice cave's mini-boss) — a
  circle of 44 on the World and Edges mask (layer 0) and a capsule hurtbox (168 × 46) along
  its 16-way facing; asleep, a circle of `wall_hurtbox_radius` on its face (`lair_edge()`),
  under the floor one of `mound_radius`. It runs on its own clock: `tempo` (1/1.25) scales the
  delta of `_physics_process` and `_process` (all its timers, cooldowns, animation) and
  `_vel` at `move_and_slide` (`velocity = _vel * tempo`), so its paths stay as predicted and
  only take 1.25× longer; compression (`_count_hold`) and the boss bar keep real time.
  Its own velocity `_vel` changes by the floor's
  grip (`_hold_at`: 0 on ice, 1 on snow and stone, from `grip_at`; `_accel_at`, `_decel_at`,
  `_turn_at`); `_move()` reports a crash into World faster than `crash_speed` while it runs,
  skids or drifts after a push on ice (`_drift_left`) → `STUN` (×`stun_scale`) and a slab
  off. `_check_floor` breaks thin and melting ice under it after `thin_break`
  (`hazards.break_at`, else a `Hole` in the data) → `SWIM` to `_nearest_shore` →
  `CLIMB_OUT`; `fall()` into water swims, into a crevasse or a chasm `_start_climb`
  (`fall_share` past the shell, never to death, `CLIMB`, then `edge_wary` braking
  `edge_gap` short of brinks). The shell: `_slabs` (3), `shell_scale[slabs]` in `_absorb`
  in phase 1, knocked off only by the world (`_lose_slab`, `slab_lost`); `_phase_name()`
  shows them. States: `FROZEN`/`STIR` (`stirred`) in the wall, `WAKE` (`NelvarBurstMark`,
  a cone) → `BURST` (`broke_out`, `NelvarIceSpikes` with `spread` along the cone, a leap
  from `lair_wall` to `lair_rest`), `FIGHT`, the run `BRACE → RAM → SKID → HALT`: its path
  is `_slide_path` (`slide_path()`), stepping the strip at its speed, then braking by the
  floor at every step, cut by walls (`_wall_distance`, three rays), drops, thin ice and,
  wary, brinks: `{strip, tail, end, speed}`, drawn by `NelvarSlideMark` (dashed strip, a
  sparser tail, the end's sign by `End`); a push breaks the brace (`steady_time`),
  compression mid-run on ice leaves `SPIN`. The swipe `REAR → SWIPE → LOWER`
  (`NelvarSwipeMark`, sectors in world angles following its facing until each locks; two
  in phase 2). Phase 2: `SHED` (frost marks under the slabs, `NelvarHopperMark` with
  `rays`/`ray_turn`, then spikes), the dig `DIG → TUNNEL → SURFACE → HALF`
  (`NelvarTunnelMark`, the mound and the ring; under the floor a finite `from` only puffs
  snow, a push, compression or a blow from every side tear it out, `_pull_out`); the dead
  end (`unreachable_time` no nearer than `reach_range`) digs to a firm, reachable spot by
  the player (`_find_escape_goal`; phase 1 off them, no blow). `toss(mouth)` is a geyser's
  throw (`TOSSED → STUN`, a slab off). Art: `NelvarFrozenBeastArt`, a 3D rig of ellipsoids
  and round cones like the beetle's (`LOOKS`: pitch, head, legs, gait, roll, lift, sink),
  33 poses × 9 painted directions on an 88×92 canvas; the slabs are separate images
  (faceted normals, depth-tested against the body) so each can go. `/spawn beast`.
- **Щитоносец** (`enemies/shield_bearer/`, the ice cave only) — the first enemy with a
  guard on one side: a sharp ice shield in front of its body (`facing`, turning at
  `turn_rate`), a sprite of its own painted in 16 directions with cracks as it wears
  (`NelvarShieldBearerArt`), before the body or behind it. Its `_absorb` gives a hit from
  the front arc to the shield (`shield_left`, broken — `bare_time` without it, then it
  grows back) and answers `guards_from(from)`, which stops an LMB shot on it. Touching
  the shield hurts (its own check, `contact_damage` is 0), hoppers bounce off it. The
  trail of spikes (`NelvarSpikeTrail`, a sibling on the floor, z −1): a dashed strip while
  the shield is raised, locked before the slam, then spikes run along it and stand; its
  length (`trail_length`) is cut by rays on the World layer (brinks excepted) and
  `is_walkable`, stopping `trail_gap` short and needing free floor along one side. The
  side bash shows a sector (`NelvarBashMark`) and `shove()`s. A wave into the shield
  (`_on_knockback` reads the hit `_absorb` saw that frame) knocks it off balance, one from
  the side turns it round, compression drops the shield: `OPEN`, unguarded on every side.
  It comes only in halls: its kind's `spawn_room` (110) is more free floor than any
  passage has. Before the player it walks its hall from wall to wall, round the ice.
- **Снежные шарики** (`enemies/snowball/`, the ice cave only) — the crowd that changes its
  number: `NelvarSnowball` is both the small ball and the clump three of them stick into.
  A band (`NelvarSnowBand`, a RefCounted ticked by its first living member) is made by
  `gather` (a lone one gets its own): it notices the player as one, gives each a place on
  a ring round them (`SLOTS`), keeps at most two aiming and two stabbing, and every second
  may huddle three that roll near each other; on the ring they are too far apart, so it
  first calls three neighbours together (`gathering`). The icicle (`NelvarIcicle`, an
  Area2D on the Enemies layer like the whistler's bubble) is broken by an LMB shot and
  `deflect()`ed by the wave. It dodges `player_shots` only from its front (`facing`, the
  way it rolls or, standing, the player) through `NelvarShotThreat` (`enemies/
  shot_threat.gd`, the shot prediction shared with the Butterfly). A huddle ends with the
  healthiest one `become_clump()`: health and `kill_share` added up, a bigger collider of
  its own, `head_count()` 3; the other two `vanish()` (out of the group, no kill). A push
  breaks the clump (`apply_knockback`, deferred out of the wave's physics signal): two new
  Snowballs from `scene_file_path` join the band, the health is split, they fly apart and
  for `break_guard` take neither hits nor pushes (the same wave would hit the new ones
  again). A charge into a World body breaks it too. Its own roll never takes it over a
  brink: the way and its sides are probed every few units (`_safe_way`), and a step that
  still ended over a drop with no push is taken back (`_hold_brink`). A band asks
  `is_walkable` a hundred times a physics step, so the cave answers it by cells
  (`NelvarCaveData.fall_kind`, §The ice cave). The marks on the
  floor are `NelvarHuddleMark` and `NelvarChargeMark` (top_level, z −1), the art
  `NelvarSnowballArt` (front, side and back views). The console's `/spawn snowballs N`
  brings one band.
- **Сосульник** (`enemies/icicler/`, the ice cave only) — the first enemy the spawner puts
  on a ceiling: a kind with `NelvarEnemyKind.ceiling` comes only where
  `NelvarGround.ceiling_at(point)` is not -1 (-1 on every map but the cave; the cave
  answers almost everywhere: a hall's index, or halls.size() + a passage's, `CEILING_INSET`
  off the walls and out of the sun). Its origin is
  the shadow on the floor, the body `_height` over it. On the ceiling (`CEILING`, `AIM`:
  `is_hidden()`, `is_airborne()`, no collision layer or mask, `_absorb` takes nothing,
  pushes and holds do not reach it) the shadow crawls after the player, kept to the
  ceiling it came under (`_ceiling`; with none, a `free_leash` circle). It drops on a
  player on foot near it over `ground.is_firm_drop` (the cave adds the walls and melting
  ice): `AIM` (snow from `$Snow`, the shadow, heap and ring in `NelvarIciclerMark`), `FALL`,
  the impact on the player and on every `on_ground()` enemy in the ring. `STUCK` in the
  floor it is on World besides Enemies (an obstacle), pushes are zeroed in
  `_on_knockback`, hits are ×`stuck_damage_scale`, compression stops its clock; `RISE`;
  then a ground enemy for good (mask World and Edges, grip-scaled steering like the
  Snowballs): `CHASE` keeps `lance_distance`, `WINDUP` (a ray on World must be clear; the
  strip is `NelvarIciclerThrustMark`, top_level, z −1), `THRUST` (the hit is checked
  against the segment its point swept, `TIP_REACH` ahead of the origin; a slide collision
  facing it is `WALL_STUCK`, an enemy at the point ends it), `RECOVER`; a push or a hold in
  the windup or the thrust is `STAGGER`. Art: `NelvarIciclerArt` (cones painted per pose
  with up to three stages of cracks by lost health; side on, the Visual tilts to the
  aim). `/spawn icicler` puts it on the ceiling over the cursor.
- **Конькобежец** (`enemies/skater/`, the ice cave only) — glides after the player
  (`CHASE`: `_steer` round walls and `fall_at` drops, `_hold_brink` stops its own glide short
  of a brink) and cuts a ring round them. The ring is a node of its own beside it,
  `NelvarSkaterRing` (top_level, z −1, group `skater_rings`): `CUT`, `CRACK`, `SPIKES` (the hit),
  `FADE`. Its look is thousands of texels, so nothing of it is drawn anew each frame: the groove
  lies in `Piece`s, only the last of which grows, the cracks are drawn again when a step more
  shows, the spikes are pictures by height (`_blade`). It holds its cutters, each cutting to the next one's start, so on a late map a
  second Skater joins with `join()` (`JOIN`). A cutter gone or `break_up()` fades it with no
  spikes. `_find_center` looks for a middle `ring_radius` from the Skater, the player within
  `ring_offset` of it, with `_ring_room` (shape queries round the ring on World and Edges,
  and `fall_at`); a middle off the player matters: right on them the ring fits about 15% of
  a hall's floor, 55 off about half. One ring lives at a time (`_ring_near`). After
  `ring_patience` with no room: `WINDUP`, `DASH` (the strip is the Icicler's
  `NelvarIciclerThrustMark`; the mask loses Edges). A slide collision facing the dash, or
  a push of `wall_speed` into World (`_check_thrown`), is `STUNNED`. It nears the player along
  the tangent of its circle (`_update_chase`), so it rides into the ring with no sharp turn
  (`SMOOTH_TURN`; any turn after `ANY_TURN_AFTER`) and glides off it at full speed. Art:
  `NelvarSkaterArt` paints a small 3D figure in 16 headings (9, the left ones mirrored), each
  look when first needed; strokes go by the distance covered, the seen heading turns at
  `TURN_SPEED`.
  `/spawn skater`.
- **Облачный скат** (`enemies/cloud_ray/`, the air islands only) — the first enemy that
  lives in the open sky past the edge: a kind with `NelvarEnemyKind.sky` comes only where
  `NelvarGround.sky_gap(point, sky_room.y)` is in `sky_room` (180–600; -1 on every map but
  the islands, whose `NelvarIslandsGround` answers 0 on land, else the distance to
  `nearest_border`), with no walk to the player measured and never without a map. Its
  origin is its point on the islands' plane, the body `height()` over it (24 over the
  clouds, 8 on the pass, 0 under). It has no collision mask (shores do not stop it, it
  swims under the islands) and is on Enemies only while not `is_hidden()` (`DEEP`,
  `STALK`, `LINE_UP`, `PASS_WARN`, the first half of `RISE`, the second of `DIVE`;
  `_sync_layer()` each frame); `_absorb` takes nothing then; `is_airborne()` always.
  With the player within `engage_edge` of a brink (`_edge`, asked every 0.25 s) it picks a
  spot out from that brink (`_hold_point`: `hold_range` from every shore, `player_range`
  from the player, `pair_distance` from other rays' spots), and volleys there when it is
  in the camera's view (`NelvarViewRect`) and no other ray rose within `pair_gap`: `RISE`,
  `CHARGE`, `VOLLEY` (`NelvarCloudBolt`: an `Area2D` like the whistler's bubble, Enemies
  layer, `deflect` turns it onto the player's attacks layer along the wave), `HOVER`,
  `DIVE`. After `volleys_before_pass` it plans a pass (`_plan_pass`: points `PASS_STEP`
  apart walked along `nearest_drop` at `pass_offset`, each over the sky within
  `pass_corridor` of the shore, cut short where they stop), swims to its start, shows the
  strip (`PASS_WARN`, pushed below the cliff by `cliff_cover` on shores facing down) and
  follows the path (`PASS`). A wave over the clouds is turned outward from the shore
  (`_outward`) and scares it (`SCARED`, `scare_time` without volleys). Under the clouds
  its ripple, rings and strip are `NelvarCloudRayWake` (top_level, z −11 absolute, under
  the islands' z −10, so land hides it); its shadow on the clouds is `$Shadow` (z −11). Art:
  `NelvarCloudRayArt` (seen from above, painted for 8 headings in a squashed plane, the
  heading picked by `sector_of`). `/spawn cloud_ray` puts it under the clouds at the cursor.

Every enemy extends `NelvarEnemy` (`enemies/enemy.gd`): health, a hit (flash and
cry), knockback, the hold of R compression, death and the fall into a drop. A kind
adds only its own behaviour through hooks (`_absorb`, `_on_hurt`, `_on_knockback`,
`_on_hold`, `_break_off`, `_on_death`, `_appear_over`). `take_damage(amount, from)`
knows where a hit came from: the LMB shot passes the point it was a step ago, the wave
where the player stood when they cast it (`NelvarWindWave.cast_from`); compression,
falls and everything else pass nothing (`Vector2.INF`: every side). `_absorb(amount,
from)` returns what reaches the health (all of it by default; the Shield Bearer's shield
takes hits from its front); 0 — no flash, no cry. Other things attacks hit (bubbles,
puffballs, the boss) take the same optional `from`. Its numbers (health, death time,
knockback) are set in its scene. `contact_damage` is what touching it does right now and
is 0 unless it attacks with its body (a Hopper in a jump, a Runner dashing): bumping into
an enemy is harmless (ENEMIES.md, rule 7). The player's `armor` stat (percent, capped at
`MAX_ARMOR`) cuts every hit it takes. The base also has what the kinds share:
the player (`_seek_player`, `_player_alive`), the springy squash (`_kick`, `_spring`: a long frame
is cut into steps of `SPRING_STEP`, or the spring blows up below ~10 FPS),
blinking, a sound fading out and handing its dust or air to the parent on death
(`_leave_behind`). The art is painted once per look and kept by `NelvarEnemyArt`
(also the round shadow; the whistler's bubbles use it too); the runner's and the
whistler's pixel painting is in `NelvarRunnerArt` and `NelvarWhistlerArt` (the
butterfly's in `NelvarButterflyArt`, the mosquito's in `NelvarMosquitoArt`, the shark's in `NelvarSharkArt`, the pterodactyl's in
`NelvarPterodactylArt`, the salamander's in `NelvarSalamanderArt`), in the colours of
their scenes' exports. Looks that take a millisecond or more each are painted ahead: the
kind lists them in `ask_looks()` (a hopper asks its `landing`), and once a map is built
`NelvarArtWarmer` (`NelvarLocation._warm_enemies()`, a child of the map) paints those of its
spawner's kinds and of its marks' guests on one low-priority thread (in a map made ahead, once
the map's own art and its mini-boss's are done); what is not ready is painted on the spot. So a painter (`paint*`) reads only the enemy's exports, never the tree.

What an enemy draws every frame is not drawn texel by texel in `_draw()`: that is a call a
texel, hundreds a frame. Paint it once into `NelvarEnemyArt.texture()` (the gust, the ice
shards) or let a shader work it out (the Pterodactyl's shadow).
What does draw itself anew every frame asks `NelvarViewRect.sees()` first and rests off
screen, as the Version Marks do.

`NelvarEnemy.is_hidden()` (false by default) marks an enemy out of reach for now (a Fire
Shark under the lava); the enemy itself keeps off the Enemies layer meanwhile, so shots
and waves pass. Compression asks `NelvarEnemy.can_be_held()` (`not is_hidden()` by
default; a Cloud Ray only on its pass along the edge): `NelvarPlayerAttacks` does not pick
an enemy that says no, and a compression already on its way lets go
(`NelvarWindCompression._is_target_alive`).

What is underfoot is `NelvarGround` (`locations/shared/ground.gd`), the only thing
enemies and the spawner know of a map: `fall_at` (the map's own kind of drop),
`is_safe_landing` and `can_spawn_at` are abstract, so a map's data that leaves one
out does not load; `is_walkable`, `grip_at` (ice), `path_distance` (the cave's
maze), `nearest_drop` (a brink a push can send the player over: none on open ground),
`crossing` (where one on foot heads to reach the player's island: none but on the islands),
`resting_spots` (bushes for a butterfly: none), `is_firm_drop` (where the Pterodactyl may
drop the player: off every drop by the body's radius and clear of solid things; the crater
answers `is_safe_landing` and clear of solid things), `is_lava_at` (yes or no, far cheaper on
a floe than the depth), `lava_edge` (how far off the lava begins on a ray: the Shark's search
for a leap; the crater skips the ground it knows to be dry), `swim_depth` and `can_swim_at` (lava a
Fire Shark swims and comes up in: none; the crater answers from `lava_depth_at` at its
clock, away from the vent), `sky_gap` (how far out in the open sky past an edge a point
is: -1, no such sky; the islands answer it) have answers for open ground; `drop_span(from,
to)` (the first stretch of drop on a segment, by `fall_at` every 8: how much lava lies
between the Salamander and the player) is built on `fall_at` for every map. The earth, fire and ice kits extend it; the air
islands wrap their data in `NelvarIslandsGround`. A map hands its ground to
`enemy_spawner.start(ground)`; a kind with `NelvarEnemyKind.swims` appears where
`can_swim_at` (never without a map), with no walk to the player measured; one with
`NelvarEnemyKind.sky` where `sky_gap` is in its `sky_room`, the same way; a kind with
`NelvarEnemyKind.spawn_room` asks `can_spawn_at` with that much room (more than the
spawner's own `spawn_clearance`): a big one keeps out of narrow ways. Its hazards
reach enemies through
`NelvarEnemy.on_ground()` and drop them with `fall()`. Brinks that stop enemies but
not the player are on `NelvarGround.EDGE_LAYER`.

Enemy sounds are positional (`AudioStreamPlayer2D`). Sounds that must outlive
their source (a popped bubble, a dead Whistler) are played by
`NelvarOneShotSound`, which also skips the same sound repeated within 40 ms.

## Mutations

Rules are in `GDD.md` §3. In code:

- `mutations/mutation_catalog.gd` — every mutation;
- `mutations/mutation.gd` — `NelvarMutation`, layers, stages, version weights
  (`VERSION_WEIGHTS`);
- `mutations/stats.gd` — `NelvarStats`, the stats mutations may touch;
- `mutations/mutation_director.gd` — `NelvarMutationDirector` under the player:
  the adaptation meter, the owner queue, the choice and its interception (the
  rules; the numbers are the run's `NelvarMutationState`,
  `mutations/mutation_state.gd`);
- `ui/mutations/` — the HUD, the cards and the inventory.

## Sound

Three audio buses (`default_bus_layout.tres`): **Master**, **Music** and
**SFX**. Every music player sends to Music and every sound to SFX; their
volumes are set in Settings → «Аудио» (main menu and pause menu alike) and
saved in `user://settings.cfg` (`GameSettings`). The settings panel is split
into tabs: «Экран», «Интерфейс», «Аудио», «Игра» and, in a modified run, «Разработчик»
(see «Console»).

Besides the window, frame rate and brightness, «Экран» has «Тряска камеры» (0–100% in
steps of 10%, `[display] camera_shake`) and «Приглушать вспышки» (`reduce_flashes`): the
Void's full-screen flashes and picture tearing (`NelvarVoidScreen`), its flash lights
(`NelvarVoidFx.flash_light`), the One's dying flares, the Rejection's flash and the
mutation's edge flare (`mutation_flash.gd`) keep `GameSettings.FLASH_DIM` (30%) of their
strength. «Аудио» fades the music out in the background («Выключать музыку в фоне»)
or all the sound, the Master bus («Выключать все звуки в фоне», `mute_in_background`),
each through its own gain over the bus volume. «Игра» has the pause on focus loss,
«Бег» (see Player) and «Спрашивать перед выходом из забега» (`confirm_run_exit`): off,
the pause menu's «В главное меню» and «Выйти из игры» go at the first press.

Its on/off switches are `NelvarToggle` (`ui/settings/toggle.gd`, a `CheckButton`):
the switch is drawn in code in whole art pixels — a symmetric rounded track and a round knob —
and a change slides the knob across in 0.2 s (ease-out), green filling the track behind
it and the knob brightening. A change made out of sight or before the first frame
shows at once. It watches its state (`set_pressed_no_signal` sends nothing) only while in
sight. The theme's `toggle_on/off.png` (`gen_ui.py`, same colours) only give
the row its size.

The value rows with arrows (`NelvarOptionRow`, `ui/settings/option_row.gd`) animate a
change in 0.2 s: the old value slides 8 art pixels away and fades (the first 40%, easing
in), then the new one slides in from the side it comes from (easing out); the arrow it
went towards pokes out an art pixel meanwhile. A wrap (Enter on the last value) slides
forwards. The sliders (`NelvarSlider`, `ui/settings/slider.gd`) glide their fill to a new
value in 0.15 s (ease-out, whole art pixels) when one step is at least 2% of the range
(brightness 5%, shake and vignette 10%, frame cap 10 FPS); the 1% volume bars and the
«Расширенные» bars follow at once. Both show a change made out of sight or before the
first frame at once.

The mouse wheel over a row (`NelvarRowWheel`, `ui/settings/row_wheel.gd`) changes it
only over the row's right part — its right half, or from a slider's bar if that starts
further left: up/right is more, the next value, on (switches too: down/left is off). A
turn there is taken even at the end of the range. Over the left part, the row's name,
the wheel is left to the page, which scrolls. The page's scroll bar is `NelvarScrollBar`
(`ui/settings/scroll_bar.gd`), drawn in art pixels like the slider bars (framed dark
track, light thumb); the ScrollContainer's own bar is hidden (`SCROLL_MODE_SHOW_NEVER`)
and only keeps the range. With nothing to scroll the bar stays empty in its place, so
the rows keep their width from page to page.

### Music

Music during a run is the `GameMusic` autoload (`core/game_music.gd`): a
track fades in, plays to its end, fades out, then 30 s of silence and the next
track is picked at random from `PLAYLIST` (`assets/audio/music/game/`).
`GameFlow` starts the map's playlist when it activates a map and stops it when the
main menu opens. It keeps playing through the pause menu and from one map to the
next of the same playlist.

Quitting goes through `GameMusic.quit_game()` everywhere — the main menu's «Выход», the
pause menu's «Выйти из игры» and closing the window anywhere (`auto_accept_quit` is off;
`GameMusic` takes `NOTIFICATION_WM_CLOSE_REQUEST`). It stops every sound player in the
tree, lets the click that asked to quit finish, waits 0.1 s for the audio thread to let
the streams go and quits: a stream still held at exit is reported as a leak.

### Effects

Sound effects are synthesised by `tools/gen_sfx.py` (numpy only) into
`assets/audio/sfx/`; run `python3 tools/gen_sfx.py` from the project root to
rebuild them.

Player abilities:

- **LMB shot** has no sound of its own: each shot feeds a small looped wind
  (`wind.wav`, `Sounds/ShotWind` under the player) that holds while the next shot is
  due and dies down without shots. A tap is a short breath of wind, held LMB
  one even wind of the same volume — five separate sounds a second would wear
  the ear out. The wind eases in and drifts away rather than switching on and
  off; volume, fade and easing are exports on the player's `Sounds` node (`shot_wind_*`).
- **RMB wave** is one gust that rushes ahead with it and sinks as it spreads
  (`wind_wave_1..3.wav` via `wind_wave.tres`, `WaveSound`).
- **R compression** rushes air in and strikes softly on impact
  (`compression_start_*`), then holds a looped tight wind whose pitch rises over
  the squeeze (`compression_hold.wav`); when the compression ends, early or
  not, both fade out instead of cutting off.
- **Flight (Shift)** takes off with a soft upward gust (`flight_lift_*`), keeps
  a looped rush of air while airborne that is louder the faster the player
  flies (`flight_air.wav`, `FlightAir`) and settles with a soft low puff on
  landing (`flight_land_*`).

The Soul Devourer (node `Voice`, `NelvarDevourerSounds` — not `Sounds`, which
`NelvarPlayer` reads as Air's): demon fire, and the souls' hollow choir.

- **Swipe (LMB)** is a short bright "fshh" of flame on every swing
  (`devourer_swipe_*`, quiet: about three a second when held) and one bite of the
  claws — a thud and a sear — when it hits anything (`devourer_swipe_hit_*`).
- **Brand (RMB)** hisses and hums as the sigil burns in (`devourer_brand_cast_*`,
  0.4 s like its delay); the blast — a boom, a roar of fire and falling embers — is
  heard at the sigil, positional (`devourer_brand_blast_*`, `NelvarBrand`).
- **Dash (Shift)** ignites with a "vuff" and a rush of fire (`devourer_dash_*`).
- **Exodus (R)**: a rising choir of souls drawn into the chest fills the 0.8 s
  wind-up (`devourer_exodus_gather.wav`), cut off by the release — a heavy blow and
  the souls' falling wail (`devourer_exodus_release_*`).
- **Souls**: one knocked out by a hit gives a falling whimper (`soul_lost_*`); one
  entering the chest is silent.

The Sculptor (node `Voice`, `NelvarSculptorSounds`): stone and wood.

- **Hammer (LMB)**: a heavy low whoosh on the windup (`sculptor_hammer_swing_*`) and a thud
  with a stone crack and gravel when the blow lands on anything (`sculptor_hammer_hit_*`).
- **Ridge of spikes (RMB)**: a rumble under a run of stone cracks, heard on the ridge
  (`sculptor_spikes_*`, `NelvarSpikeRidge`).
- **Roots (Shift)**: a wooden groan with soil crumbling, heard on the row (`sculptor_roots_*`).
- **Palisade (R)**: a rising rumble of the ground through the stance
  (`sculptor_palisade_stance.wav`), cut off by the spikes — a boom of cracking stone and falling
  debris (`sculptor_palisade_*`, at the Sculptor).

The Frostbound (node `Voice`, `NelvarFrostboundSounds`): glassy, crystalline ice.

- **Blade slash (LMB)**: a quick bright swish (`frostbound_slash_*`), a crisp crack of ice when it
  bites — one a slash, however many it hits (`frostbound_slash_hit_*`, `NelvarBladeArc`).
- **Spin (RMB)**: a whoosh turning all the way round with a ringing edge (`frostbound_spin_*`).
- **Slide (Shift)**: a hissing glide (`frostbound_slide_*`); the crystals bursting out along it are
  a rippling crunch of ice, heard there (`frostbound_crystals_*`, `NelvarSlideCrystals`).
- **Ice tomb (R)**: a rushing gust of cold that sets with a crack, heard there
  (`frostbound_tomb_*`, `NelvarIceTomb`).
- **Стужа**: an enemy freezing gives a crunch of ice forming (`frostbound_freeze_*`,
  `NelvarChill`); one killed frozen bursts with a glassy shatter and falling fragments
  (`frostbound_shatter_*`, `NelvarShatter`).


Enemies:

- **Whistler** draws breath with a rising whistle (`whistler_inhale_*`, 0.9 s,
  as long as the breath), blows a fan with a falling "pfoo"
  (`whistler_blow_*`) or a trill of three notes (`whistler_toot_1..3`, played
  in order), knocks hollow when hit (`whistler_hurt_*`) and wheezes as it
  deflates (`whistler_death_*`). Its bubbles pop (`bubble_pop_*`) and, turned
  back by the wave, bounce off with a springy "bwip" (`bubble_deflect_*`).
- **Runner** patters with every footfall (`runner_step_*`, quiet), chirps
  through its windup (`runner_chirp_*`, 0.6 s), takes off with a flutter and a
  rush of air (`runner_dash_*`), scrapes into a skid (`runner_skid_*`), bonks
  into trunks and tweets dizzily (`runner_bonk_*`), peeps when hit
  (`runner_hurt_*`) and dies with a squawk and a puff of feathers
  (`runner_death_*`).
- **Ants** rattle with a rising dry chitter as they rear (`ant_rear_*`, 0.45 s, as
  long as the rear), snap their mandibles on the bite (`ant_bite_*`), tick when hit
  (`ant_hurt_*`) and die with a crunch and a last scrabble of legs (`ant_death_*`).
  They make no footfalls: a column of them would patter without end.
- **Butterfly** rustles its wings now and then in flight (`butterfly_flutter_*`, quiet),
  swells into a quickening rustle with the wind drawn in through its windup
  (`butterfly_windup_*`, 0.7 s), claps out a gust on the flap (`butterfly_flap_*`), flicks
  dryly when hit (`butterfly_hurt_*`) and crumbles into a fading flutter
  (`butterfly_death_*`).
- **Mosquito** whines in short snatches in flight (`mosquito_buzz_*`, lower when sated),
  its whine climbs through the windup (`mosquito_windup_*`, 0.6 s; pitched down and quieter
  for the thorn's aim), the stab is a short "tsyk" (`mosquito_stab_*`), drinking a wet slurp
  (`mosquito_drink_*`), the thorn leaves with a dry crack (`mosquito_shoot_*`), a spike
  pushes out with a woody crunch (`mosquito_sprout_*`, pitched up when a thorn or spike
  breaks), a sated one bursts with a wet pop (`mosquito_pop_*`, in place of its death sound),
  it squeals when hit (`mosquito_hurt_*`) and its whine sputters out (`mosquito_death_*`).
- **Fire Shark** hisses quietly as its fin cuts the lava (`shark_swim_*`, heard only
  close by; the same hiss when a shot passes over it), boils with quickening bubbles
  over a rising rumble before it strikes (`shark_boil_*`, 0.8 s), gulps and spits
  (`shark_spit_*`), bursts out with a splash and a snap of the jaws (`shark_lunge_*`),
  cracks when hit (`shark_hurt_*`) and crumbles into hissing coals (`shark_death_*`).
  Its clot of magma lands with a heavy splat and a sizzle (`magma_splat_*`).
- **Pterodactyl** beats its leathery wings heavily (`ptero_flap_*`, loud while it
  carries), cries hoarsely now and then as it circles (`ptero_cry_*`, quiet), shrieks
  through the stoop (`ptero_screech_*`, 0.8 s), tears the air on the dive and the pass
  (`ptero_swoop_*`), snaps its beak on a bite (`ptero_bite_*`), clicks its claws on the
  rock as it runs (`ptero_step_*`), squawks when hit (`ptero_hurt_*`) and falls with a
  failing cry into a crumble of ash (`ptero_death_*`).
- **Salamander** patters on the rock as it runs (`salamander_step_*`), hisses through the
  aim (`salamander_hiss_*`, 0.8 s), lashes out its tongue (`salamander_tongue_*`), the tip
  slaps onto the ground and onto the caught player (`salamander_stick_*`), the pull
  squelches and strains (`salamander_pull_*`, every 0.5 s), a torn tongue snaps
  (`salamander_snap_*`), the jaws crunch on a bite (`salamander_bite_*`), it hisses sharply
  when hit (`salamander_hurt_*`) and its hiss sinks into crumbling embers
  (`salamander_death_*`).
- **Spider** pays out its thread with a thin rising whistle as it comes down
  (`spider_descend_*`), snaps its fangs (`spider_bite_*`), its cut thread twangs
  (`spider_snap_*`) and it lands on its back with a soft thump (`spider_thud_*`); it
  chitters when hit (`spider_hurt_*`) and dies curling up (`spider_death_*`). A web tears
  with a dry crackle (`web_tear_*`).
- **Mushroom** wakes with a dry crackle in three jerks and a sigh of spores
  (`mushroom_wake_*`), swells with a creak before a volley (`mushroom_charge_*`), lobs it
  with a dull "pff" (`mushroom_shoot_*`), hisses as it shrinks before its cloud
  (`mushroom_hiss_*`; the cloud itself is a puffball's `puffball_pop`), thuds softly when hit
  (`mushroom_hurt_*`) and crumples (`mushroom_death_*`). A sprout whistles thinly as it swells
  (`sprout_swell_*`) and pops quieter than a puffball (`sprout_pop_*`).
- **Rhino Beetle** (`tools/gen_sfx.py`, all chitin and earth): heavy steps
  (`rhino_step_*`, with a small camera quake), its armour clacks when a hit glances off
  (`rhino_clack_*`), it digs (`rhino_dig_*`, also its lair's quiet digging) and tosses
  (`rhino_toss_*`), pebbles thud (`pebble_thud_*`), it scrapes back before the ram
  (`rhino_scrape_*`), rams (`rhino_ram_*`) and sticks into a trunk (`rhino_thunk_*`); tilting
  it creaks (`rhino_creak_*`), it flips (`rhino_flip_*`), flails (`rhino_flail_*`) and rolls
  back (`rhino_roll_*`); it roars into phase 2 (`rhino_roar_*`), buzzes in flight
  (`rhino_buzz.wav`, a seamless loop), lands (`rhino_land_*`), groans when hurt
  (`rhino_hurt_*`) and dies (`rhino_death_*`). A mini-boss's fight opens with a low call
  (`mini_boss_call.wav`); a done objective chimes (`objective_done.wav`).
- **Fire Giant** (`tools/gen_sfx.py`, stone and magma): heavy grinding steps
  (`giant_step_*`, with a camera quake within `shake_range`), a low rumble that carries
  1000 from its lair (`giant_rumble.wav`, a seamless loop), it rises from the heap
  (`giant_rise_*`), hisses as it pours lava on itself (`giant_hiss_*`), cools with a
  crackle (`giant_cool_*`), bursts with steam (`giant_steam_*`),
  raises its fists (`giant_raise_*`), slams (`giant_slam_*`), opens cracks
  (`giant_crack_*`), winds up the wave (`giant_wave_windup_*`), rolls it (`giant_wave_*`),
  tears a boulder off (`giant_tear_*`) and throws it (`giant_throw_*`); a boulder lands
  (`boulder_land_*`), hums on its thread (`boulder_hum_*`), rolls (`boulder_roll_*`),
  breaks (`boulder_break_*`) and sinks (`boulder_sink_*`); the giant roars into phase 2
  (`giant_roar_*`), crouches to leap (`giant_crouch_*`), lands (`giant_land_*`), grunts
  when hurt (`giant_hurt_*`) and crumbles (`giant_death_*`).
- **Sky Jelly** (`tools/gen_sfx.py`, soft and wet, `jelly_tone`): a low hum that carries
  1100 from it (`jelly_hum.wav`, a seamless loop), it sifts a bush (`jelly_sift_*`), wakes
  (`jelly_wake_*`), pulses as it swims (`jelly_pulse_*`), lifts a tentacle (`jelly_lift_*`)
  and lashes (`jelly_lash_*`), squeezes (`jelly_squeeze_*`), drips (`jelly_drip_*`), hangs
  over the player (`jelly_hover_*`), grabs (`jelly_grab_*`) and throws (`jelly_throw_*`); a
  bubble pops (`jelly_pop_*`) and fills again (`jelly_bubble_*`), the dome sinks
  (`jelly_sink_*`) and swells (`jelly_swell_*`), cracks into phase 2 (`jelly_crack_*`), is
  hurt (`jelly_hurt_*`) and dies (`jelly_death_*`). A torn tentacle crawls
  (`tentacle_crawl_*`), lashes (`tentacle_lash_*`) and dies (`tentacle_death_*`).
- **Icicler** cracks overhead as it aims and louder as the ring fixes (`icicler_crack_*`),
  lands with a deep thud and a ring of ice (`icicler_impact_*`), creaks out of the floor
  (`icicler_rise_*`), scrapes into a rising whine in the windup (`icicler_windup_*`),
  whistles in the thrust (`icicler_thrust_*`), clinks when hit (`icicler_hurt_*`) and
  splits with a crack and falling pieces (`icicler_death_*`).
- **Skater** scrapes a rising ring as it cuts (`skater_carve_*`), the closed ring snaps and
  crackles (`skater_crack_*`) and the spikes come up as the Ice Hopper's (`spikes_rise_*`);
  it grinds on the spot before a dash (`skater_windup_*`), slices the ice in it
  (`skater_dash_*`), knocks into walls (`skater_bonk_*`), clicks when hit
  (`skater_hurt_*`) and falls with its blades clinking (`skater_death_*`).
- **Cloud Ray** parts the clouds with a swelling rustle as it rises (`cloud_ray_rise_*`),
  hums up into a whistle as it charges (`cloud_ray_charge_*`), lets each clot go with a soft
  puff (`cloud_ray_shot_*`), whistles along the shore before its pass (`cloud_ray_pass_*`),
  slaps dully when hit (`cloud_ray_hurt_*`) and dies with a long breath and a rustle
  (`cloud_ray_death_*`). A clot bursts with a fluffy "pff" (`cloud_bolt_pop_*`); batted
  back by the wave it sounds like a deflected bubble.
- **Snowballs** rustle as they roll (`snow_roll_*`, quiet, only the rolling one nearest
  the player), creak as the icicle goes up (`snow_aim_*`), whistle it away
  (`icicle_throw_*`), and the icicle tinkles apart (`icicle_break_*`); a stab is a scrape
  and a swish (`snow_stab_wind_*`, `snow_stab_*`), a dodge a puff and a squeak
  (`snow_dodge_*`). A huddle crunches tighter for a second (`snow_huddle_*`), the clump
  forms with a thump (`clump_form_*`), churns before a charge (`clump_charge_*`), hits a
  wall with a thud (`clump_hit_*`) and breaks with a whump (`clump_break_*`). A hit
  crunches (`snow_hurt_*`), death is a soft burst of snow (`snow_death_*`).

### Boss sounds

The final boss has its own sounds in `assets/audio/sfx/boss/`, synthesised by
`tools/gen_boss_sfx.py` (`boss_sfx_a.py`, `boss_sfx_b.py`, shared tools in
`boss_sfx_common.py`). Every sound has three candidate variants:
`--preview DIR` writes them all for listening, `--pick name=k ...` writes the
chosen ones into the game.

They are played by `NelvarBossSound` (`locations/void/boss/boss_sound.gd`) as
positional sounds where the attack happens: the aim, lock and rush of a dash, a
tear charging and erupting and then crackling, a gravity well appearing,
charging (timed to end on its burst), stopping still and bursting (twins differ
in pitch), a rift cracking and opening (the sound rides the light along it) and
then humming, the collapse's quickening ticks, strike and reversal, the shard
rings' charge, launch and turn, a shard hitting, and the squeeze's groan,
rising spiral, the beacon of the way out at the gap and the final blast. Around
the boss: its intro, a low presence that sinks with every phase, hits, phase
shifts and death. The ending (`boss_sfx_ending.py`) adds the sigil calling again, a version
leaving the body, being pulled taut, torn away, the player's own version coming back, and
the Void filling the body; the versions' sounds are pitched per version in the game.

Hits, cracks and many rifts at once have a shortest gap and a voice limit, so a
burst of them is heard as one event. Loops (`boss_presence`, `trail_crackle`,
`rift_hum`, `squeeze_beacon`) are imported with loop mode Forward.

## Air location

Generation parameters are in `locations/air/islands/world_config.tres`. The generator
plans 2–3 large floating islands and 6–7 small ones, shapes the shores, joins the
islands by wind currents (see Wind currents below) and subdivides the surface into a
quadtree. Interior leaves can remain large; shore regions subdivide down to 256 world
pixels by default. Each occupied leaf owns its clipped geometry and boundary
collisions. Shorelines are on their own physics layer 8 («Edges»,
`NelvarWorldData.EDGE_LAYER`): they stop enemies, but not the player or projectiles.
Off the ground the player keeps going for a moment (`COYOTE_TIME` in
`locations/air/islands/islands_main.gd`), longer is a fall: they sink into the clouds,
lose 10 HP and come back where they last stood firmly (`SAFE_CLEARANCE` from any edge).
The flight (Shift) carries them over the sky, even from island to island, but landing in
it is a fall too, unless on a current. Height differences are not implemented yet. The
enemies that go on foot cross between the islands by the currents (see Wind currents); the
Cloud Ray lives past the edge in
the sky round them (`NelvarIslandsGround.sky_gap`; the spawner's `Resource_kind_cloud_ray`
has `sky`).

### Wind currents

The islands are joined by rivers of wind, not bridges (GDD §8). `NelvarWorldGenerator._connect_islands()`
joins every island to the start with the shortest links first, then adds
`extra_connections` more between islands at least three links apart. A link
(`NelvarWorldData.Link`) is one current that blows either way: `flow`, its points every
`FLOW_STEP`, from `landing_a` on island a to `landing_b` on b, `LANDING_IN` in from the shores
(`LANDING_ROOM` clear of them) on the line between the islands' middles, bowed aside (a
quadratic curve, `BOW` of its length within `BOW_LIMIT`). Its mouths (`start`, `finish`) lie on
it `MOUTH_IN` in from each shore, `MOUTH_ROOM` clear, so one is set down further inland than the
mouth takes (`NelvarWindCurrent.MOUTH`) and is not taken back at once. It
runs over each shore once (`_mouth()`), never over a third island
(`_hits_other_island()`); two mouths of an island lie `MOUTH_APART` apart and `MOUTH_LANDING`
from another link's landing. Trees, rocks and bushes keep off the mouths and landings and the
routes from each island's middle to them (`NelvarForestGenerator.in_path()`), Линька and the
marks keep `LINK_GAP` off them (`NelvarWorldData.near_link()`); `crossings_from()` counts the
links from an island. F3 draws every current.

A current (`locations/air/islands/wind_current.gd`, `NelvarWindCurrent`, built by the map's
`_currents()` in a `Currents` layer under the actors) knows where along it the shores are
(`shore_a`, `shore_b`). `locate()` gives a point's distance along it and off its middle;
`takes(point, over_sky)` is true within `HALF_WIDTH`, over the sky or on the ground within
`MOUTH` of a shore. `sense_at(point, velocity)` says which way it carries one taken there (+1 to
island b, −1 to a): from a mouth away from it; over the sky the way they moved (over `DRIFT`, at
least `DRIFT_ALONG` of it along the current), else away from the nearer shore. The rider keeps
that sense to the end (`ends()`); `holds()` lets them go `HOLD` further out than the width;
`flow(point, sense)` is its way at `SPEED` plus a pull back to its middle (`CENTERING`). The map's `_ride()` keeps the one
carrying the Wanderer and its way (`riding`, `riding_sense`): while it holds them it asks `NelvarPlayer.ride()` each step and
counts them as off the ground for the fall check; at its end it sets them down (`carried`,
`flight_land`); out of it over the sky the usual coyote time and fall follow. Not in their own
flight, a throw, claws, a tongue, carried by Тайник's plate or up on the upper island. It is drawn
only while on screen (its `VisibleOnScreenNotifier2D` stands in the middle of its bounds, as Godot counts a
notifier's own origin as part of its rect): a band baked once (`paint_band()`: a sparse blue dither, dashed edges,
fading out at both ends), a swirl of dashes at each mouth, the Wanderer's shadow (`rider`),
and its wind: streaks with a bright head, chevrons down its middle, a few
tumbling leaves. All but the band is one mesh, a quad an art pixel (`_wind_mesh()`, made with the band on the painters: `paint()`), and
`wind_current.gdshader` puts each quad in its place in the vertex step, snapped to the art grid;
`_show_wind()` only hands it the clocks, once a frame. (Drawn by GDScript as hundreds of
rectangles a frame, four currents in view were over a third of the air's redrawing.) A new thing
drawn on a current is a `Kind` in both files. The shader is among the map's `mesh_shaders`, so it is
compiled ahead. Calm, they run out from both ends at `CALM` of the speed and die down before
the middle; a rider asks `blow(sense)` every step and all of them run its whole length that way
(eased by `PICK_UP`, `DIE_DOWN`). `wind.wav` loops quietly at each mouth. A preview's currents take nothing until `release()`.

Enemies on foot (`NelvarEnemy.can_ride()`: the Runner, the hoppers, the Snowballs that come
as guests) cross by the currents after the Wanderer. The map tells its ground which island
they are on or being carried to (`NelvarIslandsGround.follow()`: one search over the links,
the fewest crossings, when it changes); `NelvarGround.crossing(point)` then gives an enemy on
another island the mouth to make for (the island's middle first where a bay cuts the straight
way; INF on the Wanderer's own island and on every other map). `NelvarEnemy._crossing()` asks
it every `CROSSING_STEP`; a hopper asks as it plans a jump (`crossing_chance`,
`crossing_spread`). The map's `_carry_enemies()` takes one that `wants_ride()` in the mouth of
the link it needs (`way_from()`) and in no other, and over the sky any that can ride; the rest
there `fall()`. It asks `NelvarEnemy.ride(flow)` every step while the current holds it: the
enemy calls `_update_ride()` first in its physics step, is airborne, does nothing of its own
and is not stopped by the brinks. Pushed out of the width over the sky, it falls; stopped on
the far ground by something in the way, it is set down there. A new enemy on foot needs
`can_ride()`, `_update_ride()`, `_on_ride()` (break off what it does) and `_crossing()` in its
chase.

A plug stone rolled into a mouth, or off a shore onto a current, rides it too
(`NelvarPlugStone.ride()`, state `CARRIED`: along it at `SPEED` the way `sense_at()` says, drawn to its middle, hanging
`RIDE_LIFT` over it) and rolls on at `RIDE_KEEP` of the speed where the current sets it down;
off a shore anywhere else it falls. The plug stone shows through a crown as an outline
(`outline_rect()`, `draw_outline()`: the stone in plain white, not its shadow), as the earth
spouts do. Round Тайник's plate stand the three earth spouts (`earth_spout.gd`,
`NelvarEarthSpout`, built by `NelvarSkyPipe`): a mound of earth split by a crack, baked once
and drawn under the actors, a tall narrow blade of water out of the crack among them. They
throw nothing; a stone rolled into one seats in it (`NelvarSkyPipe.free_socket_near()`,
`plug()`) and `stop()` sinks the blade; the seated stone is drawn `SEAT_SINK` art px down, on
the spout's grid, its bottom on the crack's water and its foot hidden: wedged in front of the
mound. The generator (`NelvarIslandsCacheStage._sockets()`)
turns a ring of three round the vent until all fit. The plug stones' pits are on islands of the
map `MIN_CROSSINGS`–`MAX_CROSSINGS` links from the hub (`_stones()`, the fewest first); each
stone's way (`Cache.routes`, the fewest crossings) is checked roll by roll (`_roll_ok()`: firm
ground, no other mouth beside it) and kept clear of trees and rocks (`_lanes()`).

The upper island hangs over the hub (`NelvarIslandsCacheStage._sky()`: height is drawn up the
screen, so it lies north of the vent, the lowest of `SKY_HEIGHT` in `SKY_STEP`s and up to
480 aside that keeps `SKY_MARGIN` of open sky from every island; its shadow lies on the hub
under it, z −5). The map draws it as a level of its own (`_sky_level()`): `NelvarWorldView`
leaves it out (`hidden_island`, chunks and undersides), the `SkyLevel` node at `SKY_Z` draws
its art, its `Stage` (y-sorted) holds its bushes (taken out of the occluders), the Источник and
the Линьки. The level is not drawn from the ground at all (hidden, alpha 0): it fades in with
the haze as the Wanderer goes up and out as they come down (`SKY_FADE`). `up` says whether the Wanderer is on its
level: then they are drawn over it (`SKY_Z + 3`), their own outline is off, `NelvarPlayer.aloft`
keeps the level below from reaching them (no damage, shove or grab), whatever the map gets
as a child (their shots, bursts) goes over it too, and a haze (`SkyHaze`, `SKY_Z − 1`) covers
the level below. The map's footing check takes the upper island as ground only while `up`,
and nothing else then; `NelvarCache.contains` too.

The hub's plate (`lift_plate.gd`, `NelvarLiftPlate`, built by `NelvarSkyPipe` and added to
the map next to it) is the back of a creature asleep under the hub: an oval of lavender rock
(`HALF` art px), a spine of knuckles down its middle, the dead vent a blowhole, baked once (its
top, and its rim seen as it hangs). Its ring of boulders is a node of its own
(`NelvarLiftPlate.Socket`) that stays on the hub: a dark seam round the plate as it wakes, a
dark gap under it loose, the empty socket while it is away. `wake` (a share of the spouts
stopped) breathes more vapour out of the blowhole, `shake` shakes it through the hum, `loose`
hangs it `HOVER` up, bobbing, dust off its rim. Stood on loose for `STAND_TIME` (on foot, not
airborne; once off it since it last set them down: `_watch_plate()`), it carries the Wanderer
(`NelvarPlayer.grab()` with the pipe as carrier: airborne, placed every physics frame through
`carry_to()`) by `_carry()`: up (`_go_up(true)` at once) or down (`_go_up(false)` at once, the
body still drawn over the upper level), the plate and the body moved together `height` up the
screen from the vent (`smoothstep`, `PLATE_SPEED` within `PLATE_TIME`), the camera on the body
(`_carry_body()`), the plate over the haze meanwhile (`aloft`, `ALOFT_Z`). Up there the same
place on screen is the arrival (`Cache.arrival`, right over the vent): the plate docks there
(`docked_up`) and the Wanderer is `release()`d unhurt where they stood on it. Off the upper
island's shore is an ordinary fall back onto it: the plate is the only way down. Both run on a
physics-frame tween of the map's (`_flight()`), `carried` set meanwhile.

### Sky and wind

The islands float above a sea of clouds (`locations/shared/cloud_sea.gd` and its
shader): puffy pixel clouds in overlapping rows, lit from the upper right and
dithered like the menu art, with small gaps where the sky shows through. Puffs
come in two layers — a field of small and middling ones and sparse big billows
over it — and whole areas of the sea hold more big billows or more small fluff.
The sea lies deeper than the islands, so it follows the camera with parallax, and
drifts smoothly with the wind. It is computed once per cloud pixel in a small
viewport and stretched over the screen with a sub-pixel offset. Thin wind
streaks, as in the menu, fly over the world (`fx/wind_particles.gd`).

### Terrain

Island artwork is painted procedurally after map generation: pale grass and
earth patches, stepped shorelines, layered cliffs, branching roots, individual
grass tufts and small flowers beside some of them. Artwork follows a shared
world pixel grid and is baked once per island; chunks display regions of those
same textures to avoid seams. Painting does not modify the generated surface
or physics. The same seed and style reproduce the same artwork.

Visual settings are in `locations/air/islands/terrain_style.tres`: `pixel_size` is
measured in world units (4 by default), `cliff_depth` and `root_length` in
terrain pixels, `grass_density` controls tuft placement and `flower_density`
the share of tufts with a flower.

### Trees

Trees are generated in few small groves, leaving open ground between groups:
the air map is windswept and sparse, and many small islands stay bare. Each tree
is young, grown or old, so sizes in a grove clearly differ, and the number of
crown tiers follows the crown size. Their placement uses a separate seeded generator with minimum trunk spacing, clear
island hubs, reserved routes to the currents' mouths and landings and a clear spawn area. Each tree gets a
different canopy silhouette, palette, bark and size, baked to the terrain's
world pixel grid. Forest density, group sizes and clearances are in
`locations/air/islands/forest_config.tres`.

Every trunk has a circular `StaticBody2D` collider. Trees and the player share
the `Actors` Y-sort layer, sorted at their ground origins: the player is drawn
behind trees when above their bases and in front when below. Canopies stay
opaque. Collision only affects trunks, so the player can walk under foliage.

### Rocks and bushes

Rocks and bushes are scattered after the forest (`NelvarPropGenerator`). Rocks
keep the same hubs, current routes, spawn area and passages open as trunks, have
an elliptic footprint collider and stop the player, enemies and projectiles.
Bushes gather at the foot of trees and in the open and can be walked through.
Neither is placed where a tree crown would hide it. Both Y-sort with the player
and outline it when it stands behind them. Counts and sizes are in
`locations/air/islands/prop_config.tres`; clearances come from the forest config.

### The Sky Jelly's lair

The generator picks it last (`_jelly_lair` in `world_generator.gd`, `NelvarWorldData.JellyLair`):
a large island other than the start's, far ones first (1400 from the start), then more
links away, then farther; on it the clearing is a point on a 40 grid with no shore within
240 (`nearest_border`). Trees (`NelvarForestGenerator.in_lair`) and rocks keep out of it,
and at least 4 bushes stand in a ring of 260–420 round it (`_lair_bushes`). The map
(`_jelly()` in `islands_main.gd`) puts the jelly over the clearing with the bushes near it
and a `NelvarJellyLair` (`jelly_lair.gd`) for the furrows: 12–18 old ones at first, new
ones traced by its tentacle tips, fading over 40 s, at most 60, drawn on a 4 grid (each a node
of its own, drawn again only when it grows, fading by its modulate; a still tip adds no
more points past `STILL`). It is a child of `NelvarWorldView`, so its `z_index` counts from
the view's −10: 1 puts the furrows over the islands' art. A preview holds the jelly out of the tree. `NelvarIslandsGround`
answers `island_at`, `island_center` and `is_firm` for it. A bush rustles
(`NelvarProp.rustle()`): it sways a pixel and drops two or three leaves.

### The collapse

`NelvarIslandsExpulsion` (`islands_expulsion.gd`) is how the islands throw the Wanderer out (see
«A map's own passage» in [The Rejection](#the-rejection)): the islands fall one by one, theirs the
last, and it breaks to pieces under them.

- **While the reality tears** the islands go, the farthest from the Wanderer first (`LAST`,
  `PACE`: the last one by 82% of the rupture). Each is drawn by a `NelvarFallingIsland`
  (`falling_island.gd`) in place of the map's picture of it (`NelvarWorldView.take()`): it cracks,
  shakes for `SHAKE_TIME`, then sinks with all that stands on it (`standing_on()` of the map: **a
  new thing that stands on an island goes into that list**), smaller toward the middle of the view
  as the sea under it does, and is lost in the clouds. From the moment it goes it is sky
  (`NelvarWorldData.fallen`: `island_at()` and `is_walkable()` do not know it), so enemies left on it
  fall as from any shore, with the usual reward for a kill; its currents die (`held`).
- **The ground the Wanderer needs never goes** (`_kept()`): the island they stand on, both ends of
  the current carrying them, the one a fall brings them back to, the hub while they are on the
  upper island. No island begins to go while they are off the ground, and one they step onto as it
  shakes holds on (`calm()`): another goes in its place. Their own island only cracks, closer and
  closer to them.
- **The crack** (`SPLIT`, 0.7 s): the cracks close under their feet; islands still standing in view
  (the console's `/rejection`) go at once.
- **The fall** (`FALL`, 1.95 s): the island breaks along those very cracks (`NelvarIslandPieces`),
  trees, rocks and enemies going with their pieces, those in the air staying up there; the sea of
  clouds comes nearer, they are in it by `IN_CLOUDS`, it thickens to violet and the Void's cracks open
  over that. A Wanderer whom falls do not hurt (`falls_hurt` off: the Vortex) glides instead of
  tumbling.

Where an island breaks is one picture, `island_cells.gdshader`, drawn once a fragment per art pixel
when the island begins to crack (its piece, how far the nearest crack is): the cracks
(`falling_island.gdshader`) and the pieces (`island_pieces.gdshader`, all in one draw call) both
read it, and `NelvarIslandPieces.site_of()` knows the same sites. The sky under the fall
(`cloud_fall.gdshader`) begins as the map's own sea, pixel for pixel: both take it from
`locations/shared/cloud_sea.gdshaderinc`. The map stands still on the screen, only what falls is
moved on it, its `_physics_process` stopped. `_exit_tree()` puts all of it back. `can_throw()` is
false over the sky, on a current, on Тайник's plate and upper island. Sounds:
`rejection_islands_*.wav`. Test: `tests/test_collapse.gd`.

## The giant forest (earth)

`/start earth_thicket` (a modified run, on the Wanderer choice)
makes «Играть» open `locations/earth/thicket/thicket.tscn`: the floor of a forest of giants with the player
the size of a beetle. Trunks wider than the screen rise out of the top of the view into
the dark of the crowns; grass blades are taller than the player, an acorn is a boulder, a
mushroom's cap a roof, a fallen leaf a raft. The sun comes through the crowns in flecks
and in slanting rays over the clearings. The plants are alive and dangerous, and the
player's wind turns them against the enemies.

`NelvarThicketGenerator` lays it out from the seed (parameters in
`locations/earth/thicket/thicket_config.tres`; the data is `NelvarThicketData`, built on the
earth's `NelvarEarthData`, so its things and the spawner work with it):

- **The floor** is a bent oval of about 6400×5300 (enlarged ×1.4 a side on 2026-12-22). A ring of 14–19 giants stands
  shoulder to shoulder beyond its edge (none on the south side, where they would stand
  between the camera and the floor: a low bank of roots and ferns there instead).
- **The start** is on a southern clearing with a giant 500–700 to the north, so its foot
  fills the top of the first view.
- **Giants inside** (7–9 including that one, radius 220–420, at least 700 of ground
  between their bark): oaks, pines and birches. Any two solid things keep a passage wider
  than a hopper. The ring is mixed with two dead trunks.
- **Clearings** (10–13 with the start's, radius 220–420; up to 16 small sunny windows besides) are the arenas; ant trails join them (a spanning
  tree plus 3–5 loops, found by A* round the trunks, the ponds and the fallen giant).
- **Ponds** (2–3): the water is a fall, not a wall. Lily pads hold; fallen leaves drift
  round each pond on a slow loop and carry whoever stands on them (where a raft is depends
  on the time only); small ones sink under a standing player after 1.2 s. A crossing by
  pads and rafts always exists at some moment (`NelvarThicketData.crossable`), and the
  trails go round.
- **The fallen giant** (one, 1300–2200 long, at most 20° off the horizontal) with its root
  plate standing on edge at one end and a tunnel through it, open at the broken end and
  through 1–3 breaches in its south side.
- **Hazards and things:** puffballs on the damp ground, amber with creatures caught in it
  (some watch), acorns under the oaks, giant mushrooms, grass blades, clover, dandelions,
  bluebells and daisies, fallen leaves, twigs, snail shells, feathers, dew drops, bones, now
  and then a ribcage with roots grown through it, statues overgrown with roots,
  glowing mushrooms and a petrified wanderer in the tunnel.
- **Spiders' webs** (`_webs`, its own random stream `webs`): at the south feet of 3–5
  inner giants (not dead ones), 1–2 each, every web between two roots out of the bark,
  wholly in the shade, off the trails, the water, the puffballs and the fallen giant, far
  from the start (`NelvarThicketData.Web`, `web_at`), not at the Rhino Beetle's giant and
  `lair_web_gap` from its lair. Things and the spawner (`has_clearance`) keep out of them.
- **The Rhino Beetle's lair** (`_lair`, before the webs, its own stream `lair`;
  `NelvarThicketData.beetle_lair`, a `Lair`): three dig spots `lair_out` from the bark of a
  giant on the rim of a clearing at least `lair_start_distance` from the start (then 3/4,
  then half of it), on the trunk's south side (`LAIR_SOUTH`: north of its foot the trunk is
  drawn over it), every spot reached on foot from the start (`_Reach`, a flood over a grid
  of 40 with the water and the trunks closed), off the water and the puffballs; the ground
  before it (`arena`, `lair_arena`) is dry floor and solid things keep off it (`_fits`).
  With no clearing that has room, the south side of any inner giant far enough (`clearing`
  −1); none at all (about one seed in 60): no lair and no mini-boss.
- **Mushrooms** (`_sleeper_mushrooms`, after the webs, its own stream `mushrooms`;
  `NelvarThicketData.Mushroom`, `mushroom_at`, in the hazards' grid): 5–7, each 50–110 from
  the edge of a puffball with a puffball's room (`_hazard_room`), at least 700 from the
  start, 300 from the lair's spots and 450 from each other, off the webs, on the pixel
  grid. Things (`_fits`) and the spawner (`has_clearance`) keep off them.
- **Тайник** (GDD §3.9; `NelvarThicketCacheStage`, `generator/thicket_cache_stage.gd`, after
  the nests, rolled on its own stream `cache_chance` against `cache_chance`, laid on the
  stream `cache`; `NelvarThicketData.Cache`, `OldPuff`): a live giant whose bark is at least
  `cache_start_distance` from the start, not the lair's, not a spider's, no nest on it; inner
  giants first, then the ring's (most seeds end on a ring giant: the inner ones stand too
  near the start). Its hollow (`Giant.hollow`, painted by `NelvarTrunkPainter._hollow`) is
  `hollow_height` up from the bark; the sleeping bud is `bud_out` (+0/40/80) south of the
  bark on dry ground. A chain of `chain_links` old puffballs leads south from the bud,
  `chain_step` apart (their places), heading within ±0.9 rad of south; `chain_loose` of them
  (the first always, never three side by side, never the fuse; the chain is lengthened when
  they do not fit, so 5 loose make 8 places) are loose and lie `loose_shift` off their places, so the chain as it lies stops
  short of the bud (`chain_reaches` with `chain_reach`+12 fails) and only from the places it
  reaches it (with −8: the margins the test holds); the fuse is the far end, 1–2 spurs
  (`chain_spurs`) branch off. Every place is checked for the ground (`_cache_ground`: dry,
  off the water, webs, trails, lair, marks, nests, shed, other giants' passages) and the
  loose ones' lanes to their places are clear. With a chance of 1 about one seed in 13 has
  no Тайник (no giant fits the chain). The landing is 160–220 out from the bark, off
  the bud and the chain. The room (`Cache.room`) is a piece of the same scene
  `ROOM_BELOW` under the floor's bounds: an ellipse `ROOM_AXES`, the Источник at `SPRING`,
  two Линьки on the far wall. Normal puffballs within `cache_puffball_gap` and Mushrooms
  within `cache_mushroom_gap` of the chain are taken away, things off its lanes.

Playing it (`NelvarThicketMain`):

- **Trunks** (`NelvarGiantTrunk`) sort by the middle of their base; while the player is
  behind one, everything above its foot thins out to 30% in a dither (0.25 s, back in
  0.4 s; `giant_trunk.gdshader`). The fallen giant and the giant mushrooms' caps do the
  same, the fallen giant also while the player is in its tunnel. The fallen giant and its
  plate are painted whole and cut into pieces of 64 that each sort by their own lowest
  point.
- **Puffballs** (`NelvarPuffballs`) burst from a shot, the wave, a falling acorn or a walk
  into them: a cloud of 120–170 swells for 0.6 s and thins out over 5 s (3 damage every
  0.5 s to the player, 8 to enemies). The wave drives the whole cloud its way, a shot blows
  a hole in it (the spores are `NelvarSmoke` in the spores' palette; the clouds are
  `NelvarSporeClouds`, `spore_clouds`, made in `_paint_world` and shared with the Mushrooms). They grow back after
  20 s.
- **Acorns and branches** (`NelvarFalling`) fall only under an oak (never over a clearing):
  a shadow grows for 1.1 s (40% aimed where the player is going), then the acorn strikes
  within 46 (14 damage, 30 to enemies), bursts puffballs and lies 25 s as a low obstacle.
  Now and then a branch: a long shadow for 1.6 s, 20 damage, solid cover for 40 s, never
  across a trail.
- **The water:** a step in holds 0.12 s, then the player goes under (10 damage, back on safe
  ground). Hoppers blown into the water die; they never jump into it.
- **Enemies:** hoppers, whistlers (at most 3) and columns of 4–6 ants (at most 12); the
  whistlers' bubbles burst on trunks and float over low obstacles, the ants go round the
  trunks on their trail, and ants blown into the water drown like hoppers. The map itself
  puts the webs (`NelvarSpiderWeb`) and a spider (`NelvarSpider`) in the crown of each
  giant that has them (`_spiders`, `spiders`, `web_nodes`). It puts the Rhino Beetle at its lair
  (`_beetle`: `beetle`, with `falling`, `puffballs`, the data as its ground) and the lair's
  dug ground (`NelvarThicketLair`, `thicket_lair.gd`: pits by the bark and heaps of earth in
  the floor's art pixels), and makes it the map's mini-boss; a preview holds it out of the
  tree until `_let_loose()`. It puts the Mushrooms asleep among the puffballs
  (`_mushrooms`, `mushrooms`, with the map's `spore_clouds`; a preview holds them too). The
  first time the meter stops at its cap the map says
  «Чаща держится за своего хозяина» (`HINT_CAP`).
- **Тайник** (`_cache`, `_tend_cache`): the old puffballs (`NelvarOldPuffballs`,
  `old_puffballs.gd`, drawn by `NelvarOldPuffballLook`: grey, wrinkled, bigger) are hit areas
  on layer 8. A rooted one (white threads, solid) bursts from any shot, the wave, an acorn or a
  neighbour's cloud; a loose one (on its side) is pushed `SPEED` away from the player by a
  shot or the wave and rolls with `DRAG` 720 (about 62 in all; walking into it pushes it too), stops at trunks,
  solid things and the others, and bursts only from a cloud or an acorn
  (`NelvarPuffballs.shaken`). An old one's cloud (tracked for `LINGER`, hurting like a
  normal one) bursts every old one within the chain's reach of its centre after
  `CHAIN_DELAY` 0.4 s; normal clouds burst none. An old one grows back `REGROW` 8 s after
  where it burst; a loose one rolled into water sinks and grows back at its start after
  `SINK_BACK` 3 s. Grown back either way, it is proof against chain clouds for `SPORE_PROOF`
  3 s (`Ball.proof`; attacks and acorns still pop it; `/cache solve` clears it). A chain cloud over the bud (`NelvarSleepingBud`, `sleeping_bud.gd`)
  wakes it: its threads flash and an agaric grows in `WAKE_TIME` 1.5 s (`bud_grow`).
  Standing on its cap (not flying) `CAP_HOLD` 0.5 s squats it (`amanita_bounce`) and throws
  the player up the bark into the hollow (`_enter_hollow`: `grab`/`carry_to`, a fade to
  dark), into the room (`NelvarHollowRoom`, `hollow_room.gd`: the rings of the floor, glowing
  rot, resin, a bright hole in the far wall, a shaft of light, a solid ellipse wall). While
  inside the shade, the light, the leaves and the pollen are hidden and the spawner stops.
  The Источник is a big drop of dew (`NelvarDewDrop`, `dew_drop.gd`), the Линьки two cicada
  skins (`NelvarCicadaShell`). Going to the hole (`EXIT_REACH`) fades to light and drops the
  player out of the hollow onto the cap, which bounces them to the landing unhurt
  (`_leave_hollow`). The giant has a cold glint in its hollow instead of eyes
  (`NelvarGiantTrunk.cold`); the hint is «Где-то в стволе капает вода» (`HINT_CACHE`,
  sound `cache_chime_earth`). F3 shows the bud's reach, the bark to the hollow, the landing,
  each place (the fuse orange), the loose ones' lines to their places, the chain as it
  would go now (yellow) and the room's exit.

The light: the crowns' shade is multiplied over everything (`canopy_shade.gdshader`: a
green-brown dusk, full light on the clearings, flecks of sun trembling with the wind far
above), the light is added on top (`canopy_shine.gdshader`: rays from the openings towards
the upper right with pollen in them, the glow of the tunnel's mushrooms). Both read a coarse
light map (`NelvarThicketField`: sun and damp), which the logic's queries match. The floor
(`thicket_ground.gdshader`) draws the litter of each kind of giant, moss and mycelium on the
damp, the ant trails, the ponds with a clay north bank, the giants' long shadows, the
tunnel's rotten floor, the ring's roots beyond the edge. Ants march along the trails and
step round the player, big leaves glide down with their shadows. F3 shows the ring and the
trunks, the clearings and trails, the oaks' reach, the puffballs, the spore clouds, the
rafts and lily pads, the webs with the spiders' alarm round them, the spiders' perches
and leashes, the Mushrooms (body, wake radius, cloud reach, volley range), the tunnel's walls. Beetles crawl up the bark; now and then a trunk has a
hollow (dark, a ring of swollen bark) and eyes glint in it. The warnings are heard as well as seen (`tools/gen_sfx.py`:
`acorn_rustle`, `acorn_thud`, `branch_crack`, `puffball_pop`).

**The giant agaric** (`NelvarThicketExpulsion`, `thicket_expulsion.gd`) is how the forest throws
the Wanderer out (see «A map's own passage» in [The Rejection](#the-rejection)): a fly agaric
grows under them wherever they stand, and its cap tosses them up through the crowns.

- **While the reality tears** mushrooms sprout one by one all over the map (`NelvarStrayMushrooms`,
  `stray_mushrooms.gd`): the first few and far between, then ever more, bigger and more often
  violet with the Void. Every `GAP` square of the map has a place and a moment of its own, drawn
  from its square, but it is looked at only once near the view: one whose moment has passed by
  then is found grown, so the whole forest is overgrown at the price of a screen of it. They are
  sprites among the map's `actors`, freed with the expulsion, on clear floor only
  (`has_clearance()`); the violet ones' light is a sprite on a layer over the dusk, weaker in the
  sun. Both sheets (`stray_mushrooms.png`, `stray_glow.png`) are `tools/gen_rejection_art.py`'s.
  All of it harmless and in nobody's way; those where the agaric comes up are flung off.
- **The growth** (`GROW`, 0.8 s): a pale egg heaves up out of the floor, its veil tears into the
  white warts, a red cap spreads and lifts them, the camera following part of the way.
- **The squat** (`SQUAT`, 0.28 s): the cap gives under them, the Void's veins flare in it.
- **The flight** (`FLIGHT`, 1.75 s): it springs in a burst of spores, the floor drops away, they go
  up through the gloom and the leaves (`crowns.gdshader`; loose ones: `NelvarCrownLeaves`), out
  over the treetops under the open sky, which thickens to violet. They hang there under the
  Void's cracks.

The mushroom is a height field drawn in a view of its own, a fragment per art pixel, seen aslant
as the game sees everything (`agaric.gdshader`: each pixel's ray is followed to the cap), so it
swells, squats and springs with its pixels whole. While the map is seen it is the camera itself
that goes up (its `offset`), so the forest north of them comes into view as it should; once the
crowns cover the screen the map is not drawn and the camera is back (`_go_inside()`), as the
Void's cracks need it. The map's `_physics_process` stands still from the growth on: a raft would
carry them off, the agaric of Тайник take them up itself. `_exit_tree()` puts all of it back.
`can_throw()` is false in the water and in Тайник's hollow (`inside`, `carried`); from a lily pad
or a raft they are thrown. Sounds: `rejection_agaric_*.wav`. Test: `tests/test_agaric.gd`.

## The volcano (fire)

`/start fire_crater` (a modified run, on the Wanderer choice) makes «Играть» open
`locations/fire/crater/crater.tscn`: the top of one huge volcano. A broad rim of basalt and ash runs
right round the crater; the crater is a lake of lava filled almost to the brim, most of
it taken by broad floes of magma crust; past the rim's outer edge the mountain's side
falls away into clouds of ash far below. The camera looks down from the south, so the
side shows only where it faces the camera: tall under the south edge, narrowing round
the east and west flanks, hidden behind the top in the north, where the edge looks
straight down onto the clouds.

`NelvarCraterGenerator` lays it out from the seed (parameters in
`locations/fire/crater/crater_config.tres`):

- **The lake and the rim.** The lake's half-size is about 2350×2210 (enlarged ×1.2 a side on
  2026-12-23; the rim kept its width, the width of a fight); the rim round it is 400–500
  wide (never under 340) and bulges out further at 3–5 **terraces**, broad places to
  fight on. The spawn is on the southern one, looking north over the lava. A ring road of cooled
  lava runs all the way round the rim (solid things keep off it, so the way round is never
  blocked), with spurs to the capes and out onto the terraces.
- **Capes** (4–6): tongues of rock reaching 150–320 into the lake from the shore.
- **Floes of magma crust** (`NelvarCraterData.floes`) are the only ground on the lake:
  dark plates with glowing seams, cooled darker deep inside the broad ones. This is a
  roguelike, so the ground to fight on comes in whole pieces:
  - **Broad floes** (16–24, `Isle.broad`, ~800–1200 across) cover about two thirds of
    the lake. It is shared out between places scattered over it, the bigger taking more
    (a power diagram), along lines bent by a slow warp, with rounded corners and a soft
    bound round each place, so they come out as blobs. Between neighbours winds a
    channel of lava 22–150 wide, a step (22) at its **ford** where the two meet in the
    middle, and the floe reaches out to the ford in a round tongue. Along the shore lies
    a ring of open lava 12–360 wide, a step from the shore at its 5–7 fords. Each floe
    is a table of 128 radii round its place. A broad floe no step reaches swells out
    towards the nearest one that is, or the shore. They never sink.
  - **Stones** (26–43, radius 48–120: round, oval, long slabs, three-cornered, lobed)
    lie in the open lava, each a step (16–26) from the shore or a floe: stepping stones
    where the ring along the shore is wide and in the pools between broad floes.

  Any floe that cannot be reached from the shore in steps of at most a run is dropped,
  so one can walk from the rim to the vent's moat. All of them sway together on one slow
  swell (6–10 out on each axis, one sway in 50–100 s, its wave 7000 long), so the steps
  between neighbours hold. Wherever the swell takes it, a floe stays in the lava, clear
  of the shore, the capes, the vent's moat, the boiling patches and the other floes. A
  floe holds whoever walks on it, unharmed, and carries them along. About half of the
  stones (more of the small ones) **sink** by themselves every 30–55 s for 5–8 s: 3 s of
  warning (the seams flare, lava bubbles along the edge), 1.2 s going down from the edge
  in, then up again red-hot, cooling in 2 s. Where a floe is and whether it is under
  depends on the time only, so every layout is reproducible.
- **The vent** churns white-hot in the middle of the lake under a heavy plume, spitting
  fountains of lava; 4–7 **boiling patches** bubble brighter. The air shimmers only over
  these and over the smoke banks (`heat_haze.gdshader`'s `use_haze_mask`), not over the
  whole lake.
- **Geysers** (8–12, at least two on the capes as springboards out over the floes): every 10–16 s the mouth
  glows and trembles for 1.5 s, then a column of steam with a core of fire bursts for
  0.9 s. Whoever stands in the mouth takes 6 HP and is thrown (`NelvarPlayer.launch`) up
  and along their run-up ×1.25 for 1.1 s, steering at 35%; airborne, lava and hoppers do
  not touch them, and landing in the lava burns. Hoppers in the mouth take 20 and are
  thrown back.
- Stones, crystals, snags (a charred tree or two at most), vents over sulfur under smoke
  banks, ember grass by the lava, ash flowers and shrubs.
- **The Fire Giant's lair** (`_lair` in `NelvarCraterThingStage`, before the geysers, its
  own stream `lair`; `NelvarCraterData.giant_lair`, a `Lair`): on a random broad floe
  beyond `LAIR_DISTANCE` (1400) from the start, its `rest` 90 in from the floe's edge facing the
  lava, the `arena` (r 220) behind it on the floe (its middle `LAIR_FLOE_ROOM` in from the
  edge), off the vent; `floe` is set and the crust rides it (`_ride`), the giant is carried
  like any enemy. With no such floe, a random cape that far, else a random shore of the rim at
  least `LAIR_RIM` wide. No geyser on its cape and none in it, solid things keep out of it
  (`crater_layout._fits`). 6–9 patches of black crust with ember seams (`NelvarCraterLair`,
  z −1) and three smoke wisps mark it. `NelvarCraterData.nearest_drop(point, reach)` finds
  the nearest lava (rings of 16), for the giant's wave and its way to the lava.

Nothing is a wall here: **the lava and the edge are falls**. A
step over either holds for 0.12 s (sparks hiss under the player over the lava), then the
player goes down — burnt in the lava (20 HP) or dropped into the clouds (15 HP) — and
comes back where they last stood safely: on the rim (clear of the lake, the edge, the
geysers and any splash) or on a floe that never sinks, well in from its edge (then
where that floe has drifted to). A floe carries whoever stands on it (hoppers too).
Sinking eats a floe from the edge in, the same way on screen and for the logic; whoever
is on it goes down with it. Every 7–12 s **lava splashes**
over a shore or a broad floe's edge 250–800 from the player (`NelvarLavaSplashes`): it bulges
and bubbles for 1.3 s, then a tongue of lava sloshes over (10 HP and a shove away from
the lake); the fresh lava burns (4 HP every 0.5 s) and slows to 0.6 for 3 s, sets into a
safe crust for 8 s and fades. Hoppers appear on the rim and on the floes that never sink
(`NelvarCraterData.can_spawn_at`) and may land on such floes too; they burn
in the lava (floes hold them), die off the edge and on a sinking floe, and never land in a
geyser or fresh lava. A fire hopper's landing jump cracks the rock under its mark for its
windup and jump, then a round **blot** of the same lava (r 34) comes out where it lands
(`NelvarLavaSplashes.add_blot`): 6 HP and no shove, a third of their health at most for
other enemies, nothing for its own hopper; it burns and slows like a splash, its crust
cools for 4 s and fades in 4. At most 6 blots (`can_blot`/`add_blot` take a group and its
cap: the Fire Giant's trail has its own), within the 28 splashes. A **crack**
(`add_crack(from, to, width, warn, owner, damage)`) is a strip of the same lava that
warns with a glowing line growing along it, on the rim or cut short where it leaves a
steady floe (the Fire Giant's eruption). A Fire Shark's
magma spit makes the same blot (`add_blot(..., damage)`: 10 to the player) where it can
land on firm ground or a steady floe. The spawner brings fire hoppers (weight 3), Fire
Sharks (weight 1, at most 2), Pterodactyls (weight 1.5, at most 2) and Salamanders (weight 1,
at most 2) through `enemy_kinds`; sharks come up in the lake's lava (`NelvarCraterData.can_swim_at`), and
their boils light the lava as flares. A grabbed player is airborne, so the floes do not
carry them and the lava does not burn them; a resting Pterodactyl is on the ground, so
the floes carry it and a Fire Shark hunts it as it hunts Fire Hoppers.

**The eruption** (`NelvarCraterExpulsion`, `crater_expulsion.gd`) is how the volcano throws
the Wanderer out (see «A map's own passage» in [The Rejection](#the-rejection)): all of it
erupts, the whole lake is its vent.

- **While the reality tears** the expulsion raises `NelvarCraterMain.unrest` (0..1), and the
  floor, the floes and the glow show it: the lake brightens, boils and swells along its
  shores, the rock by it warms. **No shore moves**: the lava that hurts is
  `NelvarCraterData.lava_depth_at()`, and the drawn one must agree with it. The floes rock
  (`NelvarCraterData.Quake`, part of `Isle.offset_at()`, so the logic rocks with the
  picture), all of them as one, which leaves the gaps between them as they were. Up to 10
  cracks open in the rock 90–330 from the Wanderer, by the lava rather than far from it
  (`NelvarEruptionCrack`: its map is painted once, a texel per art pixel, under a
  millisecond, and `eruption_crack.gdshader` opens it from the middle and lights it; it stops
  where the rock does, rides its floe and keeps off the floes that sink). All of it harmless.
- **The flood** (`FLOOD`, 1 s): a crack runs round the rock under the Wanderer, the lava comes
  in from the lake's shores and the floes' outlines over the whole screen
  (`eruption_lava.gdshader`), the rock breaks loose and floats up as a slab
  (`eruption_slab.gdshader`). On the rim and on a broad floe, which is as big as the screen,
  the slab is the piece under them (`SLAB`), on a stone in the lake the whole stone. Only a
  picture: the lava's logic knows nothing of it, and nobody is moved.
- **The blast** (`FLIGHT`, 1.3 s): the whole surface goes up as a wall wider than the screen
  and carries the slab, which flies to pieces at `SHATTER`; the Wanderer tumbles on, black
  smoke (`eruption_smoke.gdshader`) covers the screen by `COVERED`, and the Void's cracks open
  over it.

`throw_out()` places everything by its own clock (`_at`, `_fly()`), in real seconds. The picture
is on a screen layer (the map's Glow, SmokeShadows and HeatHaze draw over world nodes) that
lies on the map as the camera saw it at first: the lava with the slab and the smoke are
`SubViewport`s of one fragment per art pixel, so they cost little on any screen, and the
Wanderer is a copy of the body's sprites, the player itself hidden. The camera's drawing back
is that layer's scale; the camera's own zoom is never touched, its `offset` only shakes during
the flood. Once the lava covers the map, the map is not drawn (`_hide_map()`). `_exit_tree()`
puts all of it back. `can_throw()` is false over the lava, on a floe about to go down and on a
floe whose art is not in yet.

The lake's shape (`crater_lake.gdshaderinc`) and the look of risen lava with the Void's violet
veins (`lake_lava.gdshaderinc`) are shared by the floor and the eruption. Sounds:
`rejection_eruption_*.wav`. Test: `tests/test_eruption.gd`.

The floor (`locations/fire/crater/crater_ground.gdshader`; the lake and the capes in
`crater_lake.gdshaderinc`) computes the lake, the capes and the summit's edge exactly as `NelvarCraterData` does (the edge from a table of
radii), and reads roads and sulfur from `NelvarCraterField`. It takes the fire's palette
and surfaces from `locations/fire/common/fire_common.gdshaderinc`. The lava lies still in broad
flat swirls (no dithering, nothing to shimmer); everything that floats on it is a sprite
on whole art pixels; the crater's inner wall shows under the north shore, only a few art
pixels high. Past the edge the mountain's side falls away, seen from the south: a point
`d` art pixels below the summit shows `d` pixels lower on screen, and the side flares
out `0.42 d`, so it shows only where it faces the camera — under the south edge and
round the flanks; in the north it lies behind the top. For each pixel the shader marches
down from the edge to the first outline that takes it in (a conservative step, so it
never jumps past the nearest side), with ribs and gullies spreading round it, lit from
the upper right (the east flank bright, the south face and the west in shade), short
ledges, ash drifts and lava trickling down a few gullies. It darkens into the haze in
dithered colour, never in see-through pixels, and sinks into the clouds of ash of the
layer below (`crater_below.gdshader` on `NelvarCloudSea`, parallax 0.6), with
dark land and rivers of lava in their gaps: the floor finds the same puffs
(`crater_clouds.gdshaderinc`, placed by the layer's `view_updated` signal) and hides the
side's foot behind those in front of it. Each puff is in front or behind as a whole, by
where the middle of its base stands, so the foot sinks into the clouds along the puffs'
round outlines; one drifting under the edge shrinks away behind the side from its rim
inwards instead of popping. Through the gaps the side goes on down into the dark. The floes are sprites (`NelvarCraterIsland`, a baked mask and `crater_island.gdshader`)
on whole art pixels; geyser columns and the vent's fountains are `NelvarGeysers`; tongues of flame
lick up along the shores, over the boils and the splashes (`NelvarEmbers.flame`), ash falls
thick. F3 shows the edge, the shore and the capes, the floes as they are
now (the ones that sink in cyan), the geysers and the splashes.

## The ice cave (ice)

`/start ice_cave` (a modified run, on the Wanderer choice) makes
«Играть» open `locations/ice/cave/cave.tscn`: a maze of halls and winding passages cut into a mass of
blue ice with dead creatures frozen into it. Mostly dusk; under holes in the roof the sun
shines in slanting shafts, snow falls and lies, pines grow; the biggest halls are cold,
with frost, mist, ice pillars and geysers.

`NelvarCaveGenerator` lays it out from the seed (parameters in
`locations/ice/cave/cave_config.tres`) in a cave of 6720×5440 with solid ice all round
(enlarged ×1.3 a side on 2026-12-22; half of each side is a multiple of 8, 20 and 32, so the
grids over it line up — keep it so when changing the size):

- **Halls:** 3–5 cold arenas (radius 450–650), 5–8 sunny halls (260–380), 9–14 dark ones
  (200–320) and 7–12 grottos (90–150), at least 220 of ice apart. The start is on the snow
  of a sunny hall with a way out to the north, so it is in view at once.
- **Passages:** a spanning tree of the Delaunay triangulation of the halls plus 35–50% of
  its other edges (loops: many ways to a place); edges grazing a third hall are left out;
  every hall has two ways out, every grotto hangs on one (dead ends). A passage winds, its
  half width wanders between 50 and 95, now and then it narrows to a slit (36, a hopper
  gets through); niches and pockets beside it hold the things, the way stays free. 3–7
  passages are smooth slippery ice. The big halls get 2–6 ice pillars (cover).
- **What a step falls into is told by cells.** Every enemy on foot asks `is_walkable` over
  and over, so `NelvarCaveData.fall_kind` keeps, per cell of `DROP_CELL` (32 units), the
  segments of cracks and the open lakes a point there can be over (`_drops_in`, listed when
  first asked, after `finish()`): mostly none. It answers exactly as the depths do. The
  drops do not change during play; the broken holes do, so they are asked on their own.
- **The walls are one distance field** (`NelvarCaveData.sdf`, a sample every 8 units,
  exact near the outline, a distance transform further in). Walls thinner than a south
  face needs are cut into the floor first, crumbs of ice and cut-off pockets of floor go.
  The collision is its zero line by marching squares (`NelvarCaveWalls`, chunks of 512, on
  World and on layer 9 «Walls»), the logic reads it bilinearly (`wall_depth`), and so does
  the floor shader per art pixel: one boundary for all three. The flight does not pass
  over the walls.
- **Zones:** sunny spots (160–320) with snow round them and in tongues into the passages,
  cold halls with soft edges (120), geysers' warmth (170–240), the icy passages, the grottos.
- **Lakes:** 3–7 frozen (thin patches, creatures frozen in, some watch),
  2–3 melting (300–400 across) and 2–5 of open water (a band of melting ice round it,
  bodies floating on it). Melting ice and open water are never on the only way anywhere:
  after each of them, each chasm and each crevasse the floor is searched from the start.
- **Chasms** (3–5): one splits a hall (one end runs into the ice, the other tapers out on
  the floor), the others cross passages. Ice arches (50–80 wide, at most 300 long) carry
  every needed way over them; narrow places (`leaps`) are crossed at a run (up to 34) or
  in flight (up to 100). 3–7 short crevasses with snow bridges.
- **Creatures:** 24–41 frozen in the walls 40–220 from the floor, seen from the passages
  through the ice (~30% open an eye as the player walks by), two or three giants running
  through the ice from one passage to another, 10–17 caught in ice flows at the foot of
  the south faces (some heads watch), the winged and the crawler besides the
  beast, fish and serpent.
- **The Frozen Beast's lair** (`NelvarCaveLairStage`, `generator/cave_lair_stage.gd`,
  after the geysers, before the lakes; `NelvarCaveData.beast_lair`, a `BeastLair`): a face
  of the biggest cold hall further than 1400 from the start (then the others), with ice at
  least 140 thick behind it, no passage mouth within 260, the cone of its burst (320,
  ±35°) clear of drops, water, geyser mouths and pillars, the floor round where it fights
  clear of drops within 260; south faces first. Its own frozen lake with thin ice within
  600 of where it fights is laid first (`_lair_lake`, `_thin_patches` toward that place);
  the other lakes keep out of its cone and off where it lands (`_try_lake`), wall creatures
  and embedded parts 300 from it (`_near_lair`), things out of the cone (`covers`). A
  second, looser pass (ice 100, mouths 150, the cone's middle); none fits (about 1 seed in
  20): no mini-boss, a warning.
- **Things:** crystals (shards, druses, hexagonal columns, slabs, fans; clear blue, deep
  blue, now and then violet; about 30% glow), boulders with snow caps on the snow and frost
  caps in the dark, smooth stones of ice, stalagmites round the geysers and under the sun,
  bones, pines and drifts on the snow, blocks of ice on the frozen lakes, statues in the
  grottos. Solid things keep off the passages' ways, the halls' middles and the start.

Playing it (`NelvarCaveMain`; the falls, the thin ice and the holes are the ice kit's
`NelvarIceHazards`):

- The dark is an overlay multiplied over everything (`cave_shade.gdshader`): a cold blue
  dusk, the sun leaves things as they are, the player carries a soft light of 190. The
  light is added on top (`cave_shine.gdshader`): shafts from the holes in the roof to the
  upper left with motes in them, the glow of the crystals and of the ice by the sun, the
  geysers' warmth and eruptions, the mist of the cold halls. Both read a coarse light map
  (`NelvarCaveField`: sun, glow, warmth, cold); there is no mini-map — the sun, the steam
  and the glowing crystals are the landmarks.
- The ice gives only under a **slow** player: slower than 150 px/s
  (`NelvarIceHazards.SLOW_SPEED`, half a walk), measured from how far they really moved
  in the frame (`measure_speed()`); a walk (300) or a run (450) is always safe. **Thin
  ice** cracks after 0.35 s that slow, the crack breaks into a hole after 0.8 s unless the
  player gets 40 away or speeds up; a crack that held breaks at once only under a slow
  step. **Melting ice**: the strain grows to 1 in 1 s that slow, 2.5 times faster
  standing (under 60), and eases twice as fast off it or on the move; at 0.5 cracks run
  under the player, at 0.8 the water seeps up, at 1 a hole opens and they fall into the
  water; the flight passes over. **Open water**, **chasms** and
  **crevasses** are falls (0.09 s on the edge, then back on safe ground with 12 HP less).
- **Geysers** (1–3 per cold hall) go round every 14–22 s: 1.5 s of bubbling, 1.2 s of
  eruption (a column of water and steam, a flash of warm light), the warmth wider for 4 s.
  The blast throws hoppers back from the mouth and tosses the Frozen Beast (`toss()`); the
  player is never hurt or thrown. Steam
  (`NelvarSmoke` in white) hangs over them and is blown away by the wind.
- **Snow** takes marks (`NelvarSnowMarks`, asking `is_snow()`); snow
  falls through each hole in the roof while it is near the screen.
- **The mini-boss** (`_beast()`): the Frozen Beast asleep at `lair.wall` with the map's
  `hazards` (it breaks the ice through them) and `snow_marks`, the ice boss bar
  (`locations/ice/common/boss_hud_style.tres`); `NelvarCaveLair` draws its old floor
  cracks, a crack along the face at each stir and the breach once it is out. A preview
  holds it out of the tree until `_let_loose()`; at the cap the map says
  `HINT_CAP` once.
- **Seals of the beast's hall** (`_watch_seals()`, `NelvarCaveSeal`,
  `locations/ice/cave/cave_seal.gd`): once the fight has begun with the player and the
  beast both in its hall, a wall of ice rises across each way out, so the fight never runs
  into a passage too narrow for the beast. `NelvarCaveData.hall_seals()` finds them when
  the beast is placed: per exit a segment across its passage `SEAL_SPARE` 40 past the
  hall's outline, on plain floor off other halls, both ends found in the ice within
  `SEAL_REACH` 220, and clear of the lair (`BeastLair.covers()`: a lair by a passage's
  mouth puts the seal further in). Each seal rises once neither the beast's body nor the
  player stands on it; small enemies on it are put on the hall's side. A seal is a `StaticBody2D` rectangle `SEAL_THICK` 28 thick on World and
  Walls (the player, the beast — it crashes into one as into a wall —, shots, sight and the
  tunnel's bump stop at it) and a row of y-sorted ice pillars that push up out of the
  floor in 0.35–0.6 s. `set_seals()` closes the cells under them in `NelvarCavePaths`
  (`block()`), so the spawner puts nothing behind them and the beast's dig out of a dead end
  stays in. The distances are found again a little a physics step from then (`tend()`), the old
  ones good meanwhile (some 15 steps): all at once it was a long frame. Who must not go by the
  old ones asks `path_distance(point, true)`, as the beast's dig does. The beast's death (`defeated`) shatters them.
- **Enemies:** Ice Hoppers (weight 3), Shield Bearers (weight 1, at most 2, only in
  halls: `spawn_room` 110), bands of 4–6 Snowballs (weight 1.5, at most 12 heads), Skaters (weight 2, at most 4) and
  Iciclers (weight 2, at most 4) on the dark ceiling (`ceiling_at`: any hall or passage
  `CEILING_INSET` 28 off the walls, where `sun_at` is under 0.05). The spawner only puts an enemy where the way on foot from the player is
  short (`path_distance`: `NelvarCavePaths`, a grid of 32 searched again as the player moves on, `STEP_CELLS` a physics step, `HASTY_CELLS` once the walls changed: `tend_paths()`), not in
  the next passage behind a wall; hoppers never jump into a drop or onto melting ice,
  and die when blown into one. A hopper landing on thin ice leaves a crack that holds
  (a slow step of the player on it breaks it), on such a crack it breaks through; the wind wave and the compression stop at the walls
  (`NelvarPlayer.sight_mask`, 0 on every other map).

**The crystal** (`NelvarCaveExpulsion`, `cave_expulsion.gd`) is how the cave throws the
Wanderer out (see «A map's own passage» in [The Rejection](#the-rejection)): a crystal of ice
grows round them wherever they stand, seals them in, and breaks, the cave with it.

- **While the reality tears** the cave groans, crumbs of ice fall from the roof (one or two art
  pixels: nothing like an Icicler's icicle), and up to 10 cracks run over the floor toward the
  Wanderer (`NelvarIceFissure`), from a wall's foot or the screen's edge, each stopping nearer
  (150 to 56). Each crack's map is painted once, a texel per art pixel
  (`ice_fissure.gdshader`); its violet light is a sprite apart (`ice_fissure_light.gdshader`)
  on a layer over the dusk, which would swallow it. They keep to the floor (`is_floor()`: no
  walls, no drops, no water). All of it harmless.
- **The growth** (`GROW`, 0.9 s): rime spreads over all that is seen, 11 small crystals shoot up
  round the Wanderer, the great one closes over them and lifts them; they are still from then on.
- **The hush** (`HUSH`, 0.35 s): nothing moves, a glint passes over the ice.
- **The cracks** (`CRACK_TIME`, 0.62 s): in three jolts (`JOLTS`) the Void's light cracks the
  crystal from the Wanderer out, then the whole floor.
- **The break** (`BREAK`, 1.15 s): the crystals fly to pieces (`NelvarCrystalShards`), the frozen
  cave breaks into plates, from the Wanderer out, that sink into the Void. The Wanderer hangs
  there under the Void's cracks.

The crystals (`crystal.gdshader`) are flat-faced prisms seen as the game sees everything, drawn in
two views of one fragment per art pixel, behind the Wanderer's copy and before it. The floor is
the screen itself (`crystal_floor.gdshader`), no pixel of it ever bigger than the map's own; its
plates are painted once into a map (`crystal_plates.gdshader`): worked out in every screen pixel
they cost four times as much at 4K. Rime, cracks and break are sized by the screen (`_reach`), so
they cover it zoomed out too. The map's `_physics_process` stands still from the throw on: thin or
melting ice would give under a Wanderer who stands and take them elsewhere. Once the floor is gone
the map is not drawn (`_go_inside()`); `_exit_tree()` puts all of it back. `can_throw()` is false
over a drop or the water. Sounds: `rejection_crevasse_groan.wav`, `rejection_crystal_*.wav`.
Test: `tests/test_crystal.gd`.

The floor (`locations/ice/cave/cave_ground.gdshader`) draws the walls' south faces (layers of
blue ice, light running down, icicles, frost and shards at their foot), the translucent
tops of the ice (slabs with cracks; `NelvarIceDepths` shows deep ice with bubbles and the
frozen creatures under them), stone in frost with frost flowers and pebbles, wet stone,
puddles and travertine by the geysers, snow, smooth ice, the three kinds of lake, and the
chasms — the far wall of ice dropping into the dark, the abyss under them
(`cave_abyss.gdshader`: ledges, mist, settling snow dust, very rarely something enormous),
the arches with their shadow on it. Snow, lake ice, crevasses, bridges, holes, cracks and
marks come from `locations/ice/common/ice_common.gdshaderinc`, the ice's own. F3 shows the
walls' collision, the halls by kind and the passages (icy ones in aquamarine), the chasms
with their arches, the crevasses with their bridges, the lakes by kind with their thin
ice, the geysers' warmth and blast, the edges of the cold, the sunny spots, the holes and
the spawner's path grid round the player.

## The Void

Rules of the route and the boss are in `GDD.md` §5.

The player wakes on debris of all four realities — torn earth, rocks, fallen
trunks, ice, cooling basalt, cloud-stone, paved ruins and violet shards —
hanging over the dark Void, and makes their way to the monolith: a black-grey
angular island that is the same in every run. The monolith is painted on a
worker thread, so the Void loads quickly.

Gaps are measured the way a player crosses them: straight from the middle of
one piece towards the middle of the next, and lines a little to either side
must stay within reach too (`NelvarVoidData.crossing_gap`, `slack_gap`). The
coyote time off an edge is `NelvarVoidData.coyote_time()`: `COYOTE_TIME` at a walk of
`WALK_SPEED`, longer for a slower Wanderer (their current `move_speed`, mutations
included), so all of them reach equally far. The test plays whole Voids with the real
player, each as the next Wanderer, from the spawn to the arena, without a single fall.

The widest gaps (`Gap.FLIGHT`) have a stream each (`NelvarVoidStream`), for every Wanderer:
stepping off the edge onto it, the player is carried to the other piece, either way, by
`NelvarPlayer.ride()`, like on the islands' wind currents. `NelvarVoidMain._ride()` takes, holds
and sets down; a flight, a dash or a throw goes first, and the stream takes the player when it
ends over it. `NelvarVoidThreads` draws it: three rows of white dots, which run faster the
rider's way while it carries.

The layout comes from `NelvarVoidGenerator` (seeded like the air map), the art
from `NelvarDebrisPainter`, the sky from `locations/void/void_sky.gdshader`.

A light costs the GPU something on every pixel of every item it touches, so the monolith (as
big as the arena, lit by every attack) is not drawn as three whole sprites. The painter keeps
the squares of each layer that hold anything (`Art.surface_tiles`, `underside_tiles`,
`glow_tiles`) and bakes them into a mesh per `CHUNK` texels: a light is worked out only on
the chunks it reaches, and the nearly empty underside and glow cost next to nothing. Where
the monolith fills the whole view (`NelvarVoidDebris.covers()`), the sky
(`NelvarCloudSea.covered`) and the far-off debris are not drawn.

### The Only One

Stepping into the arena on the monolith starts the fight (`NelvarVoidArena`):
the edge is sealed, the Void opens its eyes and the Only One (Единственный,
`locations/void/boss/`) forms out of the sigil. It is one body that the fight
bends out of shape, its contours always lagging a moment behind it. `NelvarTheOne`
holds the body, the movement, the dash and the phases; `NelvarTheOneAttacks` picks
the next attack and plays it through the boss's helpers (`wait`, `spawn`,
`wind_up`, `dash`…):

- **I · Единственный** — a hunched figure with an empty face and a huge left arm.
- **II · Искажение** — the limbs come loose from the body.
- **III · Отторжение** — it stretches, squashes and blinks part by part.
- **IV · Поглощённый** — only a crawling silhouette hovering in the centre.

The fight is lit by the boss and its attacks (violet 2D lights on the dark
arena), throws pixel sparks, and shakes the picture itself (`NelvarVoidScreen`:
shockwaves, tearing, colour fringes, slow motion at phase changes and at its
death; a wave alone redraws only its ring, not the screen). Lights of the fight change their
energy through `NelvarVoidFx.set_energy()`, which puts out one too weak to see: it would cost
as much as a bright one. A title card announces the boss and each phase. Its bar (health, a pale chip that
catches up, one diamond per phase, the phase's line) and the title cards are the shared
`NelvarBossHud` (`ui/location_ui/boss_hud.tscn`): `track()` follows the boss's
`health_changed` and `phase_changed`, the map names the phases and sets their colours.
Each phase change also heals the player to full (`_on_boss_phase` in `void_main.gd`).

### The ending

Defeating the Only One does not lift the seal: the map starts `NelvarVoidEnding`
(`locations/void/ending/`), the end of the run (GDD §5.3, LORE §7.1: the Wanderer takes
the Only One's place). Its stages — `quiet`, `call`, `versions`, `form`, `after` — run on
the map's own time (tweens of the ending node, so the pause stops them and leaving the map
ends them), and then it emits `finished`; the map hands the run back to GameFlow if it is
the one played (`GameFlow.finish_run(true)`: the run's summary, won).

- `NelvarPlayer.held`: no key moves, arms or zooms the Wanderer and nothing hurts it; the
  ending moves it itself. `NelvarLocationUI.hide_hud()` fades everything but the message
  line and stops the mutations.
- The arena: `wake_sigil()` lights the sigil and the runes again, `reseal()` the seal.
- `NelvarPlayer.set_aura()` puts out what burns around the body: the Devourer's souls go
  as the sigil calls, its light and sparks as the Void fills it; the others have nothing.
- The four versions are `NelvarVersionLight`s (a pixel halo of the element's colour, a
  light, sparks and a thread to the chest that sags, goes taut and snaps). Their colours
  are `NelvarVersionLight.COLORS`, not the menu's pale accents, and their pixels are drawn
  unshaded and not additive: otherwise all four burn out to white. They circle the chest
  at the height this Wanderer aims from (`chest_offset()`). The one that
  stays is `own_version`, the Wanderer director's `player_version` read when the ending
  starts (Air without a director): it comes out first, at the top, the others after it in
  the enum's order (`version_order()`), and those three are torn away (`torn_versions()`).
  It then sinks into the chest, a small ember (`settle()`) that goes out as the Void fills
  the body: the new Only One shows none.
- The body is moved into a `CanvasGroup` drawn with `wanderer_form.gdshader` (after the
  Only One's form shader: `drain` bleeds the colours out, `own_amount` tints it with its own
  element, `void_amount` fills it with the Void), and `NelvarWandererEcho` draws its
  sprites' outlines lagging behind it.

## Frame log

Every session played from a debug build (F5, F6 or `godot --path .`) leaves a log of its frame
times, `user://perf/frames_<date>.jsonl` (the ten newest are kept): the autoload `FrameLog`
(`core/frame_log.gd`, whose header explains the lines and the phases of a frame). Exported
releases, `--headless` runs, tests and benchmarks (`GameSettings.persist` off) keep none. It costs
about 0.1 ms a frame: a second is summed up as its frames end and written in small steps, one a
frame, so that the log drops no frames itself. Read it with

```sh
python3 tools/frame_report.py                      # the last session: maps, heavy seconds, long frames
python3 tools/frame_report.py --list               # the sessions kept; --session=2 takes the one before the last
python3 tools/frame_report.py --from=60 --to=90    # these seconds one by one
```

Played with F5 the editor's debugger is attached, and scripts, above all threads beside the
game (the next map being made), run several times slower: the report says so. To judge the
real speed play with `godot --path .`.

How smooth it looked is the line `smoothness` of each map: the share of seconds with a dropped
frame (over 1.5 screen refreshes) and how many were dropped a second. FPS hides them: a second
with one frame shown twice as long still counts 59. Seconds faster than the screen (VSync off)
are left out of it.

A long frame (over 20 ms and 1.5 screen refreshes, or over 10 ms of work) is kept in detail: its
phases, the map's nodes and kinds of enemies that took the time, the nodes that came and went.
The game adds what only it knows through `NelvarFrameSpans` (`core/frame_spans.gd`): `spent()` for
the time of a known heavy piece of work (a spawn, art laid in, a step of the next map), `note()`
for a line of text. A new piece of work that may stop a frame should call it.

## Tools

`tools/` holds the Python generators of the procedural art and sounds (Godot skips the
folder: it has a `.gdignore`). Install their dependencies with
`pip install -r tools/requirements.txt`, run each from the project root and open the editor
(or run `godot --headless --import`) afterwards so the new files are reimported.

| script | writes |
|---|---|
| `gen_ui.py` | the pixel font `assets/fonts/nelvar_pixel.*`, its coloured variants `nelvar_<element>.*` (`NelvarMenuElement.font`: each reality's on its main menu button, its Wanderer slot and the Wanderer's name on the card), frames, toggles, cursors and ability icons in `assets/textures/ui/` |
| `icon_art.py` | not run by itself: the second-generation skill icons' renderer for `gen_ui.py` (a large glyph drawn as vectors at 8x and reduced to 24x24 art pixels, volume, dark outline, glow on a dark tile); `gen_ui.py --art-icons [name...]` rewrites only the icons drawn with it (all Wanderers' skill icons; the Devourer's Swipe keeps its old drawing on the new tile; `--earth-icons` and `--ice-icons` rewrite only the Sculptor's or the Frostbound's; `--mutation-icons [name...]` rewrites the body and rule mutations' own tiles, `ART_MUTATIONS`) |
| `gen_menu_backgrounds.py` | the menu backgrounds `assets/textures/menu/bg_<element>.png` and their effect masks `bg_<element>_fx.png` (R glints, G glow, B sway) |
| `gen_menu_logo.py` | the logo `assets/textures/menu/logo.png` and its glowing layer `logo_accent.png` |
| `gen_vortex_sprites.py` | the Air Wanderer's sheets from its 3D model, two layers: `player/sprites/vortex_<animation>.png` (the vortex: idle, move and fly each way relative to the facing) and `torso_<animation>.png` (idle, move, fly and the attacks), a row per view, a column per frame, and their `SpriteFrames` `player_vortex_frames.tres`, `player_torso_frames.tres` (uids kept); `--preview FILE` also writes both layers together in six views enlarged, `--preview-only FILE` only that |
| `gen_devourer_attacks.py` | the Soul Devourer's attack art in `attacks/soul_devourer/`: the swipe (24 angles x 2 swings), the brand's sigil, blast and scorch, the dash's flames, Exodus' flash, rays (24 angles) and bursts, the soul; `--preview DIR` also writes them enlarged |
| `gen_devourer_sprites.py` | the Soul Devourer's sheets `player/soul_devourer/sprites/devourer_<animation>.png` (idle and the attacks; a row per view, a column per frame) and their `SpriteFrames` `devourer_frames.tres`; `--preview FILE` also writes every animation's frames in six views enlarged, `--preview-only FILE` only that |
| `gen_sculptor_attacks.py` | the Sculptor's attack art in `attacks/sculptor/`: the hammer's crack, the ridge's spike, the roots' clumps, tendrils and grip, the Palisade's spike, ring and burst; `--preview DIR` also writes them enlarged |
| `gen_sculptor_sprites.py` | the Sculptor's sheets `player/sculptor/sprites/sculptor_<animation>.png` (a row per view, a column per frame; the game cuts its `SpriteFrames` itself); `--preview FILE` also writes six views enlarged, `--preview-only FILE --anims=…` only that |
| `gen_frostbound_attacks.py` | the Frostbound's attack art in `attacks/frostbound/`: the blade slash's ice crescent (24 angles x 2 swings), the spin's full ring and the cut on an enemy, with the Devourer's canvas and noise; `--preview DIR` also writes them enlarged |
| `gen_frostbound_sprites.py` | the Frostbound's sheets `player/frostbound/sprites/frostbound_<animation>.png` (a row per view, a column per frame; the game cuts its `SpriteFrames` itself), made with the Sculptor's renderer; `--preview FILE` also writes six views enlarged, `--preview-only FILE --anims=…` only that |
| `gen_attack_sprites.py` | the sheets of the three attacks `attacks/*/…_sheet.png`; `--preview FILE` also writes an enlarged preview |
| `gen_sfx.py` | sound effects, see [Effects](#effects) |
| `gen_boss_sfx.py` | the boss's sounds, see [Boss sounds](#boss-sounds) |
| `gen_rejection_art.py` | the mushrooms sprouting over the tearing forest `locations/earth/thicket/stray_mushrooms.png` (a row per kind, small then big, a column per step of growth) and the violet ones' light `stray_glow.png`; `--preview FILE` also writes them enlarged |
| `gen_rejection_sounds.py` | the Rejection's sounds `assets/audio/sfx/rejection_*.wav`: a rift opening, the rupture's hum (a seamless loop), the cracks crawling, parting, the landing, the volcano's eruption (its rumble, a seamless loop, its blast, the lava flooding the map), the ice cave groaning (a seamless loop), the forest's agaric (mushrooms sprouting, a seamless loop, the growth and the squat, the spring and the flight), the islands' collapse (their rumble, a seamless loop, one of them going, the last one breaking, the fall), the cave's crystal (the growth, the break). The sounds share one random generator: add a new one at the end, or the others change |

The generators use fixed seeds, so a rerun of an unchanged script gives the same art; it overwrites
the files in place.

## Tests

Run every check without opening a window, up to 30 at once (each in its own Godot), with a
summary at the end (exit code 0 if all passed):

```sh
godot --headless --path . --script tests/run_all.gd
godot --headless --path . --script tests/run_all.gd -- --only=void,cave --logs=/tmp/nelvar
```

`--only` takes the tests' names without `test_`; `--logs` saves each test's full output;
`--parallel=N` sets how many run at once (`--parallel=1`: one after another).
Each test is started the way this Godot was: Godot run through the dynamic loader
(`ld-linux-x86-64.so.2 --library-path ... godot`, e.g. a steam-run wrapper on NixOS) reports
the loader as its executable, so `run_all.gd` repeats the loader's part of `/proc/self/cmdline`.
In VS Code the same tests are in the Testing panel: install the local extension once with
`python3 .vscode/nelvar-tests/pack.py` (it reads `TESTS` from `run_all.gd`), then reload the window.
A long test is split into parts that run at once: `void` (its seeds, hazards and the boss) and
`void/walks1..3` (the bot's walks, `--fights=0 --first-walk=N --walks=2`); `--only=void` takes them all.
Each test has a time limit in `TESTS` (`--timeout=S` sets one for all): past it, or as soon
as the test's script fails to compile (Godot would hang), the test is killed and fails.
GitHub Actions runs the same (`.github/workflows/tests.yml`: Godot 4.8 for Linux, `--import`,
`run_all.gd -- --parallel=4` for the runner's four cores) on every pull request and every push to `main`.
`tests/readme_shots.gd` (not a test) saves the README's screenshots to `docs/images/`: the main
menu and each elemental map with its own Wanderer (needs a display; see its header).
`docs/images/` has a `.gdignore`, so Godot does not import them.
`tests/bench.gd` (not a test either) measures the load, the frame at rest, with the full crowd
of each map's own enemies (`--only=crowd`), far over the caps and in the last fight; compare
before and after on a quiet machine, side by side, and see its header for the arguments.
A test (`tests/support/nelvar_test.gd`) runs on the default settings and never reads or
writes `user://settings.cfg` (`GameSettings.persist`); losing the window's focus neither
pauses it nor caps its frame rate.
`tests/run_all.gd` runs each test in its own process with these arguments; one by hand:

```sh
godot --headless --path . --script tests/test_world.gd -- --seeds=100
godot --headless --path . --script tests/test_terrain.gd
godot --headless --path . --script tests/test_forest.gd
godot --headless --path . --script tests/test_props.gd
godot --headless --path . --script tests/test_void.gd -- --seeds=50 --walks=6
godot --headless --path . --script tests/test_crater.gd -- --seeds=30
godot --headless --path . --script tests/test_cave.gd -- --seeds=6
godot --headless --path . --script tests/test_thicket.gd -- --seeds=6
godot --headless --path . --script tests/test_frame_log.gd
godot --headless --path . --script tests/test_mutations.gd
godot --headless --path . --script tests/test_locations.gd
godot --headless --path . --script tests/test_console.gd
godot --headless --path . --script tests/test_flow.gd
godot --headless --path . --script tests/test_eruption.gd
godot --headless --path . --script tests/test_crystal.gd
godot --headless --path . --script tests/test_agaric.gd
godot --headless --path . --script tests/test_collapse.gd
godot --headless --path . --script tests/test_whistler.gd
godot --headless --path . --script tests/test_runner.gd
godot --headless --path . --script tests/test_butterfly.gd
godot --headless --path . --script tests/test_mosquito.gd
godot --headless --path . --script tests/test_shark.gd
godot --headless --path . --script tests/test_pterodactyl.gd
godot --headless --path . --script tests/test_salamander.gd
godot --headless --path . --script tests/test_spider.gd
godot --headless --path . --script tests/test_mushroom.gd
godot --headless --path . --script tests/test_rhino_beetle.gd
godot --headless --path . --script tests/test_fire_giant.gd
godot --headless --path . --script tests/test_frozen_beast.gd
godot --headless --path . --script tests/test_sky_jelly.gd
godot --headless --path . --script tests/test_icicler.gd
godot --headless --path . --script tests/test_skater.gd
godot --headless --path . --script tests/test_cloud_ray.gd
godot --headless --path . --script tests/test_shield_bearer.gd
godot --headless --path . --script tests/test_snowballs.gd
godot --headless --path . --script tests/test_hopper.gd
godot --headless --path . --script tests/test_spawner.gd
godot --headless --path . --script tests/test_art_warmer.gd
godot --headless --path . --script tests/test_paint_queue.gd
godot --headless --path . --script tests/test_ants.gd
godot --headless --path . --script tests/test_threat.gd
godot --headless --path . --script tests/test_devourer.gd
godot --headless --path . --script tests/test_sculptor.gd
godot --headless --path . --script tests/test_frostbound.gd
godot --headless --path . --script tests/test_settings.gd
godot --headless --path . --script tests/test_ui.gd
```

Every test extends `tests/support/nelvar_test.gd`: `_check(condition, message)`, and
`_finish(summary)` at the end — "PASS: …" and exit 0, or the first failures and
"FAIL: n failures / m checks" and exit 1 (it stops the sounds still playing first, so
nothing leaks at exit). It also holds what the tests share: `arg_int(name, fallback)`
for `--name=N`, `_wait_frames()`, `_fast_wait(seconds)` (game time 4× faster through
`Engine.time_scale`, for waits that only let a fall or a cooldown run its course), and the
player's controls `_press(direction)`, `_release()`, `_place(player, point)` and
`_push(...)`. A test of one enemy in a bare world extends `tests/support/enemy_test.gd`
(`_fresh_world()`, `_add_player()`). A new test extends one of them and gets a line in `TESTS` of
`tests/run_all.gd` and one here. A new `class_name` is seen by `--script` runs only once
the project has been imported again (`godot --headless --import --path .`, or open the editor).

- **World** — island counts, connectivity, determinism, chunk geometry, spawn
  clearance, one current a link, its landings and mouths on firm ground of their islands and
  apart, actual character movement and collision boundaries (coasts with no current off
  them), walking into a mouth taking the Wanderer across to the landing and, from the
  other side, back by the same current, the way one is carried from the middle of the sky,
  steering out of a current over the sky a fall; on the first six seeds, the sky past the shores (`sky_gap`: 0 on land, the
  way to the nearest land 200 out); on the first eight, the Sky Jelly's lair (a large island
  that is not the start's, a firm clearing without trees or rocks, bushes round it).
- **Terrain** — repeatable island artwork across different chunk
  subdivisions, surface coverage, grass and flower settings, hanging roots and
  unchanged map geometry.
- **Forest** — repeatable groves and tree art, trunk spacing, clear currents' mouths and
  landings and routes to them, circular colliders and actual movement into and around a tree.
- **Props** — rock and bush placement rules, repeatable prop art, rock
  colliders that stop the player and bushes the player walks through.
- **Sky Jelly** — over a stub of land rectangles: its art, health, safe touch, the first hit
  asleep, nothing taken while it flies, the flame swipe passing it high and hitting it low, a shot
  bursting no bubble while it lets them go one at a time, the last one gone and the sink, the lash on its strip and beside it, the rain and its
  puddles, the grab near a brink (over the sky) and far from one (on land, unhurt), stepping,
  flying and a shove out of the ring, the hold, the push, the way back from the sky, phase 2
  and its tentacles, and the death.
- **Volcano** — the layout (the rim never narrower than its minimum, capes as
  long as asked, geysers and things on rock, passages, the ring road on rock all
  the way round), that floes never run aground or touch each other, drift
  slowly, make a way on foot from the shore to every floe and to the vent's
  moat, and about the asked share of them sink, determinism, the light and haze
  maps, the floes' masks, and in the real scene: a floe
  holds the player unharmed and carries them exactly as far as it drifts, a fall
  from it comes back onto it, a step into the lava and off the edge are falls
  that throw the player back hurt while a moment over the lava is not, a sinking
  floe takes the player down, a geyser hurts and throws (and a
  throw into the lava burns), a splash hurts and shoves, its fresh lava burns
  and slows and its crust does not, a hopper's blot hurts without a shove and
  spares its hopper, slows and keeps hoppers off till it sets, and hoppers die
  in the lava, off the edge and on a sinking floe.
- **Cave** — the layout (halls of every kind, two ways out of every hall and one
  out of every grotto, at least three loops, the start on the snow of a sunny
  hall, geysers in the cold halls, snow only round the sun and the pines and
  drifts on it, things clear of the ice and the drops, creatures where they can
  be seen, bodies on open water), that every hall can be walked to without
  melting ice or water and through ways wider than a hopper, the wall over every
  south face, that `grip_at` and `fall_kind` (short ways both) say what the full
  queries do, that the collision, the queries and the shader's field see one boundary, the floor and light maps against the queries, repeatable art for
  every kind, creature and crystal, and in the real
  scene: the walls hold even in flight, melting ice gives under a creeper and not
  under a runner and at once under a stander, open water and a chasm drop the
  player and bring them back hurt, a run crosses a narrow place of a chasm, thin
  ice breaks, a hopper's landing on it leaves a crack a slow step breaks, an
  icy passage slides, snow takes marks and stone does not,
  hoppers blown into a drop die, the wave stops at a wall, an eruption throws a
  hopper and leaves the player be, and the spawner keeps to short ways on foot.
- **Void** — walking cannot clear a leap but running can, flight covers every
  flight gap; a bot plays whole Voids from the spawn to the arena with the real
  player; the arena seals; every boss hazard hurts a player inside it and spares
  one outside; the monolith's tiles lose no pixel and it covers only what it fills; the Only One goes through its phases at their thresholds, each healing the player; its defeat
  keeps the seal and plays the whole ending (every stage in order, the Wanderer held
  and unhurt on the sigil, four versions out of
  different colours and none left, the body filled, the seal lit
  again); played as the Devourer, the Fire version stays and the other three are torn away. Known failure (since
  before 2026-11-29): with `--seeds=50 --walks=6` the bot falls once on seed 20365853.
- **Mutations** — every mutation gains and costs at every stage; the meter
  ripens them; the player's own wait and get seized; other versions pick by
  their element; stats really change the player and the HUD; the choice opens
  on E, pauses and picks with 1/2/3; the next player of a run goes on with its
  health, level and mutations, a waiting choice included.
- **Giant forest** — the layout, the floor, the art, the hazards and the real scene
  (see «The giant forest»).
- **Console** — hints, errors and every command; Alt+LMB teleports only in a modified run
  and does not attack; a standard run's lock and `/modified`, and the setting that lets every command in and turns the run modified at the
  first closed one; the commands before a run (`/start`, `/seed`) and none of the run's
  there (see «Console»).
- **Flow** — a run's seed reproduces its visits and its first map; `GameFlow` brings the
  curtain down before the scene changes, lets one change through at a time, refuses a
  map that cannot be made and leaves the old scene, hands the map its visit and the
  player the run, carries the run to the next map, leaves the pause and slow motion
  behind, and `/restart` starts a new run on the same map; a death after its delay shows
  the run's summary (the run's clock and the visit's ran and stopped at the death, the
  kills and the last visit's mutations kept, the route with the cracked gem, the tile under
  its map, no keys before it is up, skipping shows it all), «Ещё раз» starts a new run of
  the same Wanderer, a won run shows as won and «В меню» goes back to the main menu. The Rejection: a run's seed picks its realities' order, four
  different realities and then the Void; the meter grows with time, kills and
  mutations and stops at full, which tears the reality and opens rifts; the tear carries
  the run on to a reality not yet seen, with the left meter in the sum, full health,
  the level and the mutations carried, and leaves no tear, pause or slow motion.
- **Eruption** — the volcano's own expulsion: the lake stirs and its floes rock as one, drawn
  where they are; cracks open in the rock only, and all of it heals without a trace; nobody is
  thrown out from over the lava, the slab is cut out of ground, an eruption cut short gives the
  Wanderer, the map and the camera back, a whole one covers the map before the Void's cracks open and leaves
  nothing on the next map.
- **Crystal** — the ice cave's own expulsion: cracks run toward the Wanderer over the floor
  only, and heal without a trace; nobody is thrown out from over a chasm; a freeze cut short gives
  the Wanderer, the map, its hazards and the camera back; a whole one, begun on melting ice that
  must not give meanwhile, hides the map before the Void's cracks open and leaves nothing on the
  next map.
- **Agaric** — the giant forest's own expulsion: mushrooms come up one by one all over
  the map, none in the water or a trunk, and heal without a trace; nobody is thrown out from the water
  or out of Тайник's hollow; a toss cut short gives the Wanderer, the map, its hazards and the
  camera back; a whole one is over the crowns before the Void's cracks open and leaves nothing on
  the next map.
- **Collapse** — the islands' own expulsion: they fall one by one, the far ones first, with their
  currents, never the one the Wanderer stands on or steps onto as it shakes, theirs the last; it heals
  with every island and all that stood on them back; nobody is thrown out from over the sky or from the
  upper island; a fall cut short gives the Wanderer, the map and the camera back; a whole one is in
  the clouds before the Void's cracks open and leaves nothing on the next map.
- **Locations** — the catalog knows every scene and «Играть» opens the right
  map; a chosen start wins over the random one; the console opens on the Wanderer
  choice, and closing it makes the mode standard again; every map builds on `NelvarLocation` and gets the shared
  interface bound to its own player: the HUD, the mutations, the pause menu and
  cursor of its reality, the panel's title with the seed, messages, F3 and zoom.
- **Whistler** — breath, fans and trills; bubbles against walking and flying
  players, the shot, the wave and compression; the spawner's per-kind caps.
- **Runner** — chase, windup and dash, dash damage, skid and recovery, stuns
  from trunks and waves, compression cancelling the dash, getting round walls,
  death; the tempered one's look and double dash (none after a bonk).
- **Butterfly** — the player's shove (how far it carries, the guard of a second, none
  in flight); the fan from the start of the windup, locked before the flap, the flap not
  before 0.7 s; the flap hurting and shoving a player in the fan and not one behind it,
  in flight or who stepped aside; coming from the land side by a brink and shoving over
  it; shots dodged from afar, not close up or in the stall; the wave's tumble and
  compression breaking the windup; sitting on a bush and waking; death. In the real
  islands (`world`), a shove toward the nearest shore is a fall.
- **Mosquito** — every pose painted and distinct; the strip from the start of the windup,
  locked 0.25 s before the stab, the stab not before 0.6 s; the stab hurting a player on
  the strip on the ground and leaving it sated, not one behind it or in flight; a step
  aside 0.2 s into the windup getting out at 60, 95 and 130; sated it is slow and does not
  stab; a hit bursts it, the splash hurts an enemy near, bursts another sated one and
  spares the player (both kills counted); it digests; a thorn on the player hurts and
  grows nothing; a missed thorn grows into a spike that hurts a player on foot and breaks
  under a shot; a thorn under a standing player waits; a wave in the windup tumbles it,
  compression breaks it off; a hopper's gust tumbles it and it is lost after; death.
- **Shark** — on a bare shore (lava west of x = 0): a shot passes over it under the lava
  and compression does not pick it until it is out; the spit boils 0.8 s, lands where
  the player stood and hurts by the spit's damage, misses one who stepped aside after it,
  and a shot hits the shark while it is out; a wave turns the spit away; the bite boils
  0.7 s and hurts a player at the edge, not one who stepped aside after the lock; it lies
  ashore at least a second and is back under the lava after; compression keeps it out past
  its time; pushed into the lava it dives unhurt; it never swims into shallow lava and goes
  deep to get across land; death. In the real volcano (`crater`), there is lava to come up
  in away from the vent, the spawner puts a swimming kind there, and sharks of the scene
  appear in the lava. With no player about it hunts a Pterodactyl resting by the lava.
- **Pterodactyl** — circling before the stoop, the stoop no shorter than 0.8 s and its
  ring locked 0.3 s before the dive; a player walking away from the start of the stoop,
  or flying, is not taken; a standing player is taken up 56, carried 70 and dropped (12
  damage, under a second from the grab to the landing, no shove half a second later); by
  lava (west of x = 0) it carries along the land, and by the very edge it does not dive;
  three hits or compression open the claws (less damage); the pass bites a player in its
  lane for 10, not one who stepped aside; resting it is on the ground, pushed into the
  lava it is burnt and takes off; its death lets the player go and counts.
- **Salamander** — on open ground and over a channel of lava (`ChannelGround`): its art (every
  pose in 16 directions, none empty, all different); the aim no shorter than 0.8 s and its
  lane locked 0.3 s before the shot; a player stepping aside after the lock, flying, or
  just shoved is not caught; across the channel the caught player is dragged over the lava
  and a fall into it takes them off the tongue; from the near bank it leaps the channel
  and aims from across the lava; with no lava it pulls the player in and bites (14, no shove
  half a second later); three hits, a wave or compression tear the tongue off; a miss
  leaves it still for 1 s; pushed into the lava it dives (15) and comes out on the shore;
  its death lets the player go and counts.
- **Spider** — hidden in the crown; the web slows a player on foot (not a flying one) and
  catches an enemy for a while, then lets it walk out; the descent shows its shadow at least
  1 s before the bite and locks the ring 0.35 s before the drop; a standing player is bitten,
  one who walks off at the lock is not; it hangs low after the bite; a shot at the thread
  drops it stunned; a wave in the descent spares the player; the wave tears the web (a shot
  does not) and frees what it held; a torn web is mended while the player is far; a caught
  enemy is bitten; no spawner head, one kill, the web outlives it; the late web spit.
- **Rhino Beetle** — its art (every pose and direction, each different), health growing with
  the map's number, the armour (×0.35 from the front, whole from behind, a shot into its rear
  lands), phase 2 at half health (a roar, `pebbles_2` 8 pebbles); the toss (marks long before
  the blow, the player on a locked mark hurt, one who stepped off not; an acorn by its horn
  goes up as one big clod and lies down again); the ram (a step back with its strip, the
  player hurt and not shoved, a sidestep spares them, a trunk sticks its horn); the kick
  (behind: hurt, at its side: not); it cannot be turned over; the Frostbound's slash does not
  break off its ram; the flight (the circle locks, the player inside hurt, one who left not,
  compression drops it onto its feet); the dead end (it flies out); the reward (10 kills, a
  mutation ripe, none of it to the Rejection); the cap; touching it is safe.
- **Fire Giant** — in a bare world with lava past a line: its art, safe touch, health; the heap
  (the first hit doubled, it wakes); the fists (hot: bigger circles, a locked circle hurts,
  stepping off spares, the blow sticks); heat (the wave and damage spend it, at 0 it cools and
  takes ×1.5); cooled for `cooled_time`, then the steam ring (hurts inside, not out) and a lost
  boulder back; compression in a row holds it ever less; the wave (the player shoved ~110 and
  not again at once, a sidestep spares them, an enemy on the strip hit); the throw (the circle
  follows and hurts, at most two boulders); the boulders (broken or pushed into the lava: −3%;
  sunk by itself: nothing; pulled back: hurts on its way); the volley (the middle shard hurts
  the player); phase 2 (the eruption, lava does not hurt it, two boulders); the dead end (it
  leaps to the player).
- **Frozen Beast** — in a bare world of stone, ice, a thin patch, a crevasse and water: its
  art, safe touch, health; asleep in its wall (the first hit doubled, it wakes, the burst's
  cone hurts in it and not beside it); the shell; the run (the skid's tail on ice at least 4×
  that on stone, the player on the strip hurt and not shoved, a sidestep spares them; into a
  wall: stunned, a slab off, ×1.5; over a crevasse: −10%, it climbs and then brakes before the
  brink); thin ice breaks under it and it swims out; the swipe; a push carries it farther on
  ice and breaks its brace; compression mid-run on ice leaves it spinning; phase 2 (the shed,
  two sectors); the dig (a shot does nothing to the bump, a wave tears it out; the exit's
  ring); the dead end (it digs to the player).
- **Icicler** — hidden on the ceiling; it crawls slower than a step and keeps to its ceiling;
  the fall shows at least 1.2 s ahead and locks its ring 0.4 s before it; a standing player
  is hit, a flying one and one who walks off at the lock are not; an enemy in the ring is
  hit; no fall where the floor would not take it; stuck in the floor it is an obstacle,
  pushes do not move it, hits hurt it more, and it gets up after 3 s; the thrust shows 0.6 s
  ahead, locks 0.25 s before it, hits a player on the line and spares one who steps aside;
  it backs off a player too near to thrust; a wave in the windup breaks it off; a wall
  catches its point; the spawner puts it only under a dark ceiling; the late cascade.
- **Cloud Ray** — over a bare edge (land east of x = 0, sky west of it): under the clouds
  it is off every layer, compression does not pick it and a hit does nothing; it stands
  180–320 out and never comes up closer to the land; from the start of the rise to the
  first clot is at least 1.1 s; a clot hurts a player standing still by its damage and
  misses one walking aside; over the clouds a hit hurts it and compression still does not
  pick it; a wave (even one toward the land) drives it out, and no clot comes for 3 s; a
  clot batted back hurts it by the deflected damage; after two volleys (six clots) it
  passes along the edge, every point of the path in the sky within 60 of the shore, and
  compression holds it on the pass; the spawner brings a `sky` kind only 180–600 out in the
  sky and never without a map.
- **Shield Bearer** — a shot into the shield wears the shield and not the health, one from
  behind hurts; a broken shield lets a hit from the front through and grows back in 6 s;
  touching the shield hurts, standing close behind does not; the trail shows 0.8 s before
  the slam, hurts the player on its locked line and not one who stepped aside after the
  lock, its spikes stand 2.5 s; before a wall the trail stops 40 short of it, between two
  walls with no room at its sides it does not strike; the side bash shoves and hurts a
  player at its side (further on ice), not one behind; a wave into the shield does no
  harm and opens it to a shot from the front; compression breaks a trail off and leaves
  it open; death. In the real cave (`cave`), the spawner never puts one in a passage.
- **Snowballs** — a shot at a Snowball's face is dodged, at its back it hurts, at its face
  while it aims it hurts; the icicle flies 0.5 s after the windup starts and hurts the
  player on its line for 5, not one who stepped aside after the lock; an LMB shot breaks an
  icicle, a wave turns one into another Snowball (15); the stab hurts in front (4), not a
  player who got behind after the lock; three near a noticed player huddle for 1 s into one
  clump (`head_count()` 3, health and share added); a wave breaks a huddle up, and breaks a
  clump into three with the health split that the same wave does not hit again; a charge
  into a wall leaves three tumbling; a Snowball is a third of a kill, a clump a whole one;
  the spawner counts a clump and a Snowball as four.
- **Spawner** — the numbers follow the threat step: step 2 the scene's own, at step 4 the crowd,
  the pace and every kind's cap grow, and the enemies get the step as the map's number (late
  moves from step 3); on a map the crowd is the enemies near the player: one left far and off
  the screen holds no place, the next spawn hurries while the crowd is thin, and past
  `recycle_time` it leaves.
- **Threat** — the steps' tables, the step of each visit, the scaled start count,
  `max_alive`, interval and kind caps, step 0 keeping the scene's numbers, kinds held
  back from the first map, health on step 3, the tempered share per step.
- **Hopper** — the jump cycle (windup, arc over a shrinking shadow, airtime,
  distance, airborne the whole way), safe landings and middles, the slide on ice,
  walls and brinks, harmless sitting and hurting in a jump, the wave, compression, spawn, death; the
  elemental landings: no oftener than the cooldown and plain jumps unmarked, the
  mark from the windup that follows a push and goes under compression, resin that
  slows till it dries, a gust that bends shots, is blown onto enemies and hurts
  without pushing, ice shards that hurt on their rays and not in the air, and every map bringing
  its own element's hopper.
- **Ants** — the art and the rear's taller silhouette, a column that walks its leader's trail
  round a wall in a line, the rear before the bite and the bite, a step away and
  compression that spare the player, a push that scatters the column and smudges the
  trail till every ant is on a trail again, three ants for one kill, the spawner bringing
  one column of 4–6 at one spot.
- **Mushroom** — in a bare world (its clouds its own): asleep it is a puffball (the same
  look and place, no outline, compression does not pick it); the player near wakes it with
  a shudder no shorter than 0.9 s and nothing before its end; a volley lays three sprouts
  where the player is and 70 to the sides, a sprout pops 2–3 s after its fall into a cloud
  that hurts the player standing in it; walking off as the ring goes solid is safe; a hit on
  a sprout's `Hit` pops it at once; up close its cloud comes 0.5 s after the hiss, walking off
  at the hiss is safe, then it lies let out 2.5 s with no attacks; the first hit asleep is ×2
  and stuns it with no cloud, the second ×1; compression breaks off a volley; a cloud hurts a
  hopper but not the Mushroom, the wave drives a sprout's cloud; `head_count()` 0, one kill,
  its sprouts pop after its death. The giant forest's test checks the Mushrooms' placement
  and that they sleep on the map.
- **Devourer** — the Soul Devourer's attacks and souls with held Hoppers: the swipe hits in
  front only and feeds half a soul, a kill sends a soul flying; the brand waits for its delay,
  keeps to its range and gives a soul more for a kill; the dash moves, spares the body, hits
  on its way and leaves a trail that burns without feeding; Exodus winds up slowed, spends the
  whole souls, hits from inside an enemy with every ray and each enemy once per ray, and does
  nothing without souls; souls cap, add damage, burn out only near enemies, are knocked out by
  a hit (once per gap) and taken back, healing; armor cuts a hit; the swipe stuns once per gap
  and turns a bubble back, while the brand bursts one.
- **Sculptor** — its attacks and Разлом with Hoppers: the hammer winds up slowed, hits the
  sector ahead only and not past its reach, stuns, and pauses between blows; it regenerates; the
  hammer, the ridge and the Palisade lay their cracks (an arc, a line, a ring), the roots none,
  and the cracks fade in time, no more than the limit at once; a ridge crossing a crack bursts
  it and every crack crossing that one, with spikes hitting along them once each far from the
  ridge's own line; a hammer blow on a crack runs a wave along it; roots crossing a crack hold
  the enemies along it; the ridge waits for the Sculptor to reach the
  ground, hits along its length once each and not beside it; the roots hold the ground enemies
  in their row (no moving, no push), hurt them every tick, and a new row withers the old one,
  letting go; the Palisade does nothing with no enemy around, roots the Sculptor in a
  vulnerable stance, then hits those inside its ground ellipse at once for its damage and none
  outside, a mini-boss (the Rhino Beetle, through its hurtbox) with one spike; every animation in
  every view, the HUD's icons, the hit and the death.
- **Frostbound** — its attacks and Стужа with Hoppers: the blade slash hits everyone in its arc
  in front and nobody behind or past its reach, chills by its share, waits its cooldown, and
  three slashes freeze; cold slows an enemy, full cold freezes and holds it for the freeze time,
  then a thaw guards it from cold, and cold wears off after its delay; a blow on a frozen enemy
  does the shatter bonus and thaws it, one killed frozen bursts and the burst runs down a chain
  of frozen neighbours, hurting and chilling the others and not reaching far ones; the spin hits
  all around (not past its radius), chills by its share and throws them off; the Slide carries
  the body its distance unhurt, then crystals freeze (even one just thawed) and hurt everyone in
  its strip and nobody off it, and crumble; the tomb does nothing (no cooldown) with no enemy in
  its cone, then freezes those in its cone for its time and nobody beside, behind or past it,
  and its frost melts; armour, kit mutations (the Only One's share of the shatter, a longer
  reach), every animation in every view, the HUD, the hit and the death.
- **Settings** — every setting survives saving and loading (on a file of the test's
  own, `GameSettings.path`; the player's cfg is checked unchanged), a missing file
  gives the defaults, old keys carry over, bad values are clamped or ignored, a file
  that does not parse is kept aside; losing the window's focus pauses and caps the
  frame rate, and fades all the sound with «Выключать все звуки в фоне»; the run key
  held, the camera shake turned off, a flash dimmed and the exit without its question
  act (on the test arena's player); the main menu's slider and value row change their setting, a switch's
  knob slides rather than jumps, Q/E switch categories.
- **UI** — the order Esc closes things in the pause menu and the "are you sure?" of
  leaving; the console pauses and leaves the pause it found; the boss bar follows its
  boss's health and phases; `GameMusic`'s muffle, F11, `DisplayOverlay`'s brightness
  and FPS counter; the occlusion outline and the wind streaks.
