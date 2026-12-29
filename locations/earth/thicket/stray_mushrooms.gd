class_name NelvarStrayMushrooms
extends Node
## Mushrooms sprouting one by one all over the giant forest while the reality tears
## (NelvarThicketExpulsion): the first few and far between, then ever more of them, bigger and
## more often touched by the Void. Only a sign: they stop nobody and hurt nobody.
##
## The whole map is sown, a place in every GAP square with its own moment to come up, but a place
## is looked at only once it is near the view: one whose moment has passed by then is found
## grown. The mushrooms stand among the map's actors, sorted with them, and go with this node;
## the light of those the Void has touched lies on a layer over the crowns' dusk.

## tools/gen_rejection_art.py: a row per kind, the small ones first, then the same kinds big; a
## column per step of growth.
const SHEET := preload("res://locations/earth/thicket/stray_mushrooms.png")
const GLOW := preload("res://locations/earth/thicket/stray_glow.png")
const KINDS := 5
const STEPS := 6
const CELL := 32
## The kind the Void has touched.
const VOID_KIND := 4
const STEP := NelvarEarthData.PIXEL
## World units to a place, and how far from the middle of its square it may be, a share of it.
const GAP := 118.0
const STRAY := 0.42
## Free floor round a mushroom, world units.
const ROOM := 14.0
## The last ones come up at this progress of the rupture; the higher BUNCH, the more of them
## come late.
const LAST := 0.94
const BUNCH := 1.7
## The share of big ones and of the Void's, at the rupture's start and end.
const BIG := Vector2(0.15, 0.5)
const VOID := Vector2(0.06, 0.45)
## Seconds a mushroom takes to grow.
const GROW_TIME := 0.45
## They come up this far outside the view too, world units: a tall one shows over its edge.
const BEYOND := 110.0
## What is left of the Void's light in full sun: more would bleach the grass.
const IN_SUN := 0.3

## One mushroom.
class Sprout:
	var sprite: Sprite2D
	## The Void's light under it; null if it is not the Void's.
	var glow: Sprite2D
	## How well that light is seen where it stands, 0..1.
	var dark := 1.0
	var age := 0.0
	var is_big := false

## One comes up near the view, at `at` in the world.
signal sprouted(at: Vector2, is_void: bool, is_big: bool)

## How far the rupture has gone, 0..1: which of them are up.
var progress := 0.0
## 0..1: how bright the Void shines in them.
var glow := 0.4
var sprouts: Array[Sprout] = []

var _data: NelvarThicketData
var _actors: Node2D
var _lights: Node
var _salt := 0
var _rng := RandomNumberGenerator.new()
## Place (its square) -> the progress it comes up at, INF once it has been dealt with.
var _moments := {}
var _growing: Array[Sprout] = []
var _light_blend := CanvasItemMaterial.new()


## They stand among `actors`, their light on `lights`, a layer lying on the world.
func setup(data: NelvarThicketData, actors: Node2D, lights: Node, rng: RandomNumberGenerator) -> void:
	_data = data
	_actors = actors
	_lights = lights
	_salt = rng.randi()
	_light_blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD


func _exit_tree() -> void:
	for sprout in sprouts:
		_free(sprout)
	sprouts.clear()
	_growing.clear()


## `real` seconds on, `view` the world on the screen.
func advance(real: float, view: Rect2) -> void:
	var from := Vector2i((view.grow(BEYOND).position / GAP).floor())
	var to := Vector2i((view.grow(BEYOND).end / GAP).floor())
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var place := Vector2i(x, y)
			var moment: float = _moments.get(place, -1.0)
			if moment < 0.0:
				moment = _moment(place)
				_moments[place] = moment
			if moment <= progress:
				_moments[place] = INF
				_come_up(place, moment)
	for i in range(_growing.size() - 1, -1, -1):
		var sprout := _growing[i]
		sprout.age = minf(sprout.age + real, GROW_TIME)
		_show_age(sprout)
		if sprout.age >= GROW_TIME:
			_growing.remove_at(i)
	for sprout in sprouts:
		if sprout.glow != null:
			sprout.glow.modulate.a = glow * sprout.dark * sprout.age / GROW_TIME


