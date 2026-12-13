class_name NelvarAntTrail
extends Node2D
## A column's trail of pheromone (NelvarAnt): its leader lays a point every STEP of its way
## to the player, round the trunks and roots, and the rest walk it point by point, one
## behind another. It lies on the floor as a double row of lilac glistening drops that
## fade with age. A push smudges it (smudge()): the drops round the spot are gone, and an
## ant that comes to the gap has lost the way. Points are numbered from the first ever
## laid, so an ant's place keeps its number while old points are dropped from the tail.
## Freed once nobody walks it and its last drop has faded.

## Between two points (world units).
const STEP := 12.0
## How long a drop lies (seconds); it fades over its last third.
const LIFE := 9.0
const TEXEL := float(NelvarPixelArt.PIXEL)
## Lilac: nothing else on the forest floor is, so it is not taken for pollen or sun.
const DROP := Color(0.9, 0.66, 0.98, 0.6)
const SHINE := Color(1.0, 0.88, 1.0, 0.9)

## Every trail on the map: lost ants sniff for any of them.
static var all: Array[NelvarAntTrail] = []

## The ant laying it (null while none: the first to reach its end takes over).
var leader: NelvarAnt
## The ants walking it, the leader too.
var members: Array[NelvarAnt] = []
var _points := PackedVector2Array()
## When each point was laid (_clock), and 1 for the smudged ones.
var _born := PackedFloat32Array()
var _gone := PackedByteArray()
## The number of _points[0].
var _first := 0
## Where the live part begins (in _points): past the last smudge, the part that still
## leads to the leader. The part behind a smudge is a dead end.
var _tip := 0
var _clock := 0.0


func _ready() -> void:
	z_index = -1


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)


## The number of the newest point (one less than the first while it is empty).
func last_index() -> int:
	return _first + _points.size() - 1


func first_index() -> int:
	return _first


## The point is there and not smudged.
func has_point(index: int) -> bool:
	var i := index - _first
	return i >= 0 and i < _points.size() and _gone[i] == 0


func point(index: int) -> Vector2:
	return _points[clampi(index - _first, 0, _points.size() - 1)]


## The leader passes `at`: a new point once it is STEP past the last one.
func lay(at: Vector2) -> void:
	if not _points.is_empty() and _points[_points.size() - 1].distance_to(at) < STEP:
		return
	_points.append(at)
	_born.append(_clock)
	_gone.append(0)
	queue_redraw()


## Rubs out the points within `radius` of `at`.
func smudge(at: Vector2, radius: float) -> void:
	var reach := radius * radius
	var changed := false
	for i in _points.size():
		if _gone[i] == 0 and _points[i].distance_squared_to(at) <= reach:
			_gone[i] = 1
			changed = true
			_tip = maxi(_tip, i + 1)
	if changed:
		queue_redraw()


## The newest point of the live part within `radius` of `at`, or -1.
func find(at: Vector2, radius: float) -> int:
	var reach := radius * radius
	for i in range(_points.size() - 1, _tip - 1, -1):
		if _gone[i] == 0 and _points[i].distance_squared_to(at) <= reach:
			return _first + i
	return -1


## A push at `at`: every trail there is smudged.
static func smudge_all(at: Vector2, radius: float) -> void:
	for trail in all:
		trail.smudge(at, radius)


## The trail with a live point within `radius` of `at` (the nearest such point wins), or null.
static func nearest(at: Vector2, radius: float) -> NelvarAntTrail:
	var best: NelvarAntTrail = null
	var best_distance := radius * radius
	for trail in all:
		if trail.is_queued_for_deletion():
			continue
		for i in range(trail._tip, trail._points.size()):
			if trail._gone[i] == 0:
				var distance := trail._points[i].distance_squared_to(at)
				if distance <= best_distance:
					best_distance = distance
					best = trail
	return best


func join(ant: NelvarAnt) -> void:
	if not members.has(ant):
		members.append(ant)


func leave(ant: NelvarAnt) -> void:
	members.erase(ant)
	if leader == ant:
		leader = null


## No leader, or one that can no longer lead.
func leaderless() -> bool:
	return not is_instance_valid(leader) or leader.is_dead() or leader.trail != self


func _process(delta: float) -> void:
	_clock += delta
	# Old drops go from the tail, but never one an ant still has to walk.
	var keep := last_index() + 1
	for ant in members:
		if is_instance_valid(ant):
			keep = mini(keep, ant.trail_index)
	var dropped := 0
	while dropped < _points.size() and _first + dropped < keep \
			and (_gone[dropped] == 1 or _clock - _born[dropped] > LIFE):
		dropped += 1
	if dropped > 0:
		_points = _points.slice(dropped)
		_born = _born.slice(dropped)
		_gone = _gone.slice(dropped)
		_first += dropped
		_tip = maxi(_tip - dropped, 0)
	if members.is_empty() and _points.is_empty():
		queue_free()
		return
	queue_redraw()


## Two rows of drops along the way, dithered to the floor's art pixels; the newest bright.
func _draw() -> void:
	if _points.is_empty():
		return
	draw_set_transform_matrix(get_global_transform().affine_inverse())
	var view := NelvarViewRect.of(get_viewport(), TEXEL * 4.0)
	var cell := Vector2.ONE * TEXEL
	for i in _points.size():
		if _gone[i] == 1:
			continue
		var at := _points[i]
		if not view.has_point(at):
			continue
		var age := _clock - _born[i]
		var fade := clampf((LIFE - age) / (LIFE / 3.0), 0.0, 1.0)
		var ahead := _points[mini(i + 1, _points.size() - 1)]
		var behind := _points[maxi(i - 1, 0)]
		var along := behind.direction_to(ahead)
		if along == Vector2.ZERO:
			along = Vector2.RIGHT
		var side := along.orthogonal() * TEXEL * (1.5 if (_first + i) % 2 == 0 else 1.0)
		var color := DROP if age > 0.6 else SHINE
		color.a *= fade
		for spot in [at + side, at - side]:
			draw_rect(Rect2(((spot as Vector2) / TEXEL).floor() * TEXEL, cell), color)
