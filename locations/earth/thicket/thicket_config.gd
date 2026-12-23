class_name NelvarThicketConfig
extends Resource
## Generation parameters of the giant forest (developer setting "Запускать игру на
## Земле"). Distances are world units; the forest floor is centred on the origin.
## The player is a beetle here: a trunk is wider than the screen, a grass blade taller
## than the player, an acorn a boulder.

@export_group("Floor")
## Half-size of the forest floor inside the ring of giants.
@export var floor_radius: Vector2 = Vector2(3220.0, 2660.0)
@export_range(0.0, 0.2, 0.01) var floor_wobble: float = 0.07
@export_range(64, 512) var boundary_vertices: int = 256

@export_group("Giants")
## Giants standing inside, besides the one north of the start.
@export var giants: Vector2i = Vector2i(7, 9)
@export var giant_radius: Vector2 = Vector2(220.0, 420.0)
## Smallest ground between the bark of two giants.
@export var giant_gap: float = 700.0
## Giants standing shoulder to shoulder round the floor (none on the south side).
@export var ring_giants: Vector2i = Vector2i(14, 19)
## Seen height of a trunk, in its diameters, and its cap.
@export var trunk_height: Vector2 = Vector2(1.3, 1.8)
@export var trunk_height_cap: float = 1100.0
## The nearest giant north of the start: its centre this far north of the start.
@export var start_giant_distance: Vector2 = Vector2(520.0, 620.0)

@export_group("Clearings and trails")
## Clearings besides the one with the start.
@export var clearings: Vector2i = Vector2i(9, 12)
## Small sunny windows in the crowns besides the clearings (at most).
@export var sun_windows: int = 16
@export var clearing_radius: Vector2 = Vector2(220.0, 420.0)
@export var start_clearing_radius: Vector2 = Vector2(210.0, 250.0)
@export var trail_half_width: Vector2 = Vector2(20.0, 34.0)
## Loops added to the tree of ant trails.
@export var extra_trails: Vector2i = Vector2i(3, 5)
## Free ground kept between any two solid things (more than a hopper is wide).
@export var passage_width: float = 46.0
## Free ground beside a trail, in addition to its half width.
@export var trail_clearance: float = 26.0

@export_group("Ponds")
@export var ponds: Vector2i = Vector2i(2, 3)
@export var pond_radius: Vector2 = Vector2(260.0, 460.0)
@export var lilies_per_pond: Vector2i = Vector2i(4, 7)
@export var lily_radius: Vector2 = Vector2(70.0, 140.0)
@export var rafts_per_pond: Vector2i = Vector2i(3, 6)
@export var raft_length: Vector2 = Vector2(110.0, 240.0)
## Seconds for a raft to go once round its pond.
@export var raft_period: Vector2 = Vector2(60.0, 120.0)

@export_group("Fallen giant")
@export var fallen_length: Vector2 = Vector2(1600.0, 2200.0)
@export var fallen_thickness: Vector2 = Vector2(260.0, 380.0)
@export var tunnel_width: Vector2 = Vector2(120.0, 200.0)
@export var root_plate_width: Vector2 = Vector2(500.0, 700.0)
@export var breaches: Vector2i = Vector2i(1, 3)

@export_group("Hazards")
@export var puffball_groups: Vector2i = Vector2i(10, 16)
@export var puffballs_per_group: Vector2i = Vector2i(2, 5)
@export var puffball_radius: Vector2 = Vector2(24.0, 60.0)
@export var ambers: Vector2i = Vector2i(6, 12)
## Hazards keep this far from the start.
@export var start_clearance: float = 300.0

@export_group("Mushrooms")
## Mushrooms asleep among the puffballs (NelvarMushroom), each in a group of its own.
@export var mushrooms: Vector2i = Vector2i(5, 7)
## The puffball it passes for: its radius.
@export var mushroom_radius: float = 34.0
## From the edge of a puffball of its group.
@export var mushroom_puffball_gap: Vector2 = Vector2(50.0, 110.0)
@export var mushroom_start_clearance: float = 700.0
## Between two Mushrooms (so a group of puffballs has one at most).
@export var mushroom_gap: float = 450.0
## From the Rhino Beetle's lair's spots.
@export var mushroom_lair_gap: float = 300.0

@export_group("Spiders")
## Giants with a spider in the crown and its webs at their feet.
@export var spiders: Vector2i = Vector2i(3, 5)
@export var webs_per_spider: Vector2i = Vector2i(1, 2)
## A web's roots: how far they reach out of the trunk, and the chord between them at the bark.
@export var web_root_length: Vector2 = Vector2(100.0, 150.0)
@export var web_chord: Vector2 = Vector2(120.0, 180.0)
## A web keeps this far from the trails, the water and the start.
@export var web_trail_gap: float = 30.0
@export var web_water_gap: float = 40.0
@export var web_start_clearance: float = 700.0
## Free ground between two webs of one trunk.
@export var web_gap: float = 60.0

@export_group("Mini-boss")
## The Rhino Beetle's lair: at the roots of a giant on the edge of a clearing at least this
## far from the start, this far from any web and the water.
@export var lair_start_distance: float = 1400.0
@export var lair_web_gap: float = 250.0
@export var lair_water_gap: float = 120.0
## Its dig spots out from the bark, and the ground before it kept clear of solid things.
@export var lair_out: float = 70.0
@export var lair_arena: float = 320.0

