class_name NelvarIceSpikes
extends Node2D
## A volley of ice shards an ice hopper's landing let loose (NelvarSpikesLanding): `count`
## shards burst out of the landing point along the rays of its frost mark
## (NelvarHopperMark.Style.FROST) and fly out low over the floor at `speed` for `reach`.
## A shard that meets a player on foot hurts them and shatters; in the air nothing touches
## them, and enemies are left alone. Walls and rocks (the world layer, not brinks) shatter
## it too. The node goes once every shard has shattered. Pixels on the world grid.
##
## The rays go all round by default; `spread` under TAU fans them over that arc round
## `heading` (the Frozen Beast's ice thrown out of its wall).

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
## The shards fly along the mark's rays: TAU * i / count + RAY_TURN.
const RAY_TURN := 0.2
## Where a shard starts, out from the landing point (under the hopper's body).
const START := 12.0
## How near a shard must come to the player's feet to hit.
const HIT_REACH := 16.0
## How high over its shadow a shard flies, world pixels.
const FLIGHT_HEIGHT := 12.0
## Shard length in texels.
const LENGTH := 7.0
## A shard is painted once per way it flies and place on the texel it is at (shard_texture()),
## and kept for every volley: this many ways round, and this many places along each side of
## the texel.
const SHARD_WAYS := 128
const SHARD_PLACES := 4
## Half the side of a shard's canvas, texels: its tail is in the middle texel.
const SHARD_HALF := 10
const BURST_TIME := 0.25
const SHATTER_TIME := 0.22
const OUTLINE := Color("0a2a44")
const SHADE := Color("5fa8d8")
const BODY := Color("aee0f7")
const SHINE := Color("f2fcff")
const FROST := Color(0.85, 0.96, 1.0, 0.6)

var damage := 8.0
var count := 8
var speed := 260.0
var reach := 300.0
## The arc the rays fan over (TAU: all round, turned by `turn`) and its middle way.
var spread := TAU
var heading := 0.0
var turn := RAY_TURN
## Where the shards start, out from the node.
var start := START

var _age := 0.0
## Per shard: where it is (from the node), how far it has gone, and when it shattered
## (-1 while it flies).
var _positions: PackedVector2Array = []
var _travelled: PackedFloat32Array = []
var _shattered_at: PackedFloat32Array = []


func _ready() -> void:
	for i in count:
		_positions.append(direction(i) * start)
		_travelled.append(0.0)
		_shattered_at.append(-1.0)


## The way shard `i` flies.
func direction(i: int) -> Vector2:
	if spread >= TAU - 0.001:
		return Vector2.from_angle(TAU * i / count + turn)
	var share := 0.5 if count < 2 else float(i) / (count - 1)
	return Vector2.from_angle(heading + spread * (share - 0.5))


## Shard `i` is still in flight.
func is_flying(i: int) -> bool:
	return _shattered_at[i] < 0.0


func _physics_process(delta: float) -> void:
	_age += delta
	var done := _age >= BURST_TIME
	for i in count:
		if not is_flying(i):
			done = done and _age - _shattered_at[i] >= SHATTER_TIME
			continue
		done = false
		var from := global_position + _positions[i]
		var step := direction(i) * speed * delta
		if _blocked(from, from + step):
			_shattered_at[i] = _age
			continue
		_positions[i] += step
		_travelled[i] += step.length()
		var player := NelvarHopperLanding.player_on_ground_near(self, global_position + _positions[i], HIT_REACH)
		if player != null:
			player.take_damage(damage, global_position + _positions[i])
			_shattered_at[i] = _age
		elif _travelled[i] >= reach:
			_shattered_at[i] = _age
	if done:
		queue_free()


# A wall or a rock between the two points (brinks are low: a shard flies over them).
func _blocked(from: Vector2, to: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, to, NelvarObstacle.WORLD_LAYER)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var body := hit.collider as CollisionObject2D
	return body == null or body.collision_layer & NelvarGround.EDGE_LAYER == 0


func _process(_delta: float) -> void:
	queue_redraw()


