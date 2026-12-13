extends "res://tests/support/nelvar_test.gd"
## The giant forest: the layout (the clearings joined by the trails, room for a hopper
## between any two solid things, the floor walkable everywhere from the start, the start on
## a clearing with a giant right north of it, the puffballs off the trails and the clearings'
## middles, the ponds and the tunnel never on the only way, a way over each pond, the same
## layout for the same seed), the light map against the queries, the art (every kind
## paints), the start setting, and the real scene: the water drops the player, a lily pad holds, a raft
## carries exactly its shift and a small one sinks, a shot bursts a puffball into a cloud
## that hurts and the wave drives it, an acorn strikes only in its circle and only after its
## shadow, hoppers die in the water, a trunk thins out while the player is behind. The
## spiders: 2–3 giants with webs at their feet, the webs off the trails and the water, far
## from the start, in the shade and clear of things; on the map a spider and a web node
## for each. The Rhino Beetle's lair: far from the start, dry, reached on foot, clear of the
## webs and of solid things; on the map the beetle at it, the meter capped, its objective.
## Run: godot --headless --path . --script tests/test_thicket.gd -- --seeds=6

const Kind = NelvarEarthData.Kind
const BODY := NelvarPlayer.BODY_RADIUS
const PIXEL := NelvarEarthData.PIXEL
const SCENE_SEED := 20261127


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var count := maxi(1, arg_int("seeds", 6))
	var config := NelvarThicketConfig.new()
	var generator := NelvarThicketGenerator.new()
	var started := Time.get_ticks_msec()
	for index in count:
		var world_seed := 20261127 + index * 7919
		var data := generator.generate(config, world_seed)
		_check(data != null, "Seed %d: generation failed" % world_seed)
		if data == null:
			continue
		_check_layout(data, config)
		_check_webs(data, config)
		_check_mushrooms(data, config)
		_check_lair(data, config)
		if index < 2:
			_check(_fingerprint(generator.generate(config, world_seed)) == _fingerprint(data),
				"Seed %d: the layout is not reproducible" % world_seed)
		if index < 3:
			_check_walkable(data)
		if index == 0:
			_check_field(data)
			_check_art(data)
	print("Thicket: %d seeds in %.1f s" % [count, float(Time.get_ticks_msec() - started) / 1000.0])
	await _check_scene()
	_finish("%d checks; the giant forest's layout, floor, art, hazards and the scene behave" % _checks)


# --- Layout ----------------------------------------------------------------------------

