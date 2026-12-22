extends Node2D
## F3 over the islands: the chunk grid, the shores' colliders, the islands' ids and the
## geyser links (a line from each geyser to where it throws).

var world: NelvarWorldData
var show_chunks := false


func _draw() -> void:
	if world == null or not show_chunks:
		return
	for chunk in world.leaves:
		draw_rect(chunk.rect, Color(0.4, 0.92, 1.0, 0.65), false, 2.0)
	for border in world.borders:
		draw_line(border.start, border.finish, Color(1.0, 0.35, 0.4, 0.9), 2.0)
	for link in world.links:
		draw_line(link.start, link.landing_b, Color(0.5, 0.75, 1.0, 0.8), 2.0)
		draw_line(link.finish, link.landing_a, Color(0.5, 0.75, 1.0, 0.8), 2.0)
	for island in world.islands:
		var label := "%s%d" % ["L" if island.large else "S", island.id]
		draw_string(ThemeDB.fallback_font, island.center + Vector2(24, -24),
			label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 28, Color.WHITE)
