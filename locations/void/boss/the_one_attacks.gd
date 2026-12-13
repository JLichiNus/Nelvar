class_name NelvarTheOneAttacks
extends RefCounted
## The Only One's attacks (NelvarTheOne): which one comes next in each phase and how each
## goes. The boss holds the body, the movement and the dash; these only choreograph it
## through its helpers (wait, spawn, burst, blink_to, wind_up, dash).
##
## Every attack is a coroutine given the boss's token: a phase change or death bumps it
## and the attack stops at its next wait.

## The maze of rifts (phase III): cell size, line length, steps and their pace.
const MAZE_CELL := 190.0
const MAZE_LENGTH := 1500.0
const MAZE_STEPS := 4
const MAZE_STEP_TIME := 1.05

## Damage of every hazard the boss leaves (the dash's trail too, NelvarTheOne).
const DAMAGE := {
	"trail": 12.0, "pull": 24.0, "rift": 24.0, "sectors": 26.0, "shard": 14.0, "squeeze": 28.0,
}

var boss: NelvarTheOne
## The boss's own (seeded with the visit).
var rng: RandomNumberGenerator
var _last := &""


func _init(the_one: NelvarTheOne, random: RandomNumberGenerator) -> void:
	boss = the_one
	rng = random


## The next attack of `phase`: never the same one twice in a row.
func pick(phase: int) -> StringName:
	var options: Array[StringName] = []
	match phase:
		0:
			options = [&"dash", &"pull", &"rift"]
		1:
			options = [&"double_dash", &"offset_pull", &"triple_rift"]
		2:
			options = [&"dash_series", &"double_pull", &"cross_rifts", &"collapse"]
		_:
			options = [&"shards", &"squeeze"]
	options.erase(_last)
	_last = options[rng.randi_range(0, options.size() - 1)]
	return _last


func run(attack: StringName, token: int) -> void:
	match attack:
		&"dash":
			await _dashes(token, [0.75], 1.9, 30.0)
		&"double_dash":
			await _dashes(token, [0.65, 0.55], 1.9, 30.0)
		&"dash_series":
			await _dashes(token, [0.6, 0.5, 0.5], 1.9, 32.0, true)
		&"pull":
			await _pull(token, 0)
		&"offset_pull":
			await _pull(token, 1)
		&"double_pull":
			await _pull(token, 2)
		&"rift":
			await _rifts(token, 1, 0.0)
		&"triple_rift":
			await _rifts(token, 3, 175.0)
		&"cross_rifts":
			await _cross_rifts(token)
		&"collapse":
			await _collapse(token)
		&"shards":
			await _shards(token)
		&"squeeze":
			await _squeeze(token)


## One or more dashes, each wound up for its time in `windups` and aimed anew at
## where the player is heading. With `all_stay`, every tear stays open until the
## series is over, so together they cut the arena into pieces.
func _dashes(token: int, windups: Array, life: float, width: float, all_stay := false) -> void:
	var body := boss.body
	for i in windups.size():
		if not await boss.wind_up(windups[i], token):
			return
		var trail_life := life
		if all_stay:
			# Each tear lives until about 1.6 s after the last dash would end.
			var left := 0.0
			for j in range(i + 1, windups.size()):
				left += windups[j] + 0.75
			trail_life = maxf(life, left + 2.6)
		if not await boss.dash(trail_life, width, token):
			return
		body.pose = &"idle"
		if not await boss.wait(0.25, token):
			return
	await boss.wait(0.45, token)


