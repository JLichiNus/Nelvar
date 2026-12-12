class_name NelvarAnt
extends NelvarEnemy
## Муравьи: a column of 4–6 ants, each nearly as big as the player and weak on its own (a
## shot or two). Together they are the earth's own hunters:
##
## - The trail. The column's leader goes for the player, round the trunks and roots, and
##   lays a trail of pheromone (NelvarAntTrail); the rest walk it point by point, one
##   behind another. When the leader is gone, the first to reach the trail's end leads.
## - The bite. Close to the player an ant leaves the trail for them. It stops, rears up —
##   the front of its body high, mandibles wide (the silhouette changes, and it rattles) —
##   and bites a moment later: a little damage to whoever is still within reach. A step
##   away is enough.
## - The push. A wave scatters the column and smudges the trail where it hits: the pushed
##   ants run about on the spot, then sniff wider and wider for a trail; one that finds
##   none starts its own, and those near it fall in. Compression only stops a bite.
## - Rage. An ant of a trail squashed underfoot (NelvarAnts, NelvarThicketMain) enrages
##   every ant on the map (enrage_all()): for a while they are redder, faster, rush the
##   player from far off, bite sooner and harder, and a scattered one hardly stops.
##
## - The soldier. On a late map (is_late()) the ant that heads a column (gather(), or one
##   that comes alone) is a soldier (soldier_*): bigger, a big head and dark mandibles,
##   tougher. It rears longer and rattles louder, the arc of its bite lit on the ground
##   under it, and its bite grips: the player cannot walk for a moment but may still
##   attack. A push or compression lets go. Killed, it hands the lead on as any leader does.
##
## One ant counts as a third of a kill (kill_share in the scene).

## Art canvas in texels. ORIGIN, the node's origin on it, is on the ground under the
## thorax (the y-sort and the collider); PIVOT is the body's middle (the death flip).
const CANVAS := Vector2i(30, 22)
const ORIGIN := Vector2(15.0, 20.0)
const PIVOT := Vector2(15.0, 13.0)
const GROUND_ROW := 19
## Angles tried, in turn, to get round a trunk when leading (radians).
const STEER_ANGLES: Array[float] = [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3]
## Off the trail, the ants of a column close round the player from these sides (radians
## from where each came from, by its place in the column), not one on top of another.
const SLOTS: Array[float] = [0.0, 0.9, -0.9, 1.8, -1.8, 2.7]

enum State { MARCH, LOST, REAR, BITE, RECOVER }
enum Pose { WALK_0, WALK_1, WALK_2, WALK_3, REAR, BITE }

@export_category("March")
## The leader's pace (a walking player outpaces it); the others catch up a little faster.
@export var lead_speed: float = 165.0
@export var follow_speed: float = 200.0
@export var acceleration: float = 1100.0
## Kept to the ant ahead on the trail.
@export var spacing: float = 60.0
## Ants closer than this push each other apart.
@export var separation_radius: float = 44.0
## A trail point this close counts as reached.
@export var arrive_distance: float = 10.0
## Stuck this long on the trail, a follower has lost it.
@export var stuck_time: float = 1.5

@export_category("Bite")
## Closer than this to the player (with nothing between), it leaves the trail for them.
@export var swarm_range: float = 110.0
## It rears up this close and bites whoever is still within bite_hit when it comes down.
@export var bite_reach: float = 46.0
@export var bite_hit: float = 58.0
@export var bite_damage: float = 6.0
@export var rear_time: float = 0.45
@export var bite_time: float = 0.14
@export var recover_time: float = 0.5
@export var bite_cooldown: float = 0.9
@export var lunge_speed: float = 150.0

@export_category("Lost")
## Running about on the spot after a push, before it sniffs.
@export var lost_time := Vector2(1.2, 2.0)
@export var lost_speed: float = 120.0
## It sniffs from the near to the far radius over search_time; then it starts its own trail.
@export var sniff_range := Vector2(50.0, 170.0)
@export var search_time: float = 2.5
## A push rubs out the trail this far round the ant.
@export var smudge_radius: float = 56.0