func _check_layout(data: NelvarThicketData, config: NelvarThicketConfig) -> void:
	var context := "Seed %d: " % data.world_seed
	var inner := data.inner_giants().size()
	_check(inner >= config.giants.x - 1 and inner <= config.giants.y and data.giants.size() - inner >= config.ring_giants.x,
		context + "%d giants inside, %d in the ring" % [inner, data.giants.size() - inner])
	_check(data.clearings.size() >= 5 and data.fallen != null and not data.ponds.is_empty(),
		context + "%d clearings, fallen giant %s, %d ponds" % [data.clearings.size(), data.fallen != null, data.ponds.size()])
	# Every clearing joined to the start by the trails.
	var parent := []
	for i in data.clearings.size():
		parent.append(i)
	var find := func(i: int, f: Callable) -> int:
		return i if parent[i] == i else f.call(parent[i], f)
	for trail in data.trails:
		var ends: Array[int] = []
		for end in [trail.points[0], trail.points[trail.points.size() - 1]]:
			for c in data.clearings.size():
				if end.distance_to(data.clearings[c].center) < 1.0:
					ends.append(c)
		if ends.size() == 2:
			parent[find.call(ends[0], find)] = find.call(ends[1], find)
	var apart := 0
	for c in data.clearings.size():
		if find.call(c, find) != find.call(0, find):
			apart += 1
	_check(apart == 0, context + "%d clearings not joined to the start by the trails" % apart)
	# The trails keep off the water, the trunks and the fallen giant.
	var wet := 0
	for trail in data.trails:
		for point in trail.points:
			if data.pond_depth(point) > -trail.half_width or data.giant_at(point, trail.half_width) != null \
					or (data.fallen != null and data.fallen.covers(point, trail.half_width)):
				wet += 1
	_check(wet == 0, context + "%d trail points in the water, a trunk or the fallen giant" % wet)
	# The start, the giant right north of it.
	var start := data.clearings[data.start_clearing]
	var north := false
	for giant in data.giants:
		var offset := data.spawn_position - giant.center
		if absf(offset.x) < giant.radius and offset.y >= 500.0 and offset.y <= 700.0:
			north = true
	_check(data.spawn_position.distance_to(start.center) < start.radius and north
		and data.has_clearance(data.spawn_position, BODY + 10.0),
		context + "the start is not clear on its clearing with a giant 500–700 north of it")
	# Puffballs off the trails and the clearings' middles.
	var astray := 0
	for puffball in data.puffballs:
		if data.distance_to_trails(puffball.center) < puffball.radius or _in_middle(data, puffball.center, puffball.radius):
			astray += 1
	_check(astray == 0, context + "%d puffballs on a trail or in a clearing's middle" % astray)
	# A way over every pond.
	for p in data.ponds.size():
		var lilies: Array[NelvarThicketData.Lily] = []
		var rafts: Array[NelvarThicketData.Raft] = []
		for lily in data.lilies:
			if lily.pond == p:
				lilies.append(lily)
		for raft in data.rafts:
			if raft.pond == p:
				rafts.append(raft)
		_check(NelvarThicketData.crossable(data.ponds[p], lilies, rafts), context + "no way over pond %d" % p)
	# Room for a hopper between any two solid things and trunks.
	var tight := _tight(data, config.passage_width - 6.0)
	_check(tight.is_empty(), context + "no room for a hopper: " + ", ".join(tight.slice(0, 3)))
	# Things where they belong.
	var misplaced := 0
	for thing in data.things:
		if data.valley.signed_distance(thing.position) < 0.0:
			misplaced += 1
		elif thing.kind != Kind.LILY and thing.kind != Kind.REEDS and data.pond_depth(thing.position) > 0.0:
			misplaced += 1
		elif thing.solid and data.distance_to_trails(thing.position) < (thing as NelvarThicketData.Item).spread() * 0.5:
			misplaced += 1
	_check(misplaced == 0, context + "%d things out of place" % misplaced)


## 2–3 giants with webs, each with 1–2; every web off the trails, out of the water, far
## from the start, in the shade; no thing lies in a web.
func _check_webs(data: NelvarThicketData, config: NelvarThicketConfig) -> void:
	var context := "Seed %d: " % data.world_seed
	var giants := data.spider_giants()
	var per_giant := {}
	for web in data.webs:
		per_giant[web.giant] = int(per_giant.get(web.giant, 0)) + 1
	var crowded := 0
	for id: int in per_giant:
		if per_giant[id] > config.webs_per_spider.y or data.giants[id].ring:
			crowded += 1
	_check(giants.size() >= config.spiders.x and giants.size() <= config.spiders.y and crowded == 0,
		context + "%d giants with spiders, %d with too many webs" % [giants.size(), crowded])
	var astray := 0
	for web in data.webs:
		var points := web.polygon.duplicate()
		for i in web.polygon.size():
			points.append(web.polygon[i].lerp(web.polygon[(i + 1) % web.polygon.size()], 0.5))
		for point in points:
			if data.trail_clearance(point) < config.web_trail_gap - 1.0 or data.pond_depth(point) > 0.0 \
					or point.distance_to(data.spawn_position) < config.web_start_clearance or data.sun_at(point) >= 0.3:
				astray += 1
				break
	var covered := 0
	for thing in data.things:
		if data.web_at(thing.position) != null:
			covered += 1
	_check(astray == 0 and covered == 0, context + "%d webs out of place, %d things in a web" % [astray, covered])


## 3–4 Mushrooms, each 50–110 from a puffball's edge, far from the start and from each other,
## off the webs, on the pixel grid; no thing stands on one.
func _check_mushrooms(data: NelvarThicketData, config: NelvarThicketConfig) -> void:
	var context := "Seed %d: " % data.world_seed
	var astray := 0
	for mushroom in data.mushrooms:
		var near := false
		for puffball in data.puffballs:
			var gap := mushroom.center.distance_to(puffball.center) - puffball.radius
			if gap >= config.mushroom_puffball_gap.x - 3.0 and gap <= config.mushroom_puffball_gap.y + 3.0:
				near = true
		var apart := true
		for other in data.mushrooms:
			if other != mushroom and other.center.distance_to(mushroom.center) < config.mushroom_gap:
				apart = false
		if not near or not apart or mushroom.center.distance_to(data.spawn_position) < config.mushroom_start_clearance \
				or data.web_at(mushroom.center, mushroom.radius) != null or mushroom.center != (mushroom.center / PIXEL).round() * PIXEL:
			astray += 1
	var covered := 0
	for thing in data.things:
		if data.mushroom_at(thing.position, (thing.radius if thing.solid else 0.0)) != null:
			covered += 1
	_check(data.mushrooms.size() >= config.mushrooms.x and data.mushrooms.size() <= config.mushrooms.y
		and astray == 0 and covered == 0,
		context + "%d Mushrooms, %d out of place, %d things on one" % [data.mushrooms.size(), astray, covered])


