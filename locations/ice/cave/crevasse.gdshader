shader_type canvas_item;
render_mode unshaded;

// The crevasse the cave drops the Wanderer into (cave_expulsion.gd), looked down into: two walls
// of blue ice close by on either side, layered, with ledges and the Void's violet veins, going
// down into the dark; the dark turns violet at the end. Clear where the floor is still seen
// (crevasse_floor.gdshader under it), save for the cracks round the Wanderer's feet and the
// broken lip.
//
// The eye hangs `height` over the Wanderer and goes down with them: each pixel's ray is followed
// down until it meets a wall. Drawn in a view of its own, a fragment per art pixel.

// The view and the Wanderer's feet in it, art pixels.
uniform vec2 size = vec2(320.0, 180.0);
uniform vec2 center = vec2(160.0, 90.0);
// How high the eye is over the Wanderer, and how far they have fallen, art pixels.
uniform float height = 100.0;
uniform float drop = 0.0;
// How far the eye looks from the south, as the game does; 0: straight down.
uniform float tilt = 0.5;
// 0..1: the cracks round their feet before it opens.
uniform float shatter = 0.0;
// 0..1: the Void in the walls, and at the bottom.
uniform float veins = 0.0;
uniform float deep = 0.0;
uniform float time = 0.0;

#include "res://locations/ice/cave/crevasse_slot.gdshaderinc"
#include "res://locations/ice/common/ice_crack.gdshaderinc"

const vec3 ICE[9] = vec3[9](vec3(10.0, 18.0, 38.0) / 255.0, vec3(18.0, 32.0, 60.0) / 255.0,
	vec3(30.0, 52.0, 88.0) / 255.0, vec3(48.0, 80.0, 122.0) / 255.0, vec3(78.0, 124.0, 174.0) / 255.0,
	vec3(106.0, 156.0, 200.0) / 255.0, vec3(140.0, 190.0, 222.0) / 255.0, vec3(180.0, 220.0, 238.0) / 255.0,
	vec3(222.0, 242.0, 250.0) / 255.0);
const vec3 DARK = vec3(5.0, 8.0, 22.0) / 255.0;
const vec3 VOID_DEEP = vec3(0.11, 0.05, 0.24);
const vec3 VOID_DIM = vec3(0.34, 0.19, 0.62);
const vec3 VOID_GLOW = vec3(0.62, 0.38, 1.0);
const vec3 VOID_CORE = vec3(0.95, 0.9, 1.0);

// The nearest the eye looks, how far down it sees, and the steps there.
const float NEAR = 14.0;
const float FAR = 620.0;
const float PACE = 1.13;
const int STEPS = 32;
// A ledge of the walls is this deep.
const float LEDGE = 46.0;

// Where the ray through `q` is at `h` below the eye, over the floor's plan.
vec2 plan(vec2 q, float h) {
	return q * h / height - vec2(0.0, tilt * (h - height));
}

// How far inside the ice a point is, `z` under the floor (negative: in the open).
float in_ice(vec2 at, float z) {
	float s = dot(at, axis);
	// Down there it bends a little and its walls step in and out.
	float in_depth = smoothstep(10.0, 60.0, z);
	float bend = (value_noise(vec2(z * 0.011, salt + 5.0)) - 0.5) * 16.0 * in_depth;
	float off = dot(at, across) - split_line(s) - bend;
	float step_in = knot(floor(z / LEDGE + (off > 0.0 ? 0.5 : 0.0)), off > 0.0 ? 21.0 : 37.0) * 0.4 * gap * in_depth;
	return abs(off) - half_gap(s) + step_in;
}

vec3 ice(float level, vec2 pixel) {
	float t = clamp(level, 0.0, 0.9999) * 8.0;
	int i = int(t);
	if ((t - float(i)) * 16.0 > bayer(pixel) + 0.5) {
		i += 1;
	}
	return ICE[i];
}

