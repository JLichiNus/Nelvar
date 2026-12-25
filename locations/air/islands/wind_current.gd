class_name NelvarWindCurrent
extends Node2D
## A wind current of the islands (GDD §8): a river of wind between two islands, one a link
## (NelvarWorldData.Link). It has a mouth at both ends, a swirl on the ground just in from the
## shore, and blows away from the one stepped into: whoever comes in from an island is carried
## to the other and set down there, a little further inland than the mouth.
##
## Whoever steps into a mouth, or comes down on it over the sky (off a brink, out of a flight),
## is taken (takes()), and sense_at() says which way: +1 from the first island to the second, -1
## back. The map carries the Wanderer along it (flow(): its way at SPEED, a pull back to its
## middle), a plug stone rides it too (NelvarPlugStone), each the way it came in, and
## so do the enemies that go on foot, crossing after the Wanderer (the map's _carry_enemies()).
##
## Drawn under the actors, only while on screen: a band baked once (dithered, its edges
## brighter), a swirl at each mouth, streaks, chevrons and a few leaves. Calm, they run out over
## the sky from both ends and die down before the middle; carrying (blow()), all of them run
## its whole length the rider's way. A low wind sound hangs at each mouth.

const STEP := NelvarPixelArt.PIXEL
## Its half width, and how much further out a rider is still held.
const HALF_WIDTH := 32.0
const HOLD := 10.0
## How fast it carries, and how hard it pulls a rider back to its middle (per unit off it).
const SPEED := 450.0
const CENTERING := 2.5
## Within this of the far end it sets one down.
const END := 16.0
## On the ground a mouth takes this far in from the shore: well short of where it sets one down.
const MOUTH := 46.0
## Taken over the sky, one goes the way they were moving if they moved this fast, at least this
## much of it along the current; otherwise away from the nearer end.
const DRIFT := 60.0
const DRIFT_ALONG := 0.35
## Calm, its wind runs at this share of SPEED; it picks up and dies down this fast (a second),
## BLOW_HOLD after its last rider.
const CALM := 0.4
const PICK_UP := 6.0
const DIE_DOWN := 2.5
const BLOW_HOLD := 0.25
## The swirl at a mouth: how wide, how fast it turns (turns a second).
const SWIRL := 22.0
const SWIRL_TURNS := 1.4
## Blue against the white clouds: the band's dither, its edges, the streaks (head bright, tail
## dark), the chevrons down its middle pointing the way it blows, CHEVRON_EVERY apart.
const BAND := Color(0.55, 0.76, 0.98, 0.42)
const EDGE := Color(0.33, 0.55, 0.88, 0.8)
const STREAK := Color("4a78c8")
const STREAK_HEAD := Color("e8f6ff")
const CHEVRON := Color(0.3, 0.52, 0.86, 0.75)
const CHEVRON_EVERY := 56.0
## The Wanderer's shadow on it (half axes, art px): where they are between its edges.
const SHADOW := Color(0.14, 0.24, 0.46, 0.45)
const SHADOW_HALF := Vector2(4.0, 2.0)
const LEAVES: Array[Color] = [Color("9ccf7a"), Color("c4b2e6"), Color("e8f0c8")]
const SOUND := preload("res://assets/audio/sfx/wind.wav")
const SOUND_DB := -20.0
const SOUND_REACH := 520.0

## Its points (global: the map's own space), from the first island to the second.
var points := PackedVector2Array()
## The two islands.
var island_a := -1
var island_b := -1
## How far along it leaves the first island's ground, and comes onto the second's.
var shore_a := 0.0
var shore_b := 0.0
var length := 0.0
## A preview's (NelvarVisit.preview): it takes nothing until release().
var held := false
## The Wanderer's ground point while it carries them (the map's; INF: not carried).
var rider := Vector2.INF
## Riders it set down (tests).
var carried := 0

var _lengths := PackedFloat32Array()
var _bounds := Rect2()
var _band: ImageTexture
var _band_corner := Vector2.ZERO
var _notifier: VisibleOnScreenNotifier2D
var _time := 0.0
## The way it blows (the last rider's), how much of it (0 calm, 1 carrying), how long it still
## counts as ridden, and how far its wind has run, carrying and calm.
var _sense := 1.0
var _blow := 0.0
var _ridden := 0.0
var _run := 0.0
var _calm := 0.0
## Its wind has run on since it was last drawn.
var _moved := false
## Each streak: [phase, side (-1..1), art px long, speed share]; each leaf: [phase, side, wobble
## phase, colour].
var _streaks: Array[PackedFloat32Array] = []
var _leaves: Array[PackedFloat32Array] = []