## The Rhino Beetle's lair: its spots far from the start, dry, free, clear of the webs; no
## solid thing in the ground before it.
func _check_lair(data: NelvarThicketData, config: NelvarThicketConfig) -> void:
	var context := "Seed %d: " % data.world_seed
	var lair := data.beetle_lair
	_check(lair != null, context + "no lair for the Rhino Beetle")
	if lair == null:
		return
	var astray := 0
	for spot in lair.spots:
		if spot.distance_to(data.spawn_position) < config.lair_start_distance * 0.5 \
				or data.pond_depth(spot) > -config.lair_water_gap + 1.0 or data.is_blocked(spot, 30.0) \
				or data.web_at(spot, config.lair_web_gap - 1.0) != null:
			astray += 1
	var crowded := 0
	for thing in data.things:
		if thing.solid and lair.covers(thing.position, thing.radius - 1.0):
			crowded += 1
	_check(astray == 0 and crowded == 0, context + "%d lair spots out of place, %d solid things before it" % [astray, crowded])


func _in_middle(data: NelvarThicketData, point: Vector2, radius: float) -> bool:
	for clearing in data.clearings:
		if point.distance_to(clearing.center) < clearing.radius * 0.5 + radius * 0.5:
			return true
	return false


## Pairs of solid things (trunks, solid things) closer than `gap`.
func _tight(data: NelvarThicketData, gap: float) -> Array[String]:
	var found: Array[String] = []
	var solids := []
	for thing in data.things:
		if thing.solid:
			solids.append(["%s %d" % [Kind.keys()[thing.kind], thing.id], thing.position, thing.spread()])
	for giant in data.inner_giants():
		solids.append(["giant %d" % giant.id, giant.center, giant.radius])
	# Filed by cell (each solid reaches at most a giant's radius past its cell).
	var cells := {}
	for i in solids.size():
		var key := Vector2i(((solids[i][1] as Vector2) / 256.0).floor())
		if not cells.has(key):
			cells[key] = []
		cells[key].append(i)
	for a in solids.size():
		var p: Array = solids[a]
		var key := Vector2i(((p[1] as Vector2) / 256.0).floor())
		var reach := 3
		for y in range(key.y - reach, key.y + reach + 1):
			for x in range(key.x - reach, key.x + reach + 1):
				for b: int in cells.get(Vector2i(x, y), []):
					if b <= a:
						continue
					var q: Array = solids[b]
					var gap_now := (p[1] as Vector2).distance_to(q[1]) - float(p[2]) - float(q[2])
					if gap_now < gap:
						found.append("%s–%s (%.0f)" % [p[0], q[0], gap_now])
	return found


## The floor (out of the water, clear of everything solid by a body's width) is one piece
## reached from the start.
func _check_walkable(data: NelvarThicketData) -> void:
	var cell := 24.0
	var rect := Rect2(data.valley.center - data.valley.axes * 1.15, data.valley.axes * 2.3)
	var size := Vector2i((rect.size / cell).ceil())
	var free := PackedByteArray()
	free.resize(size.x * size.y)
	var total := 0
	for y in size.y:
		for x in size.x:
			var point := rect.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * cell
			if data.pond_depth(point) < -BODY and not data.is_blocked(point, BODY):
				free[y * size.x + x] = 1
				total += 1
	var start := Vector2i(((data.spawn_position - rect.position) / cell).floor())
	var queue: Array[Vector2i] = [start]
	var seen := {start: true}
	var head := 0
	while head < queue.size():
		var at := queue[head]
		head += 1
		for move: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next := at + move
			if next.x < 0 or next.y < 0 or next.x >= size.x or next.y >= size.y or seen.has(next):
				continue
			if free[next.y * size.x + next.x] == 1:
				seen[next] = true
				queue.append(next)
	var cut := total - queue.size() + 1
	if data.beetle_lair != null:
		var lair := Vector2i(((data.beetle_lair.spots[0] - rect.position) / cell).floor())
		_check(seen.has(lair), "Seed %d: the Rhino Beetle's lair cannot be reached on foot" % data.world_seed)
	_check(cut <= total / 200, "Seed %d: %d of %d floor cells cannot be reached on foot from the start" % [
		data.world_seed, cut, total])


