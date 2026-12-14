class_name NelvarMutationIcon
extends Control
## A received mutation as a small pixel tile in a frame of the colour of the
## version that picked its latest stage, with one pip per stage. A mutation of
## an ability shows that ability's icon and, in the corner, a badge of what it
## strengthens (damage, rate, reach…); a mutation of the body or the rules has
## a picture of its own (mutation_<id>.png, tools/gen_ui.py), on a background
## that tells the two layers apart. One without a picture falls back to the
## first letter of its name and a mark of its layer. With `hint` on, the tile
## takes the mouse so its owner can show build_hint() on mouse_entered.

const ART_PIXEL := 3.0
## Frame plus a 48 px ability icon drawn 1:1 (NelvarAbilityBar.ICON_SIZE).
const SIDE := 54.0
const FONT_SIZE := 33
const HINT_FONT_SIZE := 33
const BACK := Color(0.05, 0.06, 0.08, 0.82)
const EDGE := Color(0.02, 0.03, 0.05, 0.9)
const MutationText := preload("res://ui/mutations/mutation_text.gd")
## Pictures of the body's and the rules' mutations: <prefix><id>.png.
const PICTURE_PREFIX := "res://assets/textures/ui/mutation_"
## Icons of what is not on the ability bar but has mutations of its own.
const EXTRA_ICONS := {
	&"chill": preload("res://assets/textures/ui/ability_chill.png"),
}
## A gain stat's first word when it is not the ability's id.
const STAT_ABILITY := {
	&"projectile": &"primary", &"trail": &"dash", &"ray": &"exodus",
	&"freeze": &"chill", &"shatter": &"chill",
}
enum Badge { NONE, POWER, RATE, REACH, DURATION, COUNT, SPEED, PIERCE }
## A gain stat's last word -> what the badge shows.
const STAT_BADGE := {
	&"damage": Badge.POWER, &"power": Badge.POWER, &"cooldown": Badge.RATE,
	&"range": Badge.REACH, &"reach": Badge.REACH, &"size": Badge.REACH,
	&"radius": Badge.REACH, &"length": Badge.REACH, &"distance": Badge.REACH,
	&"duration": Badge.DURATION, &"time": Badge.DURATION,
	&"projectiles": Badge.COUNT, &"rays": Badge.COUNT,
	&"speed": Badge.SPEED, &"pierce": Badge.PIERCE,
}
## Badges are drawn in the ability icons' finer pixel (2 px, not the UI's 3).
const GLYPH_PIXEL := 2.0
const GLYPH_SHADE := Color(0.59, 0.63, 0.69)
## Badge glyphs, 9x9 glyph pixels: "#" lit, "+" shade.
const GLYPHS := {
	Badge.POWER: [
		"......++#", ".....+##+", "....+##+.", "...+##+..", ".#+##+...",
		"..##+....", ".+#+#....", "+#+..#...", "#+......."],
	Badge.RATE: [
		"..#####..", ".#..+..#.", "#...#...#", "#...#...#", "#+..###+#",
		"#.......#", "#...+...#", ".#.....#.", "..#####.."],
	Badge.REACH: [
		".........", ".........", "..#...#..", ".##...##.", "#########",
		".##...##.", "..#...#..", ".........", "........."],
	Badge.DURATION: [
		"#########", ".#.....#.", "..#+++#..", "...#+#...", "....#....",
		"...#.#...", "..#.+.#..", ".#+++++#.", "#########"],
	Badge.COUNT: [
		"...+#+...", "...###...", "...+#+...", ".........", ".........",
		"+#+...+#+", "###...###", "+#+...+#+", "........."],
	Badge.SPEED: [
		".........", "##..##...", ".##..##..", "..##..##.", "...##..##",
		"..##..##.", ".##..##..", "##..##...", "........."],
	Badge.PIERCE: [
		"....+....", "#...+.#..", ".#..+.##.", "#########", ".#..+.##.",
		"#...+.#..", "....+....", ".........", "........."],
}

## Take the mouse for a hover hint.
@export var hint := true
## Tile side and letter size; a bigger tile keeps the letter's font pixel
## equal to the art pixel with font_size = 33 (3x the 11 px font).
@export var side := SIDE
@export var font_size := FONT_SIZE

var mutation: NelvarMutation
var stage := 1
## Who picked each stage (NelvarMutation.Version or SPONTANEOUS).
var owners: Array[int] = []
## The ability's icon or the mutation's own picture; null draws the letter.
var _icon: Texture2D
var _badge := Badge.NONE


func setup(entry_mutation: NelvarMutation, entry_stage: int, entry_owners: Array) -> void:
	mutation = entry_mutation
	stage = entry_stage
	owners.assign(entry_owners)
	_icon = null
	_badge = Badge.NONE
	var gain := gain_stat(mutation)
	if mutation.layer == NelvarMutation.Layer.ABILITY and not gain.is_empty():
		_icon = ability_icon(gain)
		_badge = STAT_BADGE.get(StringName(gain.get_slice("_", gain.get_slice_count("_") - 1)), Badge.NONE)
	elif mutation.layer != NelvarMutation.Layer.ABILITY:
		_icon = picture(mutation.id)
	custom_minimum_size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_PASS if hint else Control.MOUSE_FILTER_IGNORE
	queue_redraw()


