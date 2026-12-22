class_name NelvarEarthSpout
extends Node2D
## An earth spout round the vent of the islands' Тайник (GDD §3.9, NelvarWorldData.Cache.sockets):
## a low mound of earth split by a crack, out of which a tall narrow blade of water runs,
## spray falling round it. It throws nothing: the Wanderer walks through it, so it does not
## stand in the way. A plug stone rolled into it (NelvarSkyPipe takes it in) wedges in the
## crack and stops it (`stop()`): the blade sinks over STOP_TIME, the mound is left wet and
## dries, now and then water seeps round the stone.
##
## The mound lies flat under the actors (the Base child, z -1); the blade, the froth and the
## spray stand among the actors, y-sorted at the crack. Both are drawn only while on screen.
## Behind a tree's crown it shows through as an outline (NelvarOcclusionOutline: the mound and
## the blade).

const STEP := NelvarPixelArt.PIXEL
## The mound's half axes and the crack's half length (art px); the middle of the crack, where
## the stone wedges, this far either side.
const MOUND := Vector2(12.0, 6.0)
const CRACK_HALF := 8
const SOCKET := 3
## How much the crack runs aslant (rows an art px), how much it zigzags.
const CRACK_SLANT := 0.3
const CRACK_ZIGZAG := 2.6
## The blade: how high it stands (art px), its half width at the crack.
const BLADE_HEIGHT := 50.0
const BLADE_WIDTH := 2.6
## Stopped, the blade sinks this long; the mound dries this long after.
const STOP_TIME := 1.0
const DRY_TIME := 6.0
## Earth, dark to light, and its outline; the crack's depth.
const EARTH: Array[Color] = [Color("5a4a48"), Color("74625a"), Color("8c7a6c"), Color("a29080"), Color("b8a896")]
const EARTH_OUTLINE := Color("43383e")
const CRACK := Color("241c24")
const CRACK_WALL := Color("3e3036")
const STONE := NelvarPropPainter.STONE
const STONE_OUTLINE := NelvarPropPainter.STONE_OUTLINE
## The blade, dark to light, and its outline; the water in the crack; foam and spray.
const JET_WATER: Array[Color] = [Color("3a66a8"), Color("5a92d0"), Color("84bce8"), Color("b4dcf6"), Color("e6f6ff")]
const OUTLINE := Color("28447a")
const POOL_WATER: Array[Color] = [Color("2c4c86"), Color("3c68a8"), Color("5a90cc"), Color("86b8e4"), Color("b8dcf4")]
const FOAM := Color("f2faff")
const SPRAY := Color("cfeafb")
## Its outline through a crown in front of it (the plug stones' too).
const SEEN_OUTLINE := Color(0.8, 0.92, 1.0, 0.85)
const SEEN_FILL := Color(0.7, 0.86, 1.0, 0.14)
const WET := Color(0.12, 0.14, 0.28, 0.32)

## The blade runs (off: a stone stops it).
var flowing := true

var _salt := 0
var _time := 0.0
## Since it was stopped (INF: it runs).
var _stopped := INF
var _base: Node2D
var _notifier: VisibleOnScreenNotifier2D
## Where it is drawn at the most (local): the notifier's and the outline's.
var _extent := Rect2()
var _mound: ImageTexture
var _corner := Vector2i.ZERO
## The crack's row at each x from -CRACK_HALF (art px).
var _crack_rows := PackedInt32Array()
## Each drop of spray: [angle, reach, speed, phase, size].
var _drops: Array[PackedFloat32Array] = []


