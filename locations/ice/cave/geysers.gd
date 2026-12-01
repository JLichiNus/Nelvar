class_name NelvarCaveGeysers
extends NelvarGeyserSpray
## What rises from the cave's geysers (NelvarGeyserSpray): the water boiling in each mouth
## (harder while it bubbles up before an eruption), and the eruption — a column of water
## and steam, drops of water thrown up on arcs that fall back and splash. The steam that
## hangs over them is NelvarSmoke's.

const STEAM: Array[Color] = [Color8(150, 170, 186), Color8(188, 204, 216), Color8(220, 230, 238),
	Color8(244, 248, 252)]
const SPRAY: Array[Color] = [Color8(104, 156, 178), Color8(150, 200, 216), Color8(206, 236, 244)]
const BUBBLE := Color8(214, 240, 246)

var data: NelvarCaveData

var _bubbles := PackedVector3Array()


func setup(cave: NelvarCaveData) -> void:
	data = cave
	_rng.seed = ("%d:cave:geysers" % cave.world_seed).hash()
	_bake_puffs([STEAM], 11)


## Geyser `index` erupts: a column of water and steam, drops thrown up all round.
func erupt(index: int) -> void:
	var at := data.geysers[index].position + Vector2(0.0, -6.0)
	columns += 1
	for i in 30:
		var puff := Puff.new()
		puff.position = at + Vector2(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-4.0, 2.0))
		puff.velocity = Vector2(_rng.randf_range(-22.0, 22.0), -_rng.randf_range(180.0, 460.0))
		puff.radius = _rng.randf_range(2.5, 5.0)
		puff.grow = _rng.randf_range(4.0, 8.0)
		puff.life = _rng.randf_range(1.2, 2.0)
		puff.age = -i * 0.02
		_puffs.append(puff)
	_throw(at, 26, 1.0)


func _throw(at: Vector2, count: int, power: float) -> void:
	for i in count:
		var drop := Drop.new()
		drop.position = at + Vector2(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-4.0, 4.0))
		drop.velocity = Vector2(_rng.randf_range(-90.0, 90.0), _rng.randf_range(-40.0, 40.0)) * power
		drop.lift = _rng.randf_range(220.0, 420.0) * power
		_drops.append(drop)


func _process(delta: float) -> void:
	if data == null:
		return
	var view := NelvarViewRect.of(get_viewport(), 300.0)
	_bubbles.clear()
	for geyser in data.geysers:
		if not view.has_point(geyser.position):
			continue
		var stage := geyser.stage_at(clock)
		var progress := geyser.progress_at(clock)
		# The pool boils; before an eruption it heaves.
		var boil := 3 if stage == 0 else (8 if stage == 1 else 12)
		for k in boil:
			var spot := Vector2.from_angle(_rng.randf() * TAU) * geyser.mouth * 0.42 * Vector2(1.0, 0.45) * sqrt(_rng.randf())
			_bubbles.append(Vector3(geyser.position.x + spot.x, geyser.position.y - geyser.mouth * 0.5 + spot.y,
				1.0 if stage > 0 and _rng.randf() < 0.3 else 0.0))
		if stage == 1 and _rng.randf() < delta * 10.0 * progress:
			_throw(geyser.position + Vector2(0.0, -geyser.mouth * 0.5), 1, 0.35)
		elif stage == 2:
			var power := 1.0 - progress * 0.6
			for i in _count(delta * 40.0 * power):
				var puff := Puff.new()
				puff.position = geyser.position + Vector2(_rng.randf_range(-5.0, 5.0), -geyser.mouth * 0.5)
				puff.velocity = Vector2(_rng.randf_range(-30.0, 30.0), -_rng.randf_range(260.0, 460.0) * power)
				puff.radius = _rng.randf_range(2.5, 4.0)
				puff.grow = _rng.randf_range(5.0, 8.0)
				puff.life = _rng.randf_range(1.0, 1.6)
				_puffs.append(puff)
			if _rng.randf() < delta * 30.0 * power:
				_throw(geyser.position + Vector2(0.0, -geyser.mouth * 0.5), 2, 0.8 * power)
	_advance(delta, Vector2(NelvarWind.DRIFT.x, -26.0), not _bubbles.is_empty())


func _puff_alpha(_puff: Puff, fade: float) -> float:
	return clampf(fade * 1.5, 0.0, 0.85)


func _draw_under() -> void:
	var cell := Vector2.ONE * STEP
	for bubble in _bubbles:
		var at := (Vector2(bubble.x, bubble.y) / STEP).floor() * STEP
		draw_rect(Rect2(at, cell), BUBBLE if bubble.z < 0.5 else Color.WHITE)


func _draw_drop(drop: Drop, at: Vector2) -> void:
	var cell := Vector2.ONE * STEP
	draw_rect(Rect2(at, cell), SPRAY[2] if drop.lift > 0.0 else SPRAY[1])
	draw_rect(Rect2(at + Vector2(0.0, STEP if drop.lift > 0.0 else -STEP), cell), SPRAY[0])
