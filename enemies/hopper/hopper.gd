class_name NelvarHopper
extends NelvarEnemy
## Прыгун: шар, который прыгает куда попало. Перед прыжком спрашивает землю
## (ground.is_safe_landing) о месте приземления и середине прыжка; сцепление
## (ground.grip_at) гасит отброс и даёт проскальзывать при приземлении.
##
## Прыгун стихии (сцены в earth/, air/, fire/, ice/) несёт landing — что он оставляет при
## приземлении (NelvarHopperLanding). Не каждый прыжок: раз в cooldown_min..max секунд,
## только при игроке ближе player_range и пока таких действий меньше max_active. Такой
## прыжок выбирается в начале замаха, замах длиннее (effect_windup), и всё это время на
## месте приземления видна отметка; если прыжок прервался, отметка гаснет без действия.
## Базовый красный прыгун (без landing) появляется только из консоли и в тестах.
##
## На поздних картах (is_late()) после приземления он иногда сразу прыгает ещё раз, вдвое
## короче (double_jump_*): тусклая отметка второго приземления видна с мига первого, а
## посидеть между прыжками он успевает. За прыжком стихии и второй оставляет свой след.
## Отталкивание в прыжке и сидя, сжатие и корни второй прыжок отменяют.
##
## Игрок на другом острове: большинство прыжков (crossing_chance) — к устью ветряного потока,
## что ведёт к нему (ground.crossing); приземлился в устье — поток несёт его через небо.


enum State { IDLE, JUMPING }

@export_category("Death")
@export var death_scale: float = 1.4

@export_category("Jumping")
@export var idle_time_min: float = 0.8
@export var idle_time_max: float = 1.8
@export var windup_duration: float = 0.12
@export var windup_scale := Vector2(1.2, 0.8)
@export var jump_distance_min: float = 120.0
@export var jump_distance_max: float = 200.0
@export var jump_duration: float = 0.45
@export var jump_height: float = 28.0
@export var jump_shadow_scale: float = 0.6
@export var landing_scale := Vector2(1.25, 0.75)
@export var landing_recovery: float = 0.15
## Its attack: touching it hurts this much while it is in a jump (contact_damage), not
## while it sits.
@export var jump_damage: float = 10.0

@export_category("Crossing")
## With the player on another island: the share of its jumps that go toward the current
## leading there (the rest at random, as ever)…
@export var crossing_chance: float = 0.75
## …this far to either side of the way (radians), till one jump reaches it.
@export var crossing_spread: float = 0.5

@export_category("Double jump")
## On a late map: the chance a landing is followed at once by a second jump…
@export var double_jump_chance: float = 0.4
## …after sitting this long (touching it then is safe)…
@export var double_jump_pause: float = 0.25
## …this share of a jump's usual length.
@export var double_jump_reach: float = 0.5
## How bright the second landing's mark is, of the usual (it is warned of from the first).
@export var double_mark_alpha: float = 0.5

@export_category("Landing")
## What it leaves where it lands now and then; null — nothing (the base hopper).
@export var landing: NelvarHopperLanding
## The windup before a landing jump: longer, so the mark is seen in time.
@export var effect_windup: float = 0.3
@export var effect_windup_scale := Vector2(1.35, 0.68)

@export_category("Visual")
## Радиус тела в мировых пикселях; рисуется пиксель-артом по сетке pixel_size.
@export var body_radius: float = 22.0
@export_range(1, 8, 1) var pixel_size: int = 3
@export var outline_color := Color("4a182c")
@export var shade_color := Color("992e4a")
@export var base_color := Color("d64f5e")
@export var light_color := Color("ee8382")
@export var highlight_color := Color("ffe0d6")
@export var eye_color := Color("3a1222")
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.35)

# Текстуры одинаковы у всех прыгунов с одинаковыми параметрами — печём один раз.

