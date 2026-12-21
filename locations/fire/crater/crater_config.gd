class_name NelvarCraterConfig
extends Resource
## Generation parameters of the volcano (developer setting "Запускать игру в Огне").
## Distances are world units; the crater is centred on the origin.

@export_group("Lake")
## Half-size of the lava lake that fills the crater almost to its brim.
@export var lake_radius: Vector2 = Vector2(1960.0, 1840.0)
## Relative depth of the slow bends of its shore.
@export_range(0.0, 0.1, 0.005) var lake_wobble: float = 0.035
@export_range(64, 512) var shore_vertices: int = 256

@export_group("Rim")
## Width of the ring of rock between the lake and the summit's edge: room to run and
## fight all the way round, still a ring round a far larger lake.
@export var rim_width: Vector2 = Vector2(400.0, 500.0)
## Nowhere narrower than this.
@export var rim_min: float = 340.0
## Broad places where the edge bulges outwards: room to fight. The spawn is on the
## southern one.
@export var terraces: Vector2i = Vector2i(2, 4)
## How far a terrace pushes the edge out, and its angular half-width (radians).
@export var terrace_bulge: Vector2 = Vector2(200.0, 280.0)
@export var terrace_spread: Vector2 = Vector2(0.16, 0.24)
## Open ground round the spawn.
@export var spawn_clearance: float = 150.0

@export_group("Capes and the vent")
## Tongues of rock reaching into the lake.
@export var capes: Vector2i = Vector2i(3, 5)
@export var cape_half_width: Vector2 = Vector2(70.0, 100.0)
## How far a cape reaches from the shore.
@export var cape_length: Vector2 = Vector2(150.0, 320.0)
## The vent in the middle of the lake.
@export var vent_radius: Vector2 = Vector2(64.0, 84.0)
## Patches where the lava boils brighter.
@export var boils: Vector2i = Vector2i(3, 5)

@export_group("Magma crust")
## Broad floes: the lake is shared out between places scattered over it, the bigger
## ones taking more, along winding lines; they are the ground to fight on and never
## sink. Each place keeps this far (drawn per place) from the others, roughly.
@export var isle_reach: Vector2 = Vector2(320.0, 480.0)
## The channel of lava between two broad floes: down to channel.x (a step) at its fords,
## at least one between any two neighbours, up to channel.y elsewhere.
@export var channel: Vector2 = Vector2(22.0, 150.0)
## How far the lines between the broad floes wander from straight.
@export var isle_wander: float = 100.0
## Open lava between the broad floes and the shore: from shore_ring.x (a step) at the
## shore's fords, `shore_fords` of them, to shore_ring.y.
@export var shore_ring: Vector2 = Vector2(12.0, 360.0)
@export var shore_fords: Vector2i = Vector2i(4, 6)
## Small floes: stepping stones in the open lava where the ring along the shore is wide and
## in the pools between the broad floes, each a step from the shore or from a floe; a
## bound on how many.
@export var stones: Vector2i = Vector2i(18, 30)
## A stone's radius before the bends.
@export var floe_radius: Vector2 = Vector2(48.0, 120.0)
## Lava between a stone and the floe it grew from (or the shore): a step.
@export var floe_gap: Vector2 = Vector2(16.0, 26.0)
## The swell they all sway on: reach on each axis (small: a floe at the shore stays
## within a run of it) and seconds of one sway.
@export var floe_drift: Vector2 = Vector2(6.0, 10.0)
@export var floe_period: Vector2 = Vector2(50.0, 100.0)
## Length of the swell's wave: far longer than a floe, so neighbours sway together.
@export var floe_swell: float = 7000.0
## Open lava kept round the vent.
@export var vent_moat: float = 140.0
## Share of the stones that sink by themselves now and then (more of the small ones):
## seconds between, and how long they stay under. They warn first: their seams flare.
@export_range(0.0, 0.8, 0.05) var sinking_share: float = 0.45
@export var sink_period: Vector2 = Vector2(30.0, 55.0)
@export var sink_time: Vector2 = Vector2(5.0, 8.0)

@export_group("Geysers")
@export var geysers: Vector2i = Vector2i(7, 10)
## Of them at the capes, as springboards out over the floes.
@export var cape_geysers: int = 2
@export var geyser_radius: Vector2 = Vector2(16.0, 22.0)
@export var geyser_period: Vector2 = Vector2(10.0, 16.0)
@export var geyser_spacing: float = 250.0

@export_group("Shed")
## Линька (GDD §3.6): an empty stone husk in a drift of cooled ash on the rim, its circle on
## the ground before it (on screen: below) this far out from the husk's foot. At least this far
## from the start and from where the Fire Giant lies (nearer only when nothing fits).
## Share of maps that get a Линька at all (about one in six).
@export_range(0.0, 1.0) var shed_chance: float = 0.175
@export var shed_start_distance: float = 1200.0
@export var shed_lair_distance: float = 800.0
@export var shed_out: float = 70.0
@export var shed_radius: float = 40.0

