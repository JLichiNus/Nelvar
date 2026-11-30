class_name NelvarThicketArt
extends RefCounted
## The giant forest's art, painted on several cores (NelvarPaintQueue): the floor's maps
## (NelvarThicketField), the trunks, the roots, the fallen giant and its root plate
## (NelvarGiantPainter), the things and the looks of the traps, the puffballs and the rafts
## (NelvarThicketPainter). The trunks and the things stand (and collide) at once and get their
## art when it is painted; what is laid in after the first frame fades in. The trunks, the
## mushrooms' caps and the fallen giant thin out while the player is behind them (fade()).

const STEP := NelvarEarthData.PIXEL
const Kind = NelvarEarthData.Kind
## Bands of rows the floor's maps are built in, at once.
const FIELD_BANDS := 32
## The first frame waits for the art this near the start (world units); the rest is painted
## while the game runs and fades in over APPEAR seconds.
const READY_REACH := 700.0
const APPEAR := 0.35
## Behind a trunk, the fallen giant or a mushroom (a little past their edge).
const BEHIND_MARGIN := 12.0

var thing_nodes: Array[NelvarThicketThing] = []
var trunk_nodes: Array[NelvarGiantTrunk] = []
var root_pieces: Array[NelvarGiantTrunk.Piece] = []
var fallen_pieces: Array[NelvarGiantTrunk.Piece] = []
var plate_node: NelvarGiantTrunk.Piece
## The looks of the traps, the puffballs and the rafts (by index), painted before the first
## frame.
var trap_arts: Array = []
var puff_arts: Array = []
var raft_arts: Array = []
## The mushrooms whose caps thin out, the drops of dew, the tops of the glowing mushrooms.
var mushrooms: Array[NelvarThicketThing] = []
var dews: Array[NelvarThicketThing] = []
var glows: Array[Vector2] = []
## How far the fallen giant has thinned out (0..1).
var fallen_fade := 0.0

var _data: NelvarThicketData
var _player: NelvarPlayer
var _actors: Node2D
var _sway: NelvarSway
var _painter := NelvarThicketPainter.new()
var _giant_painter := NelvarGiantPainter.new()
var _queue: NelvarPaintQueue
## Each big picture's plan -> [its bands (by slot), bands still out, its node or null].
var _plans := {}
var _field: NelvarThicketField
var _fallen_material: ShaderMaterial


## The art's nodes go onto `actors` (sorted); the things that sway join `sway`.
func _init(data: NelvarThicketData, player: NelvarPlayer, actors: Node2D, sway: NelvarSway) -> void:
	_data = data
	_player = player
	_actors = actors
	_sway = sway


