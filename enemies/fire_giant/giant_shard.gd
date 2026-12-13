class_name NelvarGiantShard
extends Node2D
## A red-hot shard of the Fire Giant's volley (NelvarFireGiant, «Залп осколков»): the giant
## breaks a lump off itself and throws a fan of these. Its circle (NelvarLandingMark) shows
## from the throw, fixed, and locks the giant's throw_lock_time before it lands; it flies in
## an arc after its `delay`; whoever is in the circle as it lands is hurt, and on rock it
## leaves a small blot of lava. Not an enemy: nothing hits it, and it is gone once it lands.

## Its blots: their group and how many at once (NelvarLavaSplashes.add_blot).
const BLOT_GROUP := &"giant_shards"
const MAX_BLOTS := 8
## Its rock, texel rows: o outline, r rock, h seam, c core.
const SHAPE: Array[String] = [
	"..ooo..",
	".orrho.",
	"orhccro",
	"ohcccho",
	".orhrro",
	"..ooo..",
]

var giant: NelvarFireGiant

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _delay := 0.0
var _flight := 0.8
var _arc := 120.0
var _time := 0.0
var _height := 0.0
var _landed := false
var _mark: NelvarLandingMark


## Thrown by `from_giant` from `from` onto `to`: it leaves after `delay` and flies `flight`.
func setup(from_giant: NelvarFireGiant, from: Vector2, to: Vector2, delay: float, flight: float, arc: float) -> void:
	giant = from_giant
	_from = from
	_to = to
	_delay = maxf(delay, 0.0)
	_flight = maxf(flight, 0.1)
	_arc = arc
	position = from


func _ready() -> void:
	_mark = NelvarLandingMark.new()
	if is_instance_valid(giant):
		_mark.setup(giant)
		_mark.radius = giant.shard_radius
	add_child(_mark)
	_mark.aim(_to, 0.0, false)


func landing_point() -> Vector2:
	return _to


func has_landed() -> bool:
	return _landed


func _physics_process(delta: float) -> void:
	if not is_instance_valid(giant) or giant.is_dead():
		queue_free()
		return
	if _landed:
		return
	_time += delta
	var whole := _delay + _flight
	_mark.aim(_to, _time / whole, whole - _time <= giant.throw_lock_time)
	if _time < _delay:
		return
	var t := clampf((_time - _delay) / _flight, 0.0, 1.0)
	global_position = _from.lerp(_to, t)
	_height = _arc * sin(PI * t) + 140.0 * (1.0 - t) * (1.0 - t)
	if randf() < delta * 14.0:
		giant._sparks(global_position + Vector2(0.0, -_height), 1, 40.0)
	queue_redraw()
	if t >= 1.0:
		_land()


## Down: whoever is in the circle is hurt; on rock a blot of lava, in the lava a hiss.
func _land() -> void:
	_landed = true
	global_position = _to
	_height = 0.0
	_mark.strike()
	queue_redraw()
	NelvarOneShotSound.play(get_parent(), giant.boulder_land_stream, _to, -7.0, randf_range(1.3, 1.5), 0.0)
	giant._quake(1.5, 0.1)
	var player := giant._player as NelvarPlayer
	if player != null and giant._player_alive() and not player.is_airborne() and not player.is_falling() \
			and player.global_position.distance_to(_to) < giant.shard_radius + NelvarPlayer.BODY_RADIUS:
		player.take_damage(giant.shard_damage, _to)
	for enemy in giant._enemies_near(_to, giant.shard_radius + 12.0):
		enemy.take_damage(giant.shard_enemy_damage, _to)
	var ground := giant.ground
	if giant._lava_depth(_to) > 0.0:
		giant._sparks(_to, 6, 110.0)
	else:
		giant._rubble(_to, 5, 80.0)
		giant._sparks(_to, 3, 90.0)
		if ground == null or ground.is_walkable(_to):
			giant._add_blot(_to, giant.shard_lava_radius, giant.shard_lava_warn, BLOT_GROUP, MAX_BLOTS)
	# Its circle flashes, then it goes.
	get_tree().create_timer(NelvarRhinoMark.STRIKE_TIME + 0.05, false).timeout.connect(queue_free)


func _draw() -> void:
	if _landed or _time < _delay or not is_instance_valid(giant):
		return
	var size := float(giant.pixel_size)
	var shade := lerpf(1.0, 0.5, clampf(_height / 160.0, 0.0, 1.0))
	draw_rect(Rect2(Vector2(-3.0, -1.0) * size * shade, Vector2(6.0, 2.0) * size * shade), Color(0.0, 0.0, 0.0, 0.32))
	var colors := {
		"o": giant.outline_color,
		"r": giant.rock_color,
		"h": giant.seam_hot,
		"c": giant.seam_bright,
	}
	var top := (Vector2(-3.5, -3.0 - _height / size) * size).round()
	for y in SHAPE.size():
		var row: String = SHAPE[y]
		for x in row.length():
			var key := row[x]
			if colors.has(key):
				draw_rect(Rect2(top + Vector2(x, y) * size, Vector2(size, size)), colors[key])
