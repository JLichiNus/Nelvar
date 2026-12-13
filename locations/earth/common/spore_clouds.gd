class_name NelvarSporeClouds
extends Node2D
## Clouds of spores: the giant forest's puffballs let them out, the Mushroom and its sprouts
## too (the same clouds, the same rules). A cloud swells for its `swell` seconds from 0.3 of
## its radius, then thins out over its `linger`. Every TICK the player inside it (not in
## flight) loses its `player_damage`, the enemies on the ground inside its `enemy_damage`
## (not the "spore_proof" ones). The first tick is at once. The wind wave drives the whole
## cloud its way at PUSH_SPEED (it stops in PUSH_TIME); the shot blows a hole in it (the puffs
## nearest it are blown away, NelvarSmoke does that).
##
## The clouds are logical circles (centre, radius, drift) for the damage; NelvarSmoke draws
## their puffs in the spores' palette. The map makes one beside its NelvarSmoke; with no map
## (a test, the arena, another map) find_or_make() makes one with a smoke of its own.

const TICK := 0.5
const SWELL := 0.6
const PUSH_SPEED := 300.0
const PUSH_TIME := 1.2
## A gust reaching further than this is a wave (the shot only blows a hole).
const WAVE_REACH := 36.0
const SPORES: Array[Color] = [Color8(112, 112, 52), Color8(150, 148, 70), Color8(186, 180, 96), Color8(220, 212, 136)]
const JET: Array[Color] = [Color8(132, 110, 52), Color8(170, 146, 70), Color8(204, 180, 98), Color8(232, 214, 140)]
## The smoke's place over the floor (the map's Spores node).
const SMOKE_Z := 25


## A cloud of spores.
class Cloud:
	var center := Vector2.ZERO
	var radius := 140.0
	var velocity := Vector2.ZERO
	var age := 0.0
	var tick := 0.0
	var emit := 0.0
	var swell := SWELL
	var linger := 5.0
	var player_damage := 3.0
	var enemy_damage := 8.0

	func size() -> float:
		return radius * minf(1.0, 0.3 + 0.7 * age / maxf(swell, 0.001))

	func alive() -> bool:
		return age < swell + linger

	func covers(point: Vector2) -> bool:
		return point.distance_to(center) < size()


## The world seed NelvarSmoke.setup() asks of its source, for a smoke made here.
class _Seed:
	var world_seed := 0


var clouds: Array[Cloud] = []
## Draws the puffs (the map's, or one made here).
var smoke: NelvarSmoke
## The player (the "player" group, found again when gone).
var player: NelvarPlayer
## Wind attacks this frame (NelvarWind.gusts_in of the parent: the attacks spawn there).
var gusts: Array = []

var _rng := RandomNumberGenerator.new()
## The smoke was made here: its gusts are given here too.
var _own_smoke := false


func _ready() -> void:
	add_to_group(&"spore_clouds")


## `spores`: the map's smoke; `world_seed` seeds the puffs.
func setup(spores: NelvarSmoke, world_seed: int) -> void:
	smoke = spores
	_rng.seed = ("%d:spores" % world_seed).hash()


## The clouds of the player's scene (the map's, a child of it), or new ones beside the
## player (where the attacks spawn: its owner, or its parent with none), with their own
## NelvarSmoke in the spores' palette. Null with no player and nowhere to put them.
static func find_or_make(near: Node) -> NelvarSporeClouds:
	var tree := near.get_tree() if near != null and near.is_inside_tree() else null
	if tree == null:
		return null
	var the_player := tree.get_first_node_in_group(&"player") as Node
	var scene: Node = null
	if the_player != null:
		scene = the_player.owner if the_player.owner != null else the_player.get_parent()
	if scene == null:
		scene = near.get_parent()
	if scene == null:
		return null
	for child in scene.get_children():
		if child is NelvarSporeClouds:
			return child
	var spores := NelvarSmoke.new()
	spores.name = "Spores"
	spores.z_index = SMOKE_Z
	spores.palette = SPORES
	spores.plume_palette = JET
	var source := _Seed.new()
	source.world_seed = randi()
	spores.setup(source, PackedVector2Array(), PackedVector2Array())
	scene.add_child(spores)
	var made := NelvarSporeClouds.new()
	made.name = "SporeClouds"
	made._own_smoke = true
	made.setup(spores, source.world_seed)
	scene.add_child(made)
	return made


