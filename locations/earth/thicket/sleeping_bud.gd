class_name NelvarSleepingBud
extends Node2D
## The sleeping bud of the giant forest's Тайник (GDD §3.9, «Цепочка дождевиков»): a pale lump
## in the moss at the south foot of a giant, under its hollow, breathing now and then; pale
## threads of mycelium run from it over the moss and break off — it waits for spores. A cloud
## of the chain of old puffballs (NelvarOldPuffballs.reached_bud) wakes it: the threads flash,
## it swells, and in WAKE_TIME a fly agaric stands there, a big red cap with white spots, for
## good. On its cap (on_cap()) the Wanderer is thrown up into the hollow: the map does that
## (NelvarThicketMain), the cap squats under them (squat()).
##
## Тайник's gate for the console (NelvarCache.gate): is_dead() once the agaric stands,
## state_text(), details(), thaw() (it grows at once), solve() (the loose ones to their places).

signal grown

enum State { ASLEEP, WAKING, GROWN }

const STEP := NelvarEarthData.PIXEL
const WAKE_TIME := 1.5
## The cap one stands on: an oval round the foot, a little south of it (whoever stands there
## is drawn over the cap).
const CAP_CENTER := Vector2(0.0, 10.0)
const CAP_AXES := Vector2(60.0, 30.0)
const BUD: Array[Color] = [Color8(150, 142, 120), Color8(198, 190, 166), Color8(232, 226, 206)]
const THREAD := Color8(214, 212, 196)
const FLASH := Color8(255, 246, 186)
const OUTLINE := Color8(54, 48, 40)
const RED: Array[Color] = [Color8(110, 18, 18), Color8(164, 30, 24), Color8(208, 50, 34), Color8(240, 98, 68)]
const SPOT := Color8(246, 240, 228)
const STEM: Array[Color] = [Color8(160, 150, 132), Color8(204, 196, 178), Color8(234, 228, 212)]
const GILLS := Color8(196, 184, 160)
const GROW_SOUND := preload("res://assets/audio/sfx/bud_grow.wav")
const BOUNCE_SOUND := preload("res://assets/audio/sfx/amanita_bounce.wav")
## The agaric's image: its size (art px) and where its foot is in it.
const ART_SIZE := Vector2i(38, 26)
const ART_FOOT := Vector2i(19, 25)

var state := State.ASLEEP
## A preview's (NelvarVisit.preview): asleep and deaf until release().
var held := false
var cache: NelvarThicketData.Cache
var old: NelvarOldPuffballs

var _time := 0.0
var _wake := 0.0
var _breath := 0.0
var _squash := 1.0
## The threads: each a line of art pixels from the bud out (its last third fades).
var _threads: Array[PackedVector2Array] = []
var _art: ImageTexture


func setup(spec: NelvarThicketData.Cache, puffballs: NelvarOldPuffballs) -> void:
	cache = spec
	old = puffballs
	position = spec.bud
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.appearance_seed
	_breath = rng.randf_range(1.0, 3.0)
	for i in rng.randi_range(8, 11):
		var angle := lerpf(0.15, PI - 0.15, (i + rng.randf()) / 11.0)
		var way := Vector2(cos(angle), sin(angle) * 0.55)
		var at := way * 4.0
		var line := PackedVector2Array()
		for k in rng.randi_range(12, 30):
			at += way + Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.3, 0.3))
			# Broken off here and there: it waits for spores.
			if rng.randf() > 0.1:
				line.append(at.round())
		_threads.append(line)
	_art = ImageTexture.create_from_image(_paint_agaric(rng))


func release() -> void:
	held = false


## A cloud of the chain over it: it grows (WAKE_TIME).
func wake() -> void:
	if held or state != State.ASLEEP:
		return
	state = State.WAKING
	_wake = 0.0
	if is_inside_tree():
		NelvarOneShotSound.play(get_parent(), GROW_SOUND, global_position, -2.0)


## The agaric at once (the console's /cache open).
func thaw() -> void:
	if state == State.GROWN:
		return
	state = State.GROWN
	queue_redraw()
	grown.emit()


