@abstract
class_name NelvarHopperLanding
extends Resource
## What an elemental hopper (NelvarHopper.landing) leaves where it lands, now and then: a
## puddle of resin, a gust, a blot of lava, a ring of ice spikes. The hopper decides when
## (its own cooldown, the player near, fewer than max_active of the kind alive), puts the
## mark from the start of its windup and calls land() when it comes down.
##
## The resource keeps nothing of one jump: the hopper holds the mark, so one resource
## serves every hopper of the kind.

## The reach of what it leaves; the mark is as wide.
@export var radius: float = 36.0
## Seconds between two landing jumps of one hopper.
@export var cooldown_min: float = 4.0
@export var cooldown_max: float = 7.0
## Only while the player is this near: far hoppers spend nothing on it.
@export var player_range: float = 900.0
## At most this many of the kind alive on the map (in `group`).
@export var max_active: int = 8
## The group what it leaves is in (counted against max_active).
@export var group: StringName = &"hopper_effects"


## There is room for one more (and, for the crater's lava, a crater to make it).
func can_place(hopper: NelvarHopper) -> bool:
	return hopper.get_tree().get_node_count_in_group(group) < max_active


## Still room when it comes down (a mark that is the thing itself, like the crater's
## lava, says true: it is already counted).
func can_land(hopper: NelvarHopper) -> bool:
	return can_place(hopper)


## The mark at `point` (on the ground under where the hopper will land), put into
## hopper.get_parent(); `lead`: seconds until it lands. May return null (the crater draws it).
@abstract func mark(hopper: NelvarHopper, point: Vector2, lead: float) -> Node2D


## The hopper has come down at `point` (the mark is removed by the hopper after this).
@abstract func land(hopper: NelvarHopper, point: Vector2) -> void


## The jump broke off (compression, death) or there is no room left: the mark goes,
## nothing comes.
func cancel(_hopper: NelvarHopper, mark_node: Node2D) -> void:
	var hopper_mark := mark_node as NelvarHopperMark
	if hopper_mark != null:
		hopper_mark.fade_out()
	elif is_instance_valid(mark_node):
		mark_node.queue_free()


## The looks of what it leaves, to be painted ahead (NelvarEnemy.ask_looks()).
func ask_looks() -> void:
	pass


## The mark moves to where the hopper will land after a push or a bounce; false: it stays
## where it was put (the crater's lava comes where it was warned).
func follows() -> bool:
	return true


## The player when it is in play and alive (the "player" group), else null.
static func player_of(node: Node) -> NelvarPlayer:
	var player := node.get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	if player == null or player.is_dead():
		return null
	return player


## The player stands on the ground (not in the air, not falling) within `reach` of `point`.
static func player_on_ground_near(node: Node, point: Vector2, reach: float) -> NelvarPlayer:
	var player := player_of(node)
	if player == null or player.is_airborne() or player.is_falling():
		return null
	if player.global_position.distance_squared_to(point) > reach * reach:
		return null
	return player
