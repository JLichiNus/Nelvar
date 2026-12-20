class_name NelvarMenuElement
extends Resource
## One of the four realities shown behind the main menu.
## The background art can be replaced freely; keep breath_points in sync with it.

@export var id: StringName
## Human-readable name of the reality (not shown in the menu at the moment).
@export var title: String
@export var background: Texture2D
## Effect mask, same size as background: R = glints, G = glow, B = sway.
## Optional — without it the landscape is shown static.
@export var fx_mask: Texture2D
## Color added by the mask's glow channel (lava, embers).
@export var glow_color: Color = Color(1.0, 0.55, 0.2)
## Logo glow, highlighted button and wave edge color.
@export var accent: Color = Color.WHITE
## Stylized pixel font of this reality's button in the main menu, and of its slot and its
## Wanderer's name on the card in the Wanderer choice (colours baked in, tools/gen_ui.py);
## null keeps the theme's plain font.
@export var font: Font
## Mouse cursor while this reality is shown; its tip is at NelvarLocationCursor.HOTSPOT.
@export var cursor: Texture2D
@export_group("Location")
## The reality's colours over a location (NelvarLocationUI): the info panel's title and
## the messages' text and outline.
@export var hud_color: Color = Color(0.96, 0.9, 0.72)
@export var message_color: Color = Color(0.94, 0.97, 1.0)
@export var message_outline: Color = Color(0.12, 0.16, 0.22)
@export_group("")
## Living spots of the landscape: x, y in texture UV, z = radius in UV.y units.
## Tuned for tools/gen_menu_backgrounds.py: statue, right tree, pond, far tree.
@export var breath_points: PackedVector3Array

@export_group("Particles")
@export var particle_color: Color = Color.WHITE
## Particle texture size in background texels; particles are aligned along Y to velocity.
@export var particle_size: Vector2i = Vector2i(1, 1)
@export var particle_direction: Vector2 = Vector2.DOWN
@export_range(0.0, 180.0) var particle_spread: float = 20.0
@export var particle_velocity: Vector2 = Vector2(10.0, 30.0)
@export var particle_gravity: Vector2 = Vector2.ZERO
