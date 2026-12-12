class_name NelvarMushroom
extends NelvarEnemy
## Гриб: an ambush in the giant forest. The map puts 3–4 of them among its puffballs when it
## is made (NelvarThicketMain; the spawner never brings one: head_count() 0), and asleep one
## cannot be told from a puffball: the same look on the same pixel grid (NelvarPuffballLook,
## WHOLE), no outline behind the trees, compression does not pick it, its foot blocks the
## way as a puffball's does.
##
## The player near and in sight wakes it: for wake_time it shudders — squats and stretches
## three times, spores puff out of its mouth, a dry crack (rule 1) — then it is plainly not a
## puffball (a dark band, an open mouth). Awake it stands still and every volley_gap shoots a
## volley: it swells (AIM), then lobs three spores at the ground by the player (one where the
## player is, two to the sides). Each shows where it falls from the shot on, grows into a
## little toadstool and pops into a small cloud a few seconds later (NelvarMushroomSprout).
## The player within puff_reach on foot: it shrinks with a hiss (PUFF) and lets out a cloud as
## a puffball does, then lies let out for deflated_time (the window to hit it up close).
## Walking into it asleep bursts it at once, as a puffball would be. The clouds are the
## puffballs' (NelvarSporeClouds): the wave drives them onto the enemies; they never hurt it
## ("spore_proof").
##
## On a late map (is_late()) a volley is now and then a path (path_*): 3–4 spores in a line
## from it out through the player, all shown at once, popping one after another outward
## path_step apart: a wave of clouds runs along the line. A step across it is safe; a shot
## that pops a sprout early leaves a hole in it.
##
## The first hit on it asleep passes ×2 and stuns it (sleeper_stun, stars, no cloud). The
## player gone far for sleep_time: it settles back into a puffball (no second ×2). R
## compression holds it and breaks off AIM and PUFF. Rooted: knockback only rocks it.

const STEP := NelvarPixelArt.PIXEL
const Look = NelvarPuffballLook.State
## A puffball's pop (the Mushroom passes for one when it lets its cloud out).
const POP := preload("res://assets/audio/sfx/puffball_pop.tres")
## A puffball the player walks into: faster than this, towards it.
const BUMP_SPEED := 40.0
## A spore needs this much free floor where it falls.
const SPORE_ROOM := 12.0

enum State { DORMANT, WAKE, AWAKE, AIM, PUFF, DEFLATED, STUNNED, SETTLE }

@export_category("Look")
## The puffball it passes for: its radius (world units).
@export var look_radius: float = 34.0
## Its body's radius (the circle on the Enemies layer and the foot that blocks the way).
@export var body_radius: float = 30.0

@export_category("Waking")
@export var wake_radius: float = 240.0
@export var wake_time: float = 0.9
## Back asleep once the player has been further than sleep_distance for sleep_time.
@export var sleep_distance: float = 600.0
@export var sleep_time: float = 10.0
@export var settle_time: float = 0.5

@export_category("Volley")
## The player must be this far (x..y) and in sight for a volley.
@export var volley_range := Vector2(140.0, 480.0)
@export var volley_gap := Vector2(2.6, 3.4)
@export var first_volley: float = 0.4
@export var aim_time: float = 0.7
@export var flight_time: float = 0.8
@export var arc_height: float = 90.0
@export var spores_per_volley: int = 3
## The side spores fall this far across the line to the player.
@export var side_offset: float = 70.0
## No volley while this many of its sprouts are on the ground or in the air.
@export var max_sprouts: int = 6
@export var sprout_grow: float = 0.3
@export var sprout_fuse := Vector2(2.0, 3.0)
@export var sprout_warn: float = 0.6
@export var sprout_cloud_radius: float = 56.0
@export var sprout_cloud_swell: float = 0.3
@export var sprout_cloud_linger: float = 1.5
@export var sprout_player_damage: float = 4.0
@export var sprout_enemy_damage: float = 8.0
## A foot this close to a sprout (beyond the body) pops it.
@export var sprout_step_reach: float = 10.0

