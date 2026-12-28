class_name NelvarSmoke
extends Node2D
## Smoke over a map, drawn over everything that stands (the volcano's; the cave's steam
## and the forest's spores with other palettes). Thin wisps rise from
## the vents and the smouldering trunks (and the volcano's geysers, which also throw up
## a cloud as they burst: puff()); a heavy plume climbs from each molten crater;
## over the fumarole fields lie banks of smoke thick enough to hide whoever walks in
## them. The player's wind (NelvarWind.gusts_in) blows puffs away and thins them out;
## a dispersed bank grows back from its vents in a few seconds.
##
## Puffs are pixel discs lit from the upper right, baked when a size is first drawn and laid on the
## world's art pixel grid. The palettes are parameters: the ice cave draws white steam
## over its geysers with it.

const STEP := NelvarPixelArt.PIXEL
const WIND := NelvarWind.DRIFT
## Grey smoke of the vents and banks, dark to light; the volcanoes' darker plume.
const GREY: Array[Color] = [Color8(70, 62, 66), Color8(96, 88, 90), Color8(124, 116, 116), Color8(150, 142, 140)]
const PLUME: Array[Color] = [Color8(44, 26, 32), Color8(62, 38, 42), Color8(86, 54, 54), Color8(110, 74, 66)]
const MAX_RADIUS := 12

enum Source { WISP, PLUME, BANK }


class Puff:
	var position := Vector2.ZERO
	var velocity := Vector2.ZERO
	var radius := 3.0
	var grow := 0.6
	var alpha := 0.6
	var age := 0.0
	var life := 4.0
	var source := Source.WISP
	var bank := -1
	var phase := 0.0
	## Thinned by the wind: fades this much faster.
	var thinning := 0.0


## The puffs' colours, dark to light: the wisps' and banks', the plumes'. Set before setup().
var palette: Array[Color] = GREY
var plume_palette: Array[Color] = PLUME
## Points smoke rises from: vents and smouldering tops (wisps), craters (plumes).
var wisps := PackedVector2Array()
var plumes := PackedVector2Array()
## Wind attacks this frame (NelvarWind.gusts_in).
var gusts: Array = []

var _banks: Array[Vector3] = []
var _puffs: Array[Puff] = []
var _textures := {}
var _rng := RandomNumberGenerator.new()
var _timers := PackedFloat32Array()
var _bank_timers := PackedFloat32Array()
## What is on screen, with room for the biggest puff (only those are drawn).
var _drawn := Rect2(-1e9, -1e9, 2e9, 2e9)


## `source`: the map's data — its world_seed, and its smoke_banks if it has any.
func setup(source: Object, wisp_points: PackedVector2Array, plume_points: PackedVector2Array) -> void:
	_rng.seed = ("%d:smoke" % int(source.get("world_seed"))).hash()
	wisps = wisp_points
	plumes = plume_points
	_banks.clear()
	if "smoke_banks" in source:
		_banks.assign(source.get("smoke_banks"))
	_timers.resize(wisps.size() + plumes.size())
	for i in _timers.size():
		_timers[i] = _rng.randf()
	_bank_timers.resize(_banks.size())
	# The banks lie there from the start.
	for b in _banks.size():
		for i in _bank_target(b):
			_puffs.append(_bank_puff(b, true))


## One more wisp after setup() (a thing whose art comes in late).
func add_wisp(at: Vector2) -> void:
	_timers.insert(wisps.size(), _rng.randf())
	wisps.append(at)


## How many puffs make up a full bank.
func _bank_target(bank: int) -> int:
	return clampi(int(_banks[bank].z / 11.0), 10, 22)


## Puffs of bank `bank` now.
func bank_density(bank: int) -> int:
	var total := 0
	for cloud in _puffs:
		if cloud.bank == bank and cloud.alpha > 0.25:
			total += 1
	return total


