class_name NelvarShotThreat
extends RefCounted
## Whether an LMB shot (NelvarWindProjectile, the "player_shots" group) is about to hit a
## body, and from which side: the enemies that dodge shots (the Butterfly, the Snowball)
## look ahead with it.
##
## The body is a vertical capsule round `center`: `reach` is its radius plus the margin a
## dodger keeps, `axis` half the length of its straight middle (0: a circle).


## How far to the side (signed, along the shot's left normal) the shot will pass the body
## if it comes within `reach` of it in the next `lookahead` seconds, or NAN.
static func side(shot: NelvarWindProjectile, center: Vector2, reach: float, axis: float,
		lookahead: float) -> float:
	var rel := center - shot.global_position
	var along := rel.dot(shot.direction)
	if along < -reach or along > shot.speed * lookahead + reach:
		return NAN
	var normal := shot.direction.orthogonal()
	var best := INF
	for k in [-1.0, 0.0, 1.0]:
		var offset := (rel + Vector2(0.0, k * axis)).dot(normal)
		if absf(offset) < absf(best):
			best = offset
	return best if absf(best) <= reach else NAN


## Some shot in the tree is about to hit a body at `center`.
static func any(tree: SceneTree, center: Vector2, reach: float, axis: float, lookahead: float) -> bool:
	for node in tree.get_nodes_in_group(&"player_shots"):
		var shot := node as NelvarWindProjectile
		if shot != null and not is_nan(side(shot, center, reach, axis, lookahead)):
			return true
	return false