@export_category("Path (late maps)")
## On a late map: the chance a volley is a path.
@export_range(0.0, 1.0) var path_chance: float = 0.5
## How many spores a path has (x..y).
@export var path_count := Vector2i(3, 4)
## Between two spores of a path, along the line (their clouds just meet).
@export var path_spacing: float = 80.0
## Each spore of a path pops this much later than the one before, outward.
@export var path_step: float = 0.3

@export_category("Cloud up close")
@export var puff_reach: float = 100.0
@export var puff_time: float = 0.5
@export var puff_cooldown: float = 5.0
@export var puff_cloud_radius: float = 120.0
@export var puff_cloud_swell: float = 0.6
@export var puff_cloud_linger: float = 3.0
@export var puff_player_damage: float = 3.0
@export var puff_enemy_damage: float = 8.0
@export var deflated_time: float = 2.5
## The last of deflated_time it swells back in.
@export var reinflate_time: float = 0.4

@export_category("Sound")
@export var wake_stream: AudioStream
@export var charge_stream: AudioStream
@export var shoot_stream: AudioStream
@export var hiss_stream: AudioStream
@export var swell_stream: AudioStream
@export var pop_stream: AudioStream

## The puffball it passes for: the seed of its look (the map's; 0: a random one).
var appearance_seed := 0
## The clouds it and its sprouts let out (the map's; null: found or made when needed).
var spore_clouds: NelvarSporeClouds

var _state := State.DORMANT
var _state_time := 0.0
var _volley_left := 0.0
var _puff_left := 0.0
var _far_time := 0.0
var _breath := 0.0
var _sprouts: Array[NelvarMushroomSprout] = []
## The looks painted so far (by NelvarPuffballLook state): it stands still, one spot.
var _looks := {}
var _look := -1
var _stars: NelvarRhinoBeetle.Stars

@onready var body: Sprite2D = $Visual/Body
@onready var outline: Node2D = $OcclusionOutline
@onready var stem: StaticBody2D = $Stem


func _ready() -> void:
	super()
	add_to_group(&"spore_proof")
	# On the map's pixel grid, as the puffballs: the look keeps to it.
	global_position = (global_position / STEP).round() * STEP
	if appearance_seed == 0:
		appearance_seed = randi()
	# Its body and its foot (a puffball's: the flight and the dash pass over it) of its size.
	var foot := stem.get_child(0) as CollisionShape2D
	for shape: CollisionShape2D in [collision_shape, foot]:
		var circle := CircleShape2D.new()
		circle.radius = body_radius
		shape.shape = circle
	stem.collision_layer = NelvarObstacle.LOW_OBSTACLE_LAYER
	body.centered = false
	body.scale = Vector2.ONE * STEP
	_stars = NelvarRhinoBeetle.Stars.new()
	_stars.position = Vector2(0.0, -look_radius * 2.3)
	visual.add_child(_stars)
	_enter(State.DORMANT)
	_update_look()


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()
	_puff_left = maxf(_puff_left - delta, 0.0)
	for i in range(_sprouts.size() - 1, -1, -1):
		if not is_instance_valid(_sprouts[i]) or not _sprouts[i].is_live():
			_sprouts.remove_at(i)
	if _hold_left > 0.0:
		_count_hold(delta)
		return
	_state_time -= delta
	match _state:
		State.DORMANT:
			_update_dormant()
		State.WAKE:
			if _state_time <= 0.0:
				_awake(first_volley)
		State.AWAKE:
			_update_awake(delta)
		State.AIM:
			if _close():
				_start_puff()
			elif _state_time <= 0.0:
				_shoot()
				_awake(randf_range(volley_gap.x, volley_gap.y))
		State.PUFF:
			if _state_time <= 0.0:
				_let_out()
		State.DEFLATED:
			if _state_time <= 0.0:
				_awake(maxf(_volley_left, first_volley))
		State.STUNNED:
			if _state_time <= 0.0:
				_stars.shown = false
				_awake(first_volley)
		State.SETTLE:
			if _state_time <= 0.0:
				_enter(State.DORMANT)