@export_category("Rage")
## Its pace and its bite's damage are multiplied by these while enraged.
@export var rage_speed: float = 1.7
@export var rage_damage: float = 2.5
## Enraged, it leaves the trail for the player from this far (with nothing between).
@export var rage_swarm_range: float = 420.0
@export var rage_rear_time: float = 0.25
@export var rage_bite_cooldown: float = 0.45
## Scattered while enraged, it runs about only this long before it goes on.
@export var rage_lost_time: float = 0.3
@export var rage_tint := Color(1.0, 0.55, 0.5)

@export_category("Soldier (late maps)")
@export var soldier_health: float = 160.0
## The look is this much bigger.
@export var soldier_scale: float = 1.25
## It rears this long (rear_time for the others)…
@export var soldier_rear_time: float = 0.7
## …and its bite holds the player still (they may still attack) this long.
@export var soldier_grip_time: float = 0.6
@export var soldier_mandible_color := Color("0d0503")
## The arc of its bite on the ground while it rears.
@export var bite_arc_color := Color(1.0, 0.82, 0.55, 0.55)

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var outline_color := Color("1c0b07")
@export var shade_color := Color("7a2914")
@export var base_color := Color("b8451d")
@export var light_color := Color("ea8040")
@export var gaster_shade := Color("3a1910")
@export var gaster_base := Color("5e2a18")
@export var gaster_light := Color("94502e")
@export var eye_color := Color("0d0504")
@export var eye_shine := Color("ffe6c4")
@export var leg_color := Color("4a1c0f")
@export var leg_far_color := Color("2a110a")
@export var mandible_color := Color("2b1109")
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.33)
## Distance between steps (one frame of the gait).
@export var step_length: float = 9.0

@export_category("Sound")
@export var rear_stream: AudioStream
@export var bite_stream: AudioStream

## Every ant in the tree: the band _separation() keeps apart.
static var _band: Array[NelvarAnt] = []

## The trail it walks or lays (null while lost) and the number of the point it has reached.
var trail: NelvarAntTrail
var trail_index := 0

var _state := State.MARCH
var _state_time := 0.0
var _bite_left := 0.0
var _move_velocity := Vector2.ZERO
var _bite_dir := Vector2.RIGHT
var _facing := 1.0
## Off the trail, going for the player, to its own side of them.
var _swarming := false
var _slot_angle := 0.0
## The side it goes round an obstacle when leading.
var _side := 1.0
var _stuck := 0.0
var _lost_at := Vector2.ZERO
var _search := 0.0
var _wander_dir := Vector2.RIGHT
var _wander_left := 0.0
var _sniff_left := 0.0
var _step_distance := 0.0
var _walk_frame := 0
var _anim_time := 0.0
var _pose := -1
## How long it stays enraged (enrage()).
var _rage_left := 0.0
## A soldier (make_soldier()).
var _soldier := false
## Seconds its bite still holds the player.
var _grip_left := 0.0

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var body: Sprite2D = $Visual/Body
@onready var rear_sound: AudioStreamPlayer2D = $RearSound


func _ready() -> void:
	super()
	_side = 1.0 if randf() < 0.5 else -1.0
	body.scale = Vector2.ONE * pixel_size
	body.offset = Vector2(CANVAS) * 0.5 - PIVOT
	visual.position = Vector2(0.0, (PIVOT.y - ORIGIN.y) * pixel_size)
	shadow_sprite.texture = NelvarAntArt.shadow(self)
	shadow_sprite.scale = Vector2.ONE * pixel_size
	shadow.position = Vector2(0.0, -pixel_size)
	rear_sound.stream = rear_stream
	_seek_player()
	_set_pose(Pose.WALK_0)
	# Not gathered into a column by whoever brought it: a column of its own, which it heads.
	_start_trail.call_deferred(true)


func _enter_tree() -> void:
	_band.append(self)


func _exit_tree() -> void:
	_band.erase(self)
	_leave_trail()