func _fingerprint(data: NelvarThicketData) -> String:
	var parts: Array[String] = [str(data.spawn_position), str(data.giants.size())]
	for giant in data.giants:
		parts.append("%.1f,%.1f,%.1f" % [giant.center.x, giant.center.y, giant.radius])
	for thing in data.things:
		parts.append("%d@%.1f,%.1f" % [thing.kind, thing.position.x, thing.position.y])
	for puffball in data.puffballs:
		parts.append(str(puffball.center))
	for web in data.webs:
		parts.append(str(web.roots))
	return ",".join(parts).md5_text()


# --- The floor's maps ----------------------------------------------------------------------

func _check_field(data: NelvarThicketData) -> void:
	var field := NelvarThicketField.build(data)
	var wrong := 0
	var checked := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = data.world_seed
	var cell := float(PIXEL * NelvarThicketField.LIGHT_SCALE)
	for i in 3000:
		var texel := Vector2i(rng.randi_range(0, field.light_size.x - 1), rng.randi_range(0, field.light_size.y - 1))
		var point := (Vector2(field.light_origin + texel) + Vector2(0.5, 0.5)) * cell
		var light := field.light_at(texel)
		checked += 1
		if absf(light.r - data.sun_at(point)) > 0.01 or absf(light.g - data.damp_at(point)) > 0.01:
			wrong += 1
	_check(wrong == 0, "The light map disagrees with sun_at or damp_at at %d of %d texels" % [wrong, checked])


# --- The art ------------------------------------------------------------------------------

func _check_art(data: NelvarThicketData) -> void:
	var painter := NelvarThicketPainter.new()
	var giants := NelvarGiantPainter.new()
	var seen := {}
	var blank := 0
	for thing in data.things:
		var key := "%d:%d" % [thing.kind, thing.variant]
		if seen.has(key):
			continue
		seen[key] = true
		var art := painter.paint(thing)
		if art == null or art.image == null or art.image.is_invisible():
			blank += 1
	for kind in [Kind.ACORN, Kind.GIANT_MUSHROOM, Kind.GRASS_BLADES, Kind.CLOVER, Kind.GIANT_FLOWER, Kind.LEAF, Kind.TWIG,
			Kind.SHELL, Kind.FEATHER, Kind.DEW, Kind.AMBER, Kind.BONES, Kind.RIB]:
		var thing := NelvarThicketData.Item.new()
		thing.kind = kind
		thing.radius = 30.0
		thing.size = Vector2(160.0, 180.0)
		thing.appearance_seed = 7
		var art := painter.paint(thing)
		if art == null or art.image == null or art.image.is_invisible():
			blank += 1
	for species in 4:
		for giant in data.giants:
			if giant.species == species:
				var art := giants.paint_trunk(giant)
				if art.image == null or art.image.is_invisible():
					blank += 1
				break
	for puffball: NelvarThicketData.Puffball in data.puffballs.slice(0, 1):
		for burst in [false, true]:
			if painter.paint_puffball(puffball, burst).image.is_invisible():
				blank += 1
	for raft: NelvarThicketData.Raft in data.rafts.slice(0, 1):
		if painter.paint_raft(raft).image.is_invisible():
			blank += 1
	var fallen := giants.paint_fallen(data.fallen)
	var plate := giants.paint_plate(data.fallen)
	_check(blank == 0 and not fallen.is_empty() and plate != null, "%d things painted blank (or the fallen giant)" % blank)


# --- The scene -------------------------------------------------------------------------------