@export_group("Shed")
## Линька (GDD §3.6): a cicada's cast skin on the bark of an inner giant, its circle on the
## ground before it this far out from the bark. At least this far from the start and from
## the lair's spots (nearer only when nothing fits).
## Share of maps that get a Линька at all (about one in six).
@export_range(0.0, 1.0) var shed_chance: float = 0.175
@export var shed_start_distance: float = 1200.0
@export var shed_lair_distance: float = 800.0
@export var shed_out: float = 60.0
@export var shed_radius: float = 40.0

@export_group("Version Marks")
## Следы версий (GDD §3.7): one mark of each version (four) at the giants' roots and on the
## far clearings, at least this far from the start and from each other and the lair's spots
## (3/4 and then half of it when four do not fit).
@export var mark_start_distance: float = 1200.0
@export var mark_apart: float = 1000.0
@export var mark_radius: float = 40.0
## A mark at a giant's roots: its circle this far out below the bark.
@export var mark_out: float = 110.0

@export_group("Nests")
## Гнёзда (GDD §3.8): this many on a map, the kinds in turn (the ants' hill by a node of
## their trails, the Whistlers' bubbles on the bark), at least nest_start_distance from the
## start, nest_lair_distance from the lair's spots, nest_apart from each other,
## nest_same_apart from one of the same kind and nest_gap from the Version Marks and Линька (3/4 and then half of all these when none fits).
@export var nests: Vector2i = Vector2i(3, 4)
@export var nest_start_distance: float = 1000.0
@export var nest_lair_distance: float = 800.0
@export var nest_apart: float = 800.0
@export var nest_same_apart: float = 1800.0
@export var nest_gap: float = 400.0
## Their bodies' radii (world units).
@export var anthill_radius: float = 84.0
@export var bubbles_radius: float = 52.0

@export_group("Cache")
## Тайник (GDD §3.9, «Цепочка дождевиков»): the hollow of an inner giant, reached from the
## fly agaric that the sleeping bud at its south foot grows into once a cloud of the chain
## of old puffballs on the ground before it covers it. Share of maps that have one (about
## one in ten), rolled on a stream of its own.
@export_range(0.0, 1.0) var cache_chance: float = 0.1
## The bud at least this far from the start.
@export var cache_start_distance: float = 1500.0
## The bud this far out below the bark; the hollow this high up the trunk over it.
@export var bud_out: float = 50.0
@export var hollow_height: float = 300.0
## The chain: this many places from the bud out (the farthest is the fuse), this far apart;
## an old puffball's cloud pops another this near (centres). A gap the chain does not cross
## (two places that are not neighbours) is at least chain_gap.
@export var chain_links: Vector2i = Vector2i(6, 7)
@export var chain_step: Vector2 = Vector2(110.0, 125.0)
@export var chain_reach: float = 150.0
@export var chain_gap: float = 172.0
## This many loose ones (the first of the chain and more, never three side by side, never
## the fuse); they lie this far from their places, where they can be rolled straight back.
@export var chain_loose: Vector2i = Vector2i(3, 5)
@export var loose_shift: Vector2 = Vector2(200.0, 350.0)
## Rooted ones off the chain, a dead end to one side.
@export var chain_spurs: Vector2i = Vector2i(1, 2)
@export var old_puffball_radius: Vector2 = Vector2(46.0, 54.0)
## The map's own puffballs keep this far from the bud and the old ones; the Mushrooms this
## far.
@export var cache_puffball_gap: float = 400.0
@export var cache_mushroom_gap: float = 450.0

@export_group("Things")
@export var acorns: Vector2i = Vector2i(40, 70)
@export var mushroom_groups: Vector2i = Vector2i(12, 24)
@export var grass_clumps: Vector2i = Vector2i(120, 180)
@export var clovers: Vector2i = Vector2i(30, 50)
@export var flowers: Vector2i = Vector2i(12, 20)
@export var leaves: Vector2i = Vector2i(80, 120)
@export var twigs: Vector2i = Vector2i(6, 12)
@export var shells: Vector2i = Vector2i(4, 8)
@export var feathers: Vector2i = Vector2i(2, 6)
@export var dew_drops: Vector2i = Vector2i(60, 100)
@export var statues: Vector2i = Vector2i(3, 5)
@export var bones: Vector2i = Vector2i(12, 20)
@export var rocks: Vector2i = Vector2i(4, 10)
@export var reeds_per_pond: Vector2i = Vector2i(5, 8)


func validation_error() -> String:
	if floor_radius.x < 1400.0 or floor_radius.y < 1200.0:
		return "The forest floor is too small."
	if giant_radius.x < 120.0 or giant_radius.y < giant_radius.x:
		return "Invalid giant radius."
	if trail_half_width.x < 12.0 or trail_half_width.y < trail_half_width.x:
		return "Invalid trail width."
	if passage_width < NelvarPlayer.BODY_RADIUS * 2.0 + 4.0:
		return "Passages are narrower than the player."
	if pond_radius.x < 160.0 or pond_radius.y < pond_radius.x:
		return "Invalid pond radius."
	if boundary_vertices < 64:
		return "Invalid boundary resolution."
	return ""