## The ants that came with it (itself first, nearest the player): one column on one trail,
## laid from the last of them to the first, which leads.
func gather(group: Array[NelvarEnemy]) -> void:
	var ants: Array[NelvarAnt] = []
	for enemy in group:
		var ant := enemy as NelvarAnt
		if ant != null and not ant.is_dead():
			ants.append(ant)
	if ants.is_empty():
		return
	var column := _new_trail()
	for i in range(ants.size() - 1, -1, -1):
		var from := ants[i].global_position
		var to := ants[i - 1].global_position if i > 0 else from
		var steps := maxi(ceili(from.distance_to(to) / NelvarAntTrail.STEP), 1)
		column.lay(from)
		ants[i]._leave_trail()
		ants[i]._take_trail(column, column.last_index())
		for k in range(1, steps):
			column.lay(from.lerp(to, float(k) / steps))
	column.lay(ants[0].global_position)
	column.leader = ants[0]
	ants[0].trail_index = column.last_index()
	if ants[0].is_late():
		ants[0].make_soldier()


## The column's head on a late map: tougher, bigger, a longer rear and a bite that grips.
func make_soldier() -> void:
	if _soldier or is_dead():
		return
	_soldier = true
	max_health = soldier_health
	health = soldier_health
	_pose = -1
	_set_pose(Pose.WALK_0)


func is_soldier() -> bool:
	return _soldier


# --- what attacks do to it (NelvarEnemy) ---------------------------------------

func _on_hurt() -> void:
	_kick(Vector2(-0.12, 0.14))


# A push scatters the column and smudges the trail where it was.
func _on_knockback() -> void:
	_grip_left = 0.0
	NelvarAntTrail.smudge_all(global_position, smudge_radius)
	_lose()


# R compression: held still; a bite it was in is lost, and a grip lets go.
func _on_hold() -> void:
	_grip_left = 0.0
	if _state == State.REAR or _state == State.BITE:
		_fade_out(rear_sound, 0.06)
		_enter(State.RECOVER, recover_time)
	_move_velocity = Vector2.ZERO


func is_rearing() -> bool:
	return _state == State.REAR and not is_dead()


func is_lost() -> bool:
	return _state == State.LOST and not is_dead()


func is_leading() -> bool:
	return trail != null and trail.leader == self and _state != State.LOST


# --- rage ------------------------------------------------------------------------------

## Every living ant on the map is enraged for `time` (the longer of it and what is left).
static func enrage_all(time: float) -> void:
	for ant in _band:
		ant.enrage(time)


func enrage(time: float) -> void:
	if is_dead():
		return
	_rage_left = maxf(_rage_left, time)


func is_enraged() -> bool:
	return _rage_left > 0.0 and not is_dead()


func _lead_speed() -> float:
	return lead_speed * (rage_speed if is_enraged() else 1.0)


func _follow_speed() -> float:
	return follow_speed * (rage_speed if is_enraged() else 1.0)


# --- every frame ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()
	_rage_left -= delta
	if _grip_left > 0.0:
		_grip_left -= delta
		if _player_alive() and _player.has_method("slow_down"):
			_player.call("slow_down", 0.0)
	if _hold_left > 0.0:
		_move_velocity = Vector2.ZERO
		if _count_hold(delta):
			_kick(Vector2(-0.1, 0.12))
	else:
		_state_time -= delta
		_bite_left -= delta
		match _state:
			State.MARCH:
				_march(delta)
			State.LOST:
				_wander(delta)
			State.REAR:
				_move_velocity = _move_velocity.move_toward(Vector2.ZERO, acceleration * 2.0 * delta)
				if _state_time <= 0.0:
					_bite()
			State.BITE:
				_move_velocity = _bite_dir * lunge_speed
				if _state_time <= 0.0:
					_enter(State.RECOVER, recover_time)
			State.RECOVER:
				_move_velocity = _move_velocity.move_toward(Vector2.ZERO, acceleration * delta)
				if _state_time <= 0.0:
					_back_to_march()
	velocity = _move_velocity + _knockback_velocity
	move_and_slide()
	_settle_knockback(delta)
	if trail != null and trail.leader == self and _state != State.LOST:
		trail.lay(global_position)
		trail_index = trail.last_index()
	_count_steps(delta)


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_spring(delta, 180.0, 12.0)
	var pose := Pose.WALK_0
	var shake := 0.0
	match _state:
		State.REAR:
			pose = Pose.REAR
			# A quiver as it rises.
			if _state_time > rear_time * 0.4:
				shake = 1.0 if int(_anim_time * 30.0) % 2 == 0 else -1.0
		State.BITE:
			pose = Pose.BITE
		_:
			if velocity.length() > 25.0:
				pose = [Pose.WALK_0, Pose.WALK_1, Pose.WALK_2, Pose.WALK_3][_walk_frame]
	if _hold_left > 0.0:
		shake = 1.0 if int(_anim_time * 25.0) % 2 == 0 else -1.0
	_set_pose(pose)
	body.self_modulate = rage_tint if is_enraged() else Color.WHITE
	var size := soldier_scale if _soldier else 1.0
	visual.position = Vector2(shake * pixel_size, (PIVOT.y - ORIGIN.y) * pixel_size * size)
	visual.scale = Vector2(_facing, 1.0) * (Vector2.ONE + _pulse) * _appear * size
	shadow.scale = Vector2.ONE * _appear * size
	if _soldier:
		queue_redraw()