func _check_scene() -> void:
	var game = load("res://locations/earth/thicket/thicket.tscn").instantiate()
	game.visit = NelvarVisit.standalone(game.definition, SCENE_SEED)
	root.add_child(game)
	# The player's attacks join the current scene.
	current_scene = game
	_check(game.is_painting(), "The forest waited for all its art before the first frame")
	game.finish_painting()
	await physics_frame
	await physics_frame
	var data: NelvarThicketData = game.data
	var player: NelvarPlayer = game.player
	_check(data != null, "The forest scene did not generate")
	if data == null:
		return
	_check(game.spiders.size() == data.spider_giants().size() and game.web_nodes.size() == data.webs.size()
		and not game.spiders.is_empty(),
		"Spiders on the map: %d of %d, webs: %d of %d" % [game.spiders.size(), data.spider_giants().size(),
		game.web_nodes.size(), data.webs.size()])
	# The Rhino Beetle at its lair, the map's mini-boss: the meter capped, its objective listed.
	var beetle: NelvarRhinoBeetle = game.beetle
	var ids: Array = game.objectives().map(func(line: Dictionary) -> StringName: return line.id)
	_check(beetle != null and beetle.is_inside_tree() and data.beetle_lair != null
		and beetle.global_position.distance_to(data.beetle_lair.spots[0]) < 40.0
		and game.rejection_cap() == NelvarRejection.BOSS_CAP and ids == [&"rejection", &"mini_boss"],
		"The Rhino Beetle: %s at its lair, cap %.0f, objectives %s" % [beetle != null, game.rejection_cap(), ids])
	# The Mushrooms asleep where the map put them, passing for puffballs.
	var asleep := 0
	for mushroom: NelvarMushroom in game.mushrooms:
		if mushroom.is_inside_tree() and not mushroom.can_be_held() and data.mushroom_at(mushroom.global_position) != null:
			asleep += 1
	_check(asleep == data.mushrooms.size() and not data.mushrooms.is_empty(),
		"Mushrooms asleep on the map: %d of %d" % [asleep, data.mushrooms.size()])
	# It sits the other checks out (it would fight the player over the map).
	if beetle != null:
		beetle.process_mode = Node.PROCESS_MODE_DISABLED
	var misplaced := 0
	for enemy in get_nodes_in_group("enemies"):
		if enemy == beetle:
			continue
		# The map puts the spiders by their giants and the Mushrooms among the puffballs; the
		# spawner's enemies stand clear.
		if not enemy is NelvarSpider and not enemy is NelvarMushroom and not data.has_clearance(enemy.global_position, 18.0):
			misplaced += 1
		enemy.queue_free()
	_check(misplaced == 0, "%d enemies appeared in a trunk, the water or a hazard" % misplaced)
	game.enemy_spawner.set_process(false)
	await physics_frame
	_check(game.thing_nodes.size() == data.things.size() and game.trunk_nodes.size() == data.giants.size()
		and not game.fallen_pieces.is_empty(),
		"Some things, trunks or the fallen giant are missing")
	await _check_water(game, data, player)
	await _check_puffball(game, data, player)
	await _check_acorn(game, data, player)
	await _check_hoppers(game, data, player)
	await _check_ants(game, player)
	await _check_fade(game, data, player)
	await _check_swipe_on_beetle(game, beetle)
	var key := InputEventKey.new()
	key.keycode = KEY_F3
	key.pressed = true
	game._unhandled_input(key)
	_check(game.outlines.visible, "F3 does not show the outlines")
	game.queue_free()
	await process_frame


## The Devourer's swipe only hurts the beetle: in the air it is not dropped (a push would
## knock it down, stunned, and break off what it began on the ground).
func _check_swipe_on_beetle(game: Node, beetle: NelvarRhinoBeetle) -> void:
	if beetle == null:
		return
	beetle.process_mode = Node.PROCESS_MODE_INHERIT
	await physics_frame
	beetle.begin_fight()
	beetle._enter(NelvarRhinoBeetle.State.FLIGHT, 5.0)
	var side := beetle.facing().orthogonal()
	var swipe := NelvarFlameSwipe.new()
	game.add_child(swipe)
	swipe.strike(null, beetle.global_position - side * 60.0, 14.0, side, 1, 1.0)
	swipe.queue_free()
	_check(beetle.health < beetle.max_health and beetle.state() == NelvarRhinoBeetle.State.FLIGHT,
		"The Devourer's swipe on the flying beetle: hurt %s, state %s" % [beetle.health < beetle.max_health,
		beetle.state()])
	beetle.process_mode = Node.PROCESS_MODE_DISABLED