## A puff of `radius` art pixels lit from the upper right in `colors` (dark to light),
## its rim thinned out in a dither; `glow` brightens the middle. The geysers' puffs too.
static func bake_puff(radius: int, colors: Array[Color], glow: float) -> ImageTexture:
	var size := radius * 2 + 1
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var light := Vector2(0.55, -0.65)
	for y in size:
		for x in size:
			var d := Vector2(x - radius, y - radius) / (radius + 0.5)
			if d.length() > 1.0:
				continue
			var cell := Vector2i(x, y)
			if d.length() > 0.8 and NelvarPixelArt.bayer(cell) < 8:
				continue
			var level := clampf(0.5 + d.dot(light) * 0.45 + (1.0 - d.length()) * glow, 0.0, 0.999) * (colors.size() - 1)
			var index := int(level)
			if (level - index) * 16.0 > NelvarPixelArt.bayer(cell) + 0.5:
				index += 1
			image.set_pixel(x, y, colors[mini(index, colors.size() - 1)])
	return ImageTexture.create_from_image(image)


## All the sizes baked at once would hold up the map's start.
func _puff_texture(plume: bool, radius: int) -> ImageTexture:
	var key := Vector2i(int(plume), radius)
	if not _textures.has(key):
		_textures[key] = bake_puff(radius, plume_palette if plume else palette, 0.15)
	return _textures[key]


func _bank_puff(bank: int, settled: bool) -> Puff:
	var area := _banks[bank]
	var cloud := Puff.new()
	cloud.source = Source.BANK
	cloud.bank = bank
	cloud.position = Vector2(area.x, area.y) + Vector2.from_angle(_rng.randf() * TAU) \
		* area.z * sqrt(_rng.randf()) * Vector2(1.0, 0.7)
	cloud.radius = _rng.randf_range(7.0, 11.0) if settled else _rng.randf_range(4.0, 6.0)
	cloud.grow = _rng.randf_range(0.4, 0.9)
	cloud.alpha = _rng.randf_range(0.55, 0.78) if settled else 0.0
	cloud.life = INF
	cloud.phase = _rng.randf() * TAU
	return cloud


func _process(delta: float) -> void:
	var screen := NelvarViewRect.of(get_viewport())
	_drawn = screen.grow(MAX_RADIUS * 2 * STEP)
	var view := screen.grow(400.0)
	for i in wisps.size():
		if not view.has_point(wisps[i]):
			continue
		_timers[i] -= delta
		if _timers[i] <= 0.0:
			_timers[i] = _rng.randf_range(0.35, 0.8)
			_emit(wisps[i], false)
	var plume_view := view.grow(800.0)
	var first := wisps.size()
	for i in plumes.size():
		if not plume_view.has_point(plumes[i]):
			continue
		_timers[first + i] -= delta
		if _timers[first + i] <= 0.0:
			_timers[first + i] = _rng.randf_range(0.7, 1.2)
			_emit(plumes[i], true)
	for b in _banks.size():
		_bank_timers[b] -= delta
		if _bank_timers[b] <= 0.0:
			_bank_timers[b] = 0.5
			if bank_density(b) < _bank_target(b):
				_puffs.append(_bank_puff(b, false))
	var kept := 0
	var windy := not gusts.is_empty()
	var settling := minf(1.0, delta * 0.5)
	for cloud in _puffs:
		cloud.age += delta
		if windy:
			_blow(cloud, delta)
		if cloud.source == Source.BANK:
			_hang(cloud, delta)
		else:
			# A rising puff: this runs for a hundred of them a frame.
			var plume := cloud.source == Source.PLUME
			cloud.velocity.x = lerpf(cloud.velocity.x, WIND.x * (0.9 if plume else 0.6), settling)
			cloud.radius = minf(cloud.radius + cloud.grow * delta, MAX_RADIUS)
			cloud.alpha = minf(cloud.alpha, (1.0 - cloud.age / cloud.life) * (0.85 if plume else 0.55)) \
				- cloud.thinning * delta * 0.5
		cloud.position += cloud.velocity * delta
		if cloud.alpha > 0.02 and cloud.age < cloud.life:
			_puffs[kept] = cloud
			kept += 1
	_puffs.resize(kept)
	queue_redraw()


## A cloud of `count` puffs thrown up at `at` (a geyser bursting).
func puff(at: Vector2, count: int) -> void:
	for i in count:
		var cloud := Puff.new()
		cloud.source = Source.WISP
		cloud.position = at + Vector2(_rng.randf_range(-14.0, 14.0), _rng.randf_range(-8.0, 4.0))
		cloud.phase = _rng.randf() * TAU
		cloud.radius = _rng.randf_range(4.0, 7.0)
		cloud.grow = _rng.randf_range(1.0, 1.8)
		cloud.velocity = Vector2(_rng.randf_range(-24.0, 24.0), _rng.randf_range(-70.0, -36.0))
		cloud.alpha = 0.7
		cloud.life = _rng.randf_range(2.6, 4.2)
		_puffs.append(cloud)


