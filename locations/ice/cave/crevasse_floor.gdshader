shader_type canvas_item;
render_mode unshaded;

// The cave's floor parting over the crevasse (cave_expulsion.gd): the screen itself, its two
// halves pushed off the line it splits along, then rushing out past the edges as the eye goes
// down between them. The crevasse is drawn over it (crevasse.gdshader).

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
// The screen and the Wanderer's feet on it, and how much of it an art pixel is.
uniform vec2 screen = vec2(1280.0, 720.0);
uniform vec2 feet;
uniform float art = 4.0;
// How much nearer the floor is than it was, and how far up it has gone, art pixels.
uniform float zoom = 1.0;
uniform float rise = 0.0;
// 0..1: how dark it has got.
uniform float dark = 0.0;

#include "res://locations/ice/cave/crevasse_slot.gdshaderinc"

void fragment() {
	vec2 at = (UV * screen - feet) / art / zoom + vec2(0.0, rise);
	float s = dot(at, axis);
	float side = dot(at, across) > split_line(s) ? 1.0 : -1.0;
	vec2 was = at - across * side * half_gap(s);
	vec3 color = texture(screen_tex, (feet + was * art) / screen).rgb;
	COLOR = vec4(mix(color, vec3(0.03, 0.05, 0.13), dark), 1.0);
}