var _state := State.IDLE
var _idle_time_left := 0.0
var _is_winding_up := false
var _jump_time := 0.0
var _jump_velocity := Vector2.ZERO
var _visual_tween: Tween
## Seconds until the next landing jump may come (landing only).
var _landing_cooldown := 0.0
## The windup or jump going on is a landing jump; its velocity was chosen at the windup.
var _landing_jump := false
## This idle has been asked once whether its jump is a landing jump.
var _landing_asked := false
var _planned_velocity := Vector2.ZERO
var _mark: Node2D
## The second jump of a double is planned (sitting between the two) or going on.
var _second_jump := false
## Pushed during this jump: it comes down without a second.
var _no_second := false

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var body: Sprite2D = $Visual/Body


func _ready() -> void:
	super()
	var texel_scale := Vector2.ONE * pixel_size
	body.texture = _cached_texture("body", _paint_body)
	body.scale = texel_scale
	shadow_sprite.texture = _cached_texture("shadow", _paint_shadow)
	shadow_sprite.scale = texel_scale
	if landing != null:
		_landing_cooldown = randf_range(0.0, landing.cooldown_max)
	_enter_idle()


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_landing_cooldown -= delta
	if _update_ride(delta):
		visual.position.y = -_ride_height() * pixel_size
		return
	if _state == State.IDLE:
		# Held in the current it hangs there still.
		visual.position.y = -_ride_height() * pixel_size

	if _hold_left > 0.0:
		_update_hold(delta)
	else:
		match _state:
			State.IDLE:
				_update_idle(delta)
			State.JUMPING:
				_update_jump(delta)

	velocity = _jump_velocity * cold_scale * pace + _knockback_velocity
	move_and_slide()
	_bounce_off_walls()
	_settle_knockback(delta, _grip())
	_follow_mark()


## Сцепление с землёй под врагом: 1 — обычная земля; в прыжке трения нет.
func _grip() -> float:
	if _state == State.JUMPING or ground == null:
		return 1.0
	return ground.grip_at(global_position)


## В прыжке враг над землёй: лава и выбросы его не трогают.
func is_airborne() -> bool:
	return super() or _state == State.JUMPING and not is_dead()


func can_ride() -> bool:
	return not is_dead()


func wants_ride() -> bool:
	return _state == State.IDLE and super()


# Поток подхватил: замах, отметка и второй прыжок пропадают.
func _on_ride() -> void:
	_cancel_landing()
	_cancel_second()
	_jump_velocity = Vector2.ZERO
	_restart_visual_tween().tween_property(visual, "scale", Vector2.ONE, landing_recovery)
	_enter_idle()


# Удержание (R-сжатие): враг замирает сплющенным, не прыгает и не отлетает.
func _on_hold() -> void:
	_cancel_landing()
	_cancel_second()
	if _state == State.JUMPING:
		_land()
	# Замах прерывается: после удержания он проиграется заново.
	_is_winding_up = false
	_jump_velocity = Vector2.ZERO
	_restart_visual_tween().tween_property(
		visual,
		"scale",
		windup_scale,
		0.08
	)


