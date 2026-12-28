class_name NelvarSoundLoop
extends RefCounted
## A sound file as a seamless loop, all of it.


## A copy of `stream` that loops from its first sample to its last.
static func of(stream: AudioStreamWAV) -> AudioStreamWAV:
	var loop := stream.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	# In samples: the data itself is packed (QOA), its size says nothing of them.
	loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
	return loop
