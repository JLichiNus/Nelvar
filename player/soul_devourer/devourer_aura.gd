class_name NelvarDevourerAura
extends Node2D
## Всё, что горит вокруг Пожирателя душ (soul_devourer.tscn, узел Aura) — только вид, на
## игру не влияет:
##
## - **Свет на земле:** пятно отсвета его огня под ним, пиксельными ступенями (Байер),
##   складывается с землёй. Мерцает, растёт с душами, вспыхивает на атаках; на замахе
##   Исхода багровеет и разгорается.
## - **Души вокруг:** огоньки кружат по эллипсу на уровне груди — один на SOULS_PER_WISP
##   душ запаса (до MAX_WISPS); за спиной рисуются за телом, перед ним — поверх. На замахе
##   Исхода их затягивает в грудь, после выплеска их меньше.
## - **Искры и дым:** с плеч и гривы всё время поднимаются искры; в полёте с хвоста
##   столба срывается шлейф; при выгорании душ из груди валит пепел.
## - **Отклики:** удар по нему — вспышка тела, отдача (hurt), брызги искр; душа в груди —
##   багровая вспышка; выплеск Исхода — волна багрового света по земле; смерть — искры
##   и все души разом вырываются вверх.
##
## Тело он тоже греет: чем больше душ, тем ярче его огонь (NelvarSoulDevourerBody.set_heat).

## Огонёк — на столько душ запаса.
const SOULS_PER_WISP := 5.0
const MAX_WISPS := 10
## Эллипс, по которому кружат души, и скорость (рад/с).
const ORBIT := Vector2(30.0, 11.0)
const ORBIT_SPEED := 1.6
## Пятно света: радиусы на земле и шаг ступеней.
const LIGHT_RADII := Vector2(78.0, 36.0)
const LIGHT_STEPS := 4
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const FIRE_LIGHT := Color(0.5, 0.21, 0.06)
const SOUL_LIGHT := Color(0.55, 0.07, 0.1)
## Хвост огонька: столько текселей по орбите позади, через столько радиан.
const WISP_TRAIL := 5
const TRAIL_STEP := 0.14

## How much of it burns, 1 to 0 (NelvarPlayer.set_aura()): the souls are gone by a half,
## the light and the sparks at 0.
var strength := 1.0

var _devourer: NelvarSoulDevourer
var _body: NelvarSoulDevourerBody
var _ground: Node2D
var _back: Node2D
var _front: Node2D
var _embers: NelvarCinders
var _smoke: NelvarCinders
var _light_texture: ImageTexture
var _time := 0.0
var _flare := 0.0
var _flare_color := FIRE_LIGHT
var _heat := 0.0
var _last_attack := &""
var _last_souls := 0.0
var _ember_carry := 0.0
var _smoke_carry := 0.0
# Огонёк: [угол, фаза покачивания, радиус (доля орбиты), где он сейчас (мир)]
var _wisps: Array = []
var _pull := 0.0
var _dead := false
# Волна света по земле: [мировая точка, возраст, срок, наибольшие радиусы]
var _waves: Array = []


func _ready() -> void:
	set_process(false)


## The Devourer is ready (its _ready_abilities()): the aura lights up around it.
func setup(devourer: NelvarSoulDevourer) -> void:
	_devourer = devourer
	_body = devourer.body_visual as NelvarSoulDevourerBody
	# Души за спиной — до тела, перед ним — после.
	_back = _layer(&"WispsBehind")
	_front = _layer(&"WispsFront")
	devourer.add_child.call_deferred(_back)
	devourer.move_child.call_deferred(_back, 0)
	devourer.add_child.call_deferred(_front)
	_light_texture = _make_light()
	devourer.damaged.connect(_on_damaged)
	devourer.souls_changed.connect(_on_souls_changed)
	devourer.died.connect(_on_died)
	_last_souls = devourer.souls
	_place.call_deferred()
	set_process(true)


func _layer(layer_name: StringName) -> Node2D:
	var layer := Node2D.new()
	layer.name = layer_name
	layer.draw.connect(_draw_wisps.bind(layer_name == &"WispsFront"))
	return layer


# Свет на земле и искры живут в мире: свет — под всеми, кто стоит на земле.
func _place() -> void:
	var world := _devourer.world_node()
	if world == null or not is_inside_tree():
		return
	_ground = Node2D.new()
	_ground.name = "DevourerLight"
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_ground.material = add
	_ground.top_level = true
	NelvarDevourerHits.lay_on_ground(world, _ground)
	# A world with no Actors (the arena, a test): at least under the Devourer itself.
	if world.get_node_or_null(^"Actors") == null and _devourer.get_parent() == world:
		world.move_child(_ground, _devourer.get_index())
	_ground.draw.connect(_draw_light)
	_embers = NelvarCinders.spawn(world, NelvarCinders.FIRE, 14)
	_embers.gravity = Vector2(0.0, -90.0)
	_embers.drag = 1.2
	_smoke = NelvarCinders.spawn(world, NelvarCinders.ASH, 14)
	_smoke.gravity = Vector2(0.0, -45.0)
	_smoke.drag = 2.0


