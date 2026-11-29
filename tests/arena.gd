extends Node2D
## The combat arena (tests/test_arena.tscn): no map, so no visit. Opened with F6 it is the
## scene being played, and its player's death goes back to the menu as on a map.


func _ready() -> void:
	if get_tree().current_scene == self:
		GameFlow.watch($Player)
