class_name NelvarGeyser
extends Node2D
## A geyser of the islands (GDD §8, §3.9): a pool of water in a ring of the islands' lavender
## boulders, a column of water standing out of it, spray falling round. The Wanderer stepping
## into the pool on foot is thrown at once along an arc to `landing` (none: it throws nothing,
## `stepped_in` only). The column leans and the spray falls the way it throws, so where it
## throws reads from afar. A plug stone rolled into one (Тайник's) stops in it and STONE_WAIT
## later is thrown on too. Stopped (`flowing` off: the vent asleep), the water
## stands still. The big one (Тайник's vent) is wider and taller, and its basin fills as it
## wakes (`fill`). Enemies are not thrown.
##
## The pool and the rocks behind it lie flat under the actors (the Base child, z -1); the
## column, the spray and the rocks in front stand among the actors, y-sorted at the pool's
## middle. Both are drawn only while on screen. Behind a tree's crown it shows through as an
## outline (NelvarOcclusionOutline: the pool, its rocks and the column).

## The Wanderer stepped into the pool on foot (the big one: also when it throws nothing).
signal stepped_in

const STEP := NelvarPixelArt.PIXEL
## The pool's half axes and the column's half width and height (art px): the small one, the big one.
const POOL := Vector2(10.0, 5.5)
const JET := Vector2(4.4, 26.0)
const BIG_POOL := Vector2(22.0, 12.0)
const BIG_JET := Vector2(11.0, 64.0)
## The column surges this long after a throw.
const SURGE_TIME := 0.8
## A stone stops this long in it before it is thrown.
const STONE_WAIT := 1.0
const STONE := NelvarPropPainter.STONE
const STONE_OUTLINE := NelvarPropPainter.STONE_OUTLINE
## The column, dark to light, and its outline; the pool; foam and spray.
const JET_WATER: Array[Color] = [Color("3a66a8"), Color("5a92d0"), Color("84bce8"), Color("b4dcf6"), Color("e6f6ff")]
const OUTLINE := Color("28447a")
const POOL_WATER: Array[Color] = [Color("2c4c86"), Color("3c68a8"), Color("5a90cc"), Color("86b8e4"), Color("b8dcf4")]
const FOAM := Color("f2faff")
const SPRAY := Color("cfeafb")
## Wet ground round the pool; the empty basin of the big one.
const WET := Color(0.2, 0.28, 0.42, 0.22)
const BASIN: Array[Color] = [Color("2c3048"), Color("40465e"), Color("5a607a")]
const VAPOUR := Color(0.93, 0.96, 1.0, 0.5)
const THROW_SOUND := preload("res://assets/audio/sfx/flight_lift.tres")
## Its outline through a crown in front of it.
const SEEN_OUTLINE := Color(0.8, 0.92, 1.0, 0.85)
const SEEN_FILL := Color(0.7, 0.86, 1.0, 0.14)

## Where it throws (global; INF: nowhere) and the island there.
var landing := Vector2.INF
var target := -1
var big := false
## The column stands (off: a stone seated in it; the big one asleep).
var flowing := true
## The big one's basin: 0 dry, 1 full.
var fill := 1.0
## How hard the big one shakes as it wakes, 0..1.
var shake := 0.0
## A preview's (NelvarVisit.preview): it throws nothing until release().
var held := false
## Throws so far: of the Wanderer, of stones (tests).
var thrown_player := 0
var thrown_stones := 0

var _pool := POOL
var _jet := JET
var _way := Vector2.ZERO
var _salt := 0
var _time := 0.0
var _surge := 0.0
var _inside := false
var _stone: Node
var _base: Node2D
var _notifier: VisibleOnScreenNotifier2D
## Where it is drawn at the most (local): the notifier's and the outline's.
var _extent := Rect2()
## Baked: wet ground, the pool (or the empty basin) and the rocks behind it; the rocks in front.
var _back: ImageTexture
var _front: ImageTexture
var _corner := Vector2i.ZERO
## Each drop of spray: [angle, reach, speed, phase, size].
var _drops: Array[PackedFloat32Array] = []


