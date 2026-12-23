class_name NelvarCache
extends Node
## Тайник (GDD §3.9): a rare hidden place; in it the Источник (NelvarSpring) and two Линьки
## (NelvarShed). On about one map in ten. The map builds its parts (the way in, the
## spring, the sheds); this node is the hint that the map has one: it says only that, never
## where.
##
## FIRST_DELAY after the map is in play (a preview waits for release(), when it becomes the
## map played) a short sound of the map's element (`chime`, not positional: it does not
## point the way) and a line (`text`, map.say()). Then the same sound, quieter, every
## REPEAT seconds, never while a mini-boss's bar is on screen. Once the Wanderer is inside
## (`contains`) it is found and says nothing more. A map without one has no hint at all.

signal found_now

## Seconds after the map is in play the hint first sounds.
const FIRST_DELAY := 5.0
## Seconds between the repeats (each picked in this range) and how much quieter they are.
const REPEAT := Vector2(60.0, 90.0)
const REPEAT_DB := -6.0
## While a mini-boss's bar is up a due repeat waits this long and asks again.
const FIGHT_WAIT := 5.0

## The next map made has its Тайник whatever the roll (the console's /cache next): the
## generators read it, on their thread too. A map with one in play (not a preview) clears
## it (taken()); a map with none leaves it for the next.
static var forced := false

## The map (NelvarLocation), for say(); null in a scene that is no map. Untyped: the tests
## compile this before the autoloads NelvarLocation names exist.
var map: Node
## Whether a world point is inside Тайник: (Vector2) -> bool.
var contains: Callable
## Where it is (its middle) and its way in (where it is closed), world points; what closes
## the way (`gate`: is_dead(), health_share(); null when nothing does or once it is gone)
## and its Источник (the console's /cache).
var where := Vector2.INF
var entrance := Vector2.INF
var gate: Node
var spring: NelvarSpring
## The line said the first time, and the sound of each hint.
var text := ""
var chime: AudioStream
var volume_db := -6.0
## A preview's (NelvarVisit.preview): silent until release().
var held := false
var found := false
## Hints sounded so far (tests).
var hints := 0

var _wait := FIRST_DELAY
var _rng := RandomNumberGenerator.new()
var _player: AudioStreamPlayer


func _ready() -> void:
	_rng.randomize()
	_player = AudioStreamPlayer.new()
	_player.bus = &"SFX"
	add_child(_player)


## The preview became the map played: the hint's clock starts.
func release() -> void:
	if not held:
		return
	held = false
	forced = false
	_wait = FIRST_DELAY


## A map put its Тайник in play: the next one is no longer forced (a preview's waits for
## release()).
func taken() -> void:
	if not held:
		forced = false


func _physics_process(delta: float) -> void:
	if held or found:
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player != null and contains.is_valid() and bool(contains.call(player.global_position)):
		found = true
		_player.stop()
		found_now.emit()
		return
	_wait -= delta
	if _wait > 0.0:
		return
	if NelvarMiniBoss.any_bar_up(get_tree()):
		_wait = FIGHT_WAIT
		return
	_hint()


func _hint() -> void:
	var first := hints == 0
	hints += 1
	_wait = _rng.randf_range(REPEAT.x, REPEAT.y)
	if chime != null:
		_player.stream = chime
		_player.volume_db = volume_db + (0.0 if first else REPEAT_DB)
		_player.play()
	if first and not text.is_empty() and map != null and map.has_method(&"say"):
		map.call(&"say", text)
