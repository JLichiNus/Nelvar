shader_type canvas_item;
render_mode unshaded;

// One rift of a tearing reality (rift.gd): a jagged tear in the ground, the Void behind it.
// Thin cracks run on past its tips; its lip is dark and broken, its inner edge burns cold
// violet, light spills onto the ground round it. Inside, the Void drifts far below — it
// moves slower than the world (`deep`), so the rift looks bottomless — and as the
// Rejection nears (`dread`) an eye opens in it and watches the Wanderer.
//
// Drawn in world art pixels on a square `extent` art pixels across, the rift at its middle,
// along `axis`.

uniform float extent = 64.0;
// Half its length and its widest half-width, art pixels; how far the cracks run on.
uniform float half_length = 10.0;
uniform float half_width = 0.0;
uniform float crack = 6.0;
uniform vec2 axis = vec2(1.0, 0.0);
uniform float salt = 0.0;
uniform float time = 0.0;
// The Void's art pixel under the rift's middle: the rift's place less most of the camera's.
uniform vec2 deep = vec2(0.0);
// 0..1: the beat of the tearing reality (the meter beats with it).
uniform float beat = 0.0;
// 0..1: how near the Rejection is; an eye opens past a half.
uniform float dread = 0.0;
// The Wanderer's direction from the rift, for the eye.
uniform vec2 look = vec2(0.0, 1.0);

const vec3 RIM = vec3(0.89, 0.83, 1.0);
const vec3 BURN = vec3(0.55, 0.36, 0.94);
const vec4 LIP = vec4(0.05, 0.02, 0.09, 0.96);
const vec3 SPILL = vec3(0.6, 0.42, 1.0);
const vec3 CRACK_LIGHT = vec3(0.72, 0.56, 1.0);
const vec3 VIOLET[5] = vec3[5](
	vec3(5.0, 3.0, 12.0) / 255.0, vec3(16.0, 10.0, 34.0) / 255.0, vec3(30.0, 18.0, 62.0) / 255.0,
	vec3(48.0, 30.0, 96.0) / 255.0, vec3(74.0, 48.0, 138.0) / 255.0
);
const vec3 EYE_GLOW = vec3(150.0, 90.0, 255.0) / 255.0;

#include "res://locations/shared/pixel_noise.gdshaderinc"

vec3 void_ramp(float level, vec2 cell) {
	float t = clamp(level, 0.0, 0.9999) * 4.0;
	int i = int(t);
	if ((t - float(i)) * 16.0 > bayer(cell) + 0.5) {
		i += 1;
	}
	return VIOLET[min(i, 4)];
}

// The tear's half-width at `u` along it, on the side `side` (±1): a lens with a jagged rim.
float profile(float u, float side) {
	float along = clamp(u / half_length, -1.0, 1.0);
	float lens = half_width * pow(max(1.0 - along * along, 0.0), 0.55);
	float jag = (value_noise(vec2(u * 0.55, salt + side * 7.3)) - 0.5) * 2.6;
	return lens + jag * clamp(half_width / 3.0, 0.0, 1.0);
}

