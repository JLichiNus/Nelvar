extends SceneTree
## Screenshots of the Frostbound in the ice cave (not a test, not in run_all): idle, moving
## (and slashing on the move), both slashes, the spin, the slide and its crystals, the tomb
## and a shatter, a hit and its death, for looking at its art.
## Needs a display.
##
##   godot --path . --script tests/frostbound_shots.gd -- --out=/some/dir
##   ... -- --zoom=2   (closer)

const MAP := "res://locations/ice/cave/cave.tscn"
const HOPPER := preload("res://enemies/hopper/hopper.tscn")

var _out := "user://frostbound_shots"
var _zoom := 1.0
var _frostbound: NelvarFrostbound


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--zoom="):
			_zoom = float(argument.trim_prefix("--zoom="))
	DirAccess.make_dir_recursive_absolute(_out)
	call_deferred("_run")


func _run() -> void:
	var game = (load(MAP) as PackedScene).instantiate()
	var visit := NelvarVisit.standalone(game.definition, 20261210)
	visit.run.wanderer = NelvarWanderers.FROSTBOUND
	game.visit = visit
	root.add_child(game)
	current_scene = game
	while game.has_method("is_painting") and game.is_painting():
		await process_frame
	for _i in 10:
		await process_frame
	_frostbound = game.player as NelvarFrostbound
	var spawner = game.get("enemy_spawner")
	if spawner != null:
		spawner.set_process(false)
		spawner.set_physics_process(false)
	for enemy in get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	_frostbound.set_process(false)
	_frostbound.god_mode = true
	_frostbound.aim_direction = Vector2(1.0, 0.35).normalized()
	_frostbound.camera.zoom *= _zoom
	await _frames(30)
	await _shot("idle")
	_frostbound.aim_direction = Vector2(-0.3, 1.0).normalized()
	await _frames(6)
	await _shot("idle_front")
	_frostbound.aim_direction = Vector2(1.0, 0.0)
	Input.action_press(&"move_right")
	for i in 3:
		await _frames(5)
		await _shot("move_%d" % i)
	Input.action_release(&"move_right")
	# Бежит вниз, глядя вправо, и рубит на ходу.
	Input.action_press(&"move_down")
	await _frames(10)
	_frostbound.kit.try_slash(_frostbound.global_position + Vector2(300.0, 0.0))
	for i in 2:
		await _frames(3)
		await _shot("run_slash_%d" % i)
	Input.action_release(&"move_down")
	_frostbound.aim_direction = Vector2(1.0, 0.35).normalized()
	await _frames(40)
	var foes: Array[NelvarEnemy] = []
	for at in [Vector2(110, 10), Vector2(90, -60), Vector2(-120, 50), Vector2(260, 70), Vector2(330, -10)]:
		var hopper := HOPPER.instantiate() as NelvarHopper
		hopper.idle_time_min = 1000.0
		hopper.idle_time_max = 1000.0
		hopper.position = _frostbound.global_position + at
		_frostbound.get_parent().add_child(hopper)
		hopper.health = 1000000.0
		foes.append(hopper)
	await _frames(10)
	var ahead := _frostbound.global_position + Vector2(300.0, 20.0)
	# Первое применение компилирует шейдеры: длинный кадр съел бы эффект.
	_frostbound.kit.try_slash(ahead)
	_frostbound.kit.try_spin(ahead)
	await _seconds(1.0)
	for side in ["r", "l"]:
		_frostbound.kit.reset_cooldowns()
		_frostbound.kit.try_slash(ahead)
		await _seconds(0.05)
		await _shot("slash_%s_a" % side)
		await _seconds(0.07)
		await _shot("slash_%s_b" % side)
		await _seconds(0.4)
	_frostbound.kit.reset_cooldowns()
	_frostbound.kit.try_spin(ahead)
	await _seconds(0.08)
	await _shot("spin_a")
	await _seconds(0.1)
	await _shot("spin_b")
	await _seconds(1.5)
	_frostbound.kit.reset_cooldowns()
	_frostbound.kit.try_slide(Vector2(1.0, 0.25))
	await _seconds(0.1)
	await _shot("slide")
	await _seconds(0.3)
	await _shot("slide_crystals")
	await _seconds(0.25)
	await _shot("slide_crystals_after")
	await _seconds(2.5)
	_frostbound.kit.reset_cooldowns()
	_frostbound.kit.try_tomb(_frostbound.global_position + Vector2(-300.0, 0.0))
	_frostbound.kit.try_tomb(_frostbound.global_position + Vector2(300.0, 0.0))
	await _seconds(0.1)
	await _shot("tomb_a")
	await _seconds(0.2)
	await _shot("tomb_b")
	# Раскол: замёрзших добивает удар клинком.
	for hopper in foes:
		if is_instance_valid(hopper):
			hopper.health = 1.0
	await _seconds(0.3)
	_frostbound.kit.reset_cooldowns()
	_frostbound.kit.try_spin(ahead)
	await _seconds(0.12)
	await _shot("shatter")
	await _seconds(1.2)
	_frostbound.god_mode = false
	_frostbound.take_damage(5.0, _frostbound.global_position + Vector2(40, 0))
	await _frames(4)
	await _shot("hurt")
	await _frames(40)
	_frostbound.set_health(0.0)
	await _frames(20)
	await _shot("death_a")
	await _frames(60)
	await _shot("death_b")
	quit()


func _seconds(time: float) -> void:
	await create_timer(time).timeout


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png("%s/%s.png" % [_out, name])
	print("shot ", name)
