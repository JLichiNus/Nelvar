class_name NelvarLavaSplashes
extends Node2D
## Lava slopping over the volcano's shores. Every SPLASH_INTERVAL seconds (a sequence
## drawn from the map's seed) a spot on the rim's shore or on a broad floe's edge,
## between 250 and 800 from the player (so they see it), bulges and bubbles (WARN_TIME),
## then a tongue of lava sloshes over it: whoever is in it is hurt and thrown back from
## the lake (NelvarCraterMain). The fresh lava burns and slows for FRESH_TIME, sets into
## a crust with glowing seams that is safe (COOL_TIME), and fades away (FADE_TIME).
##
## Each splash is a decal drawn by lava_splashes.gdshader; on a floe it is the floe's
## child and floats with it.
##
## A fire hopper's landing makes a round blot of the same lava (add_blot, through
## NelvarGround.landing_host): the rock cracks under the mark for as long as the hopper's
## windup and jump take, then the lava comes out where it lands. Blots are counted among
## MAX_SPLASHES, and there are never more than MAX_BLOTS of them. The Fire Giant's blots
## (its trail, its fists) have their own group and cap, and its cracks (add_crack) are
## strips of the same lava along a line.

signal struck(splash: Splash)

const SHADER := preload("res://locations/fire/crater/lava_splashes.gdshader")
const STEP := NelvarFireData.PIXEL
const INTERVAL := Vector2(7.0, 12.0)
const RANGE := Vector2(250.0, 800.0)
const WARN_TIME := 1.3
const FRESH_TIME := 3.0
const COOL_TIME := 8.0
const FADE_TIME := 20.0
const MAX_SPLASHES := 28
const WIDTH := Vector2(80.0, 160.0)
const REACH := Vector2(50.0, 110.0)
## Splashes come over floes at least this broad (their smallest radius).
const MIN_FLOE := 90.0
## Hoppers' blots alive at once at most (within MAX_SPLASHES); their decals are in BLOT_GROUP.
const MAX_BLOTS := 6
const BLOT_GROUP := &"hopper_lava"
## A blot's crust cools and fades sooner: it is small, and counts against the caps.
const BLOT_COOL_TIME := 4.0
const BLOT_FADE_TIME := 4.0

enum Stage { WARN, FRESH, COOLING, FADING, GONE }


class Splash:
	## The floe it came over, or null on the rim.
	var isle: NelvarCraterData.Isle
	## Where the lava comes over: world on the rim, from the floe's centre on a floe.
	var origin := Vector2.ZERO
	## Inland, away from the lava.
	var direction := Vector2.DOWN
	var width := 120.0
	var reach := 80.0
	var start := 0.0
	var node: Node2D
	var material: ShaderMaterial
	var struck := false
	## A hopper's blot: a disc of `radius` round the origin instead of a tongue.
	@warning_ignore("shadowed_global_identifier")
	var round := false
	var radius := 34.0
	## Its own warning (a blot warns for the hopper's windup and jump) and crust times.
	var warn_time := WARN_TIME
	var cool_time := COOL_TIME
	var fade_time := FADE_TIME
	## The hopper whose landing made it: spared by its blow.
	var hopper: Node
	## A blot's blow to the player; below 0, the crater's own (NelvarCraterMain.BLOT_DAMAGE).
	var damage := -1.0
	## A crack (add_crack): a strip `width` wide from the origin to origin + `to`.
	var crack := false
	var to := Vector2.ZERO

	func age(time: float) -> float:
		return time - start

	func stage_at(time: float) -> Stage:
		var t := age(time)
		if t < warn_time:
			return Stage.WARN
		t -= warn_time
		if t < FRESH_TIME:
			return Stage.FRESH
		t -= FRESH_TIME
		if t < cool_time:
			return Stage.COOLING
		t -= cool_time
		if t < fade_time:
			return Stage.FADING
		return Stage.GONE

	func world_origin(time: float) -> Vector2:
		return origin + (isle.position_at(time) if isle != null else Vector2.ZERO)

	## The middle of its lava, in the world.
	func center_at(time: float) -> Vector2:
		if crack:
			return world_origin(time) + to * 0.5
		if round:
			return world_origin(time)
		return world_origin(time) + direction * reach * 0.4

	## How far its lava spreads from center_at(), roughly (lights, flames).
	func extent() -> float:
		if crack:
			return to.length() * 0.5
		return radius if round else width * 0.5

	## A random point in its lava (sparks, flames).
	func random_point(time: float, spread: float) -> Vector2:
		if crack:
			return world_origin(time) + to * randf() + to.orthogonal().normalized() * randf_range(-0.5, 0.5) * width * spread
		if round:
			return world_origin(time) + Vector2.from_angle(randf() * TAU) * radius * spread * sqrt(randf())
		var across := direction.orthogonal() * randf_range(-0.5, 0.5) * spread * width
		return world_origin(time) + direction * randf() * reach * spread + across

	## True when `point` lies in its tongue of lava (`margin` beyond it).
	func covers(point: Vector2, time: float, margin: float = 0.0) -> bool:
		var local := point - world_origin(time)
		if crack:
			return local.distance_to(Geometry2D.get_closest_point_to_segment(local, Vector2.ZERO, to)) < width * 0.5 + margin
		if round:
			return local.length_squared() < (radius + margin) * (radius + margin)
		var u := local.dot(direction)
		var v := local.dot(direction.orthogonal())
		if u < -12.0 - margin:
			return false
		var along := maxf(u, 0.0) / (reach + margin)
		var across := v / (width * 0.5 + margin)
		return along * along + across * across < 1.0


