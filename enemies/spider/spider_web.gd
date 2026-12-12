class_name NelvarSpiderWeb
extends Node2D
## A spider's web on the ground (NelvarSpider): stretched between two roots that come out
## of a giant's trunk, a fan of near-white threads from the trunk out to the roots' ends
## with a spiral of catching thread across them and a few drops of dew. It is stuck down
## from the start of the map (the generator lays it); the spider only mends a torn one.
##
## - A player on foot in it is slowed to `slow`, and to `trail_slow` for `trail_time` after
##   stepping out (the threads pull after them); the flight passes over it.
## - An enemy on the ground in it is caught (NelvarEnemy.snare) for `snare_time`; let out,
##   it is not caught again for NelvarEnemy.SNARE_GUARD, time to walk out. The spider's own
##   webs do not hold the spider.
## - The player's wave (a gust wider than a shot) or compression over it tears it: what
##   it holds goes free, and a torn web neither slows nor catches until it is mended.
## - alarm(): the ground near it, where the spider in the crown above notices the player.
## - A spider's spit on a late map (spider_spit.gd) lays a small one: `rootless`, gone after
##   `life` seconds (and soon after it is torn).
##
## The node stands top_level at the root's foot by the trunk (the hub of the threads); its
## outline and the roots are in its own coordinates. The art is painted once per look on
## the figures' texel grid (one texture per web, torn, and the steps of mending).

## Fired when a player on foot steps into it (the map's hint).
signal stuck

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
## The art's mending steps (set_weave): textures are kept per step.
const WEAVE_STEPS := 8
## Gusts wider than this are the wave (a shot's is 34: NelvarWind.gusts_in).
const SHOT_REACH := 36.0
const ROOT_DARK := Color("36281f")
const ROOT_MID := Color("54402f")
const ROOT_LIGHT := Color("74594a")
const THREAD := Color(0.933, 0.953, 0.949, 0.85)
const THREAD_DIM := Color(0.86, 0.89, 0.88, 0.55)
const DEW := Color("bfe3ec")
const DEW_SHINE := Color("ffffff")
## Torn threads burst in this colour.
const TEAR_COLOR := Color(0.93, 0.95, 0.95)
## A web with a life fades away over this long at its end.
const LIFE_FADE := 0.4

@export var slow: float = 0.35
@export var trail_slow: float = 0.6
@export var trail_time: float = 0.4
@export var snare_time: float = 2.5
## The spider notices a player this far from the web's edge.
@export var alert_reach: float = 120.0
## Compression this near the web tears it.
@export var squeeze_reach: float = 40.0
## Loaded when the web enters the tree, not preloaded: the map's generator uses outline()
## on a loader thread.
@export var tear_stream: AudioStream

## a_from, a_to, b_from, b_to: the two roots, from the bark out to their ends (own coordinates).
var roots := PackedVector2Array()
## The outline: from the bark along one root, the sagging outer edge, back along the other.
var polygon := PackedVector2Array()
var appearance_seed := 0
## Laid by a spit, not between roots: no roots are painted.
var rootless := false
## Seconds it lasts (a spit's web); 0: for good. Torn, it goes at once.
var life := 0.0

var _torn := false
var _torn_time := 0.0
## 0..1 while it is being mended (set_weave); 1 whole.
var _weave := 1.0
var _trail_left := 0.0
var _holding_player := false
var _caught: Array[NelvarEnemy] = []
var _sprite: Sprite2D
var _wraps: Node2D
var _bounds := Rect2()
var _look := ""


## The outline of a web between two roots `ends` (a_from, a_to, b_from, b_to): the bark
## side straight, the outer edge sagging in a little toward the trunk.
static func outline(ends: PackedVector2Array) -> PackedVector2Array:
	var a_from := ends[0]
	var a_to := ends[1]
	var b_from := ends[2]
	var b_to := ends[3]
	var hub := (a_from + b_from) * 0.5
	var result := PackedVector2Array([a_from, a_to])
	var mid := (a_to + b_to) * 0.5
	var sag := (hub - mid).normalized() * a_to.distance_to(b_to) * 0.12
	for i in range(1, 6):
		var t := i / 6.0
		result.append(a_to.lerp(b_to, t) + sag * sin(PI * t))
	result.append(b_to)
	result.append(b_from)
	return result


