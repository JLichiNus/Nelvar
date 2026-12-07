extends SceneTree
## Screenshots of the Sculptor in the thicket (not a test, not in run_all): idle, the walk
## both ways, each attack, the roots holding, the Palisade's
## stance and spikes, a hit and its death, for looking at its art. Needs a display.
##
##   godot --path . --script tests/sculptor_shots.gd -- --out=/some/dir
##   ... -- --zoom=2   (closer)

const MAP := "res://locations/earth/thicket/thicket.tscn"
const HOPPER := preload("res://enemies/hopper/hopper.tscn")

var _out := "user://sculptor_shots"
var _zoom := 1.0
var _sculptor: NelvarSculptor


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
	var visit := NelvarVisit.standalone(game.definition, 20261206)
	visit.run.wanderer = NelvarWanderers.SCULPTOR
	game.visit = visit
	root.add_child(game)
	current_scene = game
	while game.has_method("is_painting") and game.is_painting():
		await process_frame
	for _i in 10:
		await process_frame
	_sculptor = game.player as NelvarSculptor
	var spawner = game.get("enemy_spawner")
	if spawner != null:
		spawner.set_process(false)
		spawner.set_physics_process(false)
	for enemy in get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	_sculptor.set_process(false)
	_sculptor.god_mode = true
	_sculptor.aim_direction = Vector2(1.0, 0.35).normalized()
	_sculptor.camera.zoom *= _zoom
	await _frames(30)
	await _shot("idle")
	_sculptor.aim_direction = Vector2(-0.3, 1.0).normalized()
	await _frames(6)
	await _shot("idle_front")
	_sculptor.aim_direction = Vector2(1.0, 0.0)
	Input.action_press(&"move_right")
	for i in 4:
		await _frames(5)
		await _shot("move_%d" % i)
	Input.action_release(&"move_right")
	_sculptor.aim_direction = Vector2(0.0, 1.0)
	Input.action_press(&"move_down")
	for i in 2:
		await _frames(5)
		await _shot("move_down_%d" % i)
	Input.action_release(&"move_down")
	_sculptor.aim_direction = Vector2(1.0, 0.35).normalized()
	await _frames(20)
	var foes: Array[NelvarEnemy] = []
	for at in [Vector2(110, 10), Vector2(150, -50), Vector2(-140, 60), Vector2(230, 90), Vector2(300, -20)]:
		var hopper := HOPPER.instantiate() as NelvarEnemy
		hopper.position = _sculptor.global_position + at
		_sculptor.get_parent().add_child(hopper)
		hopper.apply_hold(600.0)
		hopper.health = 1000000.0
		foes.append(hopper)
	await _frames(10)
	# Первое применение компилирует шейдеры: длинный кадр съел бы эффект.
	_sculptor.kit.try_hammer()
	await _seconds(1.2)
	_sculptor.kit.reset_cooldowns()
	_sculptor.kit.try_hammer()
	await _seconds(0.2)
	await _shot("hammer_windup")
	await _seconds(0.17)
	await _shot("hammer_strike")
	await _seconds(0.12)
	await _shot("hammer_wave")
	await _seconds(1.0)
	_sculptor.kit.reset_cooldowns()
	_sculptor.kit.try_spikes(_sculptor.global_position + Vector2(300.0, 60.0))
	await _seconds(0.25)
	await _shot("spikes_crouch")
	await _seconds(0.3)
	await _shot("spikes_ridge")
	await _seconds(0.35)
	await _shot("spikes_crumble")
	await _seconds(1.0)
	_sculptor.kit.reset_cooldowns()
	_sculptor.kit.try_roots(_sculptor.global_position + Vector2(300.0, 40.0))
	await _seconds(0.15)
	await _shot("roots_grow")
	await _seconds(0.8)
	await _shot("roots_hold")
	await _seconds(0.5)
	_sculptor.kit.reset_cooldowns()
	_sculptor.kit.try_palisade()
	await _seconds(0.3)
	await _shot("palisade_stance")
	await _seconds(0.38)
	await _shot("palisade_spikes")
	await _seconds(0.25)
	await _shot("palisade_hold")
	await _seconds(1.2)
	_sculptor.god_mode = false
	_sculptor.take_damage(5.0, _sculptor.global_position + Vector2(40, 0))
	await _frames(4)
	await _shot("hurt")
	await _frames(40)
	_sculptor.set_health(0.0)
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
