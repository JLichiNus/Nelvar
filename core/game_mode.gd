extends Node
## Autoload (GameMode): whether the run being played is standard or modified. Nothing is
## kept between launches.
##
## The mode is chosen from the Wanderer choice on: there and during the run the console's
## `/modified` turns it modified, which opens every command, the start's own commands
## (where and with what seed the run starts) and the debug keys. A modified run counts
## nothing: no achievement, unlock or record is kept for it (counts()). Once modified, it
## stays so until the main menu: closing the Wanderer choice or going back to the menu
## (GameFlow) makes it standard again. A run started again without the menu (the
## summary's «Ещё раз», /restart) keeps it.

## The mode changed: modified, or standard again in the main menu.
signal modified_changed(modified: bool)

var modified := false


## Whether the run's progress is kept: achievements, unlocks, records. Everything that
## records progress asks here first; a modified run records nothing.
func counts() -> bool:
	return not modified


## The run is modified until the main menu. Nothing if it is already.
func set_modified() -> void:
	if modified:
		return
	modified = true
	modified_changed.emit(true)


## The main menu: standard again. Only GameFlow and the main menu call it.
func reset() -> void:
	if not modified:
		return
	modified = false
	modified_changed.emit(false)
