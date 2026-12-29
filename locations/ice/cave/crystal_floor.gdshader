shader_type canvas_item;
render_mode unshaded;

// The cave as the crystal freezes it (cave_expulsion.gd): the screen itself, rime spreading over
// all of it from the Wanderer, then the Void's cracks, then plates of it breaking off, sinking
// away smaller and darker, the Void under them. By whole art pixels, none of them bigger than
// the map's own.

// The plates (crystal_plates.gdshader), a texel per art pixel, and the feet in them.
uniform sampler2D plates : filter_nearest, repeat_disable;
uniform vec2 center = vec2(170.0, 100.0);
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
// The screen and the Wanderer's feet on it, and how much of it an art pixel is.
uniform vec2 screen = vec2(1280.0, 720.0);
uniform vec2 feet;
uniform float art = 4.0;
// How far the rime has got, and the cracks, art pixels.
uniform float frost = 0.0;
uniform float run = 0.0;
// 0..1: the light gone from all but the crystal.
uniform float dusk = 0.0;
// Seconds since it broke; negative: whole.
uniform float broken = -1.0;
// How fast the break runs out, art pixels a second.
uniform float spread = 600.0;
uniform float salt = 0.0;
uniform float time = 0.0;

#include "res://locations/shared/pixel_noise.gdshaderinc"

const vec3 VOID_DIM = vec3(0.34, 0.19, 0.62);
const vec3 VOID_GLOW = vec3(0.68, 0.46, 1.0);
const vec3 VOID_CORE = vec3(1.0, 0.95, 1.0);

const vec3 RIME[6] = vec3[6](vec3(18.0, 32.0, 60.0) / 255.0, vec3(48.0, 80.0, 122.0) / 255.0,
	vec3(78.0, 124.0, 174.0) / 255.0, vec3(106.0, 156.0, 200.0) / 255.0, vec3(140.0, 190.0, 222.0) / 255.0,
	vec3(190.0, 226.0, 242.0) / 255.0);
const vec3 WHITE = vec3(222.0, 242.0, 250.0) / 255.0;
const vec3 SIDE = vec3(78.0, 124.0, 174.0) / 255.0;
const vec3 DEEP = vec3(0.055, 0.03, 0.14);
const vec3 DEEPER = vec3(0.11, 0.05, 0.24);
// The same in crystal_plates.gdshader.
const float REACH = 160.0;
// A plate is gone in this long.
const float GONE = 0.62;
const float THICK = 4.0;

vec4 plate_map(vec2 at) {
	ivec2 most = textureSize(plates, 0) - 1;
	return texelFetch(plates, clamp(ivec2(floor(at + center)), ivec2(0), most), 0);
}

// The map at `at` (art pixels from the feet), rimed.
vec3 cave(vec2 at) {
	vec3 color = texture(screen_tex, (feet + at * art) / screen).rgb;
	vec2 plan = at * vec2(1.0, 1.5);
	float r = length(plan);
	// It reaches out in needles.
	vec2 way = plan / max(r, 1.0);
	float reach = frost * (0.72 + 0.36 * value_noise(way * 9.0 + salt)) + 9.0 * (value_noise(at * 0.35) - 0.5);
	float inside = reach - r;
	if (frost > 0.0 && inside > 0.0) {
		float light = dot(color, vec3(0.3, 0.5, 0.2));
		float level = 0.16 + light * 0.6 + (value_noise(vec2(dot(at, way) * 0.06, dot(at, vec2(-way.y, way.x)) * 0.5)) - 0.5) * 0.12;
		vec3 rime = RIME[int(clamp(level * 6.0 + (bayer(floor(at)) + 0.5) / 16.0 - 0.5, 0.0, 5.0))];
		color = inside < 2.0 ? WHITE : mix(color, rime, 0.78);
	}
	color *= mix(1.0, 0.58, dusk * smoothstep(40.0, 190.0, r));
	if (run > 0.0 && r < run) {
		// Broad and white by the crystal, a violet hair far off, uneven all along.
		float near = 1.0 - r / run;
		float broad = 0.013 + 0.05 * near * near * value_noise(at * 0.07 + salt);
		float line = plate_map(at).b * 0.25;
		if (line < broad) {
			color = near > 0.45 ? VOID_CORE : VOID_GLOW;
		} else if (line < broad + 0.02 + 0.03 * near) {
			color = mix(color, VOID_DIM, 0.8);
		}
	}
	return color;
}

vec3 nothing(vec2 at) {
	float smoulder = value_noise(at * 0.035 + vec2(time * 0.3, -time * 0.2) + salt);
	return smoulder * 16.0 > bayer(floor(at)) * 0.5 + 6.0 ? DEEPER : DEEP;
}

// The plate at `at`, sunk as far as it is by now: rgb and whether there is any.
vec4 plate(vec2 at) {
	vec4 own = plate_map(at);
	vec2 way = (own.rg - 0.5) * REACH;
	vec2 site = at + way;
	float since = broken - length(site * vec2(1.0, 1.5)) / spread - 0.1 * own.a;
	if (since <= 0.0) {
		return vec4(cave(at), 1.0);
	}
	float sunk = clamp(since / GONE, 0.0, 1.0);
	float left = 1.0 - sunk * sqrt(sunk) * 0.9;
	vec2 was = floor(site - way / left) + 0.5;
	vec4 there = plate_map(was);
	if (sunk >= 1.0 || abs(there.a - own.a) > 0.002 || there.b < 0.12) {
		return vec4(0.0);
	}
	vec3 color = cave(was);
	// Into the dark by whole pixels.
	if (sunk * 20.0 > bayer(floor(at)) + 5.0) {
		color = mix(color, DEEPER, 0.7);
	}
	return vec4(mix(color, VOID_DIM, sunk * 0.6), 1.0);
}

void fragment() {
	vec2 at = floor((UV * screen - feet) / art) + 0.5;
	if (broken < 0.0) {
		COLOR = vec4(cave(at), 1.0);
	} else {
		vec4 color = plate(at);
		if (color.a == 0.0) {
			// The broken side of the plate over this pixel.
			vec4 over = plate(at - vec2(0.0, THICK));
			color.rgb = over.a > 0.0 ? mix(over.rgb, SIDE, 0.45) * 0.72 : nothing(at);
		}
		COLOR = vec4(color.rgb, 1.0);
	}
}
