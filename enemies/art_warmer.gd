class_name NelvarArtWarmer
extends Node
## Paints the looks of a map's enemies (NelvarEnemy.ask_looks()) ahead, on one thread of low
## priority, while the map is played or made ahead: a look costs up to several milliseconds
## and would stop the frame it is first seen in. What is not ready in time is painted on the
## spot as before (NelvarEnemyArt.texture()).
##
## A child of the map (warm()): it goes with it, and by itself once all is painted. The
## painters read the enemies' exports, so it keeps one of each kind, out of the tree.

## What the thread works through; apart from the node, which may be going.
class Batch:
	var looks: Array = []
	var stop := false

	func paint() -> void:
		for look: Array in looks:
			if stop:
				return
			NelvarEnemyArt.paint_ahead(look)


## The scenes of the kinds still to be asked for their looks, one a frame (a kind's list
## takes up to a few milliseconds), and the lists so far.
var _scenes: Array[PackedScene] = []
var _lists: Array[Array] = []
var _models: Array[NelvarEnemy] = []
var _batch: Batch
var _task := -1
## Asked every frame till it says true: nothing is painted before.
var _may_start := Callable()


static func warm(map: Node, kinds: Array[NelvarEnemyKind], may_start := Callable()) -> void:
	var warmer := NelvarArtWarmer.new()
	warmer._may_start = may_start
	warmer.name = "ArtWarmer"
	# A preview's map does not run yet, and a paused game may paint on.
	warmer.process_mode = Node.PROCESS_MODE_ALWAYS
	for kind in kinds:
		if kind.scene != null and not warmer._scenes.has(kind.scene):
			warmer._scenes.append(kind.scene)
	map.add_child(warmer)


func _process(_delta: float) -> void:
	if _may_start.is_valid():
		if not _may_start.call():
			return
		_may_start = Callable()
	if not _scenes.is_empty():
		_ask(_scenes.pop_front())
	elif _task < 0:
		_start()
	elif WorkerThreadPool.is_task_completed(_task):
		queue_free()


func _ask(scene: PackedScene) -> void:
	var made := scene.instantiate()
	var model := made as NelvarEnemy
	if model == null:
		made.free()
		return
	_models.append(model)
	_lists.append(NelvarEnemyArt.looks_of(model))


## The looks in turn, one of each kind: every kind's first ones (its commonest) come early.
func _start() -> void:
	_batch = Batch.new()
	var longest := 0
	for looks in _lists:
		longest = maxi(longest, looks.size())
	for i in longest:
		for looks in _lists:
			if i < looks.size():
				_batch.looks.append(looks[i])
	_task = WorkerThreadPool.add_task(_batch.paint, false, "Enemy art")


## The thread is done with the models (at most one more look is painted).
func _finish() -> void:
	if _task >= 0:
		_batch.stop = true
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for model in _models:
		model.free()
	_models.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_finish()