## Shown as a picture (not as a letter): an ability's with a badge, or its own.
func has_picture() -> bool:
	if mutation != null and mutation.layer == NelvarMutation.Layer.ABILITY:
		return _icon != null and _badge != Badge.NONE
	return _icon != null


func owner_color() -> Color:
	if owners.is_empty():
		return Color.WHITE
	return NelvarMutation.version_color(owners[-1])


func _draw() -> void:
	if mutation == null:
		return
	var rect := Rect2(Vector2.ZERO, Vector2(side, side))
	var color := owner_color()
	draw_rect(rect.grow(ART_PIXEL), EDGE)
	draw_rect(rect, BACK)
	if _icon != null:
		var icon_size := _icon.get_size()
		draw_texture(_icon, ((rect.size - icon_size) / 2.0).round())
	else:
		_draw_letter()
	draw_rect(rect.grow(-ART_PIXEL / 2.0), color, false, ART_PIXEL)
	if _icon == null:
		_draw_layer_mark(color)
	else:
		_draw_badge(color)
	_draw_pips(color)


## The stat a mutation strengthens: its first modifier that helps.
static func gain_stat(entry: NelvarMutation) -> String:
	for modifier in entry.modifiers:
		if NelvarStats.goodness(modifier) > 0:
			return String(modifier["stat"])
	return ""


## The body's or the rules' mutation `id` drawn on its own, null if it has no picture.
static func picture(id: StringName) -> Texture2D:
	var path := PICTURE_PREFIX + String(id) + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## The icon of the ability a gain stat belongs to, null if none.
static func ability_icon(stat: String) -> Texture2D:
	var word := StringName(stat.get_slice("_", 0))
	var ability: StringName = STAT_ABILITY.get(word, word)
	if NelvarAbilityBar.ICONS.has(ability):
		return NelvarAbilityBar.ICONS[ability]
	return EXTRA_ICONS.get(ability)


func _draw_letter() -> void:
	var font := get_theme_font("font", "Label")
	var letter := mutation.title.left(1)
	var width := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := side / 2.0 + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	var origin := Vector2(snappedf((side - width) / 2.0, ART_PIXEL), snappedf(baseline, ART_PIXEL))
	draw_string(font, origin + Vector2(0.0, ART_PIXEL), letter, HORIZONTAL_ALIGNMENT_LEFT,
		-1.0, font_size, EDGE)
	draw_string(font, origin, letter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, Color.WHITE)


# Stage pips along the bottom edge, on a dark strip so they show over an icon.
func _draw_pips(color: Color) -> void:
	var start := Vector2(ART_PIXEL * 3.0, side - ART_PIXEL * 3.0)
	if _icon != null:
		var back := Rect2(start - Vector2.ONE * ART_PIXEL,
			Vector2(stage * 2.0 + 1.0, 3.0) * ART_PIXEL)
		draw_rect(back, EDGE)
	for i in stage:
		draw_rect(Rect2(start + Vector2(i * ART_PIXEL * 2.0, 0.0), Vector2.ONE * ART_PIXEL), color)


# Bottom-right corner: what the mutation strengthens, on a dark plate that
# sits on the frame.
func _draw_badge(color: Color) -> void:
	if _badge == Badge.NONE:
		return
	var rows: Array = GLYPHS[_badge]
	var cells := Vector2(String(rows[0]).length(), rows.size()) + Vector2(2.0, 2.0)
	var plate := Rect2(Vector2(side, side) - cells * GLYPH_PIXEL, cells * GLYPH_PIXEL)
	draw_rect(plate.grow(GLYPH_PIXEL), color)
	draw_rect(plate, EDGE)
	var origin := plate.position + Vector2.ONE * GLYPH_PIXEL
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] != ".":
				draw_rect(Rect2(origin + Vector2(x, y) * GLYPH_PIXEL, Vector2.ONE * GLYPH_PIXEL),
					Color.WHITE if row[x] == "#" else GLYPH_SHADE)


# Top-right corner: a dot for body, a bar for ability, a cross for rule.
func _draw_layer_mark(color: Color) -> void:
	var corner := Vector2(side - ART_PIXEL * 4.0, ART_PIXEL * 2.0)
	var cells: Array[Vector2] = []
	match mutation.layer:
		NelvarMutation.Layer.STATS:
			cells = [Vector2(1, 1)]
		NelvarMutation.Layer.ABILITY:
			cells = [Vector2(0, 1), Vector2(1, 1), Vector2(2, 1)]
		NelvarMutation.Layer.RULE:
			cells = [Vector2(0, 0), Vector2(2, 0), Vector2(1, 1), Vector2(0, 2), Vector2(2, 2)]
	for cell in cells:
		draw_rect(Rect2(corner + cell * ART_PIXEL, Vector2.ONE * ART_PIXEL), color)


## The hover hint's content: name and the one-line summary.
func build_hint() -> Control:
	if mutation == null:
		return null
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 3)
	# 3x the 11 px bitmap font: one font pixel = one art pixel, so the text
	# scales as evenly as the rest of the art on non-integer window scales.
	rows.add_child(MutationText.line(mutation.title, owner_color(), HINT_FONT_SIZE))
	rows.add_child(MutationText.line(mutation.summary, Color.WHITE, HINT_FONT_SIZE))
	# The hint takes the content's minimum size: wrapped labels would make
	# it as tall as one word per line.
	for label: Label in rows.get_children():
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return rows
