class_name NelvarFrostboundSounds
extends Node
## Звуки Застывшего (frostbound.tscn, узел Voice; tools/gen_sfx.py): звон и хруст льда.
## Узел называется не Sounds: так NelvarPlayer ищет звуки Вихря.
##
## Удар клинком — свист, попадание — хрусткий щелчок (один на удар); Круговой разрез — свист
## по кругу; Скольжение — шипение льда. Кристаллы Скольжения, Ледяная гробница, заморозка и
## Раскол звучат в мире, там, где это случилось.

@onready var slash: AudioStreamPlayer = $Slash
@onready var slash_hit: AudioStreamPlayer = $SlashHit
@onready var spin: AudioStreamPlayer = $Spin
@onready var slide: AudioStreamPlayer = $Slide