func _process(delta: float) -> void:
	if is_dead():
		return
	_spring(delta, 160.0, 10.0)
	_breath += delta
	_update_look()


# --- what attacks do to it -----------------------------------------------------------

## Passing for a puffball, the aim of compression does not pick it.
func can_be_held() -> bool:
	return _state != State.DORMANT and super()


## Rooted in the ground: a web does not catch it.
func can_be_snared() -> bool:
	return false


## Not one of the spawner's: the map puts it.
func head_count() -> int:
	return 0


func _asleep() -> bool:
	return _state == State.DORMANT


## The first hit on it asleep: stunned, found out, no cloud.
func _on_sleeper_hit() -> void:
	if health <= 0.0:
		return
	_reveal()
	_enter(State.STUNNED, sleeper_stun)
	_stars.shown = true


func _on_hurt() -> void:
	_kick(Vector2(0.12, -0.12))
	# Hit asleep again (after it settled back, or as it settles): awake at once.
	if health > 0.0 and (_state == State.DORMANT or _state == State.SETTLE):
		_reveal()
		_awake(first_volley)


func _on_knockback() -> void:
	if _state != State.DORMANT:
		_kick(Vector2(-0.08, 0.08))


## Compression breaks off the volley and the cloud it was drawing.
func _on_hold() -> void:
	if _state == State.AIM:
		_awake(randf_range(volley_gap.x, volley_gap.y) * 0.6)
	elif _state == State.PUFF:
		_puff_left = puff_cooldown * 0.5
		_awake(_volley_left)


# --- states -----------------------------------------------------------------------------

func state() -> State:
	return _state


## Its sprouts still to pop (on the ground or in the air).
func sprouts() -> Array[NelvarMushroomSprout]:
	return _sprouts


func _enter(state_now: State, time: float = 0.0) -> void:
	_state = state_now
	_state_time = time
	if state_now == State.DORMANT:
		_far_time = 0.0
		_set_outline(false)


func _awake(volley_in: float) -> void:
	_enter(State.AWAKE)
	_volley_left = volley_in
	_far_time = 0.0


## Found out: the outline behind the trees, from now on until it settles back.
func _reveal() -> void:
	_set_outline(true)


func _set_outline(shown: bool) -> void:
	outline.process_mode = Node.PROCESS_MODE_INHERIT if shown else Node.PROCESS_MODE_DISABLED
	if not shown:
		outline.visible = false


func _update_dormant() -> void:
	if not _player_alive():
		return
	var player := _player as NelvarPlayer
	if player != null and player.is_falling():
		return
	var offset := global_position - _player.global_position
	# Walked into, as a puffball: its cloud at once.
	if player != null and not player.is_airborne() and player.velocity.length() > BUMP_SPEED \
			and offset.length() < body_radius + NelvarPlayer.BODY_RADIUS + 4.0 and player.velocity.dot(offset) > 0.0:
		_reveal()
		_let_out()
		return
	if offset.length() < wake_radius and (player == null or player.can_see(global_position)):
		_reveal()
		_enter(State.WAKE, wake_time)
		NelvarOneShotSound.play(get_parent(), wake_stream, global_position, -2.0, randf_range(0.95, 1.05), 0.0)


func _update_awake(delta: float) -> void:
	var far := not _player_alive() or _player.global_position.distance_to(global_position) > sleep_distance
	_far_time = _far_time + delta if far else 0.0
	if _far_time >= sleep_time:
		_enter(State.SETTLE, settle_time)
		return
	if _close():
		_start_puff()
		return
	_volley_left -= delta
	if _volley_left <= 0.0 and _can_volley():
		_enter(State.AIM, aim_time)
		NelvarOneShotSound.play(get_parent(), charge_stream, global_position, -4.0, randf_range(0.95, 1.05), 0.0)