## Call with `position` set (on the world's pixel grid).
func setup(at_landing: Vector2, target_island: int, appearance_seed: int, is_big := false) -> void:
	landing = at_landing
	target = target_island
	big = is_big
	_pool = BIG_POOL if big else POOL
	_jet = BIG_JET if big else JET
	_way = (landing - position).normalized() if landing.is_finite() else Vector2.ZERO
	var rng := RandomNumberGenerator.new()
	rng.seed = appearance_seed
	_salt = rng.randi() & 0xffff
	_drops.clear()
	for k in 44 if big else 18:
		var size := rng.randf_range(1.0, 3.6 if big else 2.6)
		_drops.append(PackedFloat32Array([rng.randf() * TAU, rng.randf_range(0.2, 1.1),
			rng.randf_range(0.7, 1.15), rng.randf(), floorf(size)]))
	_bake(rng)


func _ready() -> void:
	_base = Node2D.new()
	_base.name = "Base"
	_base.z_index = -1
	_base.draw.connect(_draw_base)
	add_child(_base)
	_notifier = VisibleOnScreenNotifier2D.new()
	var reach := Vector2(_pool.x + 14.0, _pool.y + 10.0) * STEP
	_extent = Rect2(-reach.x, -(_jet.y * 1.7 + 8.0) * STEP, reach.x * 2.0, (_jet.y * 1.7 + 8.0) * STEP + reach.y)
	_notifier.rect = _extent
	add_child(_notifier)
	var outline := NelvarOcclusionOutline.new()
	outline.name = "Outline"
	outline.sources.append(self)
	outline.outline_color = SEEN_OUTLINE
	outline.fill_color = SEEN_FILL
	add_child(outline)


func release() -> void:
	held = false


## How long one is in the air and how high, for a throw of this length.
func throw_time() -> float:
	return arc_time(global_position.distance_to(landing))


func throw_height() -> float:
	return arc_height(global_position.distance_to(landing))


static func arc_time(length: float) -> float:
	return clampf(length / 640.0, 0.9, 1.9)


static func arc_height(length: float) -> float:
	return 90.0 + length * 0.1


## True when a stone rolling at `point` drops into it (it throws, and none is in it already).
func catches(point: Vector2) -> bool:
	return not held and flowing and landing.is_finite() and not is_instance_valid(_stone) \
		and point.distance_to(global_position) < NelvarPlugStone.CATCH


## A stone stopped in it: the wait before it is thrown.
func take_stone(stone: Node) -> float:
	_stone = stone
	return STONE_WAIT


## Throws the stone in it to the landing.
func throw_stone(stone: Node) -> void:
	if stone != _stone:
		return
	_stone = null
	thrown_stones += 1
	stone.call(&"fly", landing, throw_time(), throw_height() + 40.0)
	gush()


## True when the point (feet) is in the pool.
func in_pool(point: Vector2) -> bool:
	var local := (point - global_position) / (_pool * STEP)
	return Vector2(local.x, local.y * 0.85).length() < 0.95


## The column leaps up a moment (a throw).
func surge() -> void:
	_surge = 1.0


func _physics_process(delta: float) -> void:
	_time += delta
	_surge = maxf(0.0, _surge - delta / SURGE_TIME)
	if _notifier != null and _notifier.is_on_screen():
		queue_redraw()
		_base.queue_redraw()
	if held:
		_inside = false
		return
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	var inside := player != null and not player.is_dead() and not player.is_falling() \
		and not player.is_airborne() and in_pool(player.global_position)
	if inside and not _inside:
		stepped_in.emit()
		if flowing and landing.is_finite():
			thrown_player += 1
			var time := throw_time()
			player.launch((landing - player.global_position) / time, throw_height(), time)
			gush()
	# Thrown, the Wanderer is in the air: out of it at once.
	_inside = inside and not player.is_airborne()


