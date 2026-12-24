extends "res://tests/support/nelvar_test.gd"
## The enemies' looks painted ahead (NelvarArtWarmer): each kind that asks for its looks
## (NelvarEnemy.ask_looks()) asks by the very keys it takes them by when it lives, the
## thread paints them all and the warmer goes; freed half way it waits for the thread.
## Run: godot --headless --path . --script tests/test_art_warmer.gd

const KINDS: Array[String] = ["pterodactyl/pterodactyl", "salamander/salamander", "cloud_ray/cloud_ray",
	"skater/skater", "icicler/icicler", "shark/shark", "butterfly/butterfly", "mosquito/mosquito",
	"hopper/air/hopper_air"]
## Frames each lives, to show a few of its looks, and frames the thread may take.
const LIFE := 20
const PATIENCE := 1800


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var kinds: Array[NelvarEnemyKind] = []
	var asked := {}
	for path in KINDS:
		var kind := NelvarEnemyKind.new()
		kind.scene = load("res://enemies/%s.tscn" % path)
		kinds.append(kind)
		var model := kind.scene.instantiate() as NelvarEnemy
		var looks := NelvarEnemyArt.looks_of(model)
		_check(not looks.is_empty(), "%s asks for no looks" % path)
		for look: Array in looks:
			asked[look[0]] = path
		model.free()

	var map := Node2D.new()
	root.add_child(map)
	NelvarArtWarmer.warm(map, kinds)
	var cut := map.get_child(0) as NelvarArtWarmer
	while cut._task < 0:
		await process_frame
	cut.free()
	_check(map.get_child_count() == 0, "A warmer freed half way stayed")
	NelvarArtWarmer.warm(map, kinds)
	for _i in PATIENCE:
		if map.get_child_count() == 0:
			break
		await process_frame
	_check(map.get_child_count() == 0, "The warmer did not finish")
	for key: String in asked:
		if NelvarEnemyArt._ahead.get(key) == null:
			_check(false, "Not painted ahead: %s" % key.left(60))
			break

	# Alive, each takes its body from what was painted.
	for i in kinds.size() - 1:
		var enemy := kinds[i].scene.instantiate() as NelvarEnemy
		map.add_child(enemy)
		for _j in LIFE:
			await physics_frame
		var taken := asked.keys().filter(func(key: String) -> bool:
			return asked[key] == KINDS[i] and NelvarEnemyArt._textures.has(key))
		_check(not taken.is_empty(), "%s lives by other looks than it asks for" % KINDS[i])
		enemy.free()
	map.free()
	await _silence()
	_finish("%d art warmer checks; asked, cut short, painted, taken." % _checks)
