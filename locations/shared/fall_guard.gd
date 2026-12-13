class_name NelvarFallGuard
extends RefCounted
## Falls off a map's ground: the islands' clouds, the Void, the thicket's water,
## the crater's lava, the ice's crevasses and water. The map only says, each physics frame,
## whether something holds the player here and whether the spot is safe to come back to
## (update()); a step over nothing holds for a moment (the coyote time: narrow gaps are
## crossed at a run), then the map calls fall(): the player goes down, comes back where
## they last stood safely, hurt (unless their falls_hurt is off: Air's Невесомость), and the
## first fall with a given hint says it.

var player: NelvarPlayer
## Whose tree times the fall and whose say() shows the hints.
var host: NelvarLocation
## Seconds over nothing before the fall (update() may be given another).
var coyote_time: float
## Seconds the player takes to go down, then how long they stay gone before coming back.
var fall_time: float
var rise_delay: float
## Where the player last stood safely (update() keeps it, a map may set it).
var safe_position := Vector2.ZERO
## Where a fall brings the player back, if not safe_position (a drifting floe: () -> Vector2).
var spot := Callable()
## True from a fall until the player is back on their feet.
var falling := false
## Falls so far.
var falls := 0

var _over_time := 0.0
var _hinted := {}


func _init(the_host: NelvarLocation, the_player: NelvarPlayer, coyote: float, fall_seconds: float,
		rise_seconds := 0.3) -> void:
	host = the_host
	player = the_player
	coyote_time = coyote
	fall_time = fall_seconds
	rise_delay = rise_seconds


## Falling, or dead: there is nothing to guard this frame.
func is_down() -> bool:
	return falling or player.is_falling() or player.health <= 0.0


## One physics frame of the player's footing. `supported`: something holds them here (the
## ground, or flight); `firm`: the spot is safe to come back to. True once they have been
## over nothing longer than `coyote` (coyote_time if negative): the map then calls fall().
func update(delta: float, supported: bool, firm: bool, coyote := -1.0) -> bool:
	if supported:
		_over_time = 0.0
		if firm:
			safe_position = player.global_position
		return false
	_over_time += delta
	if _over_time <= (coyote if coyote >= 0.0 else coyote_time):
		return false
	_over_time = 0.0
	return true


## The player goes down (body fading to `tint`) and comes back where they last stood
## safely, `damage` worse for it; then `hint` is said, if it has not been yet. True once
## they are back (false if the player was freed meanwhile).
func fall(tint: Color, damage: float, hint := "") -> bool:
	falling = true
	falls += 1
	_over_time = 0.0
	player.fall_into_abyss(fall_time, tint)
	# The host's own tween, not a SceneTreeTimer: if the map is left meanwhile, the tween
	# goes with it and neither this nor the map's await resumes on a freed map.
	var wait := host.create_tween()
	wait.tween_interval(fall_time + rise_delay)
	await wait.finished
	falling = false
	if not is_instance_valid(host) or not is_instance_valid(player):
		return false
	player.recover_at(spot.call() if spot.is_valid() else safe_position)
	if player.falls_hurt:
		# Past the invulnerability of the hit that threw them off (a Butterfly's flap): it
		# does not run down while they fall.
		player.take_damage(damage, Vector2.INF, true)
	if not hint.is_empty() and not _hinted.has(hint):
		_hinted[hint] = true
		host.say(hint)
	return true
