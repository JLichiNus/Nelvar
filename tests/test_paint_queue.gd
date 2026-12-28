extends "res://tests/support/nelvar_test.gd"
## The maps' painters (NelvarPaintQueue): the start's jobs are in after wait(), the late ones
## are painted nearest to the player first, wherever they have gone, a follow-up before the
## rest; each job is laid in once, and stop() half way leaves no painter at work.
## Run: godot --headless --path . --script tests/test_paint_queue.gd

const SPACING := 100.0
const JOBS := 60
## How long a job takes to paint.
const PAINT_USEC := 2000

var _mutex := Mutex.new()
var _painted: Array = []
var _laid: Array = []
var _late_laid: Array = []
var _queue: NelvarPaintQueue


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var threads := NelvarPaintQueue.threads
	# One late painter: the order is the queue's own.
	NelvarPaintQueue.threads = 2
	_fill()
	_queue.start(250.0, Vector2.ZERO)
	_queue.wait()
	_check(_laid.has("floor") and _laid.has(0) and _laid.has(2), "The start is not in after wait(): %s" % [_laid])
	_check(_late_laid.is_empty(), "Late jobs laid in by wait(): %s" % [_late_laid])

	while _painted.size() < 10:
		await process_frame
		_queue.lay_in(Vector2.ZERO)
	var early := _order(3, 8)
	_check(early == [3, 4, 5, 6, 7], "Not the nearest to the start first: %s" % [early])

	# The player is at the far end now.
	_queue.lay_in(Vector2(SPACING * (JOBS - 1), 0.0))
	var before := _painted_now().size()
	while _painted_now().size() < before + 6:
		await process_frame
	# The one being painted meanwhile may be an old one.
	var far := _painted_now().slice(before + 1, before + 5)
	_check(far == [JOBS - 2, JOBS - 3, JOBS - 4, JOBS - 5] or far == [JOBS - 1, JOBS - 2, JOBS - 3, JOBS - 4],
		"Not the nearest to the player first: %s" % [far])

	_queue.finish()
	var once := {}
	for job: Variant in _laid:
		once[job] = true
	_check(not _queue.busy() and _laid.size() == JOBS + 2 and once.size() == _laid.size(),
		"Not each job laid in once: %d of %d, %d different" % [_laid.size(), JOBS + 2, once.size()])
	_check(_late_laid.has("follow-up"), "The late follow-up is not in as a late one")
	_queue.stop()

	NelvarPaintQueue.threads = threads
	_fill()
	_queue.start(0.0, Vector2.ZERO)
	_queue.wait()
	_queue.stop()
	var left := _painted_now().size()
	_check(left < JOBS, "Stopped half way, it painted all")
	OS.delay_msec(30)
	_check(_painted_now().size() == left, "A painter went on after stop()")
	await _silence()
	_finish("%d paint queue checks; the start, the order, a follow-up, a stop." % _checks)


func _fill() -> void:
	_painted = []
	_laid = []
	_late_laid = []
	_queue = NelvarPaintQueue.new(_paint, _lay, "Test art")
	_queue.add("floor")
	# From the far end: the order is by distance, not as they were added.
	for i in range(JOBS - 1, -1, -1):
		_queue.add_at(i, Rect2(Vector2(SPACING * i, 0.0), Vector2.ZERO))


func _paint(job: Variant) -> Variant:
	OS.delay_usec(PAINT_USEC)
	_mutex.lock()
	_painted.append(job)
	_mutex.unlock()
	return job


func _lay(job: Variant, _result: Variant, late: bool) -> void:
	_laid.append(job)
	if late:
		_late_laid.append(job)
	if job is int and job == 5:
		_queue.then("follow-up")


func _painted_now() -> Array:
	_mutex.lock()
	var now := _painted.duplicate()
	_mutex.unlock()
	return now


## The numbered jobs from the `from`th painted to the `to`th.
func _order(from: int, to: int) -> Array:
	return _painted_now().filter(func(job: Variant) -> bool: return job is int).slice(from, to)