func _exit_tree() -> void:
	if _ground != null and is_instance_valid(_ground):
		_ground.queue_free()
	for cloud: Variant in [_embers, _smoke]:
		if cloud != null and is_instance_valid(cloud):
			(cloud as NelvarCinders).release()


## The light under it flares `amount` (about 1 for an attack) toward `color`.
func flare(amount: float, color := FIRE_LIGHT) -> void:
	if amount >= _flare:
		_flare_color = color
	_flare = maxf(_flare, amount)


func _process(delta: float) -> void:
	_time += delta
	_flare = maxf(_flare - delta * 3.5, 0.0)
	var winding := _devourer.is_ability_active(&"exodus")
	_pull = move_toward(_pull, 1.0 if winding else 0.0, delta * (1.6 if winding else 4.0))
	var target_heat := clampf(_devourer.souls / NelvarSoulDevourer.MAX_SOULS, 0.0, 1.0)
	if _dead:
		target_heat = 0.0
	target_heat *= strength
	_heat = move_toward(_heat, maxf(target_heat, _pull), delta * 2.0)
	_body.set_heat(_heat)
	_watch_attack()
	_update_wisps(delta)
	for wave: Array in _waves:
		wave[1] += delta
	_waves = _waves.filter(func(wave: Array) -> bool: return wave[1] < wave[2])
	if not _dead:
		_emit(delta)
	if _ground != null and is_instance_valid(_ground):
		_ground.global_position = (_devourer.global_position / TEXEL).floor() * TEXEL
		_ground.queue_redraw()
	_back.queue_redraw()
	_front.queue_redraw()


# Атака началась — свет вспыхивает по её силе.
func _watch_attack() -> void:
	var attack := _body.attack
	if attack == _last_attack:
		return
	_last_attack = attack
	match attack:
		&"swipe_r", &"swipe_l":
			flare(0.45)
		&"brand":
			flare(0.8)
		&"dash":
			flare(0.9)
		&"exodus_release":
			flare(1.6, SOUL_LIGHT)
			_body.flash(Color(1.0, 0.82, 0.78), 0.85, 0.3)
			_waves.append([_devourer.global_position, 0.0, 0.45, Vector2(260.0, 130.0)])
			_waves.append([_devourer.global_position, -0.08, 0.4, Vector2(150.0, 75.0)])


# --- души вокруг ------------------------------------------------------------------------

func _update_wisps(delta: float) -> void:
	var want := 0 if _dead else mini(ceili(_devourer.souls / SOULS_PER_WISP), MAX_WISPS)
	want = ceili(want * clampf(strength * 2.0 - 1.0, 0.0, 1.0))
	while _wisps.size() < want:
		var angle := randf() * TAU if _wisps.is_empty() else (_wisps.back()[0] as float) + TAU / maxf(want, 1.0)
		_wisps.append([angle, randf() * TAU, 0.0, _devourer.get_aim_origin()])
	while _wisps.size() > want:
		_wisps.pop_back()
	var chest := _devourer.get_aim_origin() + Vector2(0.0, 4.0)
	var speed := ORBIT_SPEED * (1.0 + _pull * 3.0)
	for i in _wisps.size():
		var wisp: Array = _wisps[i]
		# Новые выходят из груди на орбиту; на замахе Исхода всех тянет обратно.
		wisp[2] = move_toward(wisp[2], 1.0 - _pull * 0.85, delta * 2.5)
		# Огоньки расходятся по кругу равномерно.
		var even := TAU * i / _wisps.size()
		var lead: float = _wisps[0][0]
		wisp[0] = lerp_angle(wisp[0], lead + even, minf(delta * 2.0, 1.0)) + speed * delta if i > 0 \
			else wisp[0] + speed * delta
		wisp[3] = _wisp_point(wisp, wisp[0], chest)


# Where `wisp` is at `angle` of its orbit round `chest`, bobbing.
func _wisp_point(wisp: Array, angle: float, chest: Vector2) -> Vector2:
	var bob := sin(_time * 2.6 + wisp[1] + angle - (wisp[0] as float)) * 4.0
	return chest + Vector2(cos(angle) * ORBIT.x, sin(angle) * ORBIT.y + bob) * (wisp[2] as float)