func _cell(x: float, y: float, tint: Color) -> void:
	draw_rect(Rect2(Vector2(floorf(x), floorf(y)) * TEXEL, Vector2.ONE * TEXEL), tint)


func _draw() -> void:
	_draw_burst()
	var lift := Vector2(0.0, FLIGHT_HEIGHT / TEXEL)
	# The shadows on the floor, then the shards over them.
	for i in count:
		if is_flying(i):
			for s in range(1, int(LENGTH) - 1):
				var spot := _positions[i] / TEXEL + direction(i) * s
				_cell(spot.x, spot.y, Color(0.0, 0.0, 0.0, 0.18))
	for i in count:
		var tail := _positions[i] / TEXEL - lift
		if is_flying(i):
			_draw_shard(tail, direction(i))
		else:
			_shatter(tail, direction(i), (_age - _shattered_at[i]) / SHATTER_TIME)


# A puff of frost thrown out round the landing point as the shards burst out.
func _draw_burst() -> void:
	var t := _age / BURST_TIME
	if t >= 1.0:
		return
	var r := (start + t * 22.0) / TEXEL
	var cells := 20
	for k in cells:
		var at := Vector2.from_angle(TAU * k / cells + k * 0.37) * r * (0.8 + 0.2 * (k % 3))
		_cell(at.x, at.y * 0.8, Color(FROST, FROST.a * (1.0 - t)))


func _draw_shard(tail: Vector2, way: Vector2) -> void:
	var texel := tail.floor()
	var place := Vector2i(((tail - texel) * SHARD_PLACES).floor()).clampi(0, SHARD_PLACES - 1)
	var texture := shard_texture(posmod(roundi(way.angle() / TAU * SHARD_WAYS), SHARD_WAYS), place)
	draw_texture_rect(texture, Rect2((texel - Vector2.ONE * SHARD_HALF) * TEXEL, texture.get_size() * TEXEL), false)


## A shard flying the way `way` (of SHARD_WAYS), its tail at `place` (of SHARD_PLACES each
## way) on the canvas's middle texel.
static func shard_texture(way: int, place: Vector2i) -> ImageTexture:
	return NelvarEnemyArt.texture("ice_shard|%d|%d|%d" % [way, place.x, place.y], paint_shard.bind(way, place))


# A sharp icicle pointing the way it flies: widest near its tail, tapering to a point,
# outlined all round, lit on one side and a bright line down the middle.
static func paint_shard(way_index: int, place: Vector2i) -> Image:
	var size := SHARD_HALF * 2 + 1
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var way := Vector2.from_angle(TAU * way_index / SHARD_WAYS)
	var side := way.orthogonal()
	var tail := Vector2.ONE * SHARD_HALF + (Vector2(place) + Vector2(0.5, 0.5)) / SHARD_PLACES
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5) - tail
			var u := d.dot(way)
			if u < -1.0 or u > LENGTH + 1.0:
				continue
			var v := d.dot(side)
			var off := absf(v)
			if u >= 0.0 and u <= LENGTH and off <= _shard_half_width(u):
				image.set_pixel(x, y, SHINE if off < 0.5 else (SHADE if v > 0.0 else BODY))
			elif off <= _shard_half_width(clampf(u, 0.0, LENGTH)) + 1.0:
				image.set_pixel(x, y, OUTLINE)
	return image


## Half width of a shard `u` texels from its tail.
static func _shard_half_width(u: float) -> float:
	return 1.6 * minf(1.0, 0.6 + u / 4.0) * (1.0 - u / LENGTH) + 0.1


# A shard breaking up: a few splinters fly on and apart and fade.
func _shatter(at: Vector2, way: Vector2, t: float) -> void:
	if t >= 1.0:
		return
	var center := at + way * LENGTH * 0.5
	for k in 5:
		var out := way.rotated((k - 2) * 0.7) * (1.0 + t * 5.0)
		var p := center + out + Vector2(0.0, t * t * 4.0)
		var tint := SHINE if k % 2 == 0 else BODY
		_cell(p.x, p.y, Color(tint, 1.0 - t))