// The Void seen through the rift at art pixel `cell`.
vec3 the_void(vec2 cell, vec2 local) {
	vec2 p = cell + deep;
	float t = time;
	vec2 warp = vec2(fbm(p / 22.0 + vec2(t * 0.05, 0.0)), fbm(p / 22.0 + vec2(5.2, -t * 0.04)));
	float n = fbm(p / 13.0 + warp * 1.4);
	vec3 color = void_ramp(pow(n, 1.5) * 1.6 + beat * 0.08, cell);
	// Folds of cold light.
	float fold = fbm(p / 9.0 - warp * 2.0 + 3.0);
	if (abs(fold - 0.5) < 0.018) {
		color = mix(color, BURN, 0.45);
	}
	// Stars, breathing.
	float star = hash12(floor(p) * 1.37 + 0.5);
	if (star > 0.982) {
		float twinkle = 0.5 + 0.5 * sin(t * (0.8 + hash12(floor(p) + 3.3) * 1.6) + star * 40.0);
		color = mix(color, vec3(0.75, 0.68, 0.98), 0.3 + 0.6 * twinkle);
	}
	// The eye: in the middle of the rift, looking at the Wanderer.
	float open = clamp(dread * 2.0 - 1.0, 0.0, 1.0);
	if (open > 0.0 && half_width > 2.5) {
		float width = min(half_width * 1.25, half_length * 0.6);
		vec2 q = vec2(dot(local, axis), dot(local, vec2(-axis.y, axis.x)));
		float x = q.x / width;
		if (abs(x) < 1.0) {
			float blink = smoothstep(0.46, 0.5, abs(fract(t / 5.5 + salt * 0.13) - 0.5));
			float lid = width * 0.5 * open * (1.0 - blink) * (1.0 - x * x);
			if (abs(q.y) < lid) {
				vec2 pupil = vec2(dot(look, axis), dot(look, vec2(-axis.y, axis.x))) * width * 0.32;
				float iris = length(q - pupil);
				if (iris < width * 0.16) {
					color = vec3(0.0);
				} else if (iris < width * 0.34) {
					color = mix(EYE_GLOW, color, 0.2);
				} else {
					color = mix(color, vec3(0.74, 0.69, 0.82), 0.75);
				}
			} else if (abs(abs(q.y) - lid) < 0.7 && lid > 0.6) {
				color = mix(color, EYE_GLOW, 0.55);
			}
		}
	}
	return color;
}

void fragment() {
	vec2 cell = floor((UV - 0.5) * extent);
	vec2 local = cell + 0.5;
	float u = dot(local, axis);
	float v = dot(local, vec2(-axis.y, axis.x));
	float side = v < 0.0 ? -1.0 : 1.0;
	// Across: how far outside the tear (negative inside), art pixels.
	float d = abs(v) - profile(u, side);
	if (abs(u) > half_length) {
		d = max(d, abs(u) - half_length);
	}
	vec4 color = vec4(0.0);
	if (half_width > 0.2 && d < 0.0) {
		if (d > -1.0) {
			color = vec4(mix(RIM, vec3(1.0), beat * 0.3), 1.0);
		} else if (d > -2.0) {
			color = vec4(mix(BURN, RIM, beat * 0.25), 1.0);
		} else {
			color = vec4(the_void(cell, local), 1.0);
			// Just under the rim the Void is darker: the depth of the tear.
			if (d > -3.0) {
				color.rgb *= 0.55;
			}
		}
	} else {
		// The cracks running on past the tips, faint at their ends.
		float tip = abs(u) - half_length * 0.55;
		float reach = half_length * 0.45 + crack;
		if (tip > 0.0 && tip < reach) {
			float path = (value_noise(vec2(u * 0.32, salt + 3.0)) - 0.5) * 3.2 * clamp(tip / 4.0, 0.0, 1.0)
				+ (value_noise(vec2(u * 1.3, salt + 9.0)) - 0.5) * 0.9;
			if (abs(v - path) < 0.5) {
				float fade = 1.0 - tip / reach;
				if (fade * 16.0 > bayer(cell) * 0.6 + 0.5) {
					color = vec4(mix(CRACK_LIGHT, RIM, beat * 0.4), 0.95);
				}
			}
		}
		if (color.a == 0.0 && half_width > 0.2) {
			if (d < 1.0) {
				color = LIP;
			} else if (d < 2.0 && hash12(cell + salt) > 0.55) {
				// Chips broken off the lip.
				color = LIP;
			} else if (d < 6.0) {
				// Light spilling onto the ground, beating.
				float spill = (1.0 - (d - 1.0) / 5.0) * (0.4 + 0.6 * beat) * min(half_width / 3.0, 1.0);
				if (spill * 16.0 > bayer(cell) * 1.4 + 2.0) {
					color = vec4(SPILL, 0.34);
				}
			}
		}
	}
	COLOR = color;
}