func is_dead() -> bool:
	return state == State.GROWN


## On its cap (the agaric grown): `point` within the cap's oval.
func on_cap(point: Vector2) -> bool:
	return state == State.GROWN and ((point - global_position - CAP_CENTER) / CAP_AXES).length() < 1.0


## The cap squats under the one it throws (or who falls on it) and springs back.
func squat() -> void:
	if is_inside_tree():
		NelvarOneShotSound.play(get_parent(), BOUNCE_SOUND, global_position, -3.0, randf_range(0.95, 1.05))
	var tween := create_tween()
	tween.tween_method(_set_squash, 1.0, 0.62, 0.12)
	tween.tween_method(_set_squash, 0.62, 1.18, 0.1)
	tween.tween_method(_set_squash, 1.18, 1.0, 0.25)


func _set_squash(value: float) -> void:
	_squash = value
	queue_redraw()


## The console's /cache solve: the loose ones to their places.
func solve() -> void:
	old.solve()


func solved_text() -> String:
	return "Оторванные дождевики на своих местах: подожги запал."


func state_text() -> String:
	var lit := old.chain_now()
	var reached := false
	for i in lit:
		if old.balls[i].global_position.distance_to(cache.bud) < old.reach:
			reached = true
	if state == State.WAKING:
		return "закрыт, бутон вырастает"
	return "закрыт, бутон спит; цепочка от запала сейчас %s" % ("дошла бы до бутона" if reached
		else "лопнула бы %d из %d старых дождевиков и не дошла бы" % [lit.size(), old.balls.size()])


## The console's /cache: the giant, the bud, each old puffball.
func details() -> Array[String]:
	var lines: Array[String] = ["Исполин %d, бутон %s, дупло %s." % [cache.giant, NelvarCommandTree.point(cache.bud),
		NelvarCommandTree.point(cache.hollow)]]
	for ball in old.balls:
		var spec := ball.spec
		var kind := "запал" if spec.fuse else ("отросток" if spec.spur else ("оторванный" if spec.loose else "вросший"))
		var where := ""
		if spec.loose:
			var off := ball.global_position.distance_to(spec.place)
			where = ", на месте" if off < 30.0 else ", до места %d" % roundi(off)
		lines.append("  %d: %s %s%s%s." % [ball.index, kind, NelvarCommandTree.point(ball.global_position), where,
			"" if ball.is_whole() else ", лопнул"])
	return lines


func _process(delta: float) -> void:
	if held:
		return
	_time += delta
	match state:
		State.ASLEEP:
			_breath -= delta
			if _breath <= -0.8:
				_breath = randf_range(2.5, 4.5)
			queue_redraw()
		State.WAKING:
			_wake += delta
			queue_redraw()
			if _wake >= WAKE_TIME:
				state = State.GROWN
				NelvarPixelBurst.spawn(get_parent(), global_position + Vector2(0.0, -40.0), SPOT, 10,
					Vector2(30.0, 90.0), 0.5, 120.0)
				grown.emit()


func _draw() -> void:
	var cell := Vector2.ONE * STEP
	var progress := _wake / WAKE_TIME if state == State.WAKING else (1.0 if state == State.GROWN else 0.0)
	# The threads: pale; a flash runs in along them while it wakes.
	for line in _threads:
		var count := line.size()
		for k in count:
			var color := THREAD
			color.a = 0.75 if k < count * 0.65 else 0.4
			if state == State.WAKING:
				var front := 1.0 - progress * 2.2
				var here := float(k) / maxf(count, 1.0)
				if absf(here - front) < 0.18 or progress > 0.45:
					color = FLASH
					color.a = 0.95 if progress <= 0.45 else clampf(1.6 - progress * 1.6, 0.25, 0.95)
			elif state == State.GROWN:
				color.a *= 0.6
			draw_rect(Rect2(line[k] * STEP, cell), color)
	if progress < 0.35:
		var swell := 1.0 + (progress / 0.35) * 0.6
		if state == State.ASLEEP and _breath < 0.0:
			swell = 1.0 + 0.18 * sin(PI * -_breath / 0.8)
		_bud(swell)
		return
	var grow := 1.0 if state == State.GROWN else ease((progress - 0.35) / 0.65, 0.4)
	var squash := _squash
	var scale_by := Vector2(grow * (1.0 + (1.0 - squash) * 0.6), grow * squash)
	draw_set_transform(Vector2.ZERO, 0.0, scale_by)
	draw_texture_rect(_art, Rect2(-Vector2(ART_FOOT) * STEP, Vector2(ART_SIZE) * STEP), false)
	draw_set_transform(Vector2.ZERO)