var data: NelvarCraterData
var splashes: Array[Splash] = []
## Splashes so far (HUD and tests).
var count := 0
## The floes' nodes, by id (a splash on a floe is drawn as their child).
var isle_nodes := {}

var _rng := RandomNumberGenerator.new()
var _next := 0.0
## The time of the last step(): a blot starts then.
var _time := 0.0


func setup(crater: NelvarCraterData) -> void:
	data = crater
	_rng.seed = ("%d:splashes" % crater.world_seed).hash()
	_next = _rng.randf_range(INTERVAL.x * 0.5, INTERVAL.y * 0.6)


## Advances to `time`: a new splash when it is due, stages of the others.
func step(time: float, around: Vector2) -> void:
	_time = time
	if time >= _next:
		_next = time + _rng.randf_range(INTERVAL.x, INTERVAL.y)
		if splashes.size() < MAX_SPLASHES:
			var splash := _place(time, around)
			if splash != null:
				add(splash)
	for splash: Splash in splashes.duplicate():
		var stage := splash.stage_at(time)
		if stage == Stage.GONE or (splash.isle != null and splash.isle.sink_at(time) > 0.9):
			_remove(splash)
			continue
		splash.material.set_shader_parameter("age", splash.age(time))
		splash.material.set_shader_parameter("time", time)
		if stage != Stage.WARN and not splash.struck:
			splash.struck = true
			struck.emit(splash)


## Fresh lava (still burning) under the point at `time`.
func fresh_at(point: Vector2, time: float) -> Splash:
	for splash in splashes:
		if splash.stage_at(time) == Stage.FRESH and splash.covers(point, time):
			return splash
	return null


## Any splash not yet cooled near the point (warning or fresh).
func active_near(point: Vector2, time: float, margin: float) -> bool:
	for splash in splashes:
		var stage := splash.stage_at(time)
		if (stage == Stage.WARN or stage == Stage.FRESH) and splash.covers(point, time, margin):
			return true
	return false


## Fresh lava on the rim: centre and radius, for the hoppers (NelvarCraterData.fresh_lava).
func rim_hazards(time: float) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for splash in splashes:
		var stage := splash.stage_at(time)
		if splash.isle == null and (stage == Stage.WARN or stage == Stage.FRESH):
			if splash.crack:
				var parts := maxi(1, ceili(splash.to.length() / 40.0))
				for i in parts:
					var at := splash.origin + splash.to * (i + 0.5) / parts
					result.append(Vector3(at.x, at.y, maxf(splash.width * 0.5, 20.0)))
				continue
			if splash.round:
				result.append(Vector3(splash.origin.x, splash.origin.y, splash.radius))
				continue
			var center := splash.origin + splash.direction * splash.reach * 0.5
			result.append(Vector3(center.x, center.y, maxf(splash.reach, splash.width) * 0.6))
	return result


## Room for one more blot of `group` (at most `limit` of it; an empty group: no cap of its own).
func can_add_blot(group: StringName = BLOT_GROUP, limit: int = MAX_BLOTS) -> bool:
	if splashes.size() >= MAX_SPLASHES:
		return false
	return group.is_empty() or get_tree().get_node_count_in_group(group) < limit