## Some mushroom that stands in `view`; null if none was come upon.
func some_in(view: Rect2) -> Sprout:
	for i in 4:
		var sprout: Sprout = sprouts.pick_random() if not sprouts.is_empty() else null
		if sprout != null and view.has_point(sprout.sprite.global_position):
			return sprout
	return null


## Those within `reach` of `point` are gone, as what comes up there throws them off; where they
## stood.
func clear_round(point: Vector2, reach: float) -> PackedVector2Array:
	var places := PackedVector2Array()
	for i in range(sprouts.size() - 1, -1, -1):
		var sprout := sprouts[i]
		if sprout.sprite.global_position.distance_to(point) < reach:
			places.append(sprout.sprite.global_position)
			_growing.erase(sprout)
			sprouts.remove_at(i)
			_free(sprout)
	return places


## The same every time for the same place.
func _seed(place: Vector2i) -> void:
	_rng.seed = hash(Vector3i(place.x, place.y, _salt))


func _moment(place: Vector2i) -> float:
	_seed(place)
	return LAST * pow(_rng.randf(), 1.0 / BUNCH)


## The mushroom of `place`, whose moment was `moment`: if there is floor for it.
func _come_up(place: Vector2i, moment: float) -> void:
	_seed(place)
	_rng.randf()
	var at := (Vector2(place) + Vector2.ONE * 0.5) * GAP
	at += Vector2(_rng.randf_range(-STRAY, STRAY), _rng.randf_range(-STRAY, STRAY)) * GAP
	at = (at / STEP).round() * STEP
	if not _data.has_clearance(at, ROOM):
		return
	var is_void := _rng.randf() < lerpf(VOID.x, VOID.y, moment)
	var kind := VOID_KIND if is_void else _rng.randi_range(0, KINDS - 2)
	var sprout := Sprout.new()
	sprout.is_big = _rng.randf() < lerpf(BIG.x, BIG.y, moment)
	var sprite := Sprite2D.new()
	sprite.name = "StrayMushroom"
	sprite.texture = SHEET
	sprite.hframes = STEPS
	sprite.vframes = KINDS * 2
	sprite.frame_coords = Vector2i(0, kind + (KINDS if sprout.is_big else 0))
	# The foot is in the middle of the third row from the cell's bottom, earth before it.
	sprite.offset = Vector2(0.0, 3.0 - CELL * 0.5)
	sprite.scale = Vector2.ONE * STEP
	sprite.flip_h = _rng.randf() < 0.5
	sprite.position = _actors.to_local(at)
	_actors.add_child(sprite)
	sprout.sprite = sprite
	if is_void:
		sprout.dark = lerpf(1.0, IN_SUN, _data.sun_at(at))
		sprout.glow = Sprite2D.new()
		sprout.glow.texture = GLOW
		sprout.glow.material = _light_blend
		sprout.glow.scale = Vector2.ONE * STEP
		sprout.glow.position = at
		sprout.glow.modulate.a = 0.0
		_lights.add_child(sprout.glow)
	sprouts.append(sprout)
	sprout.age = clampf((progress - moment) * NelvarRejection.RUPTURE_TIME, 0.0, GROW_TIME)
	_show_age(sprout)
	if sprout.age < GROW_TIME:
		_growing.append(sprout)
		sprouted.emit(at, is_void, sprout.is_big)


func _show_age(sprout: Sprout) -> void:
	sprout.sprite.frame_coords.x = mini(int(sprout.age / GROW_TIME * STEPS), STEPS - 1)


func _free(sprout: Sprout) -> void:
	for sprite: Sprite2D in [sprout.sprite, sprout.glow]:
		if is_instance_valid(sprite):
			sprite.queue_free()
