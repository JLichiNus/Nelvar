class_name NelvarBrand
extends Node2D
## Клеймо (ПКМ, GDD §2.3.3): огненная печать на земле в точке курсора; через DELAY она
## взрывается — столб огня, ударная волна, обломки — и бьёт всех в эллипсе RADII. Убийство
## Клеймом даёт душу сверх обычной. На земле остаётся ожог с тлеющими трещинами.
##
## Узел стоит в точке на земле. Печать, взрыв и ожог — листы из
## tools/gen_devourer_attacks.py: печать и ожог лежат на земле (под персонажами), взрыв
## — над ними.

const SIGIL := preload("res://attacks/soul_devourer/brand/brand_sigil.png")
const BLAST := preload("res://attacks/soul_devourer/brand/brand_blast.png")
const SCORCH := preload("res://attacks/soul_devourer/brand/brand_scorch.png")
const CRACKS := preload("res://attacks/soul_devourer/brand/brand_scorch_cracks.png")
## Взрыв звучит у печати, а не у Пожирателя (tools/gen_sfx.py).
const BLAST_SOUND := preload("res://assets/audio/sfx/devourer_brand_blast.tres")
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const SIGIL_FRAMES := 10
const BLAST_FRAMES := 14
## Земля в кадре взрыва: строка 86 из 104.
const BLAST_GROUND := 86.0
## Зона удара — эллипс печати на земле (с запасом на тела врагов).
const RADII := Vector2(72.0, 44.0)
## Душа сверх обычной за убийство Клеймом.
const KILL_BONUS := 1.0

@export var delay := 0.4
@export var blast_time := 0.55
@export var scorch_time := 2.6

var _devourer: NelvarSoulDevourer
var _damage := 0.0
var _age := 0.0
var _exploded := false
var _mark: Node2D
var _sigil: Sprite2D
var _scorch: Sprite2D
var _cracks: Sprite2D
var _blast: Sprite2D
var _embers: NelvarCinders
var _smoke: NelvarCinders


## Draws the brand at `at` (ground) in `world`; it goes off after `delay`.
func cast(devourer: NelvarSoulDevourer, world: Node, at: Vector2, damage: float) -> void:
	_devourer = devourer
	_damage = damage
	world.add_child(self)
	global_position = at
	z_index = 10
	# Печать и ожог — на земле, под персонажами.
	_mark = Node2D.new()
	NelvarDevourerHits.lay_on_ground(world, _mark)
	_mark.global_position = at
	_sigil = _sprite(SIGIL, SIGIL_FRAMES, _mark)
	_embers = NelvarCinders.spawn(world, NelvarCinders.FIRE)
	_smoke = NelvarCinders.spawn(world, NelvarCinders.ASH, 14)
	_smoke.gravity = Vector2(0.0, -40.0)
	_smoke.drag = 2.5


func _sprite(texture: Texture2D, frames: int, parent: Node) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.hframes = frames
	sprite.scale = Vector2.ONE * TEXEL
	parent.add_child(sprite)
	return sprite


func _process(delta: float) -> void:
	_age += delta
	if not _exploded:
		_sigil.frame = mini(int(_age / delay * SIGIL_FRAMES), SIGIL_FRAMES - 1)
		# Земля под печатью уже дымится жаром.
		if randf() < delta * 30.0:
			var spot := Vector2.from_angle(randf() * TAU) * RADII * 0.8 * randf()
			_embers.emit(global_position + spot, Vector2(0.0, randf_range(-50.0, -20.0)), randf_range(0.2, 0.4))
		if _age >= delay:
			_explode()
		return
	var since := _age - delay
	if _blast != null:
		var frame := int(since / blast_time * BLAST_FRAMES)
		if frame >= BLAST_FRAMES:
			_blast.queue_free()
			_blast = null
		else:
			_blast.frame = frame
	# Ожог остывает: сначала гаснут трещины, потом сходит пятно.
	var cool := clampf(since / scorch_time, 0.0, 1.0)
	_cracks.modulate.a = clampf(1.0 - since / (scorch_time * 0.55), 0.0, 1.0)
	_scorch.modulate.a = clampf((1.0 - cool) * 1.6, 0.0, 0.8)
	if since < scorch_time * 0.5 and randf() < delta * 14.0:
		_smoke.emit(global_position + Vector2(randf_range(-30.0, 30.0), randf_range(-10.0, 10.0)),
			Vector2(randf_range(-10.0, 10.0), randf_range(-60.0, -30.0)), randf_range(0.5, 1.0), 2)
	if cool >= 1.0 and _blast == null:
		_embers.release()
		_smoke.release()
		_mark.queue_free()
		queue_free()


func _explode() -> void:
	_exploded = true
	_sigil.queue_free()
	_scorch = _sprite(SCORCH, 1, _mark)
	_cracks = _sprite(CRACKS, 1, _mark)
	_blast = _sprite(BLAST, BLAST_FRAMES, self)
	# Земля кадра взрыва — в точке узла.
	_blast.offset = Vector2(0.0, BLAST.get_height() / 2.0 - BLAST_GROUND)
	NelvarOneShotSound.play(get_parent(), BLAST_SOUND, global_position, -7.0)
	_hit()
	_embers.burst(global_position, 46, Vector2(120.0, 360.0), Vector2(0.35, 0.9), Vector2.UP, 1.4, 0.35)
	_embers.burst(global_position, 20, Vector2(160.0, 300.0), Vector2(0.2, 0.45), Vector2.ZERO, PI, 0.2)
	if _devourer != null and is_instance_valid(_devourer):
		_devourer.kit.shake(7.0, 0.25)


func _hit() -> void:
	var world := get_world_2d()
	var mask := _devourer.sight_mask if _devourer != null and is_instance_valid(_devourer) else 0
	for target in NelvarDevourerHits.in_ellipse(world, global_position, RADII):
		if not NelvarDevourerHits.seen(world, global_position, target, mask):
			continue
		var enemy := NelvarDevourerHits.is_enemy(target)
		var killed := NelvarDevourerHits.strike(_devourer, target, _damage, true)
		if killed and enemy and is_instance_valid(_devourer):
			_devourer.absorb_soul(KILL_BONUS)