## A hopper's blot of `radius` at `point` (on the rim, or on the steady floe under it):
## the rock cracks for `warn` seconds, then the lava comes out. Its decal (cancel_blot()
## takes it back), or null when there is no room or no ground for it. A Fire Shark's
## magma spit makes one too, with its own `damage` (below 0: the crater's blot damage), and the
## Fire Giant, in a `group` of its own with its own `limit`.
func add_blot(point: Vector2, radius: float, warn: float, hopper: Node, damage: float = -1.0,
		group: StringName = BLOT_GROUP, limit: int = MAX_BLOTS) -> Node2D:
	if not can_add_blot(group, limit):
		return null
	var splash := Splash.new()
	splash.round = true
	splash.radius = radius
	splash.warn_time = maxf(warn, 0.05)
	splash.cool_time = BLOT_COOL_TIME
	splash.fade_time = BLOT_FADE_TIME
	splash.hopper = hopper
	splash.damage = damage
	splash.start = _time
	splash.origin = point
	var floe := data.steady_floe_at(point)
	if floe != null:
		if not isle_nodes.has(floe.id):
			return null
		splash.isle = floe
		splash.origin = point - floe.position_at(_time)
	add(splash)
	if not group.is_empty():
		splash.node.add_to_group(group)
	return splash.node


## A crack of lava from `from` to `to`, `width` wide (the Fire Giant's fists in its second
## phase): glowing cracks run along it for `warn` seconds, then the lava comes out, burns
## and slows, and sets into crust. On the rim, or on the steady floe under `from` (cut where
## it leaves it). Its decal, or null when there is no room.
func add_crack(from: Vector2, to: Vector2, width: float, warn: float, holder: Node, damage: float = -1.0) -> Node2D:
	if splashes.size() >= MAX_SPLASHES or from.distance_to(to) < 8.0:
		return null
	var splash := Splash.new()
	splash.crack = true
	splash.round = false
	splash.width = width
	splash.radius = width * 0.5
	splash.warn_time = maxf(warn, 0.05)
	splash.cool_time = BLOT_COOL_TIME
	splash.fade_time = BLOT_FADE_TIME
	splash.hopper = holder
	splash.damage = damage
	splash.start = _time
	splash.origin = from
	splash.to = to - from
	var floe := data.steady_floe_at(from)
	if floe != null:
		if not isle_nodes.has(floe.id):
			return null
		var way := splash.to.normalized()
		var length := 0.0
		while length + 8.0 <= splash.to.length() and floe.depth_at(from + way * (length + 8.0), _time) > 0.0:
			length += 8.0
		if length < 8.0:
			return null
		splash.to = way * length
		splash.isle = floe
		splash.origin = from - floe.position_at(_time)
	add(splash)
	return splash.node


## The blot whose decal this is goes before its lava comes (the hopper's jump broke off).
func cancel_blot(node: Node2D) -> void:
	for splash in splashes:
		if splash.node == node:
			if splash.stage_at(_time) == Stage.WARN:
				_remove(splash)
			return


## A spot on the rim's shore, or on the edge of a broad floe in range.
func _place(time: float, around: Vector2) -> Splash:
	for attempt in 40:
		var splash := _on_floe(time, around) if _rng.randf() < 0.3 else _on_rim(around)
		if splash != null:
			splash.start = time
			return splash
	return null


func _on_rim(around: Vector2) -> Splash:
	var toward := (around - data.vent).angle() + _rng.randf_range(-0.55, 0.55)
	var spot := data.vent + Vector2.from_angle(toward) * (data.lake.radius_at(toward) - 30.0)
	# Out along the ray to where the rock begins (a cape may stand in the way).
	for i in 80:
		if data.lava_depth(spot) < 0.0:
			break
		spot += Vector2.from_angle(toward) * 6.0
	if data.lava_depth(spot) >= 0.0:
		return null
	var distance := spot.distance_to(around)
	if distance < RANGE.x or distance > RANGE.y:
		return null
	var e := 4.0
	var gradient := Vector2(data.lava_depth(spot + Vector2(e, 0)) - data.lava_depth(spot - Vector2(e, 0)),
		data.lava_depth(spot + Vector2(0, e)) - data.lava_depth(spot - Vector2(0, e)))
	if gradient.length_squared() < 0.0001:
		return null
	var splash := Splash.new()
	splash.direction = -gradient.normalized()
	splash.width = _rng.randf_range(WIDTH.x, WIDTH.y)
	splash.reach = _rng.randf_range(REACH.x, REACH.y)
	splash.origin = spot
	var tip := spot + splash.direction * splash.reach
	if data.rim_depth(tip) < 30.0 or data.geyser_at(tip, 40.0) != null or data.geyser_at(spot, 40.0) != null:
		return null
	for other in splashes:
		if other.isle == null and other.origin.distance_to(spot) < 200.0:
			return null
	return splash


