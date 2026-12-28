class_name NelvarPaintQueue
extends RefCounted
## A map's art painted on worker threads while it loads, and on after. The jobs the first
## frame needs (urgent ones: the floor's maps, and whatever lies within `reach` of the start)
## are painted first, with nothing else beside them: GDScript threads slow each other down,
## so the rest waits. Then the rest, nearest to the player first, while the game runs: by
## few painters of low priority, or they would take the cores from the game.
##
## Usage: add() and add_at() every job, start(), wait() in _ready(); lay_in() every frame;
## stop() when the map is left. `paint` (job) -> result runs on the painters, `lay` (job,
## result, late) on the main thread as the results come in (late: the first frame is out, so
## the art should fade in). A job laid in may queue another with then() (a big picture's
## finishing once its bands are in): it counts as urgent if the job that queued it did.

## How long wait() and finish() wait for the jobs before giving up.
const WAIT_LIMIT_MS := 60000

## Painters: one a physical core, more slow each other down.
static var threads := clampi(OS.get_processor_count() >> 1, 2, 12)
## Beside a game being played (the late jobs, and all of a map made ahead:
## NelvarLocation.paint_queue()) this share of the painters works, and what they finish is
## laid in SHARE_USEC a frame at most.
const LATE_PAINTERS := 3
const SHARE_USEC := 2000
## A map is being made ahead beside the one played (GameFlow.foresee()): split() takes the
## few painters too. Off as soon as nobody plays any more (the screen covered).
static var beside_game := false
## The late jobs are put in order again once the player is this far from where they last were.
const RESORT_DISTANCE := 150.0

## A map's made ahead: nothing is waited for but the jobs marked urgent,
## the rest is painted while the game runs, all of it out of the game's way.
var patient := false

var _paint: Callable
var _lay: Callable
var _name: String
## Until start(): the urgent jobs, and [job, area, margin] of those with a place.
var _urgent: Array = []
var _placed: Array = []
## The late jobs and their places, fixed once start() is over.
var _late: Array = []
var _late_areas: Array[Rect2] = []
var _late_margins := PackedFloat32Array()
var _late_started := false
## Under _lock: the late jobs in the order they are painted, (distance, index) each, how far
## the painters are in it, which jobs are taken; the late follow-ups, painted before them.
var _order := PackedVector2Array()
var _order_next := 0
var _claimed := PackedByteArray()
var _late_follow_ups: Array = []
## Under _lock: the late painters at work, and the ids of their tasks not cleared yet.
var _late_painters := 0
var _late_tasks: Array[int] = []
## Where the late jobs were last put in order from.
var _from := Vector2.ZERO
## finish(): nobody plays, all the painters work on the late jobs.
var _finishing := false
## The group task running (the urgent jobs) and its jobs (fixed while it runs).
var _group := -1
var _group_jobs: Array = []
var _group_left := 0
## Urgent follow-ups running: token -> task id.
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


## A job the first frame needs.
func add(job: Variant) -> void:
	_urgent.append(job)


## A job seen at `area` and up to `margin` round it: the nearest are painted first.
func add_at(job: Variant, area: Rect2, margin := 0.0) -> void:
	_placed.append([job, area, margin])


## Starts painting the urgent jobs and those within `reach` of `from`, the start.
func start(reach := 0.0, from := Vector2.ZERO) -> void:
	_from = from
	var near: Array = []
	for i in _placed.size():
		var entry: Array = _placed[i]
		var distance := _distance(entry[1], entry[2], from)
		if distance < reach and not patient:
			near.append([distance, i])
		else:
			_late.append(entry[0])
			_late_areas.append(entry[1])
			_late_margins.append(entry[2])
	near.sort()
	var now := _urgent
	for entry: Array in near:
		now.append(_placed[entry[1]][0])
	_urgent = []
	_placed = []
	_claimed.resize(_late.size())
	_sort_late()
	_left = now.size() + _late.size()
	_wanted = now.size()
	if not now.is_empty():
		_group_jobs = now
		_group_left = now.size()
		_group = WorkerThreadPool.add_group_task(_paint_urgent, now.size(),
			_few_painters() if patient else threads, not patient, _name)
	_advance()


## How far `point` is from a job's place (0 in it).
static func _distance(area: Rect2, margin: float, point: Vector2) -> float:
	return maxf(point.distance_to(point.clamp(area.position, area.end)) - margin, 0.0)


## `work` (index) for every index below `count`, shared out among the painters; returns when
## all is done. For the long sums of a map (its walls, its fields), on the main thread behind
## the curtain or on a thread of their own: beside a game (beside_game) the few painters work,
## or they would take the cores from it.
static func split(work: Callable, count: int, title: String) -> void:
	if count <= 0:
		return
	var group := WorkerThreadPool.add_group_task(work, count, _few_painters() if beside_game else threads, true, title)
	WorkerThreadPool.wait_for_group_task_completion(group)