## Everything on the floor, the trunks, the roots, the fallen giant and the traps' and
## puffballs' looks, painted on several cores (NelvarPaintQueue); the trunks, the fallen giant
## and the floor's maps in bands of rows, the root plate in bands of columns, then each laid
## together. The trunks and the things stand (and collide) at once and get their art when it
## is painted. Waits for the floor's maps, the traps', puffballs' and rafts' looks and
## everything within READY_REACH of the start; the rest is painted while the game runs.
## Returns the floor's maps, built.
func paint() -> NelvarThicketField:
	_queue = NelvarPaintQueue.new(_paint_job, _lay, "Thicket art")
	_field = NelvarThicketField.start(_data, FIELD_BANDS)
	_fallen_material = ShaderMaterial.new()
	_fallen_material.shader = NelvarGiantTrunk.SHADER
	for band in _field.band_count():
		_queue.add(["field", band], 0.0, true)
	for i in _data.flytraps.size():
		_queue.add(["trap", _data.flytraps[i], i], 0.0, true)
	for i in _data.puffballs.size():
		_queue.add(["puff", _data.puffballs[i], i], 0.0, true)
	for i in _data.rafts.size():
		_queue.add(["raft", _data.rafts[i], i], 0.0, true)
	trap_arts.resize(_data.flytraps.size())
	puff_arts.resize(_data.puffballs.size())
	raft_arts.resize(_data.rafts.size())
	var big := func(plan: NelvarGiantPainter.Plan, kind: String, parts: Array[Vector2i], node: Node2D) -> void:
		var near := _distance(Rect2(Vector2(plan.from) * STEP, Vector2(plan.to - plan.from + Vector2i.ONE) * STEP))
		var bands := []
		bands.resize(parts.size())
		_plans[plan] = [bands, parts.size(), node]
		for slot in parts.size():
			_queue.add([kind, plan, parts[slot], slot], near)
	for giant in _data.giants:
		var node := NelvarGiantTrunk.new()
		node.setup(giant)
		_actors.add_child(node)
		trunk_nodes.append(node)
		var plan := _giant_painter.plan_trunk(giant)
		big.call(plan, "trunk", plan.bands(), node)
	if _data.fallen != null:
		var plan := _giant_painter.plan_fallen(_data.fallen)
		big.call(plan, "fallen", plan.bands(), null)
		var plate := _giant_painter.plan_plate(_data.fallen)
		big.call(plate, "plate", plate.columns(), null)
	for root in _data.roots:
		var reach := Rect2(root.points[0], Vector2.ZERO)
		for point in root.points:
			reach = reach.expand(point)
		_queue.add(["root", root], _distance(reach.grow(160.0)))
	for thing in _data.things:
		var node := NelvarThicketThing.new()
		node.setup(thing, null)
		if thing.kind == Kind.STATUE or thing.kind == Kind.AMBER:
			node.watcher = _player
		_actors.add_child(node)
		thing_nodes.append(node)
		if thing.kind == Kind.GIANT_MUSHROOM:
			if thing.variant == 2:
				glows.append(thing.position + Vector2(0.0, -thing.size.y))
			else:
				mushrooms.append(node)
		if thing.kind == Kind.DEW:
			dews.append(node)
		var size := maxf(thing.radius, maxf(thing.size.x, thing.size.y))
		_queue.add(["thing", thing, node], thing.position.distance_to(_data.spawn_position) - size)
	_queue.start(READY_REACH)
	_queue.wait()
	_field.finish()
	var field := _field
	_field = null
	return field


## How far a rect is from the start (0 inside it).
func _distance(rect: Rect2) -> float:
	var point := _data.spawn_position
	return Vector2(maxf(maxf(rect.position.x - point.x, point.x - rect.end.x), 0.0),
		maxf(maxf(rect.position.y - point.y, point.y - rect.end.y), 0.0)).length()


## Waits until all the art is painted and laid in (the tests).
func finish() -> void:
	if _queue != null:
		_queue.finish()


func busy() -> bool:
	return _queue != null and _queue.busy()


## Every frame: lays in what the painters have done.
func lay_in() -> void:
	if _queue.busy():
		_queue.lay_in()


## Leaving while still painting: the painters drop what is left.
func stop() -> void:
	if _queue != null:
		_queue.stop()


## Runs on the painters.
func _paint_job(job: Array) -> Variant:
	match job[0]:
		"trunk":
			return _giant_painter.paint_trunk_rows(job[1], job[2])
		"fallen":
			return _giant_painter.paint_fallen_rows(job[1], job[2])
		"plate":
			return _giant_painter.paint_plate_columns(job[1], job[2])
		"finish":
			var plan: NelvarGiantPainter.Plan = job[1]
			if plan is NelvarGiantPainter.TrunkPlan:
				return _giant_painter.finish_trunk(plan, job[2])
			if plan is NelvarGiantPainter.FallenPlan:
				return _giant_painter.finish_fallen(plan, job[2])
			return _giant_painter.finish_plate(plan, job[2])
		"root":
			var root: NelvarThicketData.Root = job[1]
			return _giant_painter.paint_root(root, _data.giants[root.giant].species)
		"field":
			_field.build_band(_data, job[1])
		"thing":
			return _painter.paint(job[1])
		"trap":
			var arts: Array[NelvarSpriteArt] = []
			for state in 4:
				arts.append(_painter.paint_flytrap(job[1], state))
			return arts
		"puff":
			return [_painter.paint_puffball(job[1], false), _painter.paint_puffball(job[1], true)]
		"raft":
			return _painter.paint_raft(job[1])
	return null


