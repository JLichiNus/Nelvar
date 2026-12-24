class_name NelvarPaintQueue
extends RefCounted
## A map's art painted on worker threads while it loads, and on after. The jobs the first
## frame needs (urgent ones: the floor's maps, and whatever lies within `reach` of the start)
## are painted first, with nothing else beside them: GDScript threads slow each other down,
## so the rest waits. Then the rest, nearest first, while the game runs.
##
## Usage: add() every job, start(), wait() in _ready(); lay_in() every frame; stop() when
## the map is left. `paint` (job) -> result runs on the painters, `lay` (job, result, late)
## on the main thread as the results come in (late: the first frame is out, so the art should
## fade in). A job laid in may queue another with then() (a big picture's finishing once its
## bands are in): it counts as urgent if the job that queued it did.

## How long wait() and finish() wait for the jobs before giving up.
const WAIT_LIMIT_MS := 60000

## Painters: one a physical core, more slow each other down.
static var threads := clampi(OS.get_processor_count() >> 1, 2, 12)
## A map made ahead (NelvarLocation.paint_queue()) is painted beside the map being played: by
## this share of the painters, and what they finish is laid in SHARE_USEC a frame at most.
const PATIENT_PAINTERS := 3
const SHARE_USEC := 2000

## A map's made ahead: nothing is waited for but the jobs marked urgent,
## the rest is painted while the game runs, all of it out of the game's way.
var patient := false

var _paint: Callable
var _lay: Callable
var _name: String
## [sort key, job] until start(): urgent ones key -1.
var _pending: Array = []
var _later: Array = []
var _later_started := false
## The group task running and its jobs (read by the painters, fixed while it runs).
var _group := -1
var _group_jobs: Array = []
var _group_urgent := false
var _group_left := 0
## Follow-ups running: token -> task id.
var _tasks := {}
var _token := 0
## Finished on the painters, not laid in yet: [job, result, urgent, token or -1]; those the
## main thread has taken, laid in up to _next.
var _done: Array = []
var _taken: Array = []
var _next := 0
var _lock := Mutex.new()
## Not laid in yet: all, the urgent ones.
var _left := 0
var _wanted := 0
var _laying_urgent := false
var _stop := false


func _init(paint: Callable, lay: Callable, name: String) -> void:
	_paint = paint
	_lay = lay
	_name = name


## `distance`: how far from the start it shows (the nearest are painted first).
func add(job: Variant, distance: float, urgent: bool = false) -> void:
	_pending.append([-1.0 if urgent else maxf(distance, 0.0), job])


## Starts painting the urgent jobs and those within `reach` of the start.
func start(reach: float) -> void:
	if patient:
		reach = -0.5
	_pending.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var now: Array = []
	for entry: Array in _pending:
		if entry[0] < reach:
			now.append(entry[1])
		else:
			_later.append(entry[1])
	_pending.clear()
	_left = now.size() + _later.size()
	_wanted = now.size()
	_run(now, true)
	_advance()


## Lays in results until the urgent jobs are all in (the rest goes on painting).
func wait() -> void:
	var since := Time.get_ticks_msec()
	while _wanted > 0:
		_lay_in(false)
		if _wanted > 0:
			if _overdue(since, "urgent", _wanted):
				return
			OS.delay_usec(500)


## Lays in results until everything is in (the tests).
func finish() -> void:
	var since := Time.get_ticks_msec()
	while _left > 0:
		_lay_in(false)
		if _left > 0:
			if _overdue(since, "all", _left):
				return
			OS.delay_usec(1000)


## A job that never came back (a painter that failed some other way than a script error,
## which only gives a null result) must not hang the load forever: after WAIT_LIMIT the
## wait gives up and says so.
func _overdue(since: int, what: String, missing: int) -> bool:
	if Time.get_ticks_msec() - since < WAIT_LIMIT_MS:
		return false
	push_error("%s: %d %s paint jobs still not in after %d s; going on without them" % [
		_name, missing, what, WAIT_LIMIT_MS / 1000])
	return true


func busy() -> bool:
	return _left > 0


## The urgent jobs are not all in yet.
func waiting() -> bool:
	return _wanted > 0


## On the main thread, from `lay`: one more job, painted as soon as a painter is free.
func then(job: Variant) -> void:
	_left += 1
	if _laying_urgent:
		_wanted += 1
	_token += 1
	_tasks[_token] = WorkerThreadPool.add_task(_follow.bind(job, _laying_urgent, _token), true, _name)


## Lays in what the painters have finished since the last call (main thread); a patient
## queue, as much of it as fits in SHARE_USEC, the rest on the next call.
func lay_in() -> void:
	_lay_in(patient)


func _lay_in(share: bool) -> void:
	var until := Time.get_ticks_usec() + SHARE_USEC
	if _next >= _taken.size():
		_lock.lock()
		_taken = _done
		_done = []
		_lock.unlock()
		_next = 0
	while _next < _taken.size():
		var entry: Array = _taken[_next]
		_taken[_next] = null
		_next += 1
		_left -= 1
		if entry[2]:
			_wanted -= 1
		if entry[3] >= 0:
			WorkerThreadPool.wait_for_task_completion(_tasks[entry[3]])
			_tasks.erase(entry[3])
		else:
			_group_left -= 1
		_laying_urgent = entry[2]
		_lay.call(entry[0], entry[1], not entry[2])
		if share and Time.get_ticks_usec() >= until:
			break
	_laying_urgent = false
	_advance()


## Leaving: the painters drop what is left; returns once none of them runs.
func stop() -> void:
	_stop = true
	if _group >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1
	for task: int in _tasks.values():
		WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()
	_taken = []
	_next = 0
	_left = 0
	_wanted = 0


## The urgent group done: the rest starts.
func _advance() -> void:
	if _group >= 0 and _group_left == 0:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1
	if _group < 0 and _wanted == 0 and not _later_started:
		_later_started = true
		_run(_later, false)
		_later = []


func _run(jobs: Array, urgent: bool) -> void:
	if jobs.is_empty():
		return
	_group_jobs = jobs
	_group_urgent = urgent
	_group_left = jobs.size()
	var painters := maxi(threads / PATIENT_PAINTERS, 1) if patient else threads
	_group = WorkerThreadPool.add_group_task(_paint_group, jobs.size(), painters, not patient, _name)


func _paint_group(index: int) -> void:
	if _stop:
		return
	var job: Variant = _group_jobs[index]
	var result: Variant = _paint.call(job)
	_lock.lock()
	_done.append([job, result, _group_urgent, -1])
	_lock.unlock()


func _follow(job: Variant, urgent: bool, token: int) -> void:
	if _stop:
		return
	var result: Variant = _paint.call(job)
	_lock.lock()
	_done.append([job, result, urgent, token])
	_lock.unlock()