func _enter(state: State, time: float = 0.0) -> void:
	_state = state
	_state_time = time


# --- the trail ----------------------------------------------------------------------

func _march(delta: float) -> void:
	if trail == null:
		_lose()
		return
	if not _player_alive():
		_move_velocity = _move_velocity.move_toward(Vector2.ZERO, acceleration * delta)
		return
	var to_player := _player.global_position - global_position
	var distance := to_player.length()
	var reach := rage_swarm_range if is_enraged() else swarm_range
	var near := distance < reach and not test_move(global_transform, to_player * 0.9)
	if _swarming and not near:
		# The player got away: back onto the trail near its newest point, or lost.
		_swarming = false
		var found := trail.find(global_position, sniff_range.y)
		if found < 0:
			_lose()
			return
		trail_index = found
	if near and not _swarming:
		var place := maxi(trail.members.find(self), 0) % SLOTS.size()
		_slot_angle = (-to_player).angle() + SLOTS[place]
	_swarming = near
	if trail.leader != self and trail.leaderless() and trail_index >= trail.last_index():
		trail.leader = self
	var wanted := Vector2.ZERO
	if near:
		if distance < bite_reach and _bite_left <= 0.0 and not _player_airborne():
			_start_rear(to_player)
			return
		var slot := _player.global_position + Vector2.from_angle(_slot_angle) * bite_reach * 0.8
		var to_slot := slot - global_position
		if to_slot.length() > 8.0:
			wanted = to_slot.normalized() * (_lead_speed() if trail.leader == self else _follow_speed())
	elif trail.leader == self:
		wanted = _steer(to_player / maxf(distance, 0.01)) * _lead_speed()
	else:
		wanted = _follow()
		if _state != State.MARCH:
			return
	wanted = (wanted + _separation() * _follow_speed()).limit_length(_follow_speed())
	_move_velocity = _move_velocity.move_toward(wanted, acceleration * delta)
	if absf(_move_velocity.x) > 15.0:
		_facing = signf(_move_velocity.x)
	_check_stuck(delta, wanted)


## The way along the trail: to the next point, slowing behind the ant ahead.
func _follow() -> Vector2:
	var guard := 0
	while trail.has_point(trail_index + 1) and guard < 8:
		var next := trail.point(trail_index + 1)
		var skip := trail.has_point(trail_index + 2) \
			and global_position.distance_to(trail.point(trail_index + 2)) < global_position.distance_to(next)
		if global_position.distance_to(next) > arrive_distance and not skip:
			break
		trail_index += 1
		guard += 1
	if not trail.has_point(trail_index + 1):
		if trail_index + 1 <= trail.last_index():
			# A gap: the trail is smudged here.
			_lose()
		return Vector2.ZERO
	var speed := _follow_speed()
	var ahead := INF
	for other in trail.members:
		if other != self and other.trail_index > trail_index and not other._swarming:
			ahead = minf(ahead, global_position.distance_to(other.global_position))
	if ahead < spacing:
		speed *= clampf((ahead - spacing * 0.6) / (spacing * 0.4), 0.0, 1.0)
	return global_position.direction_to(trail.point(trail_index + 1)) * speed