## The column leaps with a splash and a whoosh (a throw; the vent catching the Wanderer).
func gush() -> void:
	surge()
	NelvarOneShotSound.play(get_parent(), THROW_SOUND, global_position, -2.0, 0.8, 0.1)
	NelvarPixelBurst.spawn(get_parent(), global_position + Vector2(0.0, -_jet.y * STEP * 0.5),
		Color(SPRAY, 0.95), 10, Vector2(60.0, 150.0), 0.6, 40.0, -60.0)


# --- Baking ------------------------------------------------------------------------------

## The wet ground, the pool (the big one: its empty basin, the water drawn over it) and the
## rocks: those behind the pool's middle into _back, those in front into _front.
func _bake(rng: RandomNumberGenerator) -> void:
	var size_k := 1.9 if big else 1.0
	var rocks: Array[Array] = []
	var count := 14 if big else 9
	for k in count:
		var angle := TAU * (k + rng.randf_range(-0.3, 0.3)) / count
		var radius := rng.randf_range(2.0, 3.4) * size_k
		var ring := Vector2(cos(angle), sin(angle)) * (_pool + Vector2(radius * 0.45, radius * 0.25))
		rocks.append([ring, radius, rng.randf_range(0.0, 64.0)])
	rocks.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	var reach := Vector2i(ceili(_pool.x + 4.0 * size_k + 4.0), ceili(_pool.y + 4.0 * size_k + 4.0))
	_corner = -reach
	var size := reach * 2 + Vector2i.ONE
	var grid := Vector2i((position / STEP).floor()) + _corner
	var back := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var front := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var at := Vector2(x + _corner.x, y + _corner.y) + Vector2(0.5, 0.5)
			var cell := grid + Vector2i(x, y)
			var d := (at / _pool).length()
			var color := Color.TRANSPARENT
			if d <= 1.0:
				if big:
					# The basin: dark rock going down to the mouth.
					color = NelvarPixelArt.ramp(BASIN, 0.25 + d * 0.7 - (at.y / _pool.y) * 0.15, cell)
				else:
					var level := 0.75 - (1.0 - d) * 0.55 + (at.x / _pool.x) * 0.08 - (at.y / _pool.y) * 0.06
					color = NelvarPixelArt.ramp(POOL_WATER, level, cell)
					if d > 0.84:
						color = POOL_WATER[3] if NelvarPixelArt.bayer(cell) < 10 else POOL_WATER[4]
			elif d <= 1.35 and (1.35 - d) / 0.35 * 16.0 > NelvarPixelArt.bayer(cell) + 0.5:
				color = WET
			back.set_pixel(x, y, color)
	for rock: Array in rocks:
		var on := back if rock[0].y < 0.0 else front
		_bake_rock(on, rock[0], rock[1], rock[2], grid)
	_back = ImageTexture.create_from_image(back)
	_front = ImageTexture.create_from_image(front)


## A lit boulder standing on `foot` (art px from the middle), `radius` wide.
func _bake_rock(image: Image, foot: Vector2, radius: float, phase: float, grid: Vector2i) -> void:
	var axes := Vector2(radius, radius * 0.78)
	var middle := foot + Vector2(0.0, -radius * 0.32)
	var body := {}
	var light := NelvarPixelArt.LIGHT
	for y in range(floori(middle.y - axes.y * 1.2), ceili(middle.y + axes.y * 1.2) + 1):
		for x in range(floori(middle.x - axes.x * 1.2), ceili(middle.x + axes.x * 1.2) + 1):
			var at := Vector2(x, y) + Vector2(0.5, 0.5)
			var local := NelvarPixelArt.in_wobbly(at, middle, axes, Vector2(phase, phase * 0.7), 0.14, 0.62)
			if local.x == INF:
				continue
			var nz := sqrt(maxf(0.0, 1.0 - local.length_squared()))
			var lit := local.x * light.x + local.y * light.y + nz * light.z
			body[Vector2i(x, y)] = 0.32 + 0.52 * lit
	for cell: Vector2i in body:
		var px := cell - _corner
		if px.x < 0 or px.y < 0 or px.x >= image.get_width() or px.y >= image.get_height():
			continue
		var edge := false
		for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if not body.has(cell + side):
				edge = true
		var world_cell := grid + px
		var grain := NelvarPixelArt.value_noise(world_cell.x * 0.5, world_cell.y * 0.5, _salt) - 0.5
		image.set_pixelv(px, STONE_OUTLINE if edge else NelvarPixelArt.ramp(STONE, body[cell] + grain * 0.25, world_cell))