## Takes its shape: `ends` (a_from, a_to, b_from, b_to) in world coordinates.
func setup(ends: PackedVector2Array, look_seed: int) -> void:
	top_level = true
	z_index = -1
	var hub := (ends[0] + ends[2]) * 0.5
	global_position = hub
	roots = PackedVector2Array()
	for point in ends:
		roots.append(point - hub)
	polygon = outline(roots)
	appearance_seed = look_seed
	_bounds = Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		_bounds = _bounds.expand(point)
	_bounds = _bounds.grow(TEXEL * 3.0)
	if is_inside_tree():
		_refresh_look()


func _ready() -> void:
	top_level = true
	z_index = -1
	if tear_stream == null:
		tear_stream = load("res://assets/audio/sfx/web_tear.tres")
	_sprite = Sprite2D.new()
	_sprite.centered = false
	_sprite.scale = Vector2.ONE * TEXEL
	add_child(_sprite)
	_wraps = Node2D.new()
	_wraps.top_level = true
	_wraps.z_as_relative = false
	_wraps.z_index = 2
	_wraps.draw.connect(_draw_wraps)
	add_child(_wraps)
	if not polygon.is_empty():
		_refresh_look()


# --- what the spider and the map ask -----------------------------------------------

func contains(point: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(point - global_position, polygon)


## From the point to the web: 0 inside.
func distance_to(point: Vector2) -> float:
	var local := point - global_position
	if Geometry2D.is_point_in_polygon(local, polygon):
		return 0.0
	var best := INF
	for i in polygon.size():
		var closest := Geometry2D.get_closest_point_to_segment(local, polygon[i], polygon[(i + 1) % polygon.size()])
		best = minf(best, closest.distance_to(local))
	return best


## The spider notices the player here (alert_reach from its edge).
func alarm(point: Vector2) -> bool:
	return distance_to(point) <= alert_reach


## The middle of the web (world).
func middle() -> Vector2:
	var sum := Vector2.ZERO
	for point in polygon:
		sum += point
	return global_position + sum / maxf(polygon.size(), 1)


func is_torn() -> bool:
	return _torn


## Whole and not being mended: it slows and catches.
func holds() -> bool:
	return not _torn and _weave >= 1.0


## Seconds since it was torn (0 while whole).
func torn_for() -> float:
	return _torn_time if _torn else 0.0


## The enemies it holds now.
func caught() -> Array[NelvarEnemy]:
	_forget_freed()
	return _caught


## Torn by a gust along `direction`: the threads burst away, what it held goes free.
func tear(direction: Vector2 = Vector2.ZERO) -> void:
	if _torn:
		return
	_torn = true
	_torn_time = 0.0
	_weave = 1.0
	_trail_left = 0.0
	_let_go_all()
	var parent := get_parent()
	if parent != null:
		var push := direction.normalized() * 60.0
		for i in 4:
			var at := global_position + polygon[(i * 3 + 1) % polygon.size()] * 0.7
			NelvarPixelBurst.spawn(parent, at + push * 0.2, TEAR_COLOR, 6, Vector2(40.0, 110.0), 0.5, 80.0, 140.0)
		NelvarOneShotSound.play(parent, tear_stream, middle(), -3.0, randf_range(0.95, 1.08), 0.05)
	_refresh_look()


## What it holds goes free.
func _let_go_all() -> void:
	for enemy in _caught:
		if is_instance_valid(enemy):
			enemy.free_snare()
	_caught.clear()
	_wraps.queue_redraw()


## The spider mends it: from torn, the threads come in from the roots (0..1).
func set_weave(progress: float) -> void:
	_weave = clampf(progress, 0.0, 1.0)
	if _weave >= 1.0:
		_torn = false
		_torn_time = 0.0
	_refresh_look()


## The mending was broken off: torn as it was.
func stop_weave() -> void:
	if _weave < 1.0:
		_weave = 1.0
		_refresh_look()


# --- every frame ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if life > 0.0:
		life -= delta
		if _torn:
			life = minf(life, LIFE_FADE)
		modulate.a = clampf(life / LIFE_FADE, 0.0, 1.0)
		if life <= 0.0:
			_let_go_all()
			queue_free()
			return
	if _torn:
		_torn_time += delta
		return
	if _weave < 1.0:
		return
	var player := NelvarHopperLanding.player_of(self)
	if player != null:
		_hold_player(player, delta)
		_tear_by_wind(player)
	if _torn:
		return
	_catch()


func _hold_player(player: NelvarPlayer, delta: float) -> void:
	if not player.is_airborne() and not player.is_falling() and contains(player.global_position):
		player.slow_down(slow)
		_trail_left = trail_time
		if not _holding_player:
			_holding_player = true
			stuck.emit()
		return
	_holding_player = false
	if _trail_left > 0.0:
		_trail_left -= delta
		if not player.is_airborne():
			player.slow_down(trail_slow)


func _catch() -> void:
	var before := _caught.size()
	_forget_freed()
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy is NelvarSpider or _caught.has(enemy) or not enemy.can_be_snared():
			continue
		if contains(enemy.global_position):
			enemy.snare(snare_time)
			if enemy.is_snared():
				_caught.append(enemy)
	if _caught.size() != before or not _caught.is_empty():
		_wraps.queue_redraw()


func _forget_freed() -> void:
	for i in range(_caught.size() - 1, -1, -1):
		var enemy := _caught[i]
		if not is_instance_valid(enemy) or enemy.is_dead() or not enemy.is_snared():
			_caught.remove_at(i)


## The wave (wider than a shot) touching it, or compression squeezing over it.
func _tear_by_wind(player: NelvarPlayer) -> void:
	var scene: Node = player.owner if player.owner != null else player.get_parent()
	for gust: Array in NelvarWind.gusts_in(scene):
		var reach: float = gust[2]
		if reach > SHOT_REACH and distance_to(gust[0]) < reach:
			tear(gust[1])
			return
	for child in scene.get_children():
		var squeeze := child as NelvarWindCompression
		if squeeze != null and squeeze.squeezing() and distance_to(squeeze.global_position) < squeeze_reach:
			tear((squeeze.global_position - player.global_position))
			return


# --- look -----------------------------------------------------------------------

func _refresh_look() -> void:
	if _sprite == null or polygon.is_empty():
		return
	var step := WEAVE_STEPS if not _torn else floori(_weave * WEAVE_STEPS)
	if _torn and _weave >= 1.0:
		step = -1
	var key := "web|%d|%s|%d|%s" % [appearance_seed, roots, step, rootless]
	if key == _look:
		return
	_look = key
	_sprite.texture = NelvarEnemyArt.texture(key, _paint.bind(step))
	_sprite.position = (_bounds.position / TEXEL).floor() * TEXEL


# The roots, then the threads (all of them whole; `step` of WEAVE_STEPS while mended,
# -1 torn: stubs on the roots and a couple of slack threads), then the dew.
func _paint(step: int) -> Image:
	var origin := (_bounds.position / TEXEL).floor()
	var size := Vector2i(((_bounds.end / TEXEL).ceil() - origin)) + Vector2i.ONE
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = appearance_seed
	var to_texel := func(p: Vector2) -> Vector2: return p / TEXEL - origin
	var a_from: Vector2 = to_texel.call(roots[0])
	var a_to: Vector2 = to_texel.call(roots[1])
	var b_from: Vector2 = to_texel.call(roots[2])
	var b_to: Vector2 = to_texel.call(roots[3])
	var hub: Vector2 = (a_from + b_from) * 0.5
	var edge: Array[Vector2] = []
	for point in polygon.slice(1, polygon.size() - 1):
		edge.append(to_texel.call(point))
	# The spokes: from the hub to points along the roots' ends and the outer edge.
	var spokes: Array[Vector2] = []
	var count := rng.randi_range(6, 8)
	for i in count:
		var t := (i + 0.5) / count
		spokes.append(_along(edge, t))
	var threads := []
	var share := 1.0 if step < 0 or step >= WEAVE_STEPS else float(step) / WEAVE_STEPS
	if step >= 0:
		for spoke in spokes:
			threads.append([hub, hub.lerp(spoke, share)])
		# The spiral: rings across the spokes and the roots, closer near the hub.
		var rings := rng.randi_range(5, 7)
		for r in rings:
			var f := 0.22 + 0.78 * pow((r + 1.0) / rings, 0.85)
			if f > share + 0.001:
				break
			var ring: Array[Vector2] = [a_from.lerp(a_to, f)]
			for spoke in spokes:
				ring.append(hub.lerp(spoke, f) + Vector2(0.0, rng.randf_range(-0.3, 0.3)))
			ring.append(b_from.lerp(b_to, f))
			for k in ring.size() - 1:
				threads.append([ring[k], ring[k + 1]])
		# The frame along the outer edge.
		if share >= 1.0:
			for k in edge.size() - 1:
				threads.append([edge[k], edge[k + 1]])
	else:
		for spoke in spokes:
			if rng.randf() < 0.6:
				threads.append([hub, hub.lerp(spoke, rng.randf_range(0.15, 0.35))])
		for k in 2:
			var from := a_from.lerp(a_to, rng.randf_range(0.3, 0.8))
			var to := b_from.lerp(b_to, rng.randf_range(0.3, 0.8))
			var mid := (from + to) * 0.5 + (hub - (from + to) * 0.5) * rng.randf_range(-0.4, -0.1)
			threads.append([from, mid])
			threads.append([mid, to])
	if not rootless:
		for root in [[a_from, a_to], [b_from, b_to]]:
			_paint_root(image, root[0], root[1])
	for thread: Array in threads:
		_line(image, thread[0], thread[1], THREAD if step != -1 else THREAD_DIM)
	if step >= WEAVE_STEPS:
		for i in rng.randi_range(4, 6):
			var spoke := spokes[rng.randi() % spokes.size()]
			var at := hub.lerp(spoke, rng.randf_range(0.35, 0.9)).floor()
			_dew(image, Vector2i(at))
	return image


## The point `t` (0..1) along the polyline by length.
static func _along(points: Array[Vector2], t: float) -> Vector2:
	var total := 0.0
	for k in points.size() - 1:
		total += points[k].distance_to(points[k + 1])
	var left := total * t
	for k in points.size() - 1:
		var length := points[k].distance_to(points[k + 1])
		if left <= length:
			return points[k].lerp(points[k + 1], left / maxf(length, 0.001))
		left -= length
	return points[points.size() - 1]


# A root: a dark outline, a brown body and a lit top, thick at the bark and thin at the end.
func _paint_root(image: Image, from: Vector2, to: Vector2) -> void:
	var steps := ceili(from.distance_to(to) * 2.0) + 1
	for pass_index in 3:
		for i in steps:
			var t := float(i) / (steps - 1)
			var at := from.lerp(to, t)
			var half := lerpf(2.0, 0.7, t) - pass_index * 0.6
			if half <= 0.0:
				continue
			var color: Color = [ROOT_DARK, ROOT_MID, ROOT_LIGHT][pass_index]
			var lift := Vector2(0.0, -0.5 * pass_index)
			for y in range(floori(at.y - half), ceili(at.y + half) + 1):
				for x in range(floori(at.x - half), ceili(at.x + half) + 1):
					if Vector2(x + 0.5, y + 0.5).distance_to(at + lift) <= half + 0.25:
						_put(image, x, y, color)


func _line(image: Image, from: Vector2, to: Vector2, color: Color) -> void:
	var steps := ceili(from.distance_to(to) * 1.5) + 1
	for i in steps:
		var at := from.lerp(to, float(i) / maxf(steps - 1, 1)).floor()
		var x := int(at.x)
		var y := int(at.y)
		if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height() \
				and image.get_pixel(x, y).a < color.a:
			image.set_pixel(x, y, color)


func _dew(image: Image, at: Vector2i) -> void:
	for offset in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
		_put(image, at.x + offset.x, at.y + offset.y, DEW)
	_put(image, at.x, at.y, DEW_SHINE)


static func _put(image: Image, x: int, y: int, color: Color) -> void:
	if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height():
		image.set_pixel(x, y, color)


# Threads crossed over every enemy the web holds, while it holds them.
func _draw_wraps() -> void:
	for enemy in _caught:
		if not is_instance_valid(enemy) or not enemy.is_snared():
			continue
		var at := (enemy.global_position / TEXEL).floor() * TEXEL + Vector2(0.0, -12.0)
		var lines := [[Vector2(-4, -3), Vector2(4, 3)], [Vector2(-4, 2), Vector2(4, -2)], [Vector2(-1, -4), Vector2(1, 4)]]
		for line: Array in lines:
			var from: Vector2 = line[0]
			var to: Vector2 = line[1]
			var steps := int(from.distance_to(to)) + 1
			for i in steps + 1:
				var cell := from.lerp(to, float(i) / steps).round()
				_wraps.draw_rect(Rect2(at + cell * TEXEL, Vector2(TEXEL, TEXEL)), THREAD)