## The water drops the player; a lily pad holds; a big raft carries exactly its shift; a
## small one sinks under them.
func _check_water(game: Node, data: NelvarThicketData, player: NelvarPlayer) -> void:
	_heal(player)
	var pond := data.ponds[0]
	var water := Vector2.INF
	for k in 64:
		var point := pond.point_at(TAU * k / 64.0, 60.0)
		if data.water_at(point, game.clock) and data.water_at(point, game.clock + 0.3):
			water = point
			break
	if water.is_finite():
		var plunges: int = game.plunges
		await _place(player, data.spawn_position)
		await _place(player, water)
		await create_timer(0.35).timeout
		_check(game.plunges == plunges + 1, "Stepping into the water did not drop the player")
		await _fast_wait(1.0)
	if not data.lilies.is_empty():
		var lily := data.lilies[0]
		var plunges: int = game.plunges
		await _place(player, lily.center)
		await create_timer(0.6).timeout
		_check(game.plunges == plunges and not player.is_falling(), "A lily pad did not hold the player")
	var big: NelvarThicketData.Raft = null
	var small: NelvarThicketData.Raft = null
	for raft in data.rafts:
		if not raft.small() and big == null:
			big = raft
		if raft.small() and small == null:
			small = raft
	if big != null:
		_heal(player)
		var at := big.position_at(game.clock)
		await _place(player, at)
		var from: Vector2 = player.global_position
		var raft_from: Vector2 = big.position_at(game.clock)
		for i in 40:
			await physics_frame
		var moved: Vector2 = player.global_position - from
		var shift: Vector2 = big.position_at(game.clock) - raft_from
		_check(moved.distance_to(shift) < 3.0 and shift.length() > 2.0,
			"A raft did not carry the player by its shift (%.1f moved, raft %.1f)" % [moved.length(), shift.length()])
	if small != null:
		_heal(player)
		var plunges: int = game.plunges
		await _place(player, small.position_at(game.clock))
		for i in 150:
			await physics_frame
			if game.plunges > plunges:
				break
			if small.sink < 0.5 and data.carrier_at(player.global_position, game.clock) == small:
				player.global_position = small.position_at(game.clock)
		_check(small.sink > 0.0 or game.plunges > plunges, "A small raft did not sink under the player")
		await _fast_wait(1.2)
	await _place(player, data.spawn_position)


