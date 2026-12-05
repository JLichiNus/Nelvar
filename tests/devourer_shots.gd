extends SceneTree
## Screenshots of the Soul Devourer on the volcano map (not a test, not in run_all): idle,
## flight, each attack and Exodus, a hit and its death, for looking at its art. Needs a display.
##
##   godot --path . --script tests/devourer_shots.gd -- --out=/some/dir
##   ... -- --zoom=2   (closer)

const MAP := "res://locations/fire/crater/crater.tscn"
const HOPPER := preload("res://enemies/hopper/hopper.tscn")

var _out := "user://devourer_shots"
var _zoom := 1.0
var _devourer: NelvarSoulDevourer
var _map: Node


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
	var visit := NelvarVisit.standalone(game.definition, 20261130)
	visit.run.wanderer = NelvarWanderers.SOUL_DEVOURER
	game.visit = visit
	root.add_child(game)
	current_scene = game
	_map = game
	while game.has_method("is_painting") and game.is_painting():
		await process_frame
	for _i in 10:
		await process_frame
	_devourer = game.player as NelvarSoulDevourer
	var spawner = game.get("enemy_spawner")
	if spawner != null:
		spawner.set_process(false)
		spawner.set_physics_process(false)
	for enemy in get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	_devourer.set_process(false)
	_devourer.aim_direction = Vector2(1.0, 0.35).normalized()
	_devourer.camera.zoom *= _zoom
	_devourer.souls = 24.0
	await _frames(30)
	for i in 4:
		await _shot("idle_%d" % i)
		await _frames(6)
	Input.action_press(&"move_right")
	await _frames(20)
	await _shot("move")
	Input.action_release(&"move_right")
	await _frames(10)
	var foes: Array[Node] = []
	for at in [Vector2(90, 10), Vector2(140, -40), Vector2(-120, 60), Vector2(200, 80)]:
		var hopper := HOPPER.instantiate() as NelvarEnemy
		hopper.position = _devourer.global_position + at
		_devourer.get_parent().add_child(hopper)
		hopper.apply_hold(60.0)
		hopper.health = 100000.0
		foes.append(hopper)
	await _frames(10)
	_devourer.kit.try_swipe()
	await _frames(3)
	await _shot("swipe_a")
	await _frames(4)
	await _shot("swipe_b")
	await _frames(30)
	_devourer.kit.reset_cooldowns()
	_devourer.kit.try_brand(_devourer.global_position + Vector2(160.0, 40.0))
	await _frames(14)
	await _shot("brand_sigil")
	await _frames(14)
	await _shot("brand_blast")
	await _frames(20)
	await _shot("brand_scorch")
	await _frames(60)
	_devourer.kit.reset_cooldowns()
	_devourer.aim_direction = Vector2.LEFT
	_devourer.kit.try_dash()
	await _frames(6)
	await _shot("dash")
	await _frames(20)
	await _shot("dash_trail")
	await _frames(90)
	_devourer.aim_direction = Vector2(1.0, 0.35).normalized()
	_devourer.kit.reset_cooldowns()
	_devourer.kit.try_exodus()
	await _seconds(0.4)
	await _shot("exodus_windup")
	await _seconds(0.35)
	await _shot("exodus_charged")
	await _seconds(0.12)
	await _shot("exodus_release")
	await _seconds(0.12)
	await _shot("exodus_rays")
	await _frames(40)
	_devourer.take_damage(5.0, _devourer.global_position + Vector2(40, 0))
	await _frames(4)
	await _shot("hurt")
	await _frames(30)
	await _shot("after")
	_devourer.set_health(0.0)
	await _frames(5)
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
