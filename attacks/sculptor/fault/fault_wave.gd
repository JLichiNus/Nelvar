class_name NelvarFaultWave
extends Node2D
## Ударная волна Молота по трещине Разлома (GDD §2.4.2): бежит по пути трещины от места,
## где Молот её задел, со скоростью speed. Каждые STEP единиц пути — пыль с каменной
## крошкой и удар всем в полосе шириной width: урон, оглушение по правилам Молота
## (NelvarHammerBlow._may_stun), в остальное время — толчок прочь от трещины. Враги,
## задетые одним взрывом сети, — общие (hit): каждый задет раз.

const STEP := 26.0

var _sculptor: NelvarSculptor
var _path := PackedVector2Array()
var _dists := PackedFloat32Array()
var _length := 0.0
var _speed := 1300.0
var _width := 60.0
var _damage := 0.0
var _knockback := 220.0
var _hit := {}
var _age := 0.0
var _done := 0.0


## Runs the wave in `world` along `path` after `delay` seconds.
func run(sculptor: NelvarSculptor, world: Node, path: PackedVector2Array, width: float, damage: float,
		knockback: float, speed: float, delay: float, hit: Dictionary) -> void:
	_sculptor = sculptor
	_path = path
	_width = width
	_damage = damage
	_knockback = knockback
	_speed = speed
	_hit = hit
	_age = -delay
	_dists.resize(path.size())
	for i in path.size():
		if i > 0:
			_length += path[i - 1].distance_to(path[i])
		_dists[i] = _length
	world.add_child(self)
	global_position = path[0]


func _physics_process(delta: float) -> void:
	_age += delta
	if _age < 0.0:
		return
	var reach := minf(_age * _speed, _length)
	while _done <= reach:
		_pulse(_point_at(_done))
		_done += STEP
	if reach >= _length:
		queue_free()


func _pulse(at: Vector2) -> void:
	var world := get_parent()
	if world == null:
		return
	NelvarSculptorHits.debris(world, at + Vector2(0.0, -4.0), 4, Vector2(90.0, 220.0), Vector2.UP, 1.0)
	NelvarSculptorHits.dust(world, at, 4, 14.0)
	var space := get_world_2d()
	for target in NelvarDevourerHits.in_circle(space, at, _width * 0.5):
		var id := target.get_instance_id()
		if _hit.has(id):
			continue
		_hit[id] = true
		var killed := NelvarSculptorHits.strike(target, _damage)
		if killed:
			continue
		if target.has_method("apply_hold") and NelvarHammerBlow._may_stun(target):
			target.call("apply_hold", NelvarHammerBlow.STUN)
		elif target.has_method("apply_knockback") and target is Node2D:
			var away := ((target as Node2D).global_position - at).normalized()
			target.call("apply_knockback", (away if away != Vector2.ZERO else Vector2.DOWN) * _knockback)
	if is_instance_valid(_sculptor):
		_sculptor.kit.shake(3.0, 0.15)


func _point_at(along: float) -> Vector2:
	for i in range(1, _path.size()):
		if along <= _dists[i] or i == _path.size() - 1:
			var span := maxf(_dists[i] - _dists[i - 1], 0.001)
			return _path[i - 1].lerp(_path[i], clampf((along - _dists[i - 1]) / span, 0.0, 1.0))
	return _path[0]