## A shot bursts a puffball into a cloud that hurts; the wave drives the cloud away.
func _check_puffball(game: Node, data: NelvarThicketData, player: NelvarPlayer) -> void:
	var balls: NelvarPuffballs = game.puffballs
	_check(not balls.balls.is_empty(), "No puffballs at seed %d" % SCENE_SEED)
	if balls.balls.is_empty():
		return
	var ball: NelvarPuffballs.Ball = balls.balls[0]
	var from := Vector2.INF
	for candidate in balls.balls:
		for direction: Vector2 in [Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
			var point := candidate.spec.center + direction * (candidate.spec.radius + 200.0)
			if not data.is_blocked(point, BODY) and data.pond_depth(point) < -40.0:
				ball = candidate
				from = point
				break
		if from.is_finite():
			break
	_check(from.is_finite(), "No open ground to shoot a puffball from at seed %d" % SCENE_SEED)
	if not from.is_finite():
		return
	_heal(player)
	await _place(player, from)
	_shoot(game, player, from, from.direction_to(ball.spec.center))
	for i in 30:
		await physics_frame
	var clouds := balls.spore_clouds.clouds
	_check(not ball.spec.whole() and not clouds.is_empty(), "A shot did not burst a puffball")
	if clouds.is_empty():
		return
	var cloud: NelvarSporeClouds.Cloud = clouds[clouds.size() - 1]
	await create_timer(0.7).timeout
	var health := player.health
	await _place(player, cloud.center)
	await create_timer(1.1).timeout
	_check(player.health < health, "The spore cloud did not hurt the player")
	var center := cloud.center
	await _place(player, center + Vector2(-220.0, 0.0))
	var wave: Node = player.attacks.wave_scene.instantiate()
	game.add_child(wave)
	wave.call("launch", player.global_position, Vector2.RIGHT)
	await create_timer(0.8).timeout
	_check(cloud.center.distance_to(center) > 60.0 and cloud.center.x > center.x, "The wave did not drive the spore cloud")


## An acorn strikes only in its circle and only after its shadow.
func _check_acorn(game: Node, data: NelvarThicketData, player: NelvarPlayer) -> void:
	_heal(player)
	await _fast_wait(1.1)
	var spot := data.spawn_position
	await _place(player, spot)
	var falling: NelvarFalling = game.falling
	var health := player.health
	var far := falling.add_drop(NelvarFalling.What.ACORN, spot + Vector2(120.0, 0.0), 42.0, game.clock)
	var near := falling.add_drop(NelvarFalling.What.ACORN, spot, 42.0, game.clock)
	await create_timer(0.8).timeout
	_check(player.health == health and not near.struck, "An acorn hurt before its shadow had grown")
	await create_timer(0.5).timeout
	_check(near.struck and far.struck and absf(health - player.health - NelvarFalling.PLAYER_DAMAGE) < 0.5,
		"An acorn did not strike in its circle (or one outside it struck too)")
	for item in falling.lying:
		item.queue_free()
	falling.lying.clear()


## A hopper blown into the water dies.
func _check_hoppers(game: Node, data: NelvarThicketData, player: NelvarPlayer) -> void:
	var scene := load("res://enemies/hopper/hopper.tscn") as PackedScene
	await _place(player, data.spawn_position)
	var spot := Vector2.INF
	var pond := data.ponds[0]
	for k in 32:
		var point := pond.point_at(TAU * k / 32.0, 70.0)
		if data.water_at(point, game.clock) and data.water_at(point, game.clock + 1.0):
			spot = point
			break
	_check(spot.is_finite(), "No water edge in the first pond for a hopper")
	if not spot.is_finite():
		return
	var hopper := scene.instantiate() as Node2D
	hopper.position = spot
	game.enemy_spawner.add_child(hopper)
	for i in 6:
		await physics_frame
	_check(not is_instance_valid(hopper) or hopper.call("is_dead"), "A hopper survived the water")


## A trunk thins out while the player is behind it, and comes back.
## Ants do not step aside: the player standing on one squashes it and leaves a smear.
func _check_ants(game: Node, player: NelvarPlayer) -> void:
	var ants: NelvarAnts = game.ants
	var column: NelvarAnts.Column = null
	var index := -1
	for c in ants.columns:
		for i in c.count:
			if ants.is_walking(c, i):
				column = c
				index = i
				break
		if column != null:
			break
	_check(column != null, "No ant walks a trail")
	if column == null:
		return
	var splats := ants.splats.size()
	player.global_position = ants.ant_position(column, index)
	for i in 3:
		await process_frame
		player.global_position = ants.ant_position(column, index)
	_check(column.alive[index] == 0 and ants.splats.size() > splats, "The player stood on an ant and it was not squashed")
	# The forest takes revenge: an enraged column comes; the beetle, not met yet, stays in its lair.
	var beetle: NelvarRhinoBeetle = game.beetle
	var angry := get_nodes_in_group("enemies").filter(func(enemy: Node) -> bool:
		return enemy is NelvarAnt and (enemy as NelvarAnt).is_enraged())
	_check((beetle == null or not beetle.fighting()) and not angry.is_empty(),
		"A squashed ant before the beetle was met: the beetle fighting %s, %d enraged ants" % [beetle != null and beetle.fighting(), angry.size()])
	for ant: Node in angry:
		ant.queue_free()


func _check_fade(game: Node, data: NelvarThicketData, player: NelvarPlayer) -> void:
	var trunk: NelvarGiantTrunk = game.trunk_nodes[0]
	var giant := trunk.giant
	var behind := giant.center + Vector2(0.0, -giant.radius - 60.0)
	_check(not data.is_blocked(behind, BODY), "No room behind the first giant at seed %d" % SCENE_SEED)
	if data.is_blocked(behind, BODY):
		return
	await _place(player, behind)
	await create_timer(0.4).timeout
	_check(trunk.fade > 0.95, "The trunk did not thin out with the player behind it")
	await _place(player, data.spawn_position)
	await create_timer(0.6).timeout
	_check(trunk.fade < 0.05, "The trunk did not come back")


# --- Helpers -----------------------------------------------------------------------------

func _shoot(game: Node, player: NelvarPlayer, from: Vector2, direction: Vector2) -> void:
	var shot: Node = player.attacks.projectile_scene.instantiate()
	game.add_child(shot)
	shot.call("launch", from + direction * 30.0, direction)


## Full health and no invulnerability left, so the next hit counts.
func _heal(player: NelvarPlayer) -> void:
	player.set("_invulnerability_left", 0.0)
	player.health = player.get_max_health()