## The lump in the moss, `swell` times its size.
func _bud(swell: float) -> void:
	var cell := Vector2.ONE * STEP
	var radius := 5.0 * swell
	var height := 4.0 * swell
	for y in range(-int(ceil(height)), 1):
		var half := radius * sqrt(maxf(0.0, 1.0 - pow((y + 0.5) / height, 2.0)))
		for x in range(-int(ceil(half)), int(ceil(half))):
			var edge := absf(x + 0.5) > half - 1.0 or y == -int(ceil(height))
			var level := 0.5 + (x + 0.5) / radius * 0.3 - (y + 0.5) / height * 0.3
			var color := OUTLINE if edge and x < 0 else BUD[clampi(int(level * 3.0), 0, 2)]
			draw_rect(Rect2(Vector2(x, y - 1) * STEP, cell), color)


## The fly agaric, its foot at ART_FOOT: a thick white stem with a ring, a broad red cap lit
## from the upper right, white spots, pale gills under its rim.
func _paint_agaric(rng: RandomNumberGenerator) -> Image:
	var image := Image.create(ART_SIZE.x, ART_SIZE.y, false, Image.FORMAT_RGBA8)
	var put := func(x: int, y: int, color: Color) -> void:
		var p := ART_FOOT + Vector2i(x, y)
		if p.x >= 0 and p.y >= 0 and p.x < ART_SIZE.x and p.y < ART_SIZE.y:
			image.set_pixelv(p, color)
	# The stem.
	for y in range(-11, 1):
		var half := 3 if y > -2 else 2
		for x in range(-half, half):
			var level := 0.35 + (x + half) / float(half * 2) * 0.6
			put.call(x, y, STEM[clampi(int(level * 3.0), 0, 2)])
		put.call(-half - 1, y, OUTLINE)
		put.call(half, y, OUTLINE)
	# The ring round it.
	for x in range(-4, 4):
		put.call(x, -7, STEM[2] if x > -2 else STEM[1])
		put.call(x, -6, STEM[1] if (x & 1) == 0 else STEM[0])
	# The cap: a dome over the stem.
	var cap_bottom := -11
	var cap_height := 10.0
	var cap_half := 17.0
	for y in range(int(-cap_height), 1):
		var half := cap_half * sqrt(maxf(0.0, 1.0 - pow((y - 0.5) / cap_height, 2.0)))
		for x in range(-int(ceil(half)), int(ceil(half))):
			var u := (x + 0.5) / cap_half
			var v := (y - 0.5) / cap_height
			var level := 0.45 + u * 0.35 - v * 0.25 + rng.randf_range(-0.06, 0.06)
			var color: Color = RED[clampi(int(level * 4.0), 0, 3)]
			if absf(x + 0.5) > half - 1.0 or y == int(-cap_height):
				color = OUTLINE if u < 0.3 else RED[1]
			put.call(x, cap_bottom + y, color)
	# The gills under the rim.
	for x in range(-15, 15):
		put.call(x, cap_bottom + 1, GILLS if absf(x) < 13 else OUTLINE)
	# White spots, bigger on top.
	for i in 13:
		var x := rng.randi_range(-13, 12)
		var y := rng.randi_range(-8, -1)
		var limit := cap_half * sqrt(maxf(0.0, 1.0 - pow((y - 0.5) / cap_height, 2.0))) - 2.0
		if absf(x) > limit:
			continue
		put.call(x, cap_bottom + y, SPOT)
		if rng.randf() < 0.5:
			put.call(x + 1, cap_bottom + y, SPOT)
	return image
