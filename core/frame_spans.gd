class_name NelvarFrameSpans
extends RefCounted
## What the frame log (core/frame_log.gd) is told by the game itself: how long a known heavy
## piece of work took in this frame (spent()) and what happened in it (note()). Costs nothing
## while no log is kept. Names no autoload, so any class may use it.
##
## Usage, on any thread (only the main thread's time is counted):
##   var since := Time.get_ticks_usec()
##   ...
##   NelvarFrameSpans.spent(&"spawn", since)

## A frame log is being kept.
static var on := false
## This frame's: name -> microseconds; the notes.
static var _spent := {}
static var _notes: Array[String] = []


static func spent(what: StringName, since_usec: int) -> void:
	if not on or OS.get_thread_caller_id() != OS.get_main_thread_id():
		return
	_spent[what] = int(_spent.get(what, 0)) + Time.get_ticks_usec() - since_usec


static func note(text: String) -> void:
	if not on or OS.get_thread_caller_id() != OS.get_main_thread_id():
		return
	_notes.append(text)


## The frame is over: [spent, notes], and the next one starts empty.
static func take() -> Array:
	var taken := [_spent, _notes]
	_spent = {}
	_notes = []
	return taken