## The player on foot within puff_reach and its cloud ready.
func _close() -> bool:
	if _puff_left > 0.0 or not _player_alive():
		return false
	var player := _player as NelvarPlayer
	if player != null and (player.is_airborne() or player.is_falling()):
		return false
	return _player.global_position.distance_to(global_position) < puff_reach


func _can_volley() -> bool:
	if not _player_alive() or _sprouts.size() >= max_sprouts:
		return false
	var distance := _player.global_position.distance_to(global_position)
	if distance < volley_range.x or distance > volley_range.y:
		return false
	var player := _player as NelvarPlayer
	return player == null or player.can_see(global_position)


func _start_puff() -> void:
	_enter(State.PUFF, puff_time)
	_kick(Vector2(0.1, -0.16))
	NelvarOneShotSound.play(get_parent(), hiss_stream, global_position, -3.0, randf_range(0.95, 1.05), 0.0)


## Its cloud out of its mouth, as a puffball's; then let out for deflated_time.
func _let_out() -> void:
	_puff_left = puff_cooldown
	var clouds := _clouds()
	if clouds != null:
		clouds.add(global_position + Vector2(0.0, -look_radius * 0.6), puff_cloud_radius, puff_cloud_linger,
			puff_player_damage, puff_enemy_damage, puff_cloud_swell)
		clouds.jet(_mouth())
	NelvarOneShotSound.play(get_parent(), POP, global_position, -3.0)
	_kick(Vector2(0.18, -0.24))
	_enter(State.DEFLATED, deflated_time)


## The volley: a spore where the player is and one to each side across the line to them, at
## once; on a late map now and then a path instead (_path_spots()). A spot off the floor
## (water, a trunk, a puffball, another Mushroom) gets none.
func _shoot() -> void:
	var parent := get_parent()
	if parent == null or not _player_alive():
		return
	var at := _player.global_position
	var across := (at - global_position).normalized().orthogonal()
	var spots: Array[Vector2] = [at]
	var path := is_late() and randf() < path_chance
	if path:
		spots = _path_spots(at)
	else:
		for i in range(1, spores_per_volley):
			var side := 1.0 if i % 2 == 1 else -1.0
			spots.append(at + across * side_offset * side * ceili(i / 2.0))
	var clouds := _clouds()
	var shot := false
	# A path's spores share one fuse, each path_step later than the one before it.
	var fuse := randf_range(sprout_fuse.x, sprout_fuse.y)
	for index in spots.size():
		var spot := spots[index]
		if _sprouts.size() >= max_sprouts:
			break
		if ground != null and not ground.can_spawn_at(spot, SPORE_ROOM):
			continue
		var sprout := NelvarMushroomSprout.new()
		sprout.flight_time = flight_time
		sprout.arc_height = arc_height
		sprout.grow_time = sprout_grow
		sprout.fuse = fuse + path_step * index if path else randf_range(sprout_fuse.x, sprout_fuse.y)
		sprout.warn = sprout_warn
		sprout.cloud_radius = sprout_cloud_radius
		sprout.cloud_swell = sprout_cloud_swell
		sprout.cloud_linger = sprout_cloud_linger
		sprout.player_damage = sprout_player_damage
		sprout.enemy_damage = sprout_enemy_damage
		sprout.step_reach = sprout_step_reach
		sprout.spore_clouds = clouds
		sprout.swell_stream = swell_stream
		sprout.pop_stream = pop_stream
		sprout.position = parent.to_local((spot / STEP).round() * STEP) if parent is Node2D else spot
		parent.add_child(sprout)
		sprout.launch(_mouth())
		_sprouts.append(sprout)
		shot = true
	if shot:
		_kick(Vector2(-0.14, 0.2))
		NelvarOneShotSound.play(parent, shoot_stream, _mouth(), -3.0, randf_range(0.95, 1.05), 0.0)