## Call with `position` set (on the world's pixel grid).
func setup(appearance_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = appearance_seed
	_salt = rng.randi() & 0xffff
	_crack_rows.clear()
	var slant := CRACK_SLANT * (1.0 if _salt & 1 else -1.0)
	for x in range(-CRACK_HALF, CRACK_HALF + 1):
		var out := absi(x) - SOCKET
		var zigzag := (NelvarPixelArt.value_noise(x * 0.55, 0.5, _salt) - 0.5) * CRACK_ZIGZAG * minf(out / 2.0, 1.0)
		_crack_rows.append(0 if out <= 0 else roundi(slant * signi(x) * out + zigzag))
	_drops.clear()
	for k in 16:
		_drops.append(PackedFloat32Array([rng.randf() * TAU, rng.randf_range(0.4, 1.3),
			rng.randf_range(0.8, 1.2), rng.randf(), floorf(rng.randf_range(1.0, 2.8))]))
	_bake(rng)


func _ready() -> void:
	_base = Node2D.new()
	_base.name = "Base"
	_base.z_index = -1
	_base.draw.connect(_draw_base)
	add_child(_base)
	_notifier = VisibleOnScreenNotifier2D.new()
	var top := (BLADE_HEIGHT * 1.2 + 10.0) * STEP
	var reach := Vector2(MOUND.x + 18.0, MOUND.y + 8.0) * STEP
	_extent = Rect2(-reach.x, -top, reach.x * 2.0, top + reach.y)
	_notifier.rect = _extent
	add_child(_notifier)
	var outline := NelvarOcclusionOutline.new()
	outline.name = "Outline"
	outline.sources.append(self)
	outline.outline_color = SEEN_OUTLINE
	outline.fill_color = SEEN_FILL
	add_child(outline)


## A stone wedged in the crack: the blade sinks. `at_once`: no sinking (the console, a
## restored map).
func stop(at_once := false) -> void:
	if not flowing:
		return
	flowing = false
	_stopped = STOP_TIME + DRY_TIME if at_once else 0.0


func _physics_process(delta: float) -> void:
	_time += delta
	if _stopped != INF:
		_stopped += delta
	if _notifier != null and _notifier.is_on_screen():
		queue_redraw()
		_base.queue_redraw()


# --- Baking ------------------------------------------------------------------------------

## The mound: dark earth lit as a low dome, a lip in front, a few clods and lavender pebbles,
## damp toward the crack; the crack across it, water at its bottom.
func _bake(rng: RandomNumberGenerator) -> void:
	var reach := Vector2i(ceili(MOUND.x * 1.2) + 2, ceili(MOUND.y * 1.2) + 2)
	_corner = -reach
	var size := reach * 2 + Vector2i.ONE
	var grid := Vector2i((position / STEP).floor()) + _corner
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var phase := Vector2(rng.randf_range(0.0, 64.0), rng.randf_range(0.0, 64.0))
	var light := NelvarPixelArt.LIGHT
	var body := {}
	for y in size.y:
		for x in size.x:
			var at := Vector2(x + _corner.x, y + _corner.y) + Vector2(0.5, 0.5)
			var local := NelvarPixelArt.in_wobbly(at, Vector2.ZERO, MOUND, phase, 0.16)
			if local.x != INF:
				body[Vector2i(x, y)] = local
	for cell: Vector2i in body:
		var local: Vector2 = body[cell]
		var world_cell := grid + cell
		var at := cell + _corner
		var color: Color
		if not body.has(cell + Vector2i.DOWN):
			color = EARTH_OUTLINE
		elif not body.has(cell + Vector2i.LEFT) or not body.has(cell + Vector2i.RIGHT):
			color = EARTH[1]
		else:
			var nz := sqrt(maxf(0.0, 1.0 - local.length_squared()))
			var lit := local.x * light.x + local.y * light.y + nz * light.z
			var grain := NelvarPixelArt.value_noise(world_cell.x * 0.6, world_cell.y * 0.6, _salt) - 0.5
			var damp := 0.0
			if absi(at.x) <= CRACK_HALF + 2:
				damp = maxf(0.0, 1.0 - absf(at.y - _row(at.x)) / 3.5) * 0.3
			color = NelvarPixelArt.ramp(EARTH, 0.22 + 0.62 * lit + grain * 0.3 - damp, world_cell)
		image.set_pixelv(cell, color)
	# Clods and pebbles on it.
	for k in 7:
		var at := Vector2i(roundi(rng.randf_range(-0.75, 0.75) * MOUND.x), roundi(rng.randf_range(-0.7, 0.6) * MOUND.y))
		if absi(at.y - _row(at.x)) < 3 or not body.has(at - _corner) or not body.has(at - _corner + Vector2i.RIGHT):
			continue
		var cell := at - _corner
		if k < 3:
			image.set_pixelv(cell, NelvarPixelArt.ramp(STONE, 0.75, grid + cell))
			image.set_pixelv(cell + Vector2i.RIGHT, STONE[1])
			image.set_pixelv(cell + Vector2i.DOWN, STONE_OUTLINE)
		else:
			image.set_pixelv(cell, EARTH[4])
			image.set_pixelv(cell + Vector2i.RIGHT, EARTH[3])
			image.set_pixelv(cell + Vector2i.DOWN, EARTH[1])
	# The crack: wider in the middle, where the stone wedges (its far wall, water standing at
	# its bottom), thinning to a hairline at the ends, a short branch off one end; a lit lip
	# under it, a shadowed one over it.
	var put := func(at: Vector2i, color: Color) -> void:
		if body.has(at - _corner):
			image.set_pixelv(at - _corner, color)
	for x in range(-CRACK_HALF, CRACK_HALF + 1):
		var row := _row(x)
		var deep := 1 if absi(x) <= SOCKET + 1 else 0
		if absi(x) <= SOCKET:
			put.call(Vector2i(x, row - 2), EARTH[0])
			put.call(Vector2i(x, row - 1), CRACK_WALL)
			put.call(Vector2i(x, row), POOL_WATER[0] if absi(x) < SOCKET else CRACK)
		else:
			put.call(Vector2i(x, row - deep - 1), EARTH[1])
			for y in range(row - deep, row + 1):
				put.call(Vector2i(x, y), CRACK)
			# Joined to the next column where the row steps.
			var next := _row(x + signi(x))
			if absi(x) < CRACK_HALF and absi(next - row) > 1:
				put.call(Vector2i(x, row + signi(next - row)), CRACK)
		put.call(Vector2i(x, row + 1), EARTH[3] if absi(x) <= SOCKET else EARTH[2])
	var end := CRACK_HALF - 2 if _salt & 2 else -CRACK_HALF + 2
	for k in 3:
		put.call(Vector2i(end + signi(end) * k, _row(end) + 1 + k), CRACK)
	_mound = ImageTexture.create_from_image(image)


## The crack's row at `x` (art px from the middle).
func _row(x: int) -> int:
	return _crack_rows[clampi(x, -CRACK_HALF, CRACK_HALF) + CRACK_HALF]


# --- Drawing -----------------------------------------------------------------------------

func _px(on: CanvasItem, x: float, y: float, color: Color) -> void:
	on.draw_rect(Rect2(Vector2(roundf(x), roundf(y)) * STEP, Vector2(STEP, STEP)), color)


## How high the blade stands now (art px; 0: none).
func _height() -> float:
	var full := BLADE_HEIGHT * (0.94 + 0.04 * sin(_time * 2.7) + 0.03 * sin(_time * 7.1 + 1.0))
	if flowing:
		return full
	return full * (1.0 - smoothstep(0.0, STOP_TIME, _stopped))


## How wet the mound is, 0..1: soaked while it runs, drying after it stopped.
func _wet() -> float:
	if flowing:
		return 0.75
	return 0.75 * (1.0 - clampf((_stopped - STOP_TIME) / DRY_TIME, 0.0, 1.0))


## Under the actors: the mound, its wetness, the water glinting in the crack; stopped, water
## seeping round the stone now and then.
func _draw_base() -> void:
	_base.draw_texture_rect(_mound, Rect2(Vector2(_corner) * STEP, _mound.get_size() * STEP), false)
	var wet := _wet()
	if wet > 0.0:
		for y in range(-ceili(MOUND.y) - 1, ceili(MOUND.y) + 2):
			for x in range(-ceili(MOUND.x) - 2, ceili(MOUND.x) + 3):
				var out := (Vector2(x, y) / (MOUND + Vector2(2.0, 1.5))).length()
				if out < 1.0 and (1.0 - out * out) * wet * 16.0 > NelvarPixelArt.bayer(Vector2i(x, y)) + 0.5:
					_px(_base, x, y, WET)
	if flowing:
		return
	# Water seeping out of the crack either side of the stone.
	var cycle := _time / 2.2 + (_salt % 100) * 0.01
	var phase := fmod(cycle, 1.0)
	var side := -1 if NelvarPixelArt.hash01(floori(cycle), 0, _salt) < 0.5 else 1
	var at := side * (SOCKET + 2 + floori(NelvarPixelArt.hash01(floori(cycle), 1, _salt) * 3.0))
	if phase < 0.4:
		_px(_base, at, _row(at), POOL_WATER[3])
	elif phase < 0.5:
		_px(_base, at, _row(at) - 1, Color(FOAM, 0.7))


## Among the actors: the blade, the froth where it leaves the crack, the spray.
func _draw() -> void:
	var height := _height()
	if height <= 0.5:
		return
	var strength := height / BLADE_HEIGHT
	_draw_blade(height)
	_draw_froth(strength)
	_draw_spray(height)


## Water frothing out of the crack either side of the blade.
func _draw_froth(rise: float) -> void:
	for x in range(-CRACK_HALF + 1, CRACK_HALF):
		var churn := NelvarPixelArt.hash01(x, floori(_time * 14.0), _salt + 5)
		if churn > 0.25 + rise * 0.5:
			continue
		var row := _row(x)
		var up := floorf(churn * (1.0 + rise * 3.0))
		for k in int(up) + 1:
			_px(self, x, row - k, FOAM if k == up else JET_WATER[3])


## Its outline's source (NelvarOcclusionOutline): where it is drawn, and its silhouette: the
## mound, the blade.
func outline_rect() -> Rect2:
	return _extent


func draw_outline(on: CanvasItem) -> void:
	on.draw_texture_rect(_mound, Rect2(Vector2(_corner) * STEP, _mound.get_size() * STEP), false)
	var height := _height()
	if height <= 0.5:
		return
	var spans: Array[Vector2] = _blade(height)[0]
	for r in spans.size():
		if spans[r].x <= spans[r].y:
			on.draw_rect(Rect2(Vector2(spans[r].x, -r) * STEP, Vector2(spans[r].y - spans[r].x + 1.0, 1.0) * STEP), Color.WHITE)


## The blade's rows, bottom up: [the spans (from, to; from > to: none), their middles].
func _blade(height: float) -> Array:
	var rows := ceili(height)
	var spans: Array[Vector2] = []
	var middles := PackedFloat32Array()
	for r in rows + 1:
		var t := r / height
		var middle := sin(_time * 3.1 + r * 0.21) * 0.7 * t
		# Narrow at the crack, fanning out a little, ragged and thinning at the top.
		var profile := 0.8 + 0.7 * smoothstep(0.0, 0.75, t)
		if t > 0.8:
			profile *= sqrt(maxf(0.0, 1.0 - pow((t - 0.8) / 0.2, 2.0)))
		var flow := r * 0.32 - _time * 8.0
		var left := BLADE_WIDTH * profile * (1.0 + (NelvarPixelArt.value_noise(flow, 0.5, _salt) - 0.5) * 0.7)
		var right := BLADE_WIDTH * profile * (1.0 + (NelvarPixelArt.value_noise(flow, 9.5, _salt) - 0.5) * 0.7)
		var gap := t > 0.86 and NelvarPixelArt.value_noise(r * 0.6, _time * 6.0, _salt + 4) > 0.62
		spans.append(Vector2(roundf(middle - left), roundf(middle + right)) if left + right >= 1.2 and not gap else Vector2(1.0, 0.0))
		middles.append(middle)
	return [spans, middles]


## The blade of water out of the crack: narrow, ragged at the edges, lit from the right,
## streaks running up it, breaking into blobs at the top.
func _draw_blade(height: float) -> void:
	var blade := _blade(height)
	var spans: Array[Vector2] = blade[0]
	var middles: PackedFloat32Array = blade[1]
	for r in spans.size():
		var span := spans[r]
		if span.x > span.y:
			continue
		var above := spans[r + 1] if r + 1 < spans.size() else Vector2(1.0, 0.0)
		var half := maxf((span.y - span.x) * 0.5, 0.5)
		for x in range(int(span.x), int(span.y) + 1):
			var color: Color
			if x == int(span.x) or x == int(span.y) or x < above.x or x > above.y:
				color = OUTLINE
			else:
				var level := 0.5 + 0.34 * (x - middles[r]) / half
				var streak := NelvarPixelArt.value_noise(x * 0.8, r * 0.18 - _time * 9.0, _salt + 1)
				if streak > 0.64:
					level += 0.32
				elif streak < 0.24:
					level -= 0.2
				color = NelvarPixelArt.ramp(JET_WATER, level, Vector2i(x, r))
			_px(self, x, -r, color)


## Drops flung off the top of the blade, falling round the mound; a splash where each comes
## down.
func _draw_spray(height: float) -> void:
	for drop in _drops:
		var phase := fmod(_time * drop[2] * 0.8 + drop[3], 1.0)
		var out := Vector2.from_angle(drop[0])
		var top := height * (0.6 + 0.3 * drop[1])
		var ground := out * (BLADE_WIDTH + MOUND.x * drop[1] * 1.1) * phase
		var lift := top * (1.0 - phase * phase) + 8.0 * 4.0 * phase * (1.0 - phase)
		var at := Vector2(ground.x, ground.y * 0.55 - lift)
		if phase > 0.92:
			_px(self, at.x - 1.0, at.y, Color(FOAM, 0.75))
			_px(self, at.x + 1.0, at.y, Color(FOAM, 0.75))
			continue
		var size := int(drop[4])
		for y in size:
			for x in size:
				_px(self, at.x + x, at.y + y, FOAM if x == 0 and y == 0 or size == 1 else JET_WATER[3])
		for x in size:
			_px(self, at.x + x, at.y + size, Color(OUTLINE, 0.85))