## One puff drifting from `at` with `velocity` (the giant forest's spores): `radius` in art
## pixels, gone in `life` seconds; `plume`: in the plume palette (the spores' jet).
func drift(at: Vector2, velocity: Vector2, radius: float, life: float, alpha: float, plume: bool) -> void:
	var cloud := Puff.new()
	cloud.source = Source.PLUME if plume else Source.WISP
	cloud.position = at
	cloud.phase = _rng.randf() * TAU
	cloud.radius = radius
	cloud.grow = _rng.randf_range(0.6, 1.2)
	cloud.velocity = velocity
	cloud.alpha = alpha
	cloud.life = life
	_puffs.append(cloud)


func _emit(at: Vector2, plume: bool) -> void:
	var cloud := Puff.new()
	cloud.position = at + Vector2(_rng.randf_range(-4.0, 4.0), 0.0)
	cloud.phase = _rng.randf() * TAU
	if plume:
		cloud.source = Source.PLUME
		cloud.radius = _rng.randf_range(5.0, 8.0)
		cloud.grow = _rng.randf_range(0.5, 0.9)
		cloud.velocity = Vector2(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-34.0, -24.0))
		cloud.alpha = 0.85
		cloud.life = _rng.randf_range(9.0, 13.0)
	else:
		cloud.source = Source.WISP
		cloud.radius = 2.0
		cloud.grow = _rng.randf_range(0.5, 0.9)
		cloud.velocity = Vector2(_rng.randf_range(-3.0, 3.0), _rng.randf_range(-26.0, -16.0))
		cloud.alpha = 0.55
		cloud.life = _rng.randf_range(3.0, 4.5)
	_puffs.append(cloud)


## The wind's attacks push the puff away and thin it out.
func _blow(cloud: Puff, delta: float) -> void:
	for gust: Array in gusts:
		var offset: Vector2 = cloud.position - gust[0]
		var reach: float = gust[2] + cloud.radius * STEP
		if offset.length_squared() < reach * reach:
			var push: Vector2 = gust[1] * 0.45 + offset.normalized() * 80.0
			cloud.velocity = cloud.velocity.lerp(push, minf(1.0, delta * 6.0))
			cloud.thinning = minf(cloud.thinning + delta * 6.0, 2.5)


## A bank's puff sways over its field, and grows back once it was thinned out.
func _hang(cloud: Puff, delta: float) -> void:
	cloud.phase += delta * 0.6
	var area := _banks[cloud.bank]
	var home := Vector2(area.x, area.y)
	var sway := Vector2(sin(cloud.phase) * 6.0, cos(cloud.phase * 0.7) * 4.0) + WIND * 0.25
	# A bank stays over its field: puffs that wander off are pulled back.
	if cloud.position.distance_to(home) > area.z and cloud.thinning <= 0.0:
		sway += cloud.position.direction_to(home) * 14.0
	cloud.velocity = cloud.velocity.lerp(sway, minf(1.0, delta * 0.7))
	cloud.radius = minf(cloud.radius + cloud.grow * delta, 11.0)
	if cloud.thinning > 0.0:
		cloud.alpha -= delta * cloud.thinning * 0.5
		cloud.thinning = maxf(0.0, cloud.thinning - delta * 0.5)
	else:
		cloud.alpha = minf(cloud.alpha + delta * 0.12, 0.78)


func _draw() -> void:
	for cloud in _puffs:
		if not _drawn.has_point(cloud.position):
			continue
		var r := clampi(roundi(cloud.radius), 2, MAX_RADIUS)
		var texture := _puff_texture(cloud.source == Source.PLUME, r)
		var at := (cloud.position / STEP).floor() * STEP - Vector2.ONE * r * STEP
		draw_texture_rect(texture, Rect2(at, Vector2.ONE * (r * 2 + 1) * STEP), false,
			Color(1, 1, 1, clampf(cloud.alpha, 0.0, 1.0)))