# --- Drawing -----------------------------------------------------------------------------

func _px(on: CanvasItem, x: float, y: float, color: Color) -> void:
	on.draw_rect(Rect2(Vector2(roundf(x), roundf(y)) * STEP, Vector2(STEP, STEP)), color)


## A row of pixels from `from` to `to` (inclusive) at `y`.
func _span(on: CanvasItem, from: float, to: float, y: float, color: Color) -> void:
	on.draw_rect(Rect2(Vector2(from, y) * STEP, Vector2(to - from + 1.0, 1.0) * STEP), color)


func _tex(on: CanvasItem, texture: Texture2D, shift: float) -> void:
	# One texel an art pixel: stretched to STEP.
	on.draw_texture_rect(texture, Rect2((Vector2(_corner) + Vector2(shift, 0.0)) * STEP,
		texture.get_size() * STEP), false)


func _shift() -> float:
	return roundf(randf_range(-1.0, 1.0) * shake) if shake > 0.0 else 0.0


## How high the column stands now (art px; 0: none).
func _height() -> float:
	if not flowing:
		return 0.0
	var pulse := 0.93 + 0.05 * sin(_time * 2.1) + 0.03 * sin(_time * 5.3 + 1.0)
	return _jet.y * pulse * (1.0 + 0.55 * _surge)


## Under the actors: the pool and the rocks behind it, the water of the big one's basin,
## ripples, the foam behind the column, vapour out of a sleeping vent.
func _draw_base() -> void:
	var shift := _shift()
	_tex(_base, _back, shift)
	var water := _pool
	if big:
		water = _pool * (0.25 + 0.75 * clampf(fill, 0.0, 1.0)) if fill > 0.0 else Vector2.ZERO
		if water.x > 0.0:
			for y in range(-ceili(water.y), ceili(water.y) + 1):
				var half := water.x * sqrt(maxf(0.0, 1.0 - pow((y + 0.5) / water.y, 2.0)))
				if half < 0.5:
					continue
				var deep := 1.0 - absf(y + 0.5) / water.y
				_span(_base, shift - roundf(half), shift + roundf(half) - 1.0, y,
					POOL_WATER[1] if deep > 0.45 else POOL_WATER[2])
	if water.x > 0.0:
		_draw_ripples(water)
	var height := _height()
	if height > 0.0:
		_draw_foam(height, true)
	elif big:
		# Asleep: a little vapour (and bubbles as it fills).
		var wisps := 3 + roundi(fill * 8.0) + roundi(shake * 10.0)
		for k in wisps:
			var phase := fmod(_time * (0.35 + 0.05 * (k % 3)) + k / float(wisps), 1.0)
			var at := Vector2(sin(_time * 1.3 + k * 1.7) * _pool.x * 0.4, -phase * (14.0 + fill * 10.0))
			_px(_base, at.x, at.y, Color(VAPOUR, VAPOUR.a * (1.0 - phase)))
		if fill > 0.0:
			for k in 4 + roundi(shake * 8.0):
				var phase := fmod(_time * 1.1 + k * 0.37, 1.0)
				var at := Vector2(NelvarPixelArt.hash01(k, floori(_time * 1.1 + k * 0.37), _salt) - 0.5,
					NelvarPixelArt.hash01(k, floori(_time * 1.1 + k * 0.37), _salt + 1) - 0.5) * water * 1.4
				if phase < 0.7:
					_px(_base, at.x, at.y, Color(FOAM, 0.8 * (1.0 - phase)))