# Огонёк — язычок багрового пламени: тело 2x2 текселя, белёсое ядро, кончик вверх
# колышется; позади по орбите тает хвост. Ближние к камере (sin > 0) — поверх тела.
func _draw_wisps(front: bool) -> void:
	var canvas := _front if front else _back
	var chest := _devourer.get_aim_origin() + Vector2(0.0, 4.0)
	var back := -signf(ORBIT_SPEED)
	for wisp: Array in _wisps:
		var angle: float = wisp[0]
		if (sin(angle) > 0.0) != front:
			continue
		for k in range(WISP_TRAIL, 0, -1):
			var color := NelvarCinders.SOUL[mini(k, NelvarCinders.SOUL.size() - 1)]
			_cell(canvas, _wisp_point(wisp, angle + back * TRAIL_STEP * k, chest), color, 1)
		var head: Vector2 = wisp[3]
		var flick := sin(_time * 9.0 + wisp[1])
		_cell(canvas, head + Vector2(0.0, -TEXEL), NelvarCinders.SOUL[2], 2)
		_cell(canvas, head + Vector2(TEXEL * (1.0 if flick > 0.3 else 0.0), -TEXEL * 2.0),
			NelvarCinders.SOUL[2 if flick > -0.5 else 3], 1)
		_cell(canvas, head, NelvarCinders.SOUL[1], 2)
		_cell(canvas, head + Vector2(0.0, -TEXEL * (1.0 if flick > 0.0 else 0.0)),
			NelvarCinders.SOUL[0], 1)


# A texel square at world point `at`, on the world's grid; both layers sit at the
# Devourer's origin.
func _cell(canvas: Node2D, at: Vector2, color: Color, size: int) -> void:
	var origin := _devourer.global_position
	var cell := (at / TEXEL).floor() * TEXEL - origin
	canvas.draw_rect(Rect2(cell, Vector2.ONE * TEXEL * size), color)


# --- искры и дым --------------------------------------------------------------------------

func _emit(delta: float) -> void:
	if _embers == null or not is_instance_valid(_embers):
		return
	var at := _devourer.global_position
	var moving := _devourer.velocity.length() > 40.0
	var dashing := _devourer.kit.is_dashing()
	# С плеч и гривы — всё время; на ходу и с душами — гуще.
	_ember_carry += delta * strength * (7.0 + 10.0 * _heat + (8.0 if moving else 0.0))
	while _ember_carry >= 1.0:
		_ember_carry -= 1.0
		var from := at + Vector2(randf_range(-14.0, 14.0), randf_range(-74.0, -44.0))
		_embers.emit(from, Vector2(randf_range(-18.0, 18.0), randf_range(-70.0, -30.0)) - _devourer.velocity * 0.15,
			randf_range(0.35, 0.8), 2 if randf() < 0.15 else 1)
	# Хвост столба в полёте: шлейф искр и пепла назад.
	if moving and not dashing:
		var back := -_devourer.velocity.normalized()
		if randf() < delta * 14.0:
			_embers.emit(at + back * 14.0 + Vector2(randf_range(-6.0, 6.0), randf_range(-16.0, -4.0)),
				back * randf_range(20.0, 60.0) + Vector2(0.0, -20.0), randf_range(0.25, 0.5))
		if randf() < delta * 4.0:
			_smoke.emit(at + back * 16.0 + Vector2(randf_range(-4.0, 4.0), -8.0),
				back * 15.0 + Vector2(0.0, -15.0), randf_range(0.5, 0.9), 2)
	# Выгорание: из груди валит пепел.
	if _devourer.is_burning_out() and strength >= 1.0:
		_smoke_carry += delta * 10.0
		while _smoke_carry >= 1.0:
			_smoke_carry -= 1.0
			_smoke.emit(_devourer.get_aim_origin() + Vector2(randf_range(-8.0, 8.0), randf_range(-6.0, 6.0)),
				Vector2(randf_range(-15.0, 15.0), randf_range(-55.0, -25.0)), randf_range(0.6, 1.1), 2)


# --- свет на земле ----------------------------------------------------------------------

# Пятно света: ступени яркости к краю, переходы — шахматкой Байера; тексели мира.
func _make_light() -> ImageTexture:
	var size := Vector2i((LIGHT_RADII * 2.0 / TEXEL).ceil())
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var bayer := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
	var center := Vector2(size) / 2.0
	for y in size.y:
		for x in size.x:
			var d := ((Vector2(x, y) + Vector2(0.5, 0.5) - center) / center).length()
			if d >= 1.0:
				continue
			var level := (1.0 - d) * LIGHT_STEPS
			var step := floorf(level)
			if level - step > (bayer[(y % 4) * 4 + x % 4] + 0.5) / 16.0:
				step += 1.0
			var value := clampf(step / LIGHT_STEPS, 0.0, 1.0)
			image.set_pixel(x, y, Color(value, value, value, 1.0))
	return ImageTexture.create_from_image(image)