static func _few_painters() -> int:
	return maxi(threads / LATE_PAINTERS, 1)


## The late jobs not taken yet, the nearest to _from first.
func _sort_late() -> void:
	_lock.lock()
	var claimed := _claimed.duplicate()
	_lock.unlock()
	var order := PackedVector2Array()
	for i in _late.size():
		if claimed[i] == 0:
			order.append(Vector2(_distance(_late_areas[i], _late_margins[i], _from), i))
	order.sort()
	_lock.lock()
	_order = order
	_order_next = 0
	_lock.unlock()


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
	_finishing = true
	if _late_started:
		_start_late_painters()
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
	if not _laying_urgent:
		_lock.lock()
		_late_follow_ups.append(job)
		_lock.unlock()
		_start_late_painters()
		return
	_wanted += 1
	_token += 1
	_tasks[_token] = WorkerThreadPool.add_task(_follow.bind(job, _token), true, _name)


## Lays in what the painters have finished since the last call (main thread), as much of it
## as fits in SHARE_USEC, the rest on the next call. `from`: where the player is now, what is
## near them is painted next (not given: the order stays). `seen`: the map is on screen, so
## what comes late may fade in; on a map made ahead it is simply there.
func lay_in(from := Vector2.INF, seen := true) -> void:
	if from.is_finite() and from.distance_squared_to(_from) > RESORT_DISTANCE * RESORT_DISTANCE:
		_from = from
		_sort_late()
	_lay_in(true, seen)


func _lay_in(share: bool, seen := true) -> void:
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
		elif entry[2]:
			_group_left -= 1
		_laying_urgent = entry[2]
		_lay.call(entry[0], entry[1], seen and not entry[2])
		if share and Time.get_ticks_usec() >= until:
			break
	NelvarFrameSpans.spent(&"art laid in", until - SHARE_USEC)
	_laying_urgent = false
	_advance()


## Leaving: the painters drop what is left; returns once none of them runs.
func stop() -> void:
	# Under the lock: no late painter goes on to another task after this.
	_lock.lock()
	_stop = true
	var late_tasks := _late_tasks
	_late_tasks = []
	_lock.unlock()
	if _group >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1
	for task: int in _tasks.values():
		WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()
	for task in late_tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_taken = []
	_next = 0
	_left = 0
	_wanted = 0


## The urgent jobs done: the rest starts. The late painters' finished tasks are cleared.
func _advance() -> void:
	if _group >= 0 and _group_left == 0:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1
	if _group < 0 and _wanted == 0 and not _late_started:
		_late_started = true
		_start_late_painters()
	_lock.lock()
	for i in range(_late_tasks.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_late_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_late_tasks[i])
			_late_tasks.remove_at(i)
	_lock.unlock()


## As many late painters as there should be and there are jobs for.
func _start_late_painters() -> void:
	_lock.lock()
	var jobs := _order.size() - _order_next + _late_follow_ups.size()
	var wanted := mini(threads if _finishing else _few_painters(), _late_painters + jobs)
	while _late_painters < wanted and not _stop:
		_late_painters += 1
		_late_tasks.append(WorkerThreadPool.add_task(_paint_late, _finishing, _name))
	_lock.unlock()


## One late job, then a new task for the next one: the engine runs few tasks of low priority
## at once, in turn, and the enemies' and mini-bosses' art painted ahead waits for its turn
## among them.
func _paint_late() -> void:
	_lock.lock()
	var job: Variant = null if _stop else _take_late()
	if job == null:
		_late_painters -= 1
		_lock.unlock()
		return
	_lock.unlock()
	var result: Variant = _paint.call(job)
	_lock.lock()
	_done.append([job, result, false, -1])
	if _stop:
		_late_painters -= 1
	else:
		_late_tasks.append(WorkerThreadPool.add_task(_paint_late, _finishing, _name))
	_lock.unlock()


## The next late job, null when none is left (under _lock).
func _take_late() -> Variant:
	if not _late_follow_ups.is_empty():
		return _late_follow_ups.pop_front()
	while _order_next < _order.size():
		var index := int(_order[_order_next].y)
		_order_next += 1
		if _claimed[index] == 0:
			_claimed[index] = 1
			return _late[index]
	return null


func _paint_urgent(index: int) -> void:
	if _stop:
		return
	var job: Variant = _group_jobs[index]
	var result: Variant = _paint.call(job)
	_lock.lock()
	_done.append([job, result, true, -1])
	_lock.unlock()


func _follow(job: Variant, token: int) -> void:
	if _stop:
		return
	var result: Variant = _paint.call(job)
	_lock.lock()
	_done.append([job, result, true, token])
	_lock.unlock()
