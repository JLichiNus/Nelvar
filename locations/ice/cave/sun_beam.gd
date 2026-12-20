class_name NelvarSunBeam
extends Node2D
## The light of Тайник's prisms in the ice cave (GDD §3.9): the sun falls through a crack in
## the roof on the first prism (NelvarCaveData.Cache.shaft) and leaves it the way it is
## turned, on through every prism it meets (NelvarCaveData.trace_light()), until the walls.
## Followed again whenever a prism turns or the walls change (retrace()).
##
## Where the passage to Тайник was frozen shut the ice is like any other; only close by a
## faint warmth shows under it and water drips behind. The first time the light lands on it
## (within mouth_reach of the mouth) the puzzle is solved: the ice rings, every prism locks
## (the light can be moved no more) and the ice melts: steam rises, it hisses and glows
## warmer, and after `melt_time` it gives (melted: the map thaws the way in).
##
## Drawn over the dusk (a canvas layer above it): from the crack a pale column down to the
## first prism, a warm core with a soft glow along each leg at the prisms' heart height,
## motes drifting in it, a splash where it meets the walls. The light it sheds on the cave
## is the map's (flares()).
##
## It is what the map's Cache counts as the gate (is_dead(), health_share(); the console's
## thaw() and solve()).

signal melted

const STEP := NelvarIceData.PIXEL
const HEART := NelvarSunPrism.HEART
## The canvas layer it is drawn on (the dusk and the light are on 1, the HUD on 4).
const LAYER := 2
const CORE := Color(1.0, 0.96, 0.84, 0.9)
const HALO := Color(1.0, 0.76, 0.42, 0.2)
const MOTE := Color(1.0, 0.92, 0.7, 0.55)
const STEAM := Color8(214, 226, 236)
const WATER := Color8(150, 196, 226)
## The crack's column of light: how high it reaches over the first prism.
const COLUMN := 230.0
## Steam puffs off the mouth while the light is on it.
const STEAM_GAP := 0.14
const HISS := preload("res://assets/audio/sfx/beam_hiss.wav")
const SOLVED := preload("res://assets/audio/sfx/cache_chime_ice.wav")
const DRIP := preload("res://assets/audio/sfx/cache_drip.wav")
const HISS_VOLUME := -6.0
const DRIP_VOLUME := -14.0
## The dripping behind the ice is heard only this near.
const DRIP_REACH := 300.0


## The beam itself, on the canvas layer above the dusk.
class Ray:
	extends Node2D

	var beam: NelvarSunBeam
	var time := 0.0

	func _process(delta: float) -> void:
		time += delta
		queue_redraw()

	func _draw() -> void:
		if beam == null or beam.light == null or beam.light.points.size() < 2:
			return
		var points := beam.light.points
		var up := Vector2.UP * HEART
		var source := points[0] + up
		# The column from the crack down onto the first prism.
		var top := source + Vector2.UP * COLUMN
		var half_top := 18.0
		var half_low := 9.0
		draw_polygon(PackedVector2Array([top + Vector2(-half_top, 0.0), top + Vector2(half_top, 0.0),
			source + Vector2(half_low, -6.0), source + Vector2(-half_low, -6.0)]),
			PackedColorArray([Color(HALO, 0.0), Color(HALO, 0.0), Color(HALO, 0.35), Color(HALO, 0.35)]))
		for i in points.size() - 1:
			var a := ((points[i] + up) / STEP).round() * STEP
			var b := ((points[i + 1] + up) / STEP).round() * STEP
			var flicker := 0.85 + 0.15 * sin(time * 9.0 + i * 1.7)
			draw_line(a, b, Color(HALO, HALO.a * flicker), STEP * 4.0)
			draw_line(a, b, Color(HALO, HALO.a * 1.6 * flicker), STEP * 2.0)
			draw_line(a, b, Color(CORE, CORE.a * flicker), STEP)
			# Motes drifting along it.
			var length := a.distance_to(b)
			var across := (b - a).orthogonal().normalized()
			var count := int(length / 46.0)
			for k in count:
				var seed_value := float(k * 7 + i * 31)
				var t := fposmod(seed_value * 0.618 + time * (0.03 + 0.02 * fposmod(seed_value * 0.37, 1.0)), 1.0)
				var off := sin(time * 1.3 + seed_value) * STEP * 2.5
				var at := ((a.lerp(b, t) + across * off) / STEP).floor() * STEP
				draw_rect(Rect2(at, Vector2(STEP, STEP)), Color(MOTE, MOTE.a * (0.5 + 0.5 * sin(time * 3.0 + seed_value))))
		# The splash where it meets the walls (bigger and warmer while it melts them).
		var end := beam.light.end() + up
		var heat := beam.melt if beam.solved else 0.0
		var radius := STEP * (2.0 + 0.6 * sin(time * 7.0)) * (1.0 + heat * 0.5)
		draw_circle(end, radius * 2.0, Color(HALO, 0.25 + 0.15 * heat))
		draw_circle(end, radius, Color(CORE, 0.7))


var data: NelvarCaveData
var prisms: Array[NelvarSunPrism] = []
var melt_time := 3.0
## 0..1 toward melting the mouth open; solved once the light has found the mouth (the
## prisms locked), opened once it has melted.
var melt := 0.0
var solved := false
var opened := false
## A preview's (NelvarVisit.preview): no sound, no melting until release().
var held := false
## Where the light goes now.
var light: NelvarCaveData.Light

