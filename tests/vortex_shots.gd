extends SceneTree
## Frame strips of the Air Wanderer's attacks on the air islands (not a test, not in
## run_all): the shot, the wind wave and the compression, each as a row of frames cropped
## around the Wanderer, for looking at the effects in motion. Needs a display; a headless
## compositor keeps the window off the screen:
##
##   weston --backend=headless --renderer=gl --socket=nelvar-shots &
##   WAYLAND_DISPLAY=nelvar-shots godot --path . --display-driver wayland --fixed-fps 60 \
##       --script tests/vortex_shots.gd -- --out=/some/dir
##   ... -- --only=wave,compression   ... -- --step=2 (frames between shots)

const MAP := "res://locations/air/islands/islands.tscn"
const HOPPER := preload("res://enemies/hopper/hopper.tscn")
## Cropped around the Wanderer, screen pixels; each strip is this many frames.
const CROP := Vector2i(520, 300)
const FRAMES := 14

var _out := "user://vortex_shots"
var _only: PackedStringArray = []
var _step := 2
var _player: NelvarPlayer
## What the strip is cropped around: the Wanderer, or the target of the compression.
var _focus: Node2D


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--only="):
			_only = argument.trim_prefix("--only=").split(",")
		elif argument.begins_with("--step="):
			_step = int(argument.trim_prefix("--step="))
	DirAccess.make_dir_recursive_absolute(_out)
	call_deferred("_run")


func _run() -> void:
	var game = (load(MAP) as PackedScene).instantiate()
	var visit := NelvarVisit.standalone(game.definition, 20261130)
	visit.run.wanderer = NelvarWanderers.AIR
	game.visit = visit
	root.add_child(game)
	current_scene = game
	while game.has_method("is_painting") and game.is_painting():
		await process_frame
	for _i in 10:
		await process_frame
	_player = game.player
	var spawner = game.get("enemy_spawner")
	if spawner != null:
		spawner.set_process(false)
		spawner.set_physics_process(false)
	for enemy in get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	_player.set_process(false)
	_player.god_mode = true
	_player.aim_direction = Vector2(1.0, 0.3).normalized()
	_player.camera.zoom = Vector2.ONE * 1.6
	var foes: Array[NelvarEnemy] = []
	for at in [Vector2(150, 30), Vector2(210, -30), Vector2(190, 90)]:
		var hopper := HOPPER.instantiate() as NelvarEnemy
		hopper.position = _player.global_position + at
		_player.get_parent().add_child(hopper)
		hopper.apply_hold(600.0)
		hopper.health = 100000.0
		foes.append(hopper)
	await _frames(30)
	# Every attack once, unseen: the first use compiles its shaders, and that frame's long
	# delta would carry the attack halfway through before the first shot.
	_player.attacks.try_primary()
	_player.attacks.try_wave()
	_compress(foes[2])
	await _frames(240)
	if _wants("shot"):
		await _strip("shot", func() -> void: _player.attacks.try_primary())
	if _wants("wave"):
		await _strip("wave", func() -> void: _player.attacks.try_wave())
	if _wants("compression"):
		_focus = foes[0]
		await _strip("compression", func() -> void: _compress(foes[0]), 3, 28)
		_focus = null
	quit()


func _wants(name: String) -> bool:
	return _only.is_empty() or name in _only


# R without a cursor: what try_compression() does once it has found its target.
func _compress(target: Node2D) -> void:
	var attacks := _player.attacks
	var compression := attacks.compression_scene.instantiate() as NelvarWindCompression
	_player.get_parent().add_child(compression)
	_player.on_attack(&"attack_compression")
	compression.setup(attacks.damage(attacks.compression_impact_percent, &"compression_damage"),
		attacks.damage(attacks.compression_tick_percent, &"compression_damage"))
	compression.start_compression(target, _player.get_aim_origin())


## A row of frames from the moment `act` goes off, every `step` frames.
func _strip(name: String, act: Callable, step := -1, count := FRAMES) -> void:
	if step < 0:
		step = _step
	_player.attacks.reset_cooldowns()
	act.call()
	var shots: Array[Image] = []
	for i in count:
		await RenderingServer.frame_post_draw
		shots.append(_crop(root.get_texture().get_image()))
		await _frames(step - 1)
	var columns := 7
	var rows := ceili(float(count) / columns)
	var sheet := Image.create(CROP.x * columns, CROP.y * rows, false, Image.FORMAT_RGBA8)
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(Vector2i.ZERO, CROP), Vector2i(i % columns * CROP.x, i / columns * CROP.y))
	sheet.save_png("%s/%s.png" % [_out, name])
	print("strip ", name)
	await _frames(60)


func _crop(image: Image) -> Image:
	image.convert(Image.FORMAT_RGBA8)
	var center := Vector2i(_player.get_global_transform_with_canvas().origin) + Vector2i(150, -30)
	if _focus != null:
		center = Vector2i(_focus.get_global_transform_with_canvas().origin)
	var origin := (center - CROP / 2).clamp(Vector2i.ZERO, image.get_size() - CROP)
	return image.get_region(Rect2i(origin, CROP))


func _frames(count: int) -> void:
	for _i in count:
		await process_frame