## A cloud of `radius` at `center`: it swells for `swell`, thins out over `linger`; every
## TICK (the first at once) it takes `player_damage` from the player on the ground in it,
## `enemy_damage` from the enemies on the ground (not the spore_proof ones).
func add(center: Vector2, radius: float, linger: float, player_damage: float, enemy_damage: float,
		swell: float = SWELL) -> Cloud:
	var cloud := Cloud.new()
	cloud.center = center
	cloud.radius = radius
	cloud.linger = linger
	cloud.player_damage = player_damage
	cloud.enemy_damage = enemy_damage
	cloud.swell = swell
	clouds.append(cloud)
	return cloud


## A jet of `count` puffs shooting up from `at` (a puffball's mouth bursting), `strength`
## scales how high and how big.
func jet(at: Vector2, count: int = 6, strength: float = 1.0) -> void:
	if smoke == null:
		return
	for i in count:
		smoke.drift(at + Vector2(_rng.randf_range(-4.0, 4.0), 0.0),
			Vector2(_rng.randf_range(-20.0, 20.0), _rng.randf_range(-150.0, -80.0) * strength),
			_rng.randf_range(3.0, 5.0) * lerpf(0.6, 1.0, minf(strength, 1.0)),
			_rng.randf_range(0.8, 1.4) * strength, 0.9, true)


func _process(_delta: float) -> void:
	gusts = NelvarWind.gusts_in(get_parent())
	if _own_smoke and smoke != null:
		smoke.gusts = gusts


func _physics_process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if clouds.is_empty():
		return
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	for cloud: Cloud in clouds.duplicate():
		cloud.age += delta
		if not cloud.alive():
			clouds.erase(cloud)
			continue
		for gust: Array in gusts:
			var reach: float = gust[2]
			# The wave (not the shot) drives the whole cloud.
			if reach > WAVE_REACH and (gust[0] as Vector2).distance_to(cloud.center) < cloud.size() + reach:
				cloud.velocity = (gust[1] as Vector2).normalized() * PUSH_SPEED
		cloud.velocity = cloud.velocity.move_toward(Vector2.ZERO, PUSH_SPEED / PUSH_TIME * delta)
		cloud.center += cloud.velocity * delta
		cloud.tick -= delta
		if cloud.tick <= 0.0:
			cloud.tick = TICK
			_hurt(cloud)
		cloud.emit -= delta
		if cloud.emit <= 0.0 and smoke != null:
			cloud.emit = 0.11
			var fade := 1.0 - maxf(0.0, cloud.age - cloud.swell) / maxf(cloud.linger, 0.001)
			# A small cloud is drawn with fewer and smaller puffs.
			var small := clampf(cloud.radius / 120.0, 0.45, 1.0)
			for i in (3 if cloud.age < cloud.swell else 1):
				var at := cloud.center + Vector2.from_angle(_rng.randf() * TAU) * cloud.size() * sqrt(_rng.randf()) * Vector2(1.0, 0.7)
				smoke.drift(at, cloud.velocity * 0.8 + Vector2(_rng.randf_range(-8.0, 8.0), _rng.randf_range(-10.0, 2.0)),
					_rng.randf_range(6.0, 10.0) * small, _rng.randf_range(1.2, 2.0), 0.75 * fade, false)


func _hurt(cloud: Cloud) -> void:
	if is_instance_valid(player) and not player.is_airborne() and not player.is_falling() and cloud.covers(player.global_position):
		player.take_damage(cloud.player_damage, cloud.center)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if cloud.covers(enemy.global_position) and not enemy.is_in_group(&"spore_proof"):
			enemy.take_damage(cloud.enemy_damage)
