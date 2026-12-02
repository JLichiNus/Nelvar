shader_type canvas_item;
render_mode unshaded;

// A reality tearing, over the whole screen (rifts.gd): a violet dark closing in from the
// corners, beating with the meter, and thin violet streaks rising from the ground
// everywhere — the reality coming loose — fixed to the world, in its art pixels.

uniform float amount = 0.0;
uniform float beat = 0.0;
// Screen pixels per world art pixel; the art pixel at the screen's top left corner.
uniform float pixel = 4.0;
uniform vec2 world = vec2(0.0);
// 0..1: how many streaks rise.
uniform float streaks = 0.0;
uniform float time = 0.0;

const vec3 DARK = vec3(0.07, 0.03, 0.14);
const vec3 GLARE = vec3(0.45, 0.26, 0.85);
const vec3 STREAK = vec3(0.72, 0.56, 1.0);
const vec3 HEAD = vec3(0.95, 0.9, 1.0);

#include "res://locations/shared/pixel_noise.gdshaderinc"

void fragment() {
	vec2 screen = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 cell = floor(SCREEN_UV * screen / pixel) + world;
	vec2 d = (SCREEN_UV - 0.5) * vec2(1.25, 1.0);
	float edge = smoothstep(0.32, 0.78, length(d) + (value_noise(cell * 0.08) - 0.5) * 0.06);
	float strength = edge * amount * (0.65 + 0.35 * beat);
	float stepped = floor(strength * 5.0 + bayer(cell) / 16.0) / 5.0;
	vec4 color = vec4(mix(DARK, GLARE, beat * edge * 0.35), clamp(stepped, 0.0, 1.0) * 0.75);

	// Streaks: a column of the world in a few carries one, rising at its own speed.
	float column = hash12(vec2(cell.x, 7.0));
	if (column < streaks * 0.16) {
		float speed = mix(9.0, 26.0, hash12(vec2(cell.x, 3.0)));
		float period = mix(26.0, 60.0, hash12(vec2(cell.x, 5.0)));
		float length = mix(3.0, 8.0, hash12(vec2(cell.x, 11.0)));
		float run = fract((cell.y + time * speed) / period + column * 13.0) * period;
		if (run < length) {
			float k = run / length;
			vec3 c = k < 0.2 ? HEAD : STREAK;
			color = vec4(mix(color.rgb, c, 0.85), max(color.a, (1.0 - k) * 0.8 * min(streaks * 2.0, 1.0)));
		}
	}
	COLOR = color;
}