## `flow_points`: its points, from the first island to the second; `world`: to tell where the
## shores are; `band`: its band, painted ahead (paint_band()), painted now without it.
func setup(flow_points: PackedVector2Array, first: int, second: int, world: NelvarWorldData,
		appearance_seed: int, band: Image = null) -> void:
	points = flow_points
	island_a = first
	island_b = second
	_lengths = _lengths_of(points)
	length = _lengths[-1]
	_bounds = _bounds_of(points)
	shore_a = 0.0
	while shore_a < length and world.island_at(point_at(shore_a)) == island_a:
		shore_a += 4.0
	shore_b = length
	while shore_b > shore_a and world.island_at(point_at(shore_b)) == island_b:
		shore_b -= 4.0
	var rng := RandomNumberGenerator.new()
	rng.seed = appearance_seed
	_streaks.clear()
	for k in maxi(6, roundi(length / 26.0)):
		_streaks.append(PackedFloat32Array([rng.randf(), rng.randf_range(-0.85, 0.85),
			rng.randi_range(3, 7), rng.randf_range(0.8, 1.15)]))
	_leaves.clear()
	for k in maxi(2, roundi(length / 140.0)):
		_leaves.append(PackedFloat32Array([rng.randf(), rng.randf_range(-0.6, 0.6),
			rng.randf() * TAU, rng.randi_range(0, LEAVES.size() - 1)]))
	_band = ImageTexture.create_from_image(band if band != null else paint_band(points))
	_band_corner = (_bounds.position / STEP).floor() * STEP


## How far along the flow each of its points is.
static func _lengths_of(flow_points: PackedVector2Array) -> PackedFloat32Array:
	var lengths := PackedFloat32Array()
	lengths.resize(flow_points.size())
	var along := 0.0
	for i in flow_points.size():
		if i > 0:
			along += flow_points[i - 1].distance_to(flow_points[i])
		lengths[i] = along
	return lengths


## All that is drawn of a flow lies in this.
static func _bounds_of(flow_points: PackedVector2Array) -> Rect2:
	var bounds := Rect2(flow_points[0], Vector2.ZERO)
	for point in flow_points:
		bounds = bounds.expand(point)
	return bounds.grow(HALF_WIDTH + SWIRL + 8.0)


func _ready() -> void:
	# In the middle of what it watches: Godot counts a notifier's own origin as part of its
	# rect, so left at (0, 0) every current would be on screen by the middle of the map.
	_notifier = VisibleOnScreenNotifier2D.new()
	_notifier.position = _bounds.get_center()
	_notifier.rect = Rect2(-_bounds.size * 0.5, _bounds.size)
	add_child(_notifier)
	var loop := SOUND.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = loop.data.size() / 2
	for end in 2:
		var sound := AudioStreamPlayer2D.new()
		sound.stream = loop
		sound.bus = &"SFX"
		sound.volume_db = SOUND_DB
		sound.max_distance = SOUND_REACH
		sound.position = _mouth_at(end)
		sound.autoplay = true
		add_child(sound)


func release() -> void:
	held = false


