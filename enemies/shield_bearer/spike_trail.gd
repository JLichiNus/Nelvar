class_name NelvarSpikeTrail
extends Node2D
## The Shield Bearer's trail of spikes (NelvarShieldBearer) and its mark before it.
##
## MARK: while the shield goes up, a dashed strip trail_width wide grows on the floor
## ahead of it (every line with a dark twin under it, so it shows on the pale ice); it
## turns with the Bearer and goes light when the aim locks. RUN: on the slam, spikes rise
## along the strip from its start at `speed`, and the player on foot where they rise is
## hurt (`damage`, once). STAND: the spikes stand `life`; the player walking in them is
## hurt by half the damage, not more often than `tick` — they can be walked through, so
## the trail never shuts anyone against a wall. In the air nothing touches the player,
## and enemies are left alone. Then they crumble and the node goes. It stands on the
## floor, not in physics: it asks only where the player is.
##
## A sibling of the Bearer (it stays when the Bearer dies), world positions (top_level),
## z -1 under everything that stands; pixels on the world grid.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const DASH_PERIOD := 15.0
const DASH_ON := 9.0
const FILL_ALPHA := 0.18
## Spikes this far apart along the strip, in two rows either side of its middle.
const SPIKE_SPACING := 10.0
const ROW_OFFSET := 6.0
## A spike grows out of the floor this long after the run reaches it.
const GROW_TIME := 0.08
const CRUMBLE_TIME := 0.3
## Spike heights in texels (the variants of its art).
const HEIGHTS: Array[int] = [5, 6, 7]

enum Phase { MARK, RUN, STAND, CRUMBLE }

var width := 28.0
var damage := 12.0
var speed := 650.0
var life := 2.5
var tick := 0.6
var color := Color(0.75, 0.93, 1.0, 0.9)
var lock_color := Color.WHITE
var dark := Color(0.02, 0.1, 0.2, 0.7)
var spike_body := Color("aee0f7")
var spike_shade := Color("5fa8d8")
var spike_shine := Color("f2fcff")
var spike_outline := Color("0a2a44")
var frost := Color(0.85, 0.96, 1.0, 0.6)

var _phase := Phase.MARK
var _from := Vector2.ZERO
var _way := Vector2.RIGHT
var _length := 0.0
var _progress := 0.0
var _locked := false
var _cleared := false
var _age := 0.0
var _front := 0.0
var _hit := false
var _tick_left := 0.0
## Per spike: how far along the strip, how far aside, its height variant.
var _spike_along := PackedFloat32Array()
var _spike_aside := PackedFloat32Array()
var _spike_kind := PackedInt32Array()
## The spikes in drawing order: far ones (higher on the screen) first.
var _order: Array[int] = []


func setup(bearer: NelvarShieldBearer) -> void:
	width = bearer.trail_width
	damage = bearer.trail_damage
	speed = bearer.spike_speed
	life = bearer.trail_life
	tick = bearer.trail_tick
	color = bearer.mark_color
	lock_color = bearer.mark_lock_color
	dark = bearer.mark_dark
	spike_body = Color(bearer.shield_color, 1.0)
	spike_shade = bearer.shield_shade
	spike_shine = bearer.shield_edge
	spike_outline = bearer.shield_outline
	frost = Color(bearer.frost_color, 0.6)


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1


## The mark from `from` along `way`, `length` long, `progress` of the way through the
## raise; `locked` once the aim is fixed.
func aim(from: Vector2, way: Vector2, length: float, progress: float, locked: bool) -> void:
	if _phase != Phase.MARK:
		return
	_from = from
	_way = way.normalized()
	_length = length
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	queue_redraw()


## The slam: the spikes run along the strip as it was last aimed.
func erupt() -> void:
	if _phase != Phase.MARK or _cleared:
		return
	_phase = Phase.RUN
	_age = 0.0
	_front = 0.0
	var d := SPIKE_SPACING * 0.5
	var row := 0
	while d <= _length:
		_spike_along.append(d + randf_range(-1.5, 1.5))
		_spike_aside.append((ROW_OFFSET if row % 2 == 0 else -ROW_OFFSET) + randf_range(-1.5, 1.5))
		_spike_kind.append(randi() % HEIGHTS.size())
		d += SPIKE_SPACING * 0.5
		row += 1
	var side := _way.orthogonal()
	for i in _spike_along.size():
		_order.append(i)
	_order.sort_custom(func(a: int, b: int) -> bool:
		return _spike_point(a, side).y < _spike_point(b, side).y)


## The mark goes without spikes (the raise was broken off).
func clear() -> void:
	if _phase != Phase.MARK:
		return
	_cleared = true
	queue_free()


func phase() -> Phase:
	return _phase


func is_marked() -> bool:
	return _phase == Phase.MARK and not _cleared


## The spikes are up (running or standing).
func is_standing() -> bool:
	return _phase == Phase.RUN or _phase == Phase.STAND


## The strip's start, way and length.
func strip() -> Array:
	return [_from, _way, _length]


## A body of `radius` at `point` touches the strip, out to `reach` along it.
func covers(point: Vector2, radius: float, reach: float = INF) -> bool:
	var rel := point - _from
	var along := rel.dot(_way)
	var aside := absf(rel.dot(_way.orthogonal()))
	return aside <= width * 0.5 + radius and along >= -radius and along <= minf(_length, reach) + radius


func _physics_process(delta: float) -> void:
	if _phase == Phase.MARK:
		return
	_age += delta
	_tick_left -= delta
	match _phase:
		Phase.RUN:
			var before := _front
			_front = minf(_front + speed * delta, _length)
			_hurt_where_rising(before)
			_hurt_in_spikes(_front)
			if _front >= _length:
				_phase = Phase.STAND
				_age = 0.0
		Phase.STAND:
			_hurt_in_spikes(_length)
			if _age >= life:
				_phase = Phase.CRUMBLE
				_age = 0.0
		Phase.CRUMBLE:
			if _age >= CRUMBLE_TIME:
				queue_free()