## Rings running out over the water toward the rocks.
func _draw_ripples(water: Vector2) -> void:
	var from := (_jet.x + 1.5) / water.x if _height() > 0.0 else 0.2
	var rings := 3 if big else 2
	for ring in rings:
		var phase := fmod(_time * (0.55 if flowing else 0.25) + ring / float(rings), 1.0)
		var scale := lerpf(from, 0.92, phase)
		var steps := ceili(water.x * scale * 4.0)
		for k in steps:
			var angle := TAU * k / steps
			if NelvarPixelArt.hash01(k, ring + floori(_time * 2.0), _salt) < 0.35:
				continue
			var at := Vector2(cos(angle), sin(angle)) * water * scale
			_px(_base, at.x, at.y, Color(POOL_WATER[4], 0.65 * (1.0 - phase)))


## The churning foam where the column leaves the water: its back half (under the column) or
## its front half.
func _draw_foam(height: float, behind: bool) -> void:
	var on: CanvasItem = _base if behind else self
	var radius := Vector2(_jet.x + 1.6, (_jet.x + 1.6) * 0.45) * (1.0 + 0.3 * _surge)
	var steps := ceili(radius.x * 5.0)
	for k in steps:
		var angle := TAU * k / steps
		if (sin(angle) < 0.0) != behind:
			continue
		var churn := NelvarPixelArt.hash01(k, floori(_time * 12.0), _salt + 3)
		var at := Vector2(cos(angle), sin(angle)) * radius * (0.85 + churn * 0.3)
		_px(on, at.x, at.y, Color(FOAM, 0.6 + churn * 0.4))
	if behind and height > 0.0:
		for k in 6:
			var phase := fmod(_time * 0.6 + k / 6.0, 1.0)
			var at := Vector2(sin(_time + k * 2.1) * radius.x * 1.3, -phase * 6.0 + radius.y)
			_px(on, at.x, at.y, Color(FOAM, 0.35 * (1.0 - phase)))


## Among the actors: the column, the front foam, the spray, the rocks in front.
func _draw() -> void:
	var height := _height()
	var shift := _shift()
	if height > 0.0:
		_draw_column(height, shift)
		_draw_foam(height, false)
		_draw_spray(height)
	_tex(self, _front, shift)


## Its outline's source (NelvarOcclusionOutline): where it is drawn, and its silhouette: the
## pool with the rocks round it, the column.
func outline_rect() -> Rect2:
	return _extent


func draw_outline(on: CanvasItem) -> void:
	_tex(on, _back, 0.0)
	_tex(on, _front, 0.0)
	var height := _height()
	if height <= 0.0:
		return
	var spans: Array[Vector2] = _column(height, 0.0)[0]
	for r in spans.size():
		if spans[r].x <= spans[r].y:
			_span(on, spans[r].x, spans[r].y, -r, Color.WHITE)


## The column's rows, bottom up: [the spans (from, to; from > to: none), their middles].
func _column(height: float, shift: float) -> Array:
	var rows := ceili(height)
	var width := _jet.x * (1.0 + 0.3 * _surge)
	var lean := _way.x * height * 0.2
	var ragged := 0.55 if big else 0.7
	var spans: Array[Vector2] = []
	var middles := PackedFloat32Array()
	for r in rows + 1:
		var t := r / height
		var middle := lean * t * t + sin(_time * 2.3 + r * 0.17) * 0.6 * t + shift
		# Wide where it leaves the water, a little narrower, then the crown, rounded on top.
		var profile := 1.0 + 0.3 * (1.0 - smoothstep(0.0, 0.16, t)) - 0.2 * t + 0.42 * smoothstep(0.55, 0.86, t)
		if t > 0.84:
			profile *= sqrt(maxf(0.0, 1.0 - pow((t - 0.84) / 0.16, 2.0)))
		var flow := r * 0.3 - _time * 6.5
		var left := width * profile * (1.0 + (NelvarPixelArt.value_noise(flow, 0.5, _salt) - 0.5) * ragged)
		var right := width * profile * (1.0 + (NelvarPixelArt.value_noise(flow, 9.5, _salt) - 0.5) * ragged)
		spans.append(Vector2(roundf(middle - left), roundf(middle + right)) if left + right >= 1.2 else Vector2(1.0, 0.0))
		middles.append(middle)
	return [spans, middles]