## Where along it the point is nearest it and how far off its middle (to its left: below 0),
## as (along, off); (INF, INF) when it is far from it.
func locate(point: Vector2) -> Vector2:
	if not _bounds.has_point(point):
		return Vector2.INF
	var best := INF
	var result := Vector2.INF
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var ab := b - a
		var t := clampf((point - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var closest := a + ab * t
		var distance := point.distance_squared_to(closest)
		if distance < best:
			best = distance
			var side := signf(ab.cross(point - a))
			result = Vector2(_lengths[i] + ab.length() * t, sqrt(distance) * (side if side != 0.0 else 1.0))
	return result


## True when the point (feet, a stone's middle) is taken by it: within its width, over the sky
## (`over_sky`) or on the ground in one of its mouths.
func takes(point: Vector2, over_sky: bool) -> bool:
	if held:
		return false
	var at := locate(point)
	if not at.is_finite() or absf(at.y) >= HALF_WIDTH:
		return false
	return over_sky or at.x > shore_a - MOUTH and at.x < shore_a \
		or at.x > shore_b and at.x < shore_b + MOUTH


## Which way it carries one taken at `point` and moving at `velocity`: +1 to the second island,
## -1 to the first. From a mouth, away from it; over the sky, the way they were moving, or away
## from the nearer end.
func sense_at(point: Vector2, velocity: Vector2) -> float:
	var along := locate(point).x
	if along <= shore_a:
		return 1.0
	if along >= shore_b:
		return -1.0
	var ahead := velocity.dot(way_at(along))
	if velocity.length() > DRIFT and absf(ahead) > velocity.length() * DRIFT_ALONG:
		return signf(ahead)
	return 1.0 if along < (shore_a + shore_b) * 0.5 else -1.0


## True when `along` is at the end one carried toward `sense` is set down at.
func ends(along: float, sense: float) -> bool:
	return along >= length - END if sense > 0.0 else along <= END


## True while a rider at `point` is still in it: within its width and the hold.
func holds(point: Vector2) -> bool:
	return absf(locate(point).y) < HALF_WIDTH + HOLD


## How it carries one at `point` toward `sense` (world units a second): at SPEED, pulled back to
## its middle.
func flow(point: Vector2, sense: float) -> Vector2:
	var at := locate(point)
	if not at.is_finite():
		return Vector2.ZERO
	var way := way_at(at.x)
	return way * SPEED * sense + way.orthogonal() * at.y * CENTERING


## A rider asks every step it is carried: its wind is seen to blow that way. Of two going
## opposite ways, the first one's.
func blow(sense: float) -> void:
	if _ridden > 0.0 and sense != _sense:
		return
	_sense = sense
	_ridden = BLOW_HOLD


## The point `along` it.
func point_at(along: float) -> Vector2:
	var i := _segment(along)
	var span := _lengths[i + 1] - _lengths[i]
	return points[i].lerp(points[i + 1], (along - _lengths[i]) / span if span > 0.0 else 0.0)


## Its way toward the second island (a unit vector) `along` it.
func way_at(along: float) -> Vector2:
	var i := _segment(along)
	return points[i].direction_to(points[i + 1])


func _segment(along: float) -> int:
	var i := _lengths.bsearch(clampf(along, 0.0, length)) - 1
	return clampi(i, 0, points.size() - 2)


func _physics_process(delta: float) -> void:
	_time += delta
	_ridden = maxf(_ridden - delta, 0.0)
	_blow = move_toward(_blow, 1.0 if _ridden > 0.0 else 0.0, (PICK_UP if _ridden > 0.0 else DIE_DOWN) * delta)
	_run += SPEED * delta
	_calm += SPEED * CALM * delta
	_moved = true


## Redrawn here and not in the physics step: a slow frame takes several steps, and each would
## draw it anew.
func _process(_delta: float) -> void:
	if _moved and _notifier != null and _notifier.is_on_screen():
		_moved = false
		queue_redraw()


# --- Drawing -----------------------------------------------------------------------------

## The band of a flow: every art pixel within its width, a sparse dither inside, its edges
## brighter, fading out at both ends. Safe on a thread.
static func paint_band(flow_points: PackedVector2Array) -> Image:
	var lengths := _lengths_of(flow_points)
	var whole := lengths[-1]
	var bounds := _bounds_of(flow_points)
	var corner := (bounds.position / STEP).floor()
	var size := Vector2i(((bounds.end / STEP).ceil() - corner)) + Vector2i.ONE
	var nearest := PackedFloat32Array()
	nearest.resize(size.x * size.y)
	nearest.fill(INF)
	var alongs := PackedFloat32Array()
	alongs.resize(size.x * size.y)
	for i in flow_points.size() - 1:
		var a := flow_points[i]
		var b := flow_points[i + 1]
		var ab := b - a
		var span := ab.length_squared()
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(HALF_WIDTH + STEP)
		var from := Vector2i((box.position / STEP).floor() - corner)
		var to := Vector2i((box.end / STEP).ceil() - corner)
		for y in range(maxi(from.y, 0), mini(to.y, size.y)):
			for x in range(maxi(from.x, 0), mini(to.x, size.x)):
				var at := (Vector2(x, y) + corner + Vector2(0.5, 0.5)) * STEP
				var t := clampf((at - a).dot(ab) / span, 0.0, 1.0)
				var distance := at.distance_to(a + ab * t)
				var index := y * size.x + x
				if distance < nearest[index]:
					nearest[index] = distance
					alongs[index] = lengths[i] + sqrt(span) * t
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var index := y * size.x + x
			var distance := nearest[index]
			if distance >= HALF_WIDTH:
				continue
			var along := alongs[index]
			var fade := smoothstep(0.0, 90.0, along) * smoothstep(0.0, 90.0, whole - along)
			var cell := Vector2i(x, y) + Vector2i(corner)
			var color := Color.TRANSPARENT
			if distance > HALF_WIDTH - STEP * 1.2:
				# Dashed along its way.
				if fposmod(along, 24.0) < 16.0:
					color = EDGE
			elif NelvarPixelArt.bayer(cell) < 6:
				color = BAND
			if color.a > 0.0 and fade * 16.0 > NelvarPixelArt.bayer(cell) * 0.6:
				image.set_pixel(x, y, color)
	return image


func _px(at: Vector2, color: Color) -> void:
	draw_rect(Rect2((at / STEP).floor() * STEP, Vector2(STEP, STEP)), color)


## The middle of the swirl at its first end (0) or its second (1).
func _mouth_at(end: int) -> Vector2:
	return point_at(shore_a - NelvarWorldGenerator.MOUTH_IN if end == 0 else shore_b + NelvarWorldGenerator.MOUTH_IN)


func _draw() -> void:
	draw_texture_rect(_band, Rect2(_band_corner, _band.get_size() * STEP), false)
	if _blow < 1.0:
		# Calm: out from both ends, dying down before they meet.
		_draw_wind(1.0, length * 0.5, _calm, 1.0 - _blow)
		_draw_wind(-1.0, length * 0.5, _calm, 1.0 - _blow)
	if _blow > 0.0:
		_draw_wind(_sense, length, _run, _blow)
	if rider.is_finite():
		for y in range(-int(SHADOW_HALF.y), int(SHADOW_HALF.y) + 1):
			for x in range(-int(SHADOW_HALF.x), int(SHADOW_HALF.x) + 1):
				if (Vector2(x, y) / (SHADOW_HALF + Vector2(0.5, 0.5))).length() < 1.0:
					_px(rider + Vector2(x, y) * STEP, SHADOW)
	# The swirls at the mouths: dashes turning round them.
	for end in 2:
		var mouth := _mouth_at(end)
		for k in 6:
			var angle := _time * SWIRL_TURNS * TAU + TAU * k / 6.0
			var radius := SWIRL * (0.55 + 0.45 * sin(_time * 3.0 + k))
			for j in 3:
				var at := mouth + Vector2.from_angle(angle - j * 0.22) * radius * Vector2(1.0, 0.6)
				_px(at, Color(STREAK if j > 0 else STREAK_HEAD, 0.9 * (1.0 - j / 3.0)))


## Its wind running toward `sense` over `reach` from the end it comes from, `run` so far: the
## streaks, the chevrons down its middle, the leaves; `strength` 0..1 how much of it is seen.
func _draw_wind(sense: float, reach: float, run: float, strength: float) -> void:
	var from := 0.0 if sense > 0.0 else length
	var share := reach / length
	for i in ceili(_streaks.size() * share):
		var streak := _streaks[i]
		var gone := fposmod(streak[0] * reach + run * streak[3], reach)
		var fade := _fade(gone, reach) * strength
		if fade <= 0.05:
			continue
		var side := way_at(from + gone * sense).orthogonal() * streak[1] * HALF_WIDTH
		for k in int(streak[2]):
			var color := STREAK_HEAD if k == 0 else STREAK
			_px(point_at(from + (gone - k * STEP) * sense) + side, Color(color, fade * (1.0 - 0.6 * k / streak[2])))
	var tip := fposmod(run * 0.5, CHEVRON_EVERY)
	while tip < reach:
		var fade := _fade(tip, reach) * strength
		if fade > 0.05:
			var way := way_at(from + tip * sense) * sense
			var at := point_at(from + tip * sense)
			for k in 4:
				for wing: float in [-1.0, 1.0]:
					_px(at - way * k * STEP + way.orthogonal() * wing * k * STEP, Color(CHEVRON, CHEVRON.a * fade))
		tip += CHEVRON_EVERY
	for i in ceili(_leaves.size() * share):
		var leaf := _leaves[i]
		var gone := fposmod(leaf[0] * reach + run * 0.9, reach)
		var fade := _fade(gone, reach) * strength
		if fade <= 0.05:
			continue
		var wobble := sin(_time * 5.0 + leaf[2]) * 0.3
		var at := point_at(from + gone * sense) \
			+ way_at(from + gone * sense).orthogonal() * (leaf[1] + wobble) * HALF_WIDTH
		var color := Color(LEAVES[int(leaf[3])], fade)
		_px(at, color)
		# It tumbles: lying, then standing.
		var turn := Vector2.RIGHT if fposmod(_time * 6.0 + leaf[2], TAU) < PI else Vector2.DOWN
		_px(at + turn * STEP, color.darkened(0.2))


static func _fade(gone: float, reach: float) -> float:
	return smoothstep(20.0, 80.0, gone) * smoothstep(0.0, 70.0, reach - gone)
