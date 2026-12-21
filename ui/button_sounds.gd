class_name NelvarButtonSounds
extends RefCounted
## Hover and click sounds for every button under a node (the main menu, the pause menu),
## and for the buttons added under it later: each node's child_entered_tree is watched,
## not the whole tree's node_added. The menu keeps the object while it lives.

## The menus' hover and click sit under the game's own sounds.
const VOLUME_DB := -6.0

var _hover: AudioStreamPlayer
var _click: AudioStreamPlayer


func _init(hover: AudioStreamPlayer, click: AudioStreamPlayer) -> void:
	_hover = hover
	_click = click


## A UI sound player under `parent`, on the SFX bus.
static func make_player(parent: Node, stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = &"SFX"
	player.volume_db = VOLUME_DB
	player.max_polyphony = 4
	parent.add_child(player)
	return player


func watch(node: Node) -> void:
	if node is BaseButton and not node.has_meta(&"button_sounds"):
		node.set_meta(&"button_sounds", true)
		node.mouse_entered.connect(_on_hovered.bind(node))
		node.pressed.connect(_click.play)
	if not node.child_entered_tree.is_connected(watch):
		node.child_entered_tree.connect(watch)
	for child in node.get_children():
		watch(child)


func _on_hovered(button: BaseButton) -> void:
	if not button.disabled and button.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		_hover.play()
