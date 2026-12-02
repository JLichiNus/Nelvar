class_name NelvarVoidPull
extends NelvarVoidHazard
## A gravity well: drags the player towards its heart, harder as it charges, while
## the circle it will burst over grows from `start_radius` to `radius`. It may
## creep after the player (`follow`) or circle a point with a twin (`orbit_*`),
## and stops `lock_time` before it bursts, its rim turning pale. With
## `pulse_period` its pull swells and ebbs; a twin ebbs as this one swells.

var radius := 240.0
var start_radius := 120.0
var duration := 2.2
## Pull at its heart at the end of the charge, and at its start.
var strength := 170.0
var start_strength := 55.0
## The pull reaches past the final circle (by this factor), so it catches.
var reach := 1.6
var follow: Node2D
var follow_speed := 0.0
var orbit_center := Vector2.INF
var orbit_radius := 0.0
var orbit_angle := 0.0
var orbit_speed := 0.0
var lock_time := 0.0
var pulse_period := 0.0
var pulse_offset := 0.0
## A twin circling the same point: this one draws the orbit and the bond.
var twin: Node2D
## Pitch of its sounds: twins are told apart by ear.
var voice := 1.0
var _burst := false
var _charge_sound: AudioStreamPlayer2D
var _charge_started := false
var _lock_heard := false
var _light: PointLight2D
var _motes: CPUParticles2D

func _setup() -> void:
	_light = NelvarVoidFx.make_light(VIOLET, 0.1, radius * 1.6)
	add_child(_light)
	# Motes spiralling in from the edge of its reach.
	_motes = NelvarVoidFx.spark_emitter(PALE)
	_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	_motes.emission_sphere_radius = radius * reach
	_motes.amount = 70
	_motes.lifetime = 0.9
	_motes.gravity = Vector2.ZERO
	_motes.radial_accel_min = -radius * 2.4
	_motes.radial_accel_max = -radius * 1.8
	_motes.tangential_accel_min = radius * 0.8
	_motes.tangential_accel_max = radius * 1.2
	_motes.local_coords = true
	add_child(_motes)
	_motes.emitting = true
	if orbit_center != Vector2.INF:
		position = orbit_center + Vector2.from_angle(orbit_angle) * orbit_radius
	sound(&"pull_spawn", Vector2.ZERO, 0.0, voice)

## The charge sound is 2.4 s long and ends on the burst: slowed a little for
## a long charge (and started late), sped up a little for a short one.
func _charge_pitch() -> float:
	return clampf(2.4 / duration, 0.88, 1.12) * voice

func _sound_step(delta: float) -> void:
	var pitch := _charge_pitch()
	if not _charge_started and age >= duration - 2.4 / pitch:
		_charge_started = true
		_charge_sound = NelvarBossSound.play(&"pull_charge", self, global_position, 0.0, pitch)
	if locked() and not _lock_heard:
		_lock_heard = true
		NelvarBossSound.fade_out(_charge_sound, 0.06)
		sound(&"pull_lock", Vector2.ZERO, 0.0, voice)
	if age >= duration and age - delta < duration:
		sound(&"pull_burst", Vector2.ZERO, 0.0, voice)

func charge() -> float:
	return clampf(age / duration, 0.0, 1.0)

func locked() -> bool:
	return lock_time > 0.0 and age >= duration - lock_time

## 0.25..1: how strong it is right now against its peak (always 1 without a pulse).
func weight() -> float:
	if pulse_period <= 0.0:
		return 1.0
	return 0.25 + 0.75 * (0.5 + 0.5 * sin(TAU * age / pulse_period + pulse_offset))

func current_radius() -> float:
	return lerpf(start_radius, radius, ease(charge(), 0.6))

func current_strength() -> float:
	var k := charge()
	return lerpf(start_strength, strength, k * k) * weight()

func _step(delta: float) -> void:
	_sound_step(delta)
	var k := charge()
	if age < duration and not locked():
		if orbit_center != Vector2.INF:
			orbit_angle += orbit_speed * delta
			position = orbit_center + Vector2.from_angle(orbit_angle) * orbit_radius
		elif is_instance_valid(follow) and follow_speed > 0.0:
			var to_target := follow.global_position - global_position
			position += to_target.limit_length(follow_speed * delta)
	var point := player_point()
	var offset := global_position - point
	if age < duration:
		_light.energy = (0.2 + 1.4 * k) * (0.55 + 0.45 * weight()) * (0.85 + 0.15 * sin(age * 18.0))
		_motes.speed_scale = 0.6 + 1.2 * weight() * (0.4 + k)
		if is_instance_valid(player) and not player.is_airborne() and not player.is_falling():
			var distance := offset.length()
			if distance < radius * reach and distance > 4.0:
				var pull := current_strength() * (0.6 + 0.4 * (1.0 - distance / (radius * reach)))
				player.move_and_collide(offset / distance * minf(pull * delta, distance))
		return
	if not _burst:
		_burst = true
		if offset.length() < radius + 6.0:
			hurt()
		var burst := NelvarVoidBurst.new()
		burst.radius = radius
		burst.power = 0.9
		burst.position = position
		get_parent().add_child(burst)
		NelvarVoidFx.burst(get_parent(), position, 46, VIOLET, radius * 2.6, 0.6, radius * 0.25)
		queue_free()