## 0: a well around itself; 1: one next to the player that creeps after them and
## stops before it bursts; 2: twins circling a point between the boss and the
## player, pulling in turn, bursting one after the other.
func _pull(token: int, mode: int) -> void:
	var body := boss.body
	var player := boss.player
	body.pose = &"cast"
	body.flare(1.2)
	NelvarVoidFx.burst(boss.hazard_layer, boss.global_position + Vector2(0.0, -110.0), 20, NelvarVoidFx.PALE, 200.0, 0.5)
	if not await boss.wait(0.3, token):
		return
	var wait := 2.6
	match mode:
		0:
			var pull := NelvarVoidPull.new()
			pull.start_radius = 130.0
			pull.radius = 270.0
			pull.duration = 2.3
			pull.strength = 175.0
			boss.spawn(pull, boss.global_position, DAMAGE["pull"])
		1:
			var pull := NelvarVoidPull.new()
			pull.start_radius = 100.0
			pull.radius = 235.0
			pull.duration = 2.7
			pull.strength = 165.0
			pull.follow = player
			pull.follow_speed = 75.0
			pull.lock_time = 0.7
			boss.spawn(pull, player.global_position + Vector2.from_angle(rng.randf() * TAU) * 90.0, DAMAGE["pull"])
			wait = 3.0
		_:
			var pivot := boss.global_position.lerp(player.global_position, 0.6)
			var start := rng.randf() * TAU
			var turn := 0.55 * (1.0 if rng.randf() < 0.5 else -1.0)
			var twins: Array[NelvarVoidPull] = []
			for i in 2:
				var pull := NelvarVoidPull.new()
				pull.start_radius = 90.0
				pull.radius = 195.0
				pull.duration = 2.6 + i * 0.9
				pull.strength = 150.0
				pull.orbit_center = pivot
				pull.orbit_radius = 215.0
				pull.orbit_angle = start + i * PI
				pull.orbit_speed = turn
				pull.lock_time = 0.55
				pull.pulse_period = 1.5
				pull.pulse_offset = i * PI
				pull.voice = 1.0 if i == 0 else 0.84
				twins.append(pull)
			twins[0].twin = twins[1]
			for pull in twins:
				boss.spawn(pull, pivot, DAMAGE["pull"])
			wait = 3.8
	if not await boss.wait(wait, token):
		return
	body.pose = &"idle"
	await boss.wait(0.4, token)