func _on_floe(time: float, around: Vector2) -> Splash:
	var floes: Array[NelvarCraterData.Isle] = []
	for isle in data.floes:
		if isle.inner < MIN_FLOE or not isle_nodes.has(isle.id):
			continue
		var distance := isle.position_at(time).distance_to(around)
		if distance > RANGE.x and distance < RANGE.y and isle.sink_at(time) < 0.01 \
				and isle.sink_at(time + WARN_TIME + FRESH_TIME) < 0.01:
			floes.append(isle)
	if floes.is_empty():
		return null
	var isle := floes[_rng.randi_range(0, floes.size() - 1)]
	for other in splashes:
		if other.isle == isle:
			return null
	var angle := _rng.randf() * TAU
	var splash := Splash.new()
	splash.isle = isle
	splash.origin = Vector2.from_angle(angle) * (isle.radius_at(angle) - 2.0)
	splash.direction = -Vector2.from_angle(angle)
	splash.width = minf(_rng.randf_range(WIDTH.x, WIDTH.y), isle.inner * 1.1)
	splash.reach = minf(_rng.randf_range(REACH.x, REACH.y), isle.inner * 0.7)
	return splash


## Puts a splash in play (its decal, on the floe's node when it is on a floe).
func add(splash: Splash) -> void:
	count += 1
	var extent := splash.radius if splash.round else maxf(splash.reach, splash.width * 0.5)
	if splash.crack:
		extent = splash.to.length() + splash.width
	var size := ceili(extent / STEP) + 8
	var decal := SplashDecal.new()
	decal.half = size
	splash.material = ShaderMaterial.new()
	splash.material.shader = SHADER
	splash.material.set_shader_parameter("direction", splash.direction)
	splash.material.set_shader_parameter("reach_px", splash.reach / STEP)
	splash.material.set_shader_parameter("width_px", splash.width / STEP)
	splash.material.set_shader_parameter("size_px", float(size * 2 + 1))
	splash.material.set_shader_parameter("warn_time", splash.warn_time)
	splash.material.set_shader_parameter("cool_time", splash.cool_time)
	splash.material.set_shader_parameter("fade_time", splash.fade_time)
	splash.material.set_shader_parameter("round_px", splash.radius / STEP if splash.round else 0.0)
	splash.material.set_shader_parameter("crack_px", splash.to / STEP if splash.crack else Vector2.ZERO)
	splash.material.set_shader_parameter("crack_width_px", splash.width / STEP if splash.crack else 0.0)
	splash.material.set_shader_parameter("seed_offset", Vector2(_rng.randi_range(-4096, 4096), _rng.randi_range(-4096, 4096)))
	decal.material = splash.material
	decal.position = (splash.origin / STEP).round() * STEP
	splash.node = decal
	if splash.isle != null:
		(isle_nodes[splash.isle.id] as Node2D).add_child(decal)
	else:
		add_child(decal)
	splashes.append(splash)


func _remove(splash: Splash) -> void:
	splashes.erase(splash)
	if is_instance_valid(splash.node):
		# Out of the count at once (queue_free keeps it in its group till the frame ends).
		for group in splash.node.get_groups():
			splash.node.remove_from_group(group)
		splash.node.queue_free()


## A square of art pixels round the splash's origin; the shader draws the splash in it.
class SplashDecal extends Node2D:
	var half := 16
	static var _white: ImageTexture

	func _draw() -> void:
		if _white == null:
			var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
			image.fill(Color.WHITE)
			_white = ImageTexture.create_from_image(image)
		var side := (half * 2 + 1) * STEP
		draw_texture_rect(_white, Rect2(Vector2.ONE * -half * STEP, Vector2.ONE * side), false)
