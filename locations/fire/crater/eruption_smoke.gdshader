shader_type canvas_item;
render_mode unshaded;

// The black smoke the Wanderer is thrown through (crater_expulsion.gd), over the whole
// screen: billows of it swell up all along the wall of lava till they cover everything, rushing
// down past the Wanderer. Lit red from below by the eruption; as that falls behind, the
// Void's cracks show in it. Flat tones, drawn in a view of its own, a fragment per art pixel.

// The screen, in art pixels.
uniform vec2 size = vec2(320.0, 180.0);
// Where the Wanderer stood, art pixels from the left: it is highest there.
uniform float source = 160.0;
// 0..1: how much of the screen it covers; 1: all of it.
uniform float cover = 0.0;
// How far it has rushed down, art pixels.
uniform float scroll = 0.0;
// 0..1: the eruption's light from below.
uniform float heat = 1.0;
// 0..1: the Void showing in it.
uniform float veins = 0.0;
uniform float time = 0.0;

const vec3 SMOKE[5] = vec3[5](vec3(13.0, 9.0, 14.0) / 255.0, vec3(23.0, 17.0, 22.0) / 255.0,
	vec3(36.0, 27.0, 32.0) / 255.0, vec3(53.0, 41.0, 45.0) / 255.0, vec3(74.0, 59.0, 60.0) / 255.0);
const vec3 GLOW[3] = vec3[3](vec3(92.0, 28.0, 24.0) / 255.0, vec3(160.0, 46.0, 26.0) / 255.0,
	vec3(222.0, 92.0, 38.0) / 255.0);
const vec3 VOID_DIM = vec3(0.30, 0.17, 0.52);
const vec3 VOID_GLOW = vec3(0.62, 0.38, 1.0);
const vec3 VOID_CORE = vec3(0.95, 0.9, 1.0);

// How much it falls off to the sides: 0 is a level front, 1 a round one.
const float WIDE = 0.4;

#include "res://locations/shared/pixel_noise.gdshaderinc"

// How far the smoke has got past a point of the screen: over 0 it is there.
float front(vec2 at) {
	vec2 from = vec2(source, size.y * 1.1);
	vec2 far = vec2(max(source, size.x - source) * WIDE, size.y * 1.1);
	return cover * 1.35 - length((at - from) * vec2(WIDE, 1.0)) / length(far);
}

// The billow on top at `p`, in cells of `cell` art pixels rushing at `pace` of the scroll:
// its normal (xy) and how high it stands (z), 0 where there is none.
vec3 billow(vec2 p, float cell, float pace, float seed) {
	float run = floor(scroll * pace);
	vec2 q = vec2(p.x, p.y - run) / cell;
	vec2 i = floor(q);
	vec3 best = vec3(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = i + vec2(float(x), float(y));
			vec3 h = hash32(o + seed);
			vec2 middle = o + 0.2 + h.xy * 0.6;
			vec2 on_screen = middle * cell + vec2(0.0, run);
			float r = (0.62 + 0.36 * h.z) * smoothstep(0.0, 0.22, front(on_screen));
			vec2 d = q - middle;
			float inside = r * r - dot(d, d);
			if (inside > 0.0) {
				float height = sqrt(inside) + h.z * 0.35;
				if (height > best.z) {
					best = vec3(d / r, height);
				}
			}
		}
	}
	return best;
}

// How far a point is from the crack between two plates, in plates.
float crack(vec2 q) {
	vec2 i = floor(q);
	float near = 8.0;
	float next = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = i + vec2(float(x), float(y));
			vec2 d = o + 0.1 + hash32(o + 71.0).xy * 0.8 - q;
			float far = dot(d, d);
			if (far < near) {
				next = near;
				near = far;
			} else {
				next = min(next, far);
			}
		}
	}
	return sqrt(next) - sqrt(near);
}

void fragment() {
	vec2 p = floor(UV * size);
	// The edges of the billows are ragged.
	vec2 rough = p + (vec2(value_noise((p - vec2(0.0, scroll)) * 0.19), value_noise((p - vec2(9.0, scroll)) * 0.19)) - 0.5) * 7.0;
	vec3 b = billow(rough, 30.0, 1.0, 11.0);
	float dim = 0.0;
	if (b.z <= 0.0) {
		b = billow(rough, 46.0, 0.6, 47.0);
		dim = 0.24;
	}
	vec3 color;
	if (b.z > 0.0) {
		float light = 0.42 + dot(b.xy, vec2(0.28, -0.42)) - dim + (bayer(p) / 16.0 - 0.5) * 0.12;
		color = SMOKE[int(clamp(light, 0.0, 0.999) * 5.0)];
		// The fire underneath, on the billows' undersides.
		float low = p.y / size.y;
		float fire = heat * (b.y * 0.9 + low * 0.9 - 0.62) + (bayer(p) / 16.0 - 0.5) * 0.12;
		if (fire > 0.08) {
			color = GLOW[int(clamp(fire * 1.7, 0.0, 0.999) * 3.0)];
		}
	} else if (front(p) > 0.3) {
		color = SMOKE[0];
	} else {
		discard;
	}
	if (veins > 0.0) {
		vec2 q = vec2(p.x, p.y - floor(scroll * 0.6));
		// Jagged cracks between big plates, in patches that flicker.
		float here = value_noise(q * 0.028 + 60.0) + (value_noise(vec2(time * 7.0, 2.0)) - 0.5) * 0.12;
		float open = here - 1.0 + veins * 0.62;
		if (open > 0.0) {
			vec2 bent = q + (vec2(value_noise(q * 0.21), value_noise(q * 0.21 + 33.0)) - 0.5) * 9.0;
			// They taper out to the edges of the patch.
			float line = crack(bent / 40.0) / min(open * 5.0, 1.0);
			if (line < 0.022) {
				color = VOID_CORE;
			} else if (line < 0.055) {
				color = VOID_GLOW;
			} else if (line < 0.11) {
				color = mix(color, VOID_DIM, 0.75);
			}
		}
	}
	COLOR = vec4(color, 1.0);
}