func _draw_light() -> void:
	var flicker := 0.85 + 0.1 * sin(_time * 11.0) + 0.06 * sin(_time * 23.0 + 1.3)
	var power := ((0.6 + 0.4 * _heat) * flicker + _flare * 0.6) * strength
	if _dead:
		power = 0.0
	var crimson := _pull
	if _flare_color == SOUL_LIGHT:
		crimson = maxf(crimson, clampf(_flare * 2.0, 0.0, 1.0))
	var color := FIRE_LIGHT.lerp(SOUL_LIGHT, crimson)
	var size := Vector2(_light_texture.get_size()) * TEXEL
	var grow := 1.0 + 0.2 * _heat + 0.25 * _pull
	size = (size * grow / TEXEL).floor() * TEXEL
	# Added to the ground: the alpha stays whole, the colour carries the strength.
	var light := Color(color.r * power, color.g * power, color.b * power, 1.0)
	_ground.draw_texture_rect(_light_texture, Rect2(-size * 0.5, size), false, light)
	_draw_waves()


# Волна: эллипс на земле в тексель толщиной расходится, тускнея; впереди ярче.
func _draw_waves() -> void:
	var origin := _ground.global_position
	for wave: Array in _waves:
		var share: float = wave[1] / wave[2]
		if share < 0.0:
			continue
		var radii: Vector2 = (wave[3] as Vector2) * (1.0 - pow(1.0 - share, 3.0))
		var fade := 1.0 - share
		var color := Color(0.9 * fade, 0.2 * fade, 0.22 * fade, 1.0)
		var count := maxi(int(TAU * maxf(radii.x, 1.0) / TEXEL), 8)
		for i in count:
			var at := (wave[0] as Vector2) + Vector2.from_angle(TAU * i / count) * radii
			var cell := (at / TEXEL).floor() * TEXEL - origin
			_ground.draw_rect(Rect2(cell, Vector2.ONE * TEXEL), color)


# --- отклики ------------------------------------------------------------------------------

func _on_damaged(_amount: float, from: Vector2) -> void:
	if _dead:
		return
	_body.flash(Color(1.0, 0.95, 0.9), 1.0, 0.16)
	_body.play_attack(&"hurt")
	if _embers != null and is_instance_valid(_embers):
		var away := Vector2.UP
		if from.is_finite() and not from.is_equal_approx(_devourer.global_position):
			away = (_devourer.global_position - from).normalized()
		_embers.burst(_devourer.get_aim_origin(), 14, Vector2(80.0, 220.0), Vector2(0.2, 0.45), away, 1.0, 0.3)


func _on_souls_changed(souls: float, _maximum: float) -> void:
	var gained := souls - _last_souls
	_last_souls = souls
	if _dead or gained == 0.0:
		return
	if gained >= 1.0:
		_body.flash(Color(1.0, 0.45, 0.4), 0.55, 0.22)
		flare(0.5, SOUL_LIGHT)
	elif gained < 0.0 and _devourer.is_burning_out() and _smoke != null and is_instance_valid(_smoke):
		# Душа выгорела: клуб пепла и чёрная тень по телу.
		_smoke.burst(_devourer.get_aim_origin(), 8, Vector2(20.0, 70.0), Vector2(0.5, 1.0), Vector2.UP, 0.9, 0.6)
		_body.flash(Color(0.1, 0.06, 0.08), 0.5, 0.25)


# Смерть: искры фонтаном, все огоньки душ вырываются вверх, свет гаснет.
func _on_died() -> void:
	_dead = true
	flare(1.2)
	var world := _devourer.world_node()
	if world == null:
		return
	var chest := _devourer.get_aim_origin()
	if _embers != null and is_instance_valid(_embers):
		_embers.burst(chest, 40, Vector2(80.0, 300.0), Vector2(0.4, 1.0), Vector2.UP, 1.2, 0.4)
	var souls := NelvarCinders.spawn(world, NelvarCinders.SOUL, 15)
	souls.gravity = Vector2(0.0, -120.0)
	souls.drag = 0.8
	for wisp: Array in _wisps:
		var at: Vector2 = wisp[3]
		souls.burst(at, 6, Vector2(60.0, 160.0), Vector2(0.6, 1.2), Vector2.UP, 0.5, 0.6)
	souls.burst(chest, 16, Vector2(40.0, 200.0), Vector2(0.5, 1.1), Vector2.UP, 1.0, 0.4)
	souls.release()
	_wisps.clear()