## A path's spots, nearest it first: path_count of them path_spacing apart on the line from
## it through the player `at`, one before the player, then the player's spot and on past.
func _path_spots(at: Vector2) -> Array[Vector2]:
	var way := global_position.direction_to(at)
	var count := randi_range(path_count.x, maxi(path_count.x, path_count.y))
	var spots: Array[Vector2] = []
	for i in count:
		spots.append(at + way * path_spacing * (i - 1))
	return spots


func _clouds() -> NelvarSporeClouds:
	if not is_instance_valid(spore_clouds):
		spore_clouds = NelvarSporeClouds.find_or_make(self)
	return spore_clouds


## Its mouth on top, world.
func _mouth() -> Vector2:
	return global_position + Vector2(0.0, -look_radius * 1.85)


# --- look -------------------------------------------------------------------------------

func _update_look() -> void:
	var look := Look.WHOLE
	var shape := Vector2.ONE
	var tilt := 0.0
	match _state:
		State.WAKE:
			# Three jerks: squat, stretch, spores out.
			var beat := fmod(wake_time - _state_time, wake_time / 3.0) / (wake_time / 3.0)
			look = Look.WAKE_LOW if beat < 0.33 else (Look.WAKE_HIGH if beat < 0.66 else Look.WAKE_JET)
			if look == Look.WAKE_JET and _look != Look.WAKE_JET and is_instance_valid(_clouds()):
				_clouds().jet(_mouth(), 2, 0.45)
				_kick(Vector2(-0.06, 0.1))
		State.AWAKE:
			look = Look.AWAKE_BREATH if fmod(_breath, 1.2) > 0.6 else Look.AWAKE
		State.AIM:
			look = Look.AIM if _state_time < aim_time * 0.75 else Look.AWAKE_BREATH
		State.PUFF:
			look = Look.PUFF
		State.DEFLATED:
			look = Look.DEFLATED
			if _state_time < reinflate_time and int(_state_time * 10.0) % 2 == 0:
				look = Look.AWAKE
		State.STUNNED:
			look = Look.AWAKE
			tilt = sin(_breath * 9.0) * 0.12
		State.SETTLE:
			look = Look.WHOLE if int(_state_time * 10.0) % 2 == 0 else Look.AWAKE
	_set_look(look)
	if _state == State.DORMANT:
		# Exactly a puffball's place and size.
		visual.scale = Vector2.ONE * _appear
		visual.rotation = 0.0
		_pulse = Vector2.ZERO
		_pulse_velocity = Vector2.ZERO
		return
	if _hold_left > 0.0:
		shape *= Vector2(0.88, 0.9)
	visual.scale = shape * (Vector2.ONE + _pulse) * _appear
	visual.rotation = tilt


func _set_look(look: int) -> void:
	if look == _look:
		return
	_look = look
	var art := look_art(look)
	body.texture = art.texture
	body.offset = art.local_rect.position / STEP


## Its look `look` (NelvarPuffballLook.State) painted for its spot, kept.
func look_art(look: int) -> NelvarSpriteArt:
	if not _looks.has(look):
		var art := NelvarPuffballLook.paint(global_position, look_radius, appearance_seed, look)
		art.bake()
		_looks[look] = art
	return _looks[look]


# --- death ------------------------------------------------------------------------------

func _break_off() -> void:
	_stars.shown = false
	stem.set_deferred("collision_layer", 0)
	_set_outline(false)


## It crumples into a burst skin, a weak wisp of dust (it does not hurt), and fades. Its
## sprouts stay and pop in their time.
func _on_death() -> void:
	_set_look(Look.BURST)
	visual.rotation = 0.0
	visual.scale = Vector2.ONE
	if is_instance_valid(_clouds()):
		_clouds().jet(_mouth() + Vector2(0.0, look_radius), 3, 0.35)
	var tween := create_tween()
	tween.tween_property(visual, "modulate:a", 0.0, death_duration).set_delay(death_duration * 0.3)
	tween.tween_callback(queue_free)
