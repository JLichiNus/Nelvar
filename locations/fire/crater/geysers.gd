class_name NelvarGeysers
extends NelvarGeyserSpray
## What rises over the volcano's top (NelvarGeyserSpray): the geysers' columns of steam
## with a fiery core when they erupt, and the lava fountains of the vent — drops of lava
## thrown up on arcs that fall back and splash.

const WIND := NelvarWind.DRIFT
const STEAM: Array[Color] = [Color8(138, 128, 128), Color8(176, 168, 164), Color8(212, 206, 200),
	Color8(240, 236, 230)]
const FIRE: Array[Color] = [Color8(170, 44, 24), Color8(226, 92, 40), Color8(255, 168, 70),
	Color8(255, 232, 150)]
const DROP: Array[Color] = [Color8(255, 236, 160), Color8(255, 196, 96), Color8(246, 130, 52),
	Color8(212, 76, 34), Color8(118, 26, 20)]
## Puff.palette of the fiery core.
const CORE := 1

var data: NelvarCraterData
## The vent spits no lava (Тайник's islet lies on it).
var vent_stopped := false
## Fountains thrown so far (the tests count them).
var fountains := 0

var _fountain_timer := 0.0
var _burst_timer := 2.0
var _embers: NelvarEmbers


func setup(crater: NelvarCraterData, embers: NelvarEmbers) -> void:
	data = crater
	_embers = embers
	_rng.seed = ("%d:geysers" % crater.world_seed).hash()
	_bake_puffs([STEAM, FIRE], 12)


## Geyser `index` erupts: a column of steam round a core of fire.
func erupt(index: int) -> void:
	erupt_at(data.geysers[index].position)


## A column of steam round a core of fire goes up from `at` (a geyser's, or Тайник's).
func erupt_at(at: Vector2) -> void:
	columns += 1
	for i in 26:
		var puff := Puff.new()
		puff.position = at + Vector2(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-4.0, 2.0))
		puff.velocity = Vector2(_rng.randf_range(-26.0, 26.0), -_rng.randf_range(160.0, 440.0))
		puff.radius = _rng.randf_range(2.5, 5.0)
		puff.grow = _rng.randf_range(4.0, 8.0)
		puff.life = _rng.randf_range(1.1, 1.9)
		puff.age = -i * 0.02
		_puffs.append(puff)
	for i in 12:
		var puff := Puff.new()
		puff.palette = CORE
		puff.position = at + Vector2(_rng.randf_range(-3.0, 3.0), 0.0)
		puff.velocity = Vector2(_rng.randf_range(-14.0, 14.0), -_rng.randf_range(180.0, 330.0))
		puff.radius = _rng.randf_range(2.0, 3.5)
		puff.grow = _rng.randf_range(1.0, 2.5)
		puff.life = _rng.randf_range(0.45, 0.75)
		puff.age = -i * 0.04
		_puffs.append(puff)


## One puff of a geyser's column: steam, or the fiery core low in it.
func _jet(at: Vector2, fire: bool, power: float) -> void:
	var puff := Puff.new()
	puff.palette = CORE if fire else 0
	puff.position = at + Vector2(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-3.0, 1.0))
	if fire:
		puff.velocity = Vector2(_rng.randf_range(-12.0, 12.0), -_rng.randf_range(200.0, 340.0) * power)
		puff.radius = _rng.randf_range(2.0, 3.0)
		puff.grow = _rng.randf_range(1.0, 2.0)
		puff.life = _rng.randf_range(0.35, 0.6)
	else:
		puff.velocity = Vector2(_rng.randf_range(-34.0, 34.0), -_rng.randf_range(260.0, 480.0) * power)
		puff.radius = _rng.randf_range(2.5, 4.0)
		puff.grow = _rng.randf_range(5.0, 8.0)
		puff.life = _rng.randf_range(1.0, 1.6)
	_puffs.append(puff)


## Drops of lava thrown up from `at`.
func fountain(at: Vector2, count: int, power: float) -> void:
	fountains += 1
	for i in count:
		var drop := Drop.new()
		drop.position = at + Vector2(_rng.randf_range(-10.0, 10.0), _rng.randf_range(-6.0, 6.0))
		drop.velocity = Vector2(_rng.randf_range(-60.0, 60.0), _rng.randf_range(-30.0, 30.0)) * power
		drop.lift = _rng.randf_range(180.0, 340.0) * power
		_drops.append(drop)


func _process(delta: float) -> void:
	if data == null:
		return
	var view := NelvarViewRect.of(get_viewport(), 300.0)
	# The vent spits lava all the time, now and then a big burst.
	if view.has_point(data.vent) and not vent_stopped:
		_fountain_timer -= delta
		_burst_timer -= delta
		if _fountain_timer <= 0.0:
			_fountain_timer = _rng.randf_range(0.15, 0.4)
			var spot := data.vent + Vector2.from_angle(_rng.randf() * TAU) * data.vent_radius * 0.6 * sqrt(_rng.randf())
			fountain(spot, _rng.randi_range(2, 5), 0.6)
		if _burst_timer <= 0.0:
			_burst_timer = _rng.randf_range(2.5, 6.0)
			fountain(data.vent, _rng.randi_range(16, 26), 1.0)
	# An erupting geyser keeps pouring out its column; a warning one steams harder.
	for geyser in data.geysers:
		if not view.has_point(geyser.position):
			continue
		pour(geyser.position, geyser.stage_at(clock), geyser.progress_at(clock), delta)
	_advance(delta, Vector2(WIND.x * 1.5, -30.0))


## A geyser at `at` in `stage` (0 at rest, 1 warning, 2 erupting) `progress` through it, for
## `delta` seconds: an erupting one keeps pouring out its column, a warning one steams.
func pour(at: Vector2, stage: int, progress: float, delta: float) -> void:
	if stage == 2:
		var power := 1.0 - progress * 0.6
		for i in _count(delta * 46.0 * power):
			_jet(at, false, power)
		for i in _count(delta * 26.0 * power):
			_jet(at, true, power)
	elif stage == 1:
		for i in _count(delta * 7.0 * progress):
			_jet(at, false, 0.25)


func _landed(drop: Drop) -> void:
	if _embers != null and _rng.randf() < 0.3:
		_embers.burst(drop.position, 1, 0.4)


func _puff_alpha(puff: Puff, fade: float) -> float:
	return clampf(fade * 2.0, 0.0, 1.0) if puff.palette == CORE else clampf(fade * 1.6, 0.0, 0.9)


func _draw_drop(drop: Drop, at: Vector2) -> void:
	var cell := Vector2.ONE * STEP
	var heat := clampi(int(drop.age * 3.0), 0, DROP.size() - 2)
	draw_rect(Rect2(at, cell), DROP[heat])
	var trail := Vector2(0.0, STEP if drop.lift > 0.0 else -STEP)
	draw_rect(Rect2(at + trail, cell), DROP[heat + 1])