## A follower held up on the trail has lost it; a leader tries the other side.
func _check_stuck(delta: float, wanted: Vector2) -> void:
	if wanted.length() < 40.0 or velocity.length() > wanted.length() * 0.3:
		_stuck = 0.0
		return
	_stuck += delta
	if trail.leader == self and _stuck > 0.5:
		_side = -_side
		_stuck = 0.0
	elif trail.leader != self and _stuck > stuck_time:
		_lose()


func _steer(direction: Vector2) -> Vector2:
	for angle in STEER_ANGLES:
		var candidate := direction.rotated(angle * _side)
		if test_move(global_transform, candidate * 22.0):
			continue
		if ground != null and not ground.is_walkable(global_position + candidate * 36.0):
			continue
		return candidate
	return direction


## Ants keep a little apart, so a column reads as ants, not a heap.
func _separation() -> Vector2:
	var push := Vector2.ZERO
	var at := global_position
	var reach := separation_radius * separation_radius
	for other in _band:
		if other == self or other.is_dead():
			continue
		var away := at - other.global_position
		var distance_squared := away.length_squared()
		if distance_squared > 0.0001 and distance_squared < reach:
			var distance := sqrt(distance_squared)
			push += away / distance * (1.0 - distance / separation_radius)
	return push


func _new_trail() -> NelvarAntTrail:
	var column := NelvarAntTrail.new()
	var parent := get_parent()
	if parent != null:
		parent.add_child(column)
	return column


func _take_trail(column: NelvarAntTrail, index: int) -> void:
	trail = column
	trail_index = maxi(index, column.first_index())
	column.join(self)


func _leave_trail() -> void:
	if trail != null and is_instance_valid(trail):
		trail.leave(self)
	trail = null


## A trail of its own, which it leads. `heading`: it came alone (not gathered into a
## column): on a late map it is the soldier of its column of one.
func _start_trail(heading: bool = false) -> void:
	if is_dead() or trail != null or not is_inside_tree():
		return
	if heading and is_late():
		make_soldier()
	var column := _new_trail()
	column.lay(global_position)
	_take_trail(column, column.last_index())
	column.leader = self
	_swarming = false
	_enter(State.MARCH)


func _back_to_march() -> void:
	_enter(State.MARCH)
	if trail == null:
		_lose()


# --- lost ----------------------------------------------------------------------------

func _lose() -> void:
	_leave_trail()
	_fade_out(rear_sound, 0.06)
	_swarming = false
	_stuck = 0.0
	_lost_at = global_position
	_search = 0.0
	_sniff_left = 0.0
	_wander_left = 0.0
	_enter(State.LOST, rage_lost_time if is_enraged() else randf_range(lost_time.x, lost_time.y))


## Running about on the spot; after a while sniffing wider and wider for a trail. None
## found by search_time: it starts its own.
func _wander(delta: float) -> void:
	_wander_left -= delta
	if _wander_left <= 0.0:
		_wander_left = randf_range(0.18, 0.35)
		_wander_dir = Vector2.from_angle(randf() * TAU)
		var back := _lost_at - global_position
		if back.length() > 30.0:
			_wander_dir = (_wander_dir + back.normalized() * 1.2).normalized()
	_move_velocity = _move_velocity.move_toward(_wander_dir * lost_speed, acceleration * 1.5 * delta)
	if absf(_move_velocity.x) > 15.0:
		_facing = signf(_move_velocity.x)
	if _state_time > 0.0 or not _player_alive():
		return
	if is_enraged():
		# No sniffing about: it makes for the player on a trail of its own.
		_start_trail()
		return
	_search += delta
	_sniff_left -= delta
	if _sniff_left > 0.0:
		return
	_sniff_left = 0.15
	var radius := lerpf(sniff_range.x, sniff_range.y, clampf(_search / search_time, 0.0, 1.0))
	var found := NelvarAntTrail.nearest(global_position, radius)
	if found != null:
		_take_trail(found, found.find(global_position, radius) - 1)
		_enter(State.MARCH)
	elif _search >= search_time:
		_start_trail()


