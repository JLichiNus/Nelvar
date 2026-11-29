class_name NelvarThicketRootStage
extends NelvarThicketLayout
## The roots stage of the giant forest's generator: a skirt of roots round each giant
## inside, grown side by side, some branching; then each split into its parts (a wall near
## the trunk, low further out, now and then an arch, dipping under the trails).

## Free ground under an arch, from wall to wall.
const ARCH_WIDTH := Vector2(60.0, 110.0)
## Root samples filed by cell: [point, width, root id, giant, along].
var _samples := {}
const SAMPLE_CELL := 160.0


## A skirt of roots round each giant inside: grown outwards side by side, bending gently,
## stopping short of the clearings, the water, the edge, other giants and other roots;
## some branch once. Then each is split into its parts: a wall near the trunk, low
## further out, an arch where it runs across the screen, a dip under every trail.
func _roots(rng: RandomNumberGenerator) -> void:
	var plans := []
	for giant in _data.inner_giants():
		var count := rng.randi_range(_config.roots_per_giant.x, _config.roots_per_giant.y)
		var offset := rng.randf() * TAU
		for i in count:
			var angle := offset + TAU * (float(i) + rng.randf_range(-0.22, 0.22)) / count
			plans.append([giant, angle, i])
	# Round robin: the first root of every giant, then the second...
	plans.sort_custom(func(p: Array, q: Array) -> bool: return p[2] < q[2] if p[2] != q[2] else p[0].id < q[0].id)
	var mains: Array[NelvarThicketData.Root] = []
	for plan: Array in plans:
		var giant: NelvarThicketData.Giant = plan[0]
		var size := clampf((giant.radius - 200.0) / 220.0, 0.0, 1.0)
		var length := rng.randf_range(_config.root_length.x, _config.root_length.y) * lerpf(0.75, 1.0, size)
		var width := lerpf(80.0, _config.root_width.y, size) * rng.randf_range(0.8, 1.0)
		var start := giant.center + Vector2.from_angle(plan[1]) * (giant.radius - 24.0)
		var root := _grow(giant, start, plan[1], length, width, -1, rng)
		if root != null:
			mains.append(root)
	for root in mains:
		if rng.randf() >= _config.branch_chance or root.points.size() < 16:
			continue
		var at := int(root.points.size() * rng.randf_range(0.38, 0.65))
		var heading := root.points[at - 1].direction_to(root.points[at + 1]).angle()
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var left := (root.points.size() - at) * STEP
		var branch := _grow(_data.giants[root.giant], root.points[at], heading + side * rng.randf_range(0.45, 0.7),
			left * rng.randf_range(0.4, 0.7), root.widths[at] * 0.72, root.id, rng)
		if branch != null:
			branch.fork = at
	for root in _data.roots:
		_shape_root(root, rng)


## Grows one root from `start` along `angle`; null when it stays too short.
func _grow(giant: NelvarThicketData.Giant, start: Vector2, angle: float, length: float, width: float,
		parent: int, rng: RandomNumberGenerator) -> NelvarThicketData.Root:
	var root := NelvarThicketData.Root.new()
	root.giant = giant.id
	root.parent = parent
	root.points.append(start)
	var bend := rng.randf_range(0.18, 0.42)
	var wave := rng.randf_range(1.0 / 380.0, 1.0 / 200.0)
	var phase := rng.randf() * TAU
	var drift := rng.randf_range(-0.12, 0.12)
	var heading := angle
	var steps := int(length / STEP)
	var tip := minf(width, _config.root_width.x)
	for k in range(1, steps + 1):
		var along := k * STEP
		var want := angle + sin(along * wave + phase) * bend + drift * along / 300.0
		var w := lerpf(width, tip, pow(float(k) / steps, 0.75))
		var next := Vector2.INF
		for attempt: float in [0.0, 0.3, -0.3, 0.6, -0.6]:
			var direction := lerp_angle(heading, want, 0.35) + attempt
			var candidate := root.points[k - 1] + Vector2.from_angle(direction) * STEP
			if _root_room(candidate, w, giant, root, along, parent):
				next = candidate
				heading = direction
				break
		if not next.is_finite():
			break
		root.points.append(next)
	if root.points.size() < 8:
		return null
	var count := root.points.size()
	for k in count:
		root.widths.append(lerpf(width, tip, pow(float(k) / maxf(1.0, count - 1), 0.75)))
	root.id = _data.roots.size()
	root.appearance_seed = rng.randi()
	_data.roots.append(root)
	giant.roots.append(root.id)
	for k in count:
		_file_sample(root.points[k], root.widths[k], root.id, giant.id, k * STEP)
	return root


