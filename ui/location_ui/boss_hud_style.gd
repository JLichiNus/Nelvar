class_name NelvarBossHudStyle
extends Resource
## The colours of a boss's bar and titles (NelvarBossHud.set_style()): the bar's frame and
## track, its name and the phase's line, the diamonds of the phases (NelvarBossPips), the big
## titles. The fill is the boss's own (its phases' colours). Without one the bar keeps the
## colours of its scene (the Void's).

@export_group("Bar")
@export var name_color := Color(0.86, 0.78, 1.0)
@export var hint_color := Color(0.55, 0.5, 0.64)
## The bar's frame, and its flash when the boss is hit.
@export var edge_color := Color(0.5, 0.34, 0.82)
@export var hit_color := Color(0.95, 0.9, 1.0)
## Behind the fill.
@export var track_color := Color(0.03, 0.02, 0.06, 0.9)
## The pale chip catching up with the fill, the sheen gliding over it, the glint at its end.
@export var chip_color := Color(0.92, 0.86, 1.0, 0.85)
@export var sheen_color := Color(1.0, 0.95, 1.0, 0.22)
@export var glint_color := Color(1.0, 0.97, 1.0)

@export_group("Phases")
## Phases to come (outline), the current one (burn, lit), the broken ones and the thread.
@export var pip_dim := Color(0.36, 0.28, 0.5, 0.9)
@export var pip_lit := Color(0.9, 0.84, 1.0)
@export var pip_burn := Color(0.62, 0.4, 1.0)
@export var pip_dark := Color(0.12, 0.08, 0.2, 0.9)

@export_group("Titles")
@export var title_color := Color(0.9, 0.84, 1.0)
@export var title_shadow := Color(0.32, 0.12, 0.7)
@export var subtitle_color := Color(0.62, 0.55, 0.78)