func _process(_delta: float) -> void:
	if _phase != Phase.MARK or _cleared:
		queue_redraw()


func _player_on_foot() -> NelvarPlayer:
	var player := NelvarHopperLanding.player_of(self)
	if player == null or player.is_airborne() or player.is_falling():
		return null
	return player


# The spikes rising between `before` and the front hurt the player on foot there.
func _hurt_where_rising(before: float) -> void:
	if _hit:
		return
	var player := _player_on_foot()
	if player == null:
		return
	var radius := NelvarPlayer.BODY_RADIUS
	var along := (player.global_position - _from).dot(_way)
	if not covers(player.global_position, radius, _front) or along < before - radius:
		return
	_hit = true
	_tick_left = tick
	player.take_damage(damage, _from + _way * clampf(along, 0.0, _length))


# One who walks in the spikes that are up is hurt now and then.
func _hurt_in_spikes(reach: float) -> void:
	if _tick_left > 0.0:
		return
	var player := _player_on_foot()
	if player == null or not covers(player.global_position, NelvarPlayer.BODY_RADIUS * 0.5, reach):
		return
	_tick_left = tick
	var along := clampf((player.global_position - _from).dot(_way), 0.0, _length)
	player.take_damage(damage * 0.5, _from + _way * along)


func _draw() -> void:
	match _phase:
		Phase.MARK:
			_draw_mark()
		Phase.RUN, Phase.STAND, Phase.CRUMBLE:
			_draw_spikes()


func _draw_mark() -> void:
	if _cleared or _length <= 0.0:
		return
	var tint := lock_color if _locked else color
	tint.a *= lerpf(0.45, 1.0, _progress)
	var side := _way.orthogonal()
	var half := width * 0.5
	var reach := _length * minf(1.0, 0.3 + _progress * 1.6)
	var end := _from + _way * reach
	draw_colored_polygon(PackedVector2Array([_from + side * half, end + side * half,
		end - side * half, _from - side * half]), Color(tint, FILL_ALPHA * _progress))
	var cells: Array[Vector2] = []
	var march := fmod(_progress * 30.0, DASH_PERIOD)
	for k in [-1.0, 1.0]:
		var along := 0.0
		while along <= reach:
			if fmod(along + march, DASH_PERIOD) < DASH_ON:
				cells.append(_from + _way * along + side * half * k)
			along += TEXEL
	# Ticks across the strip where the spikes will stand, denser as the slam nears.
	var d := SPIKE_SPACING
	while d <= reach:
		if int(d / SPIKE_SPACING) % 2 == 0 or _locked:
			cells.append(_from + _way * d)
		d += SPIKE_SPACING
	if reach >= _length - 0.5:
		for k in range(-int(half / TEXEL), int(half / TEXEL) + 1):
			cells.append(end + side * k * TEXEL)
	for at in cells:
		_cell(at + Vector2(0.0, TEXEL), dark)
	for at in cells:
		_cell(at, tint)


func _draw_spikes() -> void:
	var side := _way.orthogonal()
	var fade := 1.0
	var sink := 0.0
	if _phase == Phase.CRUMBLE:
		var t := clampf(_age / CRUMBLE_TIME, 0.0, 1.0)
		fade = 1.0 - t
		sink = t
	# Frost on the floor where the spikes stand.
	var reach := _front if _phase == Phase.RUN else _length
	var half := width * 0.5
	var end := _from + _way * reach
	draw_colored_polygon(PackedVector2Array([_from + side * half, end + side * half,
		end - side * half, _from - side * half]), Color(frost, frost.a * 0.35 * fade))
	if _phase == Phase.RUN and _age < 0.25:
		_draw_burst(_age / 0.25)
	for i in _order:
		var along := _spike_along[i]
		if along > reach:
			continue
		var grow := 1.0
		if _phase == Phase.RUN:
			grow = clampf((_front - along) / (speed * GROW_TIME), 0.0, 1.0)
		grow *= 1.0 - sink * 0.6
		if grow <= 0.0:
			continue
		var base := _spike_point(i, side)
		var texture := NelvarShieldBearerArt.spike(self, _spike_kind[i])
		var size := Vector2(texture.get_size())
		var shown := maxf(1.0, roundf(size.y * grow))
		var origin := (base / TEXEL).floor() * TEXEL - Vector2(floorf(size.x * 0.5), shown) * TEXEL
		draw_texture_rect_region(texture, Rect2(origin, Vector2(size.x, shown) * TEXEL),
			Rect2(0.0, 0.0, size.x, shown), Color(1.0, 1.0, 1.0, fade))
		if _phase == Phase.CRUMBLE:
			for k in 2:
				var bit := base + Vector2((k * 2 - 1) * (2.0 + sink * 8.0), -4.0 + sink * sink * 10.0)
				_cell(bit, Color(spike_shine if k == 0 else spike_body, fade))


func _spike_point(i: int, side: Vector2) -> Vector2:
	return _from + _way * _spike_along[i] + side * _spike_aside[i]


# A puff of frost thrown out where the shield hit the floor.
func _draw_burst(t: float) -> void:
	var cells := 18
	for k in cells:
		var at := _from + Vector2.from_angle(TAU * k / cells + k * 0.41) * (6.0 + t * 26.0) * (0.8 + 0.2 * (k % 3))
		_cell(Vector2(at.x, _from.y + (at.y - _from.y) * 0.6), Color(frost, frost.a * (1.0 - t)))


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
