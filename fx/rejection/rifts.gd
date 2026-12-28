class_name NelvarRifts
extends NelvarExpulsion
## A reality tearing before the Rejection (NelvarRejection, GDD §1.2): over its
## RUPTURE_TIME seconds rifts open one after another round the Wanderer, faster and wider
## towards the end, the Void showing through them (NelvarRift).
##
## Where they open comes from the visit's seed (NelvarVisit.rng("rifts")); when, from the
## rupture's progress. They open on screen, away from the Wanderer and from each other.
##
## All the while the signs common to every tearing reality go on (NelvarRuptureSigns: the
## violet edges, the hum, the camera trembling and kicking at every rift), and sparks fly from
## the rifts (NelvarSparks).
##
## The expulsion of a map with none of its own, and of the last map before the Void: it
## throws nobody out, the tear (NelvarRejectionTear) does it all.

const HUM := preload("res://assets/audio/sfx/rejection_rupture_hum.wav")
const MOTE := Color(0.72, 0.56, 1.0)
const SPARK := Color(0.95, 0.9, 1.0)
## Rifts over the whole rupture; the n-th opens at progress (n / COUNT) ^ PACE, so they
## come faster and faster.
const COUNT := 16
const PACE := 0.62
## Half-length of the first and of the last rifts, art pixels; half-width a share of it.
const FIRST_LENGTH := 6.0
const LAST_LENGTH := 18.0
const WIDTH_SHARE := Vector2(0.38, 0.56)
## A rift opens at least this far from the Wanderer (world units) and this far inside the
## screen's edges.
const CLEAR_OF_PLAYER := 110.0
const SCREEN_INSET := 70.0
const TRIES := 14

var rifts: Array[NelvarRift] = []

var _rng: RandomNumberGenerator
var _opened := 0
var _signs: NelvarRuptureSigns
var _sparks: NelvarSparks


func can_throw() -> bool:
	return false


func _ready() -> void:
	name = "Rifts"
	var visit: NelvarVisit = rejection.map.get(&"visit")
	_rng = visit.rng("rifts") if visit != null else RandomNumberGenerator.new()
	_signs = NelvarRuptureSigns.new()
	_signs.setup(rejection, HUM)
	add_child(_signs)
	_sparks = NelvarSparks.new()
	_sparks.name = "Sparks"
	_sparks.z_index = 18
	add_child(_sparks)


## A rift opened at `at`: the camera kicks, sparks fly.
func kick(at: Vector2, size: float) -> void:
	_signs.kick()
	_sparks.burst(at, int(12 + size), Vector2(40.0, 150.0), SPARK, Vector2(0.25, 0.6), Color(MOTE, 0.0), 120.0)
	_sparks.burst(at, int(8 + size * 0.5), Vector2(20.0, 70.0), MOTE, Vector2(0.6, 1.1), Color(MOTE, 0.0), -30.0,
		Vector2.UP, 0.6, Vector2(1.0, 2.0))


func _process(delta: float) -> void:
	var progress := rejection.rupture_progress()
	while _opened < COUNT and progress >= pow(float(_opened) / COUNT, PACE):
		_open(float(_opened) / (COUNT - 1))
		_opened += 1
	var pulse := NelvarRifts.beat(rejection.rupture_time, progress)
	var player := rejection.player
	var camera := player.camera.get_screen_center_position() if is_instance_valid(player) else Vector2.ZERO
	var target := player.global_position if is_instance_valid(player) else Vector2.ZERO
	for rift in rifts:
		rift.advance(delta, progress, pulse, camera, target)
		# Motes keep rising out of every open rift.
		if randf() < delta * (3.0 + progress * 9.0):
			var along := rift.axis * randf_range(-1.0, 1.0) * rift.half_length * NelvarRift.PIXEL
			_sparks.emit(rift.position + along, Vector2(randf_range(-6.0, 6.0), -randf_range(25.0, 70.0)),
				MOTE, randf_range(0.8, 1.6), Color(SPARK, 0.0), Vector2(1.0, randf_range(1.0, 3.0)))


## The beat of a tearing reality `time` seconds into it, `progress` 0..1 on: 1.4 to 6
## beats a second, 0..1 (the meter's shader beats the same way).
static func beat(time: float, progress: float) -> float:
	var rate := lerpf(1.4, 6.0, progress * progress)
	return pow(0.5 + 0.5 * sin(time * rate * TAU), 2.0)


## Opens the next rift; `late` 0..1: how late in the rupture (later ones are bigger).
func _open(late: float) -> void:
	var player := rejection.player
	if not is_instance_valid(player) or not player.is_inside_tree():
		return
	var length := lerpf(FIRST_LENGTH, LAST_LENGTH, late) * _rng.randf_range(0.8, 1.2)
	var width := length * _rng.randf_range(WIDTH_SHARE.x, WIDTH_SHARE.y)
	var view := NelvarViewRect.of(get_viewport(), -SCREEN_INSET)
	var spot := Vector2.INF
	for i in TRIES:
		var candidate := Vector2(_rng.randf_range(view.position.x, view.end.x),
			_rng.randf_range(view.position.y, view.end.y))
		if candidate.distance_to(player.global_position) < CLEAR_OF_PLAYER:
			continue
		if _crowded(candidate, length):
			continue
		spot = candidate
		break
	if spot == Vector2.INF:
		return
	var rift := NelvarRift.new()
	rift.setup(length, width, Vector2.from_angle(_rng.randf_range(-PI, PI)), _rng.randf_range(0.0, 100.0))
	rift.position = spot
	add_child(rift)
	rifts.append(rift)


func _crowded(spot: Vector2, length: float) -> bool:
	for rift in rifts:
		var apart := (rift.half_length + length) * NelvarRift.PIXEL * (1.0 + NelvarRift.GROWTH) * 0.8
		if rift.position.distance_to(spot) < apart:
			return true
	return false