## Drags the long arm over the floor: rifts run out towards the player. With more
## than one they go side by side, `spacing` apart, cutting the floor into corridors;
## the middle one goes straight at the player, so they have to step into one.
func _rifts(token: int, count: int, spacing: float) -> void:
	var body := boss.body
	body.pose = &"swipe"
	var reach := boss.create_tween()
	reach.tween_property(body, "reach", 1.7, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if not await boss.wait(0.45, token):
		body.reach = 1.0
		return
	var at := boss.global_position
	var direction := at.direction_to(boss.player.global_position)
	var side := direction.orthogonal()
	body.flare(1.0)
	boss.burst(70.0, 0.4, at + direction * 60.0)
	for i in count:
		var offset := (i - (count - 1) * 0.5) * spacing
		var rift := NelvarVoidRift.new()
		rift.direction = direction
		rift.length = 1050.0
		rift.telegraph = 0.8 + absf(offset) / maxf(spacing, 1.0) * 0.15
		rift.hold = 2.0 if count == 1 else 2.6
		boss.spawn(rift, at + direction * 30.0 + side * offset - direction * absf(offset) * 0.4, DAMAGE["rift"])
	boss.create_tween().tween_property(body, "reach", 1.0, 0.5)
	if not await boss.wait(1.3, token):
		return
	body.pose = &"idle"
	await boss.wait(0.3, token)


## The maze: a grid of lines through the cells around the player. First two lanes
## either side of them, then lines across, one after another, each through the cell
## the player should be in, so they step from cell to cell. Every next line leaves
## a neighbouring cell free of every line open at the time: there is always a way.
func _cross_rifts(token: int) -> void:
	var body := boss.body
	body.pose = &"swipe"
	boss.create_tween().tween_property(body, "reach", 1.8, 0.3)
	if not await boss.wait(0.4, token):
		body.reach = 1.0
		return
	body.flare(1.2)
	NelvarVoidFx.glitch(boss, 0.2, 0.4)
	var plan := maze_plan(boss.player.global_position, rng.randf() * PI, rng, boss.arena_center)
	var clock := 0.0
	for line: Dictionary in plan:
		if line["at"] > clock:
			if not await boss.wait(line["at"] - clock, token):
				body.reach = 1.0
				return
			clock = line["at"]
			body.flare(0.5)
		var rift := NelvarVoidRift.new()
		rift.direction = line["direction"]
		rift.length = MAZE_LENGTH
		rift.width = 40.0
		rift.telegraph = line["telegraph"]
		rift.hold = line["hold"]
		boss.spawn(rift, line["from"], DAMAGE["rift"])
	boss.create_tween().tween_property(body, "reach", 1.0, 0.6)
	if not await boss.wait(2.2, token):
		return
	body.pose = &"idle"
	await boss.wait(0.3, token)


## The lines of the maze around `center`, its grid turned by `angle`, kept within the
## arena round `arena_center`: each is {at, from, direction, telegraph, hold}, `at`
## seconds after the start. The cell the player is meant to stand in moves one step
## across each new line.
static func maze_plan(center: Vector2, angle: float, random: RandomNumberGenerator,
		arena_center: Vector2) -> Array[Dictionary]:
	var u := Vector2.from_angle(angle)
	var v := u.orthogonal()
	# Lines as [axis (0: along u, through a row; 1: along v, through a column),
	# index, opens, closes].
	var lines: Array[Array] = []
	var plan: Array[Dictionary] = []
	var add := func(axis: int, index: int, at: float, telegraph: float, hold: float) -> void:
		var through := center + (v if axis == 0 else u) * index * MAZE_CELL
		var along := u if axis == 0 else v
		# Alternate the end each line tears from.
		if (plan.size() % 2) == 1:
			along = -along
		var travel := MAZE_LENGTH / 1300.0
		lines.append([axis, index, at + telegraph, at + telegraph + hold + travel + 0.3])
		plan.append({"at": at, "from": through - along * MAZE_LENGTH * 0.5, "direction": along,
			"telegraph": telegraph, "hold": hold})
	# Two lanes either side of the player.
	add.call(0, -1, 0.0, 0.9, 3.4)
	add.call(0, 1, 0.0, 0.9, 3.4)
	var cell := Vector2i.ZERO
	var last_axis := 0
	for step in MAZE_STEPS:
		var at := 0.55 + step * MAZE_STEP_TIME
		var opens := at + 1.0
		var options: Array[Array] = []
		for axis in 2:
			for way in [-1, 1]:
				# A line through the cell along `axis`; the way out is across it.
				var target: Vector2i = cell + (Vector2i(0, way) if axis == 0 else Vector2i(way, 0))
				var world := center + u * target.x * MAZE_CELL + v * target.y * MAZE_CELL
				if world.distance_to(arena_center) > NelvarVoidData.ARENA_REACH - 170.0:
					continue
				if _maze_cell_hit(lines, target, opens - 0.6, opens + MAZE_STEP_TIME + 0.6):
					continue
				options.append([axis, target])
		if options.is_empty():
			break
		# Prefer crossing the last line, so the maze turns.
		var crossing := options.filter(func(o: Array) -> bool: return o[0] != last_axis)
		var chosen: Array = (crossing if not crossing.is_empty() else options)[
			random.randi_range(0, (crossing if not crossing.is_empty() else options).size() - 1)]
		var axis: int = chosen[0]
		add.call(axis, cell.y if axis == 0 else cell.x, at, 1.0, 2.2)
		cell = chosen[1]
		last_axis = axis
	return plan


## Whether a line open at some moment between `from` and `to` runs through `cell`.
static func _maze_cell_hit(lines: Array[Array], cell: Vector2i, from: float, to: float) -> bool:
	for line in lines:
		if line[3] < from or line[2] > to:
			continue
		if (line[0] == 0 and line[1] == cell.y) or (line[0] == 1 and line[1] == cell.x):
			return true
	return false


## Collapse: to the centre, then sectors of the arena tear open and turn, again and again.
func _collapse(token: int) -> void:
	var body := boss.body
	var center := boss.arena_center
	body.pose = &"spread"
	body.flare(1.5)
	var sectors := NelvarVoidSectors.new()
	sectors.start = center.direction_to(boss.player.global_position).angle()
	boss.spawn(sectors, center, DAMAGE["sectors"])
	# A new phase takes the collapse away with it.
	var drop := func(_phase: int) -> void:
		if is_instance_valid(sectors):
			sectors.queue_free()
	boss.phase_changed.connect(drop, CONNECT_ONE_SHOT)
	# Show the destination before the boss can make contact at the centre.
	var alive := await boss.wait(0.45, token)
	if alive:
		alive = await boss.blink_to(center, token)
	if alive:
		alive = await boss.wait(sectors.duration() - sectors.age + 0.3, token)
	# Over without a phase change: the next collapse must not pile up another connection.
	if boss.phase_changed.is_connected(drop):
		boss.phase_changed.disconnect(drop)
	if alive:
		body.pose = &"idle"


## The second outward spiral crosses the first as it curls back in.
func _shards(token: int) -> void:
	boss.body.pose = &"spread"
	var tell := NelvarVoidShard.WARNING
	var spacing := NelvarVoidShard.LAUNCH_SPACING
	_spawn_shard_ring(0.0)
	if not await boss.wait(tell, token):
		return
	_launch_shards(token)
	if not await boss.wait(spacing - tell, token):
		return
	_spawn_shard_ring(NelvarVoidShard.crossing_offset(spacing))
	if not await boss.wait(tell, token):
		return
	_launch_shards(token, 0.9)
	await boss.wait(NelvarVoidShard.FLIGHT_TIME + NelvarVoidShard.SPOKE_STAGGER + 0.3, token)


## The Void closes in from the edges of the arena; one gap in the ring lets the player out.
func _squeeze(token: int) -> void:
	var body := boss.body
	body.pose = &"cast"
	body.flare(1.5)
	NelvarVoidFx.glitch(boss, 0.3, 0.6)
	var squeeze := NelvarVoidSqueeze.new()
	# The path is already in reach if the player starts at the arena's edge.
	squeeze.gap = boss.global_position.direction_to(boss.player.global_position).angle() - squeeze.gap_at(squeeze.warn)
	boss.spawn(squeeze, boss.global_position, DAMAGE["squeeze"])
	if not await boss.wait(squeeze.duration + 0.4, token):
		return
	body.pose = &"spread"


func _spawn_shard_ring(heading: float) -> void:
	var count := NelvarVoidShard.COUNT
	for i in count:
		var shard := NelvarVoidShard.new()
		shard.heading = heading + TAU * i / count
		shard.telegraph += NelvarVoidShard.SPOKE_STAGGER * (i % 2)
		boss.spawn(shard, boss.global_position, DAMAGE["shard"])
	NelvarBossSound.play(&"shard_charge", boss.hazard_layer, boss.global_position + NelvarTheOne.HEART)


## The ring flies: one sound for all of it (the second ring a little lower), and
## one more as it turns back at the edge.
func _launch_shards(token: int, pitch := 1.0) -> void:
	boss.body.flare(1.2)
	boss.burst(120.0, 0.35)
	var at := boss.global_position
	NelvarBossSound.play(&"shard_launch", boss.hazard_layer, at + NelvarTheOne.HEART, 0.0, pitch)
	if await boss.wait(NelvarVoidShard.OUT_TIME, token):
		NelvarBossSound.play(&"shard_turn", boss.hazard_layer, at, 0.0, pitch)