// What the ray through `q` meets under the floor, which lies `floor_at` below the eye.
vec3 below(vec2 pixel, vec2 q, float floor_at) {
	float h = max(floor_at, NEAR);
	float before = h;
	bool hit = false;
	for (int i = 0; i < STEPS && h < FAR; i++) {
		if (in_ice(plan(q, h), h - floor_at) > 0.0) {
			hit = true;
			break;
		}
		before = h;
		h *= PACE;
	}
	vec3 bottom = mix(DARK, VOID_DEEP, deep);
	float smoulder = value_noise(q * 0.05 + vec2(time * 0.6, -time * 0.4)) + (bayer(pixel) / 16.0 - 0.5) * 0.2;
	if (deep * 1.1 + smoulder * 0.5 > 1.0) {
		bottom = VOID_DIM;
	}
	if (!hit) {
		return bottom;
	}
	for (int i = 0; i < 5; i++) {
		float middle = (before + h) * 0.5;
		if (in_ice(plan(q, middle), middle - floor_at) > 0.0) {
			h = middle;
		} else {
			before = middle;
		}
	}
	vec2 at = plan(q, h);
	float z = h - floor_at;
	float s = dot(at, axis);
	float side = dot(at, across) > split_line(s) ? 1.0 : -1.0;
	// Along the wall and down it: the look is fixed to the ice.
	vec2 on_wall = vec2(s + side * 400.0, z);
	float turned = clamp((split_line(s + 3.0) - split_line(s - 3.0)) * 0.09, -0.3, 0.3);
	float layer = floor((z + value_noise(vec2(on_wall.x * 0.05, 1.0)) * 26.0) / 13.0);
	// The day stays above: the deeper, the darker; the ice right by the eye is a dim blur.
	float day = mix(0.62, 0.36, smoothstep(0.0, 260.0, drop)) - 0.16 * smoothstep(70.0, 25.0, h) * smoothstep(60.0, 160.0, drop);
	float level = day - side * 0.07 + turned * 0.8
		+ (hash12(vec2(layer, side + 7.0)) - 0.5) * 0.16
		+ (value_noise(on_wall * vec2(0.22, 0.03)) - 0.5) * 0.24;
	// The top of a ledge catches the light, the wall under it is in its shade.
	float on_ledge = fract(z / LEDGE + (side > 0.0 ? 0.5 : 0.0)) * LEDGE;
	if (z > 30.0) {
		level += on_ledge < 3.0 ? 0.24 : (on_ledge > LEDGE - 9.0 ? -0.14 : 0.0);
	}
	float dim = smoothstep(40.0, FAR * 0.62, h);
	vec3 color = ice(level * (1.0 - dim * 0.95), pixel);
	// White cracks in the ice.
	if (abs(value_noise(on_wall * vec2(0.07, 0.035) + 30.0) - 0.5) < 0.006 && dim < 0.5) {
		color = ICE[drop > 120.0 ? 6 : 8];
	}
	if (veins > 0.0) {
		float here = value_noise(on_wall * vec2(0.021, 0.011) + 60.0) - 1.0 + veins * 0.85;
		vec2 bent = on_wall + (value_noise(on_wall * 0.1) - 0.5) * 14.0;
		float line = abs(value_noise(bent * vec2(0.05, 0.022) + 90.0) - 0.5);
		if (here > 0.0) {
			float broad = min(here * 0.2, 0.034);
			if (line < broad * 0.35) {
				color = mix(VOID_CORE, VOID_GLOW, dim);
			} else if (line < broad) {
				color = mix(VOID_GLOW, VOID_DIM, dim);
			} else if (line < broad * 2.4) {
				color = mix(color, VOID_DIM, 0.55);
			}
		}
	}
	// Into the dark at the bottom, by whole pixels.
	if (dim * 16.0 > bayer(pixel) + 4.5) {
		color = mix(color, bottom, smoothstep(0.25, 1.0, dim));
	}
	return color;
}

void fragment() {
	vec2 pixel = floor(UV * size);
	vec2 q = pixel + 0.5 - center;
	float floor_at = height - drop;
	vec2 at = plan(q, floor_at);
	float s = dot(at, axis);
	float open = half_gap(s);
	float out_of = in_ice(at, 0.0);
	if (floor_at <= 1.0 || (out_of < 0.0 && open > 0.0)) {
		COLOR = vec4(below(pixel, q, floor_at), 1.0);
	} else if (open > 0.0 && out_of < 1.3) {
		// The broken lip.
		COLOR = vec4(hash12(floor(at) + 3.0) < 0.75 ? ICE[8] : ICE[6], 1.0);
	} else if (shatter > 0.0 && on_crack(at, 38.0, shatter, vec2(salt, 4.0))) {
		COLOR = vec4(hash12(floor(at) + floor(time * 12.0)) < 0.3 ? VOID_GLOW : VOID_CORE, 1.0);
	} else {
		discard;
	}
}
