extends Node
## Autoload (GameMode): whether the run being played is standard or modified. Nothing is
## kept between launches.
##
## The mode is chosen from the Wanderer choice on: there and during the run the console's
## `/modified` turns it modified, which opens every command, the start's own commands
## (where and with what seed the run starts), the debug keys and the settings' «Разработчик»
## category. Alt+F12 does the same from anywhere, the main menu included (DevConsole). A
## modified run counts nothing: no achievement, unlock or record is kept for it (counts()).
## Once modified, it stays so until the main menu: closing the Wanderer choice or going back
## to the menu (GameFlow) makes it standard again. A run started again without the menu (the
## summary's «Ещё раз», /restart) keeps it. With the setting «Всегда разработчик»
## (GameSettings.always_developer) it is modified from the launch on, the menu included.

## The mode changed: modified, or standard again in the main menu.
signal modified_changed(modified: bool)

var modified := false


func _ready() -> void:
	GameSettings.game_changed.connect(_follow_setting)
	_follow_setting()


func _follow_setting() -> void:
	if GameSettings.always_developer:
		set_modified()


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


## The main menu: standard again, unless the player is always a developer. Only GameFlow and
## the main menu call it.
func reset() -> void:
	if not modified or GameSettings.always_developer:
		return
	modified = false
	modified_changed.emit(false)
