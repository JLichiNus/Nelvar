extends "res://tests/support/nelvar_test.gd"
## A test of one enemy in a bare world (no map): a fresh Node2D under the root for every
## case, the real player in it. tests/test_runner.gd, test_whistler.gd and test_hopper.gd
## extend this file.

const PLAYER_SCENE := preload("res://player/player.tscn")

## The current case's world; _fresh_world() frees the last one.
var _world: Node2D


## An empty world for the next case.
func _fresh_world() -> Node2D:
	if is_instance_valid(_world):
		_world.free()
	_world = Node2D.new()
	root.add_child(_world)
	return _world


## The real player at `at`, standing still: the test presses no keys.
func _add_player(at: Vector2) -> NelvarPlayer:
	var player := PLAYER_SCENE.instantiate() as NelvarPlayer
	player.position = at
	_world.add_child(player)
	return player
