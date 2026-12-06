class_name NelvarWandererBody
extends Node2D
## A Wanderer's visible body (node Body of its scene): what NelvarPlayer asks of every
## body — facing, locomotion, the lift and landing of a flight or a throw, the fall into
## the abyss and the death pose. Each Wanderer's body extends it with its own look
## (NelvarPlayerBody: Air's vortex and torso; NelvarSoulDevourerBody). The player decides
## what happens and calls it; it has no _process of its own.

const DEAD_COLOR := Color(0.45, 0.47, 0.5, 1.0)
## A body drawn from a 3D model (tools/gen_devourer_sprites.py, gen_vortex_sprites.py) has
## every animation in VIEWS views (idle_0 … idle_23): view 0 faces right on the screen,
## the next ones turn clockwise by 360 / VIEWS degrees. It is never mirrored.
const VIEWS := 24
## Depth along the ground is squashed this much in the sprites (GROUND_SQUASH of the
## generators): looking 45° down the screen is a view turned further than 45° to the camera.
const GROUND_SQUASH := 0.5

## The view a body drawn in VIEWS views faces; at first — the camera.
var view := VIEWS / 4

# Положение тела на земле; полёт поднимает его выше.
var rest_position := Vector2.ZERO
# Масштаб спрайта при взгляде вправо; взгляд влево — отрицательный scale.x.
var _rest_scale := Vector2.ONE
var _facing_left := false
var _tween: Tween


## The view whose facing, drawn on the screen, is closest to `aim` (a screen direction).
static func view_for(aim: Vector2) -> int:
	return posmod(roundi(ground_angle(aim) / TAU * VIEWS), VIEWS)


## The angle of a screen direction on the ground, as the model sees it (0 — right on the
## screen, clockwise): the inverse of the sprites' squash.
static func ground_angle(direction: Vector2) -> float:
	return atan2(direction.y / GROUND_SQUASH, direction.x)


func _ready() -> void:
	_rest_scale = scale.abs()
	rest_position = position


## Every frame: the body's own idle motion (Air's torso bobs over the vortex).
func hover(_delta: float) -> void:
	pass


## Every physics frame: the time the body keeps facing the cursor after an attack runs out.
func hold_facing(_delta: float) -> void:
	pass


## Every physics frame: faces the way it moves (with no sideways movement, the cursor)
## and plays the locomotion.
func animate(direction: Vector2, aim_direction: Vector2, _airborne: bool, _running: bool) -> void:
	_face(direction.x if absf(direction.x) >= 0.01 else aim_direction.x)


## The sprites the body is drawn with, back to front: effects that copy or tint the
## Wanderer's silhouette (the mutation flash, the ending's echo) take them.
func sprites() -> Array[AnimatedSprite2D]:
	return []


## An attack went off (NelvarPlayer.on_attack()).
func play_attack(_animation_name: StringName) -> void:
	pass


## The rate of attacks (NelvarPlayer.attack_rate): attack animations follow it.
func set_attack_rate(_rate: float) -> void:
	pass


## Flight: the body rises `height` above the ground.
func lift_off(height: float, duration: float) -> void:
	_restart_tween().tween_property(
		self,
		"position:y",
		rest_position.y - height,
		duration
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func land(duration: float) -> void:
	_restart_tween().tween_property(
		self,
		"position:y",
		rest_position.y,
		duration
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Stops the lift, the landing or the fall where it is.
func stop_tween() -> void:
	if _tween != null:
		_tween.kill()


# Пустота: тело уходит вниз, сжимается и тает в `tint`.
func fall(duration: float, tint: Color) -> void:
	var tween := _restart_tween().set_parallel()
	tween.tween_property(self, "position:y", rest_position.y + 90.0, duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "scale", scale * 0.25, duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "modulate", tint, duration)


## Back on the ground after a fall, as it was.
func recover() -> void:
	position = rest_position
	scale = Vector2(-_rest_scale.x if _facing_left else _rest_scale.x, _rest_scale.y)
	modulate = Color.WHITE


func die() -> void:
	modulate = DEAD_COLOR
	stop_tween()
	position = rest_position


# Смотрит туда, куда указывает facing_x; почти ноль — взгляд не меняется.
func _face(facing_x: float) -> void:
	if absf(facing_x) >= 0.01:
		_facing_left = facing_x < 0.0
	scale = Vector2(
		-_rest_scale.x if _facing_left else _rest_scale.x,
		_rest_scale.y
	)


func _restart_tween() -> Tween:
	stop_tween()
	_tween = create_tween()
	return _tween