## On the main thread: art onto its node; new nodes for the roots, the fallen giant and the
## root plate; a big picture's finishing queued when its last band is in.
func _lay(job: Array, result: Variant, late: bool) -> void:
	match job[0]:
		"trunk", "fallen", "plate":
			var entry: Array = _plans[job[1]]
			entry[0][job[3]] = result
			entry[1] -= 1
			if entry[1] == 0:
				_queue.then(["finish", job[1], entry[0]])
		"finish":
			var plan: NelvarGiantPainter.Plan = job[1]
			if plan is NelvarGiantPainter.TrunkPlan:
				var art: NelvarSpriteArt = result
				art.bake()
				var node: NelvarGiantTrunk = _plans[plan][2]
				node.set_art(art)
				_appear(node, late)
			elif plan is NelvarGiantPainter.FallenPlan:
				for piece: NelvarGiantPainter.Piece in result:
					piece.art.bake()
					var node := NelvarGiantTrunk.Piece.new()
					node.setup(piece, _fallen_material)
					node.name = "Fallen_%d" % fallen_pieces.size()
					_actors.add_child(node)
					fallen_pieces.append(node)
					_appear(node, late)
			elif result != null:
				var piece: NelvarGiantPainter.Piece = result
				piece.art.bake()
				plate_node = NelvarGiantTrunk.Piece.new()
				plate_node.setup(piece)
				plate_node.name = "RootPlate"
				_actors.add_child(plate_node)
				_appear(plate_node, late)
			_plans.erase(plan)
		"root":
			for piece: NelvarGiantPainter.Piece in result:
				piece.art.bake()
				var node := NelvarGiantTrunk.Piece.new()
				node.setup(piece)
				node.name = "Root_%d_%d" % [job[1].id, root_pieces.size()]
				_actors.add_child(node)
				root_pieces.append(node)
				NelvarOcclusionOutline.add_occluder(node, piece.art.texture,
					Rect2(piece.origin + piece.art.local_rect.position, piece.art.local_rect.size))
				node.tree_exiting.connect(NelvarOcclusionOutline.remove_occluder.bind(node))
				_appear(node, late)
		"thing":
			# Untyped until checked: a typed assignment of a freed node (a popped dew) errors.
			var held: Variant = job[2]
			if not is_instance_valid(held) or (held as Node).is_queued_for_deletion():
				return
			var node: NelvarThicketThing = held
			var art: NelvarSpriteArt = result
			if art == null:
				thing_nodes.erase(node)
				mushrooms.erase(node)
				dews.erase(node)
				node.queue_free()
				return
			art.bake()
			node.set_art(art)
			if art.sway > 0:
				_sway.add(node)
			_appear(node, late)
		"trap":
			trap_arts[job[2]] = result
		"puff":
			puff_arts[job[2]] = result
		"raft":
			raft_arts[job[2]] = result


## Art laid in after the first frame fades in.
func _appear(node: CanvasItem, late: bool) -> void:
	if not late:
		return
	node.modulate.a = 0.0
	node.create_tween().tween_property(node, "modulate:a", 1.0, APPEAR)


## Trunks, mushrooms' caps and the fallen giant thin out while the player is behind them.
func fade(point: Vector2, delta: float) -> void:
	for node in trunk_nodes:
		if node.giant.center.distance_to(point) < node.reach() + node.giant.radius + 400.0 or node.fade > 0.0:
			node.update_fade(node.hides(point, BEHIND_MARGIN), delta)
			node.crawl(delta)
	for node in mushrooms:
		if node.position.distance_to(point) < 500.0 or node.fade > 0.0:
			node.update_fade(node.hides(point), delta)
	if _data.fallen != null:
		var behind := fallen_hides(point)
		var target := 1.0 if behind else 0.0
		if not is_equal_approx(fallen_fade, target):
			fallen_fade = move_toward(fallen_fade, target, delta / (NelvarGiantTrunk.FADE_IN if behind else NelvarGiantTrunk.FADE_OUT))
			_fallen_material.set_shader_parameter("fade", fallen_fade)


## True when the point is in the fallen giant's tunnel, or behind it on screen.
func fallen_hides(point: Vector2) -> bool:
	var fallen := _data.fallen
	if fallen == null:
		return false
	var local := fallen.local(point)
	if local.x < -BEHIND_MARGIN or local.x > fallen.length() + BEHIND_MARGIN:
		return false
	var top := fallen.radius * 1.45
	return local.y < fallen.radius and local.y > -fallen.radius - top


## F3: the things' and the trunks' colliders.
func set_debug(shown: bool) -> void:
	for node in thing_nodes:
		if node.thing.solid:
			node.show_collision = shown
			node.queue_redraw()
	for node in trunk_nodes:
		node.show_collision = shown
		node.queue_redraw()