@export_group("Version Marks")
## Следы версий (GDD §3.7): one mark of each version (four) out on the capes and on the
## terraces, else on the rim, at least this far from the start and from each other and
## where the Fire Giant lies (3/4 and then half of it when four do not fit).
@export var mark_start_distance: float = 1200.0
@export var mark_apart: float = 1000.0
@export var mark_radius: float = 40.0

@export_group("Nests")
## Гнёзда (GDD §3.8, NelvarNestPlaces: how many and how far): the Pterodactyls' snag on the
## rock and the Fire Sharks' clutch in the lava by the shore; their bodies' radii.
@export var snag_nest_radius: float = 28.0
@export var clutch_radius: float = 44.0

@export_group("Cache")
## Тайник (GDD §3.9): on about one map in ten lava bubbles — humps of cooled crust by the lava on
## the rim's shore, all alike at a glance; one hides Тайник (the Источник, the fruit under a
## living tree, and two Линьки), the rest are empty. A bubble's crust opens to the Fire Shark's
## fire only: its spit on the two far seams, its lunge into the seam by the lava.
@export_range(0.0, 1.0) var cache_chance: float = 0.1
## A bubble's radius (its outline wobbles round it by bubble_wobble of it) and how high its
## hump stands.
@export var bubble_radius: Vector2 = Vector2(162.0, 172.0)
@export_range(0.0, 0.08) var bubble_wobble: float = 0.035
@export var bubble_height: float = 54.0
## The empty bubbles beside the real one: as many as fit of this many, never fewer than
## the least (else no Тайник).
@export var false_bubbles: Vector2i = Vector2i(3, 4)
@export var false_bubbles_least: int = 2
## No two bubbles nearer than this; the real one no nearer than this to the start.
@export var bubble_apart: float = 600.0
@export var cache_start_distance: float = 1500.0
## The old Fire Shark that keeps to the bubbles: the Wanderer this near a bubble's middle draws
## it there; it keeps this near the bubble; down at no health, it comes back this much later.
@export var keeper_call: float = 650.0
@export var keeper_leash: float = 400.0
@export var keeper_away: float = 10.0
## The fruit under the living tree where the Wanderer heals (its radius).
@export var fruit_radius: float = 60.0

@export_group("Things")
## Roads of cooled lava: the ring along the rim and spurs to the capes and terraces.
@export var flow_half_width: Vector2 = Vector2(14.0, 20.0)
## Fumarole fields with smoke banks over them, and vents in each.
@export var vent_fields: Vector2i = Vector2i(2, 3)
@export var vents_per_field: Vector2i = Vector2i(2, 3)
@export var rocks: Vector2i = Vector2i(30, 42)
@export var crystal_clusters: Vector2i = Vector2i(9, 13)
@export var snags: Vector2i = Vector2i(6, 10)
## A burnt tree or two: almost nothing grows up here.
@export var trees: Vector2i = Vector2i(0, 2)
@export var ember_grass: Vector2i = Vector2i(32, 46)
@export var ash_flowers: Vector2i = Vector2i(16, 24)
@export var shrubs: Vector2i = Vector2i(10, 15)
## Free ground kept between any two solid things, and between them and any edge.
@export var passage_width: float = 46.0
## Free ground beside a road, in addition to its half width.
@export var path_clearance: float = 20.0


func validation_error() -> String:
	if lake_radius.x < 1200.0 or lake_radius.y < 1200.0:
		return "The lake is too small."
	if rim_width.x < rim_min or rim_width.y < rim_width.x or rim_min < 160.0:
		return "Invalid rim width."
	if floe_radius.x < NelvarPlayer.BODY_RADIUS * 3.0 or floe_period.x < 20.0 or floe_swell < 3000.0:
		return "Invalid floes."
	if floe_gap.x < 12.0 or floe_gap.y > 30.0 or floe_gap.y < floe_gap.x:
		return "Floes must stay a step apart."
	if isle_reach.x < 200.0 or isle_reach.y < isle_reach.x or stones.y < stones.x:
		return "Invalid broad floes or stones."
	# The fords stay a step however the swell moves the floes, and never close.
	if channel.x < 20.0 or channel.x > 30.0 or channel.y < channel.x:
		return "Channels between the broad floes must be a step at their fords."
	if shore_ring.x < 10.0 or shore_ring.x > 16.0 or shore_ring.y < shore_ring.x or shore_fords.x < 2:
		return "The broad floes must come a step from the shore at its fords."
	if capes.x < 1 or capes.y < capes.x:
		return "Invalid cape count."
	if cape_length.x < 60.0 or cape_length.y < cape_length.x:
		return "Invalid cape length."
	if sink_period.x < sink_time.y + 10.0:
		return "Sinking floes must stay up longer than under."
	if passage_width < NelvarPlayer.BODY_RADIUS * 2.0 + 4.0:
		return "Passages are narrower than the player."
	return ""