# --- the bite --------------------------------------------------------------------------

func _start_rear(to_player: Vector2) -> void:
	var rear := soldier_rear_time if _soldier else rear_time
	# Enraged it rears as much sooner as any ant does.
	_enter(State.REAR, rear * rage_rear_time / maxf(rear_time, 0.01) if is_enraged() else rear)
	_bite_dir = to_player.normalized()
	if absf(_bite_dir.x) > 0.05:
		_facing = signf(_bite_dir.x)
	_kick(Vector2(-0.08, 0.1))
	if rear_sound.stream != null:
		# The soldier's rattle: louder and lower.
		rear_sound.volume_db = 3.0 if _soldier else -3.0
		rear_sound.pitch_scale = 0.8 if _soldier else 1.0
		rear_sound.play()


func _bite() -> void:
	_enter(State.BITE, bite_time)
	_bite_left = rage_bite_cooldown if is_enraged() else bite_cooldown
	_kick(Vector2(0.15, -0.1))
	NelvarOneShotSound.play(get_parent(), bite_stream, global_position, -3.0, 1.0, 0.0)
	if _player_alive() and not _player_airborne() \
			and _player.global_position.distance_to(global_position) <= bite_hit \
			and _player.has_method("take_damage"):
		_player.call("take_damage", bite_damage * (rage_damage if is_enraged() else 1.0), global_position)
		if _soldier:
			_grip_left = soldier_grip_time


## The soldier's bite arc on the ground while it rears: a band of bite_hit round it toward
## where it bites, on the world grid.
func _draw() -> void:
	if not _soldier or _state != State.REAR or is_dead():
		return
	var texel := float(pixel_size)
	var rise := 1.0 - clampf(_state_time / maxf(soldier_rear_time, 0.01), 0.0, 1.0)
	var color := Color(bite_arc_color, bite_arc_color.a * (0.5 + 0.5 * rise))
	var r := bite_hit / texel
	var size := ceili(r) + 1
	var snap := (global_position / texel).round() * texel - global_position
	for y in range(-size, size + 1):
		for x in range(-size, size + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.length()
			if d > r or d < r - 2.0 or p.normalized().dot(_bite_dir) < 0.35:
				continue
			draw_rect(Rect2(snap + Vector2(x, y) * texel, Vector2.ONE * texel), color)


func _player_airborne() -> bool:
	return _player.has_method("is_airborne") and _player.call("is_airborne")


# --- look ------------------------------------------------------------------------------

func _count_steps(delta: float) -> void:
	var speed := velocity.length()
	if speed < 25.0:
		return
	_step_distance += speed * delta
	if _step_distance >= step_length:
		_step_distance -= step_length
		_walk_frame = (_walk_frame + 1) % 4


func _set_pose(pose: Pose) -> void:
	if pose == _pose:
		return
	_pose = pose
	body.texture = NelvarAntArt.body(self, pose)


func _break_off() -> void:
	_grip_left = 0.0
	_fade_out(rear_sound, 0.06)
	_leave_trail()


# It flips onto its back, a few bits of shell fly, and it fades.
func _on_death() -> void:
	_grip_left = 0.0
	queue_redraw()
	_move_velocity = Vector2.ZERO
	_set_pose(Pose.WALK_0)
	NelvarPixelBurst.spawn(get_parent(), global_position + Vector2(0.0, -12.0), base_color, 8)
	var tween := create_tween()
	tween.tween_property(visual, "scale:y", -absf(visual.scale.y), death_duration * 0.35) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(visual, "position:y", visual.position.y - 6.0, death_duration * 0.35)
	tween.tween_property(visual, "modulate:a", 0.0, death_duration * 0.65)
	tween.parallel().tween_property(shadow, "modulate:a", 0.0, death_duration * 0.65)
	tween.tween_callback(queue_free)