func _draw() -> void:
	var k := charge()
	var fill := VOID
	fill.a = 0.18 + 0.4 * k
	draw_circle(Vector2.ZERO, current_radius(), fill)
	var heart := VOID
	heart.a = 0.5 + 0.4 * k
	draw_circle(Vector2.ZERO, current_radius() * 0.35, heart)

func _draw_glow() -> void:
	var k := charge()
	var w := weight()
	var r := current_radius()
	var lock := locked()
	var blink := lock and int(age * 16.0) % 2 == 0
	# Three spiral arms turning inwards, faster as it charges and as it swells.
	for arm in 3:
		for step in 28:
			var t := float(step) / 28.0
			var angle := TAU * arm / 3.0 + t * 4.2 - age * (2.0 + 5.0 * k) * (0.5 + w)
			var color := VIOLET.lerp(PALE, t)
			color.a = (0.2 + 0.65 * k) * (1.0 - t * 0.4) * (0.45 + 0.55 * w)
			dot(Vector2.from_angle(angle) * r * (1.0 - t), 3.0 + floorf(t * 2.0) * 3.0, color, true)
	# The rim it will burst over: a ring of beads chasing round, pale once it stops.
	var ring := PALE if lock else VIOLET
	var beads := 56
	for i in beads:
		var angle := TAU * i / beads + age * (0.6 + 1.4 * k)
		var lit := (i + int(age * 20.0)) % 3 != 0
		ring.a = (0.5 + 0.5 * k if lit else 0.2) * (1.0 if not blink else 0.55)
		dot(Vector2.from_angle(angle) * r, 6.0 if lit else 3.0, ring, true)
	var halo := VIOLET.lerp(PALE, 0.5 if lock else 0.0)
	halo.a = 0.18 + 0.3 * k
	_glow.draw_arc(Vector2.ZERO, r, 0.0, TAU, 72, halo, 7.0)
	if lock:
		# Spikes stabbing inwards from the rim: it is about to go.
		var spike := PALE
		spike.a = 0.9 if blink else 0.5
		for i in 12:
			var axis := Vector2.from_angle(TAU * i / 12.0 + PI / 12.0)
			_glow.draw_line(axis * r, axis * (r - 18.0 - 10.0 * k), spike, 3.0)
	# How far it pulls: a faint dotted circle, flickering with its strength.
	var outer := VIOLET
	outer.a = 0.12 + 0.25 * w * (0.4 + k)
	for i in 60:
		if i % 2 == 0:
			var angle := TAU * i / 60.0 - age * 0.4
			_glow.draw_arc(Vector2.ZERO, radius * reach, angle, angle + TAU / 60.0, 3, outer, 2.0)
	if orbit_center != Vector2.INF and is_instance_valid(twin):
		_draw_orbit()
	# Summoned: a ring of light snaps open from the heart to the reach.
	if age < 0.45:
		var open := age / 0.45
		var snap := PALE
		snap.a = 1.0 - open
		_glow.draw_arc(Vector2.ZERO, radius * reach * (1.0 - pow(1.0 - open, 3.0)), 0.0, TAU, 72, snap, 6.0 * (1.0 - open) + 2.0)
	# Runes turning on the edge of its reach, against the pull.
	var rune := VIOLET.lerp(PALE, k * 0.5)
	rune.a = 0.25 + 0.45 * k * w
	for i in 8:
		var angle := TAU * i / 8.0 - age * 0.5
		var at := Vector2.from_angle(angle) * radius * reach
		var tangent := Vector2.from_angle(angle + PI * 0.5)
		var normal := Vector2.from_angle(angle)
		_glow.draw_polyline(PackedVector2Array([at - tangent * 9.0 - normal * 6.0, at - tangent * 3.0 + normal * 6.0,
			at + tangent * 3.0 - normal * 6.0, at + tangent * 9.0 + normal * 6.0]), rune, 2.0)
	# The heart of it swells until it bursts.
	var core := PALE
	core.a = 0.35 + 0.5 * k
	_glow.draw_circle(Vector2.ZERO, (6.0 + 22.0 * k) * (0.75 + 0.25 * w) * (0.9 + 0.1 * sin(age * 30.0)), core)
	var aura := VIOLET
	aura.a = 0.25 * w
	_glow.draw_circle(Vector2.ZERO, 14.0 + 34.0 * k * w, aura)

## The circle both twins run along, and the bond between them, brighter
## towards whichever pulls harder now.
func _draw_orbit() -> void:
	var pivot := orbit_center - position
	var track := VIOLET
	track.a = 0.22
	for i in 48:
		if i % 3 != 2:
			var angle := TAU * i / 48.0 + age * orbit_speed * 0.5
			dot(pivot + Vector2.from_angle(angle) * orbit_radius, 3.0, track, true)
	var other: Vector2 = twin.position - position
	var mine := weight()
	var theirs: float = twin.call(&"weight")
	var length := other.length()
	var along := 0.0
	while along < length:
		var t := along / length
		var bond := VIOLET.lerp(PALE, absf(mine - theirs))
		bond.a = 0.15 + 0.55 * lerpf(mine, theirs, t) * (0.6 + 0.4 * sin(along * 0.08 - age * 16.0))
		dot(other * t + other.orthogonal().normalized() * sin(t * PI * 3.0 + age * 5.0) * 6.0, 3.0, bond, true)
		along += 8.0
	var center := PALE
	center.a = 0.5 + 0.3 * sin(age * 8.0)
	for i in 4:
		dot(pivot + Vector2.from_angle(TAU * i / 4.0 + age * 2.0) * 9.0, 3.0, center, true)