var _dirty := true
var _steam_wait := 0.0
var _time := 0.0
var _ray: Ray
var _hiss: AudioStreamPlayer2D
var _drip: AudioStreamPlayer2D


func setup(cave: NelvarCaveData, nodes: Array[NelvarSunPrism], seconds: float) -> void:
	data = cave
	prisms = nodes
	melt_time = maxf(seconds, 0.1)
	for prism in prisms:
		prism.turned.connect(retrace)


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Light"
	layer.layer = LAYER
	layer.follow_viewport_enabled = true
	add_child(layer)
	_ray = Ray.new()
	_ray.name = "Ray"
	_ray.beam = self
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_ray.material = add
	layer.add_child(_ray)
	var mouth := data.cache.mouth
	_hiss = _loop(HISS, HISS_VOLUME, 900.0)
	_hiss.name = "Hiss"
	_hiss.position = mouth
	_drip = _loop(DRIP, DRIP_VOLUME, DRIP_REACH)
	_drip.name = "Drip"
	_drip.position = mouth + data.cache.inward * 30.0
	if not held:
		_drip.play()
	_trace()


func _loop(stream: AudioStreamWAV, volume: float, reach: float) -> AudioStreamPlayer2D:
	var loop := stream.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = loop.data.size() / 2
	var player := AudioStreamPlayer2D.new()
	player.stream = loop
	player.bus = &"SFX"
	player.volume_db = volume
	player.max_distance = reach
	player.attenuation = 1.4
	add_child(player)
	return player


## The preview became the map played.
func release() -> void:
	if not held:
		return
	held = false
	for prism in prisms:
		prism.release()
	if not opened and is_inside_tree():
		_drip.play()


## A prism turned, or the walls changed: the light is followed again.
func retrace() -> void:
	_dirty = true


func _trace() -> void:
	var turns := PackedInt32Array()
	for prism in prisms:
		turns.append(prism.turn)
	light = data.trace_light(turns)
	for i in prisms.size():
		prisms[i].lit = light.lit.has(i)
	_dirty = false


func _physics_process(delta: float) -> void:
	if data == null:
		return
	_time += delta
	if _dirty:
		_trace()
	if opened or held:
		return
	if light.on_mouth and not solved:
		_solve_now()
	if solved:
		melt = minf(melt + delta / melt_time, 1.0)
		if not _hiss.playing:
			_hiss.play()
		_hiss.volume_db = HISS_VOLUME - 8.0 * (1.0 - melt)
		_steam_wait -= delta
		if _steam_wait <= 0.0:
			_steam_wait = STEAM_GAP
			var at := light.end() + Vector2.UP * HEART * randf_range(0.2, 1.2) \
				+ data.cache.inward.orthogonal() * randf_range(-1.0, 1.0) * data.cache.mouth_reach * 0.6
			NelvarPixelBurst.spawn(get_parent(), at, STEAM, 2, Vector2(20.0, 50.0), 0.9, 30.0, -30.0)
			if randf() < melt:
				NelvarPixelBurst.spawn(get_parent(), at, WATER, 1, Vector2(10.0, 30.0), 0.5, 40.0, 260.0)
		if melt >= 1.0:
			thaw()


## The light has found the mouth: the prisms lock, the ice rings.
func _solve_now() -> void:
	solved = true
	for prism in prisms:
		prism.locked = true
	NelvarOneShotSound.play(get_parent(), SOLVED, data.cache.mouth, -2.0, 0.8, 0.0)


## The mouth melts open now (also the console's /cache open).
func thaw() -> void:
	if opened:
		return
	opened = true
	solved = true
	melt = 1.0
	for prism in prisms:
		prism.locked = true
	_hiss.stop()
	_drip.stop()
	melted.emit()


## Every prism turned the right way (the console's /cache solve).
func solve() -> void:
	var cache := data.cache
	for i in prisms.size():
		if cache.prisms[i].aim >= 0:
			prisms[i].set_turn(cache.prisms[i].aim, true)
	retrace()


func is_dead() -> bool:
	return opened


## How much of the ice over the mouth is left.
func health_share() -> float:
	return 1.0 - melt


## The light it sheds on the cave near `view`, for the dusk and the glow (art pixel, radius
## in art pixels, strength): where it meets the walls, the lit prisms, and over the mouth
## the warmth under the ice (faint until the light is on it).
func flares(view: Rect2) -> Array[Vector4]:
	var list: Array[Vector4] = []
	if light == null or light.points.is_empty():
		return list
	var end := light.end() + Vector2.UP * HEART
	if view.has_point(end):
		var heat := melt if solved else 0.0
		list.append(Vector4(end.x / STEP, end.y / STEP, 10.0 + 8.0 * heat, 0.5 + 0.3 * heat))
	for index in light.lit:
		var spot := prisms[index].global_position + Vector2.UP * HEART
		if view.has_point(spot):
			list.append(Vector4(spot.x / STEP, spot.y / STEP, 9.0, 0.5))
	var mouth := data.cache.mouth
	if not opened and view.has_point(mouth) and not light.on_mouth:
		list.append(Vector4(mouth.x / STEP, mouth.y / STEP - 3.0, 6.0, 0.08 + 0.05 * sin(_time * 1.1)))
	return list