## The column: a wide body of water, ragged at the edges, lit from the right, streaks and
## pockets running up it, swelling into a crown on top; it leans the way it throws.
func _draw_column(height: float, shift: float) -> void:
	var column := _column(height, shift)
	var spans: Array[Vector2] = column[0]
	var middles: PackedFloat32Array = column[1]
	for r in spans.size():
		var span := spans[r]
		if span.x > span.y:
			continue
		var above := spans[r + 1] if r + 1 < spans.size() else Vector2(1.0, 0.0)
		var below := spans[r - 1] if r > 0 else span
		var half := maxf((span.y - span.x) * 0.5, 0.5)
		for x in range(int(span.x), int(span.y) + 1):
			var color: Color
			if x == int(span.x) or x == int(span.y) or x < above.x or x > above.y:
				color = OUTLINE
			else:
				var u := (x - middles[r]) / half
				var level := 0.48 + 0.34 * u
				var streak := NelvarPixelArt.value_noise(x * 0.7, r * 0.2 - _time * 7.0, _salt + 1)
				var pocket := NelvarPixelArt.value_noise(x * 0.45, r * 0.32 - _time * 5.0, _salt + 2)
				if pocket > 0.8 and r > 2 and x > span.x + 1 and x < span.y - 1:
					# A pocket of air in the water: dark-rimmed.
					color = OUTLINE if pocket < 0.84 else JET_WATER[1]
				else:
					if streak > 0.66:
						level += 0.32
					elif streak < 0.22:
						level -= 0.18
					if x >= below.y and x == int(span.y) - 1:
						level += 0.2
					color = NelvarPixelArt.ramp(JET_WATER, level, Vector2i(x, r))
			_px(self, x, -r, color)


## Drops and blobs of water flung off the crown, falling round the pool, more the way it
## throws; a splash where each comes down.
func _draw_spray(height: float) -> void:
	var top := height * 0.82
	var lean := _way.x * height * 0.2
	for drop in _drops:
		var phase := fmod(_time * drop[2] * (0.75 + 0.6 * _surge) + drop[3], 1.0)
		var out := Vector2.from_angle(drop[0])
		if _way != Vector2.ZERO:
			out = (out + _way * 0.9).normalized()
		var ground := out * (_jet.x + _pool.x * drop[1] * 1.3) * phase
		var lift := top * (1.0 - phase * phase) + height * 0.3 * 4.0 * phase * (1.0 - phase)
		var at := Vector2(lean * (1.0 - phase) + ground.x + out.x * _jet.x * 0.6, ground.y * 0.55 - lift)
		if phase > 0.92:
			_px(self, at.x - 1.0, at.y, Color(FOAM, 0.75))
			_px(self, at.x + 1.0, at.y, Color(FOAM, 0.75))
			_px(self, at.x, at.y - 1.0, Color(SPRAY, 0.5))
			continue
		var size := int(drop[4])
		for y in size:
			for x in size:
				var color := JET_WATER[3]
				if x == 0 and y == 0 or size == 1:
					color = FOAM
				elif y == size - 1 or x == 0:
					color = JET_WATER[2]
				_px(self, at.x + x, at.y + y, color)
		for x in size:
			_px(self, at.x + x, at.y + size, Color(OUTLINE, 0.85))