func _appear_over(duration: float) -> void:
	visual.scale = Vector2.ZERO
	shadow.scale = Vector2.ZERO
	var tween := _restart_visual_tween().set_parallel(true)
	tween.tween_property(visual, "scale", Vector2.ONE, duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(shadow, "scale", Vector2.ONE, duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _update_hold(delta: float) -> void:
	_jump_velocity = Vector2.ZERO
	if _count_hold(delta):
		_restart_visual_tween().tween_property(
			visual,
			"scale",
			Vector2.ONE,
			landing_recovery
		).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _enter_idle() -> void:
	_state = State.IDLE
	contact_damage = 0.0
	_is_winding_up = false
	_landing_asked = false
	_second_jump = false
	_idle_time_left = randf_range(idle_time_min, idle_time_max)


func _update_idle(delta: float) -> void:
	_idle_time_left -= delta
	if not _is_winding_up and not _landing_asked and _idle_time_left <= effect_windup:
		_landing_asked = true
		if _landing_due() and _plan_jump():
			_begin_landing_windup()
	if not _is_winding_up and _idle_time_left <= windup_duration:
		_is_winding_up = true
		_restart_visual_tween().tween_property(
			visual,
			"scale",
			windup_scale,
			maxf(_idle_time_left, 0.01)
		)
	if _idle_time_left <= 0.0:
		_start_jump()


## Chooses where to jump (_planned_velocity), `reach` of the usual length; false when no
## way is safe.
func _plan_jump(reach: float = 1.0) -> bool:
	var direction := Vector2.from_angle(randf() * TAU)
	var distance := randf_range(jump_distance_min, jump_distance_max) * reach
	var mouth := _mouth_wanted()
	if mouth.is_finite():
		var to := mouth - global_position
		direction = to.normalized()
		if to.length() <= jump_distance_max * reach:
			distance = to.length()
		else:
			direction = direction.rotated(randf_range(-crossing_spread, crossing_spread))
	if ground != null:
		# Несколько попыток в разные стороны; если опасно везде — пропускаем прыжок.
		var found := false
		for attempt in 8:
			var landing_point := global_position + direction * distance
			var middle := global_position + direction * distance * 0.5
			if ground.is_safe_landing(landing_point) and ground.is_safe_landing(middle):
				found = true
				break
			direction = direction.rotated(TAU / 8.0 * 3.0)
		if not found:
			return false
	_planned_velocity = direction * distance / maxf(jump_duration, 0.01)
	return true


## The mouth of the current it jumps toward this time; INF: anywhere, as ever.
func _mouth_wanted() -> Vector2:
	_seek_player()
	if ground == null or not _player_alive() or randf() >= crossing_chance:
		return Vector2.INF
	return ground.crossing(global_position)


func _start_jump() -> void:
	# В корнях не прыгнуть: присел — и снова стоит, рвётся из них.
	if is_rooted():
		_cancel_landing()
		_cancel_second()
	if is_rooted() or (not _landing_jump and not _second_jump and not _plan_jump()):
		_restart_visual_tween().tween_property(visual, "scale", Vector2.ONE, landing_recovery)
		_enter_idle()
		return
	_state = State.JUMPING
	contact_damage = jump_damage
	_is_winding_up = false
	_jump_time = 0.0
	_jump_velocity = _planned_velocity
	_no_second = false

	var tween := _restart_visual_tween()
	tween.tween_property(visual, "scale", Vector2(0.85, 1.15), 0.08)
	tween.tween_property(visual, "scale", Vector2.ONE, 0.15)


func _update_jump(delta: float) -> void:
	_jump_time += delta
	var progress := clampf(_jump_time / maxf(jump_duration, 0.01), 0.0, 1.0)
	var arc := sin(PI * progress)
	visual.position.y = -arc * jump_height
	shadow.scale = Vector2.ONE * lerpf(1.0, jump_shadow_scale, arc)
	if progress >= 1.0:
		_land(true)


## `natural`: the jump has run its course (not cut short by compression): a double may follow.
func _land(natural: bool = false) -> void:
	var was_second := _second_jump
	var leaves_trace := _landing_jump
	if _second_jump and not _landing_jump and is_instance_valid(_mark):
		(_mark as NelvarHopperMark).fade_out()
		_mark = null
	if _landing_jump:
		_landing_jump = false
		_landing_cooldown = randf_range(landing.cooldown_min, landing.cooldown_max)
		if landing.can_land(self):
			landing.land(self, ground_point())
			if is_instance_valid(_mark) and landing.follows():
				_mark.queue_free()
			_mark = null
		else:
			_drop_mark()
	# На льду приземление проскальзывает: часть скорости прыжка остаётся.
	if ground != null:
		var grip := ground.grip_at(global_position)
		if grip < 1.0:
			_knockback_velocity += _jump_velocity * (1.0 - grip) * 0.35
	_jump_velocity = Vector2.ZERO
	visual.position = Vector2.ZERO
	shadow.scale = Vector2.ONE
	visual.scale = landing_scale
	_restart_visual_tween().tween_property(
		visual,
		"scale",
		Vector2.ONE,
		landing_recovery
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_enter_idle()
	if natural and not was_second and not _no_second and is_late() and randf() < double_jump_chance:
		_begin_second_jump(leaves_trace)


func _bounce_off_walls() -> void:
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if _jump_velocity.dot(normal) < 0.0:
			_jump_velocity = _jump_velocity.bounce(normal)
		if _knockback_velocity.dot(normal) < 0.0:
			_knockback_velocity = _knockback_velocity.bounce(normal)


func _break_off() -> void:
	_cancel_landing()
	_cancel_second()


## A push in a jump knocks the double out of it; sitting between the two, it calls off the second.
func _on_knockback() -> void:
	if _state == State.JUMPING:
		_no_second = true
	elif _second_jump:
		_cancel_second()


func _on_root() -> void:
	_cancel_second()


func _exit_tree() -> void:
	# Freed without dying (the map or the test world goes): the mark goes too.
	_cancel_landing()
	_abandon_second()


func _on_death() -> void:
	_abandon_second()
	_jump_velocity = Vector2.ZERO
	contact_damage = 0.0
	var tween := _restart_visual_tween().set_parallel(true)
	tween.tween_property(
		visual,
		"scale",
		Vector2.ONE * death_scale,
		death_duration
	)
	tween.tween_property(self, "modulate:a", 0.0, death_duration)
	tween.chain().tween_callback(queue_free)


# --- Landing jumps ------------------------------------------------------------

## The point on the ground under the hopper (its shadow): where what it leaves lies.
func ground_point() -> Vector2:
	return global_position + shadow.position


## A landing jump is due: it has a landing, its cooldown is over, the player is near and
## there is room for one more.
func _landing_due() -> bool:
	if landing == null or _landing_cooldown > 0.0:
		return false
	_seek_player()
	if not _player_alive():
		return false
	if _player.global_position.distance_squared_to(global_position) > landing.player_range * landing.player_range:
		return false
	return landing.can_place(self)


## The windup of a landing jump: longer and deeper, the mark put down at once.
func _begin_landing_windup() -> void:
	_landing_jump = true
	_is_winding_up = true
	_idle_time_left = effect_windup
	_restart_visual_tween().tween_property(visual, "scale", effect_windup_scale, effect_windup) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_mark = landing.mark(self, _landing_forecast(), _time_to_land())


## Seconds until a landing jump comes down (the windup left and the flight).
func _time_to_land() -> float:
	if _state == State.JUMPING:
		return maxf(jump_duration - _jump_time, 0.0)
	return maxf(_idle_time_left, 0.0) + jump_duration


## Where it will come down on the ground: its jump and what is left of a push.
func _landing_forecast() -> Vector2:
	var time := _time_to_land()
	var jump := _jump_velocity * time if _state == State.JUMPING else _planned_velocity * jump_duration
	return ground_point() + jump + _push_reach(time)


## How far the push it has now still carries it in `time` (dying down at knockback_friction).
func _push_reach(time: float) -> Vector2:
	var speed := _knockback_velocity.length()
	if speed < 0.01:
		return Vector2.ZERO
	var friction := maxf(knockback_friction * _grip(), 1.0)
	var t := minf(time, speed / friction)
	return _knockback_velocity / speed * (speed * t - 0.5 * friction * t * t)


## The mark keeps to where it will land, after a push or a bounce off a wall.
func _follow_mark() -> void:
	if not is_instance_valid(_mark) or not (_landing_jump or _second_jump):
		return
	if _landing_jump and not landing.follows():
		return
	if _mark.has_method("place"):
		_mark.call("place", _landing_forecast())
	else:
		_mark.global_position = _landing_forecast()


# --- Double jump (late maps) --------------------------------------------------

## Just down from a jump: sits double_jump_pause and jumps again, double_jump_reach as far,
## with a dim mark where it will land. After a landing jump (`trace`) the second leaves
## the trace too, where there is room for one more. No safe way: no second jump.
func _begin_second_jump(trace: bool) -> void:
	if is_rooted() or not _plan_jump(double_jump_reach):
		return
	_second_jump = true
	_landing_asked = true
	_is_winding_up = true
	_idle_time_left = double_jump_pause
	var lead := double_jump_pause + jump_duration
	if trace and landing != null and landing.can_place(self):
		_landing_jump = true
		_mark = landing.mark(self, _landing_forecast(), lead)
	else:
		_mark = NelvarHopperMark.spawn(get_parent(), _landing_forecast(), NelvarHopperMark.Style.RING,
			body_radius, light_color, lead)
	if is_instance_valid(_mark):
		_mark.modulate.a = double_mark_alpha
	_restart_visual_tween().tween_property(visual, "scale", windup_scale, double_jump_pause) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## The second jump of a double is off (compression, a push while it sits, roots, death):
## its mark goes. One already in the air flies on.
func _cancel_second() -> void:
	if not _second_jump or _state == State.JUMPING:
		return
	_second_jump = false
	if _landing_jump:
		_cancel_landing()
	elif is_instance_valid(_mark):
		(_mark as NelvarHopperMark).fade_out()
		_mark = null
	# Sits on for a whole idle, not straight into a jump of its own.
	if _state == State.IDLE:
		_enter_idle()


## Dead or freed: the second jump is off even in the air, as it will not land to take its
## mark away (left behind, the mark would redraw itself till the end of the map). A trace's
## mark goes with _cancel_landing().
func _abandon_second() -> void:
	if _second_jump and _state == State.JUMPING and not _landing_jump:
		_second_jump = false
		if is_instance_valid(_mark):
			(_mark as NelvarHopperMark).fade_out()
		_mark = null
	_cancel_second()


## The landing jump broke off: the mark fades, nothing comes, the cooldown starts over.
func _cancel_landing() -> void:
	if not _landing_jump:
		return
	_landing_jump = false
	_landing_cooldown = randf_range(landing.cooldown_min, landing.cooldown_max)
	_drop_mark()


func _drop_mark() -> void:
	if landing != null:
		landing.cancel(self, _mark)
	_mark = null


func _restart_visual_tween() -> Tween:
	if _visual_tween != null:
		_visual_tween.kill()
	_visual_tween = create_tween()
	return _visual_tween


## Its own looks are cheap; what its landing leaves may not be (NelvarEnemy).
func ask_looks() -> void:
	if landing != null:
		landing.ask_looks()


func _cached_texture(kind: String, painter: Callable) -> ImageTexture:
	var key := "hopper|%s|%s|%d|%s" % [
		kind,
		body_radius,
		pixel_size,
		[outline_color, shade_color, base_color, light_color,
			highlight_color, eye_color, shadow_color],
	]
	return NelvarEnemyArt.texture(key, painter)


# Шар чуть шире, чем выше: контур, три тона по свету сверху-слева, блик и глаза.
func _paint_body() -> Image:
	var r := maxi(3, roundi(body_radius / pixel_size))
	var size := 2 * r + 1
	var radii := Vector2(r + 0.5, r * 0.86 + 0.5)
	# Низ эллипса прижат к нижнему краю текстуры.
	var center := Vector2(r, r + (r - radii.y + 0.5))
	var light := Vector3(-0.45, -0.65, 0.61).normalized()
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			if not _in_ellipse(x, y, center, radii):
				continue
			var color := outline_color
			if _in_ellipse(x + 1, y, center, radii) \
					and _in_ellipse(x - 1, y, center, radii) \
					and _in_ellipse(x, y + 1, center, radii) \
					and _in_ellipse(x, y - 1, center, radii):
				var d := (Vector2(x, y) - center) / radii
				var normal := Vector3(d.x, d.y, sqrt(maxf(0.0, 1.0 - d.length_squared())))
				var brightness := normal.dot(light)
				if brightness < 0.3:
					color = shade_color
				elif brightness < 0.82:
					color = base_color
				else:
					color = light_color
			image.set_pixel(x, y, color)

	var spot := Vector2i(
		roundi(center.x - radii.x * 0.42),
		roundi(center.y - radii.y * 0.5)
	)
	for offset in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN]:
		image.set_pixelv(spot + offset, highlight_color)

	var eye_gap := maxi(1, floori(r / 3.0))
	var eye_y := roundi(center.y)
	for eye_x in [r - eye_gap, r + eye_gap]:
		image.set_pixel(eye_x, eye_y - 1, eye_color)
		image.set_pixel(eye_x, eye_y, eye_color)
	return image


func _paint_shadow() -> Image:
	return NelvarEnemyArt.shadow(Vector2(body_radius * 0.9, body_radius * 0.35) / pixel_size, shadow_color)


func _in_ellipse(x: int, y: int, center: Vector2, radii: Vector2) -> bool:
	var d := (Vector2(x, y) - center) / radii
	return d.length_squared() <= 1.0
