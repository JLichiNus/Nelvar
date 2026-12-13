class_name NelvarHopper
extends NelvarEnemy
## Прыгун: шар, который прыгает куда попало. Перед прыжком спрашивает землю
## (ground.is_safe_landing) о месте приземления и середине прыжка; сцепление
## (ground.grip_at) гасит отброс и даёт проскальзывать при приземлении.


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

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var body: Sprite2D = $Visual/Body


func _ready() -> void:
	super()
	var texel_scale := Vector2.ONE * pixel_size
	body.texture = _cached_texture("body", _paint_body)
	body.scale = texel_scale
	shadow_sprite.texture = _cached_texture("shadow", _paint_shadow)
	shadow_sprite.scale = texel_scale
	_enter_idle()


func _physics_process(delta: float) -> void:
	if is_dead():
		return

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


## Сцепление с землёй под врагом: 1 — обычная земля; в прыжке трения нет.
func _grip() -> float:
	if _state == State.JUMPING or ground == null:
		return 1.0
	return ground.grip_at(global_position)


## В прыжке враг над землёй: лава и выбросы его не трогают.
func is_airborne() -> bool:
	return _state == State.JUMPING and not is_dead()


# Удержание (R-сжатие): враг замирает сплющенным, не прыгает и не отлетает.
func _on_hold() -> void:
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
	_idle_time_left = randf_range(idle_time_min, idle_time_max)


func _update_idle(delta: float) -> void:
	_idle_time_left -= delta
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


func _start_jump() -> void:
	# В корнях не прыгнуть: присел — и снова стоит, рвётся из них.
	if is_rooted():
		_restart_visual_tween().tween_property(visual, "scale", Vector2.ONE, landing_recovery)
		_enter_idle()
		return
	var direction := Vector2.from_angle(randf() * TAU)
	var distance := randf_range(jump_distance_min, jump_distance_max)
	if ground != null:
		# Несколько попыток в разные стороны; если опасно везде — пропускаем прыжок.
		var found := false
		for attempt in 8:
			var landing := global_position + direction * distance
			var middle := global_position + direction * distance * 0.5
			if ground.is_safe_landing(landing) and ground.is_safe_landing(middle):
				found = true
				break
			direction = direction.rotated(TAU / 8.0 * 3.0)
		if not found:
			_restart_visual_tween().tween_property(visual, "scale", Vector2.ONE, landing_recovery)
			_enter_idle()
			return
	_state = State.JUMPING
	contact_damage = jump_damage
	_is_winding_up = false
	_jump_time = 0.0
	_jump_velocity = direction * distance / maxf(jump_duration, 0.01)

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
		_land()


func _land() -> void:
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


func _bounce_off_walls() -> void:
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if _jump_velocity.dot(normal) < 0.0:
			_jump_velocity = _jump_velocity.bounce(normal)
		if _knockback_velocity.dot(normal) < 0.0:
			_knockback_velocity = _knockback_velocity.bounce(normal)


func _on_death() -> void:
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


func _restart_visual_tween() -> Tween:
	if _visual_tween != null:
		_visual_tween.kill()
	_visual_tween = create_tween()
	return _visual_tween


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