## Room for a root sample: on the floor, off the clearings and the water, clear of other
## giants, the fallen giant and other roots (its own giant's next to the trunk, and the
## root it branches from at the fork, may come closer).
func _root_room(point: Vector2, width: float, giant: NelvarThicketData.Giant, root: NelvarThicketData.Root,
		along: float, parent: int) -> bool:
	var half := width * 0.5
	var passage := _config.passage_width
	if _data.valley.signed_distance(point) < half + 70.0:
		return false
	for clearing in _data.clearings:
		if point.distance_to(clearing.center) < clearing.radius + half + 30.0:
			return false
	if _data.pond_depth(point) > -(half + 16.0):
		return false
	for other in _data.giants:
		if other != giant and other.edge_distance(point) < half + passage + 20.0:
			return false
	if along > giant.radius * 0.6 and giant.edge_distance(point) < -giant.radius * 0.4:
		# Never curling back under its own trunk.
		return false
	var fallen := _data.fallen
	if fallen != null and (fallen.covers(point, half + passage) or fallen.plate_blocks(point, half + passage)):
		return false
	var cell := Vector2i((point / SAMPLE_CELL).floor())
	for y in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			for sample: Array in _samples.get(Vector2i(x, y), []):
				var other_root: int = sample[2]
				if other_root == root.id:
					continue
				var other_along: float = sample[4]
				if sample[3] == giant.id and along < 170.0 and other_along < 170.0 + giant.radius * 0.2:
					continue
				if other_root == parent and along < 110.0:
					continue
				var gap := point.distance_to(sample[0]) - half - float(sample[1]) * 0.5
				if gap < passage:
					return false
	return true


func _file_sample(point: Vector2, width: float, root: int, giant: int, along: float) -> void:
	var key := Vector2i((point / SAMPLE_CELL).floor())
	if not _samples.has(key):
		_samples[key] = []
	_samples[key].append([point, width, root, giant, along])


## Heights and parts along a root: a wall for the first 40–60%, low after that, an arch
## where it runs across the screen, dipped under every trail it crosses.
func _shape_root(root: NelvarThicketData.Root, rng: RandomNumberGenerator) -> void:
	var giant := _data.giants[root.giant]
	var count := root.points.size()
	var size := clampf((giant.radius - 200.0) / 220.0, 0.0, 1.0)
	var top := lerpf(18.0, 30.0, size) * rng.randf_range(0.85, 1.0)
	var share := rng.randf_range(_config.high_share.x, _config.high_share.y)
	if root.parent >= 0:
		# A branch starts as high as its root is at the fork.
		var parent := _data.roots[root.parent]
		top = maxf(parent.heights[mini(root.fork, parent.heights.size() - 1)] * 0.9, 6.0)
		share = 0.3 if top >= 14.0 else 0.0
	var high := int(count * share)
	if root.parent < 0:
		high = maxi(2, high)
	var low_top := 10.0 if high > 0 else minf(top, 10.0)
	root.heights.resize(count)
	root.lifts.resize(count)
	root.parts.resize(count)
	for k in count:
		if k < high:
			root.heights[k] = lerpf(top, 14.0, float(k) / high)
			root.parts[k] = Part.HIGH
		else:
			root.heights[k] = lerpf(low_top, 4.0, float(k - high) / maxf(1.0, count - high))
			root.parts[k] = Part.LOW
	# An arch where the root runs across the screen (never right at the trunk).
	if rng.randf() < _config.arch_chance:
		# The free ground under it runs from one wall sample to the next: (gap + 1) steps.
		var gap := maxi(3, roundi(rng.randf_range(ARCH_WIDTH.x, ARCH_WIDTH.y) / STEP) - 1)
		var options: Array[int] = []
		for k in range(maxi(int(count * 0.25), int(140.0 / STEP)), count - gap - 3):
			var flat := true
			for j in range(k - 1, k + gap + 1):
				var direction := root.points[j].direction_to(root.points[mini(j + 1, count - 1)])
				if absf(direction.y) > sin(deg_to_rad(35.0)) or _trail_near(root.points[j], 60.0):
					flat = false
					break
			if flat:
				options.append(k)
		if not options.is_empty():
			var from := options[rng.randi_range(0, options.size() - 1)]
			var lift := rng.randf_range(10.0, 16.0)
			for j in range(from, from + gap):
				root.parts[j] = Part.ARCH
				root.lifts[j] = lift
				root.heights[j] = lift + clampf(root.widths[j] / NelvarThicketData.PIXEL * 0.35, 5.0, 9.0)
			# The ends it stands on are walls.
			for j in [from - 2, from - 1, from + gap, from + gap + 1]:
				if j >= 0 and j < count:
					root.parts[j] = Part.HIGH
					root.heights[j] = maxf(root.heights[j], lift + 4.0)
	# Under the trails the root dips into the ground.
	for k in count:
		if _data.trail_clearance(root.points[k]) < 30.0 + root.widths[k] * 0.5:
			root.parts[k] = Part.PASS
			root.lifts[k] = 0.0
			root.heights[k] = 2.0


func _trail_near(point: Vector2, reach: float) -> bool:
	return _data.trail_clearance(point) < reach
