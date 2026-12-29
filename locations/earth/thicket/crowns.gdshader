shader_type canvas_item;
render_mode unshaded;

// The way up from the giant forest's floor (thicket_expulsion.gd), a fragment per art pixel:
// the gloom under the crowns with the giants' trunks in it comes down over the map, leaves whip
// past in layers, nearer ones faster, more and more light among them; then the crowns are below,
// a sea of treetops sinking away under the open sky, and the sky thickens to the Void's violet.
// Clear where the map is still seen: under the gloom's lower edge.

// The view, art pixels.
uniform vec2 size = vec2(320.0, 180.0);
// How high the eye has gone, art pixels; where the crowns begin to come down over the view and
// where it comes out over their tops.
uniform float rise = 0.0;
uniform float enter = 90.0;
uniform float leave = 520.0;
// 0..1: the sky turning into the Void, its light in the leaves.
uniform float deep = 0.0;
uniform float time = 0.0;
uniform float salt = 0.0;

#include "res://locations/shared/pixel_noise.gdshaderinc"

const vec3 GREEN[8] = vec3[8](vec3(10.0, 20.0, 18.0) / 255.0, vec3(18.0, 36.0, 26.0) / 255.0,
	vec3(30.0, 58.0, 32.0) / 255.0, vec3(48.0, 84.0, 38.0) / 255.0, vec3(76.0, 116.0, 46.0) / 255.0,
	vec3(116.0, 152.0, 56.0) / 255.0, vec3(168.0, 192.0, 78.0) / 255.0, vec3(224.0, 226.0, 128.0) / 255.0);
const vec3 BARK[5] = vec3[5](vec3(16.0, 14.0, 16.0) / 255.0, vec3(30.0, 24.0, 22.0) / 255.0,
	vec3(50.0, 38.0, 30.0) / 255.0, vec3(76.0, 58.0, 42.0) / 255.0, vec3(106.0, 84.0, 58.0) / 255.0);
const vec3 SKY_TOP = vec3(92.0, 158.0, 200.0) / 255.0;
const vec3 SKY_LOW = vec3(238.0, 228.0, 176.0) / 255.0;
const vec3 CLOUD = vec3(250.0, 246.0, 226.0) / 255.0;
const vec3 VOID_DEEP = vec3(0.11, 0.05, 0.24);
const vec3 VOID_DIM = vec3(0.34, 0.19, 0.62);
const vec3 VOID_GLOW = vec3(0.62, 0.38, 1.0);
const vec3 VOID_CORE = vec3(0.95, 0.9, 1.0);

vec3 green(float level, vec2 pixel) {
	return GREEN[int(clamp(level * 8.0 + (bayer(pixel) + 0.5) / 16.0 - 0.5, 0.0, 7.0))];
}

vec3 bark(float level, vec2 pixel) {
	return BARK[int(clamp(level * 5.0 + (bayer(pixel) + 0.5) / 16.0 - 0.5, 0.0, 4.0))];
}

// How light it is among the crowns by now.
float day() {
	return smoothstep(enter + size.y, leave, rise);
}

vec3 sky(vec2 pixel) {
	// The sky is far: it hardly moves.
	float down = pixel.y / size.y - (rise - leave) * 0.0006;
	float step_down = floor((down + (bayer(pixel) / 16.0 - 0.5) * 0.1) * 10.0) / 10.0;
	vec3 color = mix(SKY_TOP, SKY_LOW, clamp(step_down * 1.2, 0.0, 1.0));
	vec2 far = pixel - vec2(0.0, (rise - leave) * 0.12);
	float sun = length(far - vec2(size.x * 0.76, size.y * 0.2)) + bayer(pixel) * 0.5;
	color = sun < 17.0 ? vec3(1.0, 0.98, 0.86) : (sun < 30.0 ? mix(color, vec3(1.0, 0.95, 0.74), 0.55)
		: (sun < 52.0 ? mix(color, vec3(1.0, 0.94, 0.72), 0.25) : color));
	float puff = fbm(far * vec2(0.016, 0.05) + vec2(time * 0.05, salt));
	if (puff * 16.0 > 9.6 + bayer(pixel) * 0.08) {
		color = mix(color, CLOUD, 0.75);
	}
	if (deep > 0.0) {
		// Violet from the top down, by whole pixels, veins of the Void in it.
		float smoulder = value_noise(pixel * 0.035 + vec2(time * 0.3, salt - time * 0.2));
		float dark = deep * 2.0 - down * 0.8 - smoulder * 0.5;
		float grain = (bayer(pixel) / 16.0 - 0.5) * 0.3;
		if (dark + grain > 0.95) {
			color = VOID_DEEP;
		} else if (dark + grain > 0.55) {
			color = VOID_DIM;
		} else if (dark + grain > 0.2) {
			color = mix(color, VOID_GLOW, 0.5);
		}
		vec2 bent = pixel + (vec2(value_noise(pixel * 0.11 + salt), value_noise(pixel * 0.11 - salt)) - 0.5) * 22.0;
		float line = abs(value_noise(bent * vec2(0.03, 0.017) + 90.0 + salt) - 0.5);
		// Broken off here and there: cracks, not loops.
		float broad = clamp(dark - 0.5, 0.0, 1.0) * 0.05 * (value_noise(pixel * 0.024 + 50.0 + salt) - 0.42);
		if (line < broad * 0.35) {
			color = VOID_CORE;
		} else if (line < broad) {
			color = VOID_GLOW;
		}
	}
	return color;
}

// How far above a layer's own ground its treetops stand at `x`: round crowns side by side.
float tops(float x, float broad, float seed) {
	float cell = floor(x / broad);
	float best = 0.0;
	for (int i = -1; i <= 1; i++) {
		vec3 h = hash32(vec2(cell + float(i), seed));
		float u = (x - (cell + float(i) + 0.3 + h.x * 0.4) * broad) / (broad * (0.6 + h.y * 0.35));
		best = max(best, sqrt(max(1.0 - u * u, 0.0)) * broad * (0.35 + h.z * 0.4));
	}
	return best;
}

// Which side of the crown standing highest at `x` it is: -1 its left edge, 1 its right one.
float side_light(float x, float broad, float seed) {
	float cell = floor(x / broad);
	float best = 0.0;
	float side = 0.0;
	for (int i = -1; i <= 1; i++) {
		vec3 h = hash32(vec2(cell + float(i), seed));
		float u = (x - (cell + float(i) + 0.3 + h.x * 0.4) * broad) / (broad * (0.6 + h.y * 0.35));
		float high = sqrt(max(1.0 - u * u, 0.0)) * (0.35 + h.z * 0.4);
		if (high > best) {
			best = high;
			side = u;
		}
	}
	return side;
}

// The forest going on to the horizon, crown behind crown, under the sky.
vec4 far_forest(vec2 pixel) {
	for (int i = 0; i < 3; i++) {
		// The nearest first.
		float pace = 0.45 - float(i) * 0.05;
		float broad = 46.0 - float(i) * 13.0;
		float seed = salt + 71.0 + float(i) * 13.0;
		float down = pixel.y - (rise - leave) * pace + tops(pixel.x, broad, seed) * 0.7 + value_noise(pixel * 0.4 + seed) * 3.0;
		if (down > 0.0) {
			float level = 0.6 - float(i) * 0.02 + side_light(pixel.x, broad, seed) * 0.08 - smoothstep(0.0, 26.0, down) * 0.3
				+ (value_noise(vec2(pixel.x, down) * 0.35 + seed) - 0.5) * 0.24;
			vec3 color = mix(green(level, pixel), SKY_LOW, 0.16 + float(i) * 0.2);
			return vec4(mix(color, VOID_DIM, deep * (0.55 + float(i) * 0.14)), 1.0);
		}
	}
	return vec4(0.0);
}

// A layer of leaves going by `pace` times as fast as the gloom, each `leaf` long. `cover`: how
// much of it is leaves (1: no holes). rgb and whether there is a leaf.
vec4 leaves(vec2 pixel, float pace, float leaf, float cover, float base, float seed) {
	vec2 at = pixel - vec2(0.0, rise * pace);
	float bottom = -enter * pace - 6.0;
	float top = -leave * pace;
	if (at.y > bottom + 14.0 || at.y < top - 80.0) {
		return vec4(0.0);
	}
	vec2 grid = vec2(leaf, leaf * 0.72);
	vec2 cell = floor(at / grid);
	float rank = -1.0;
	vec3 color = vec3(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = cell + vec2(float(i), float(j));
			vec3 h = hash32(c + seed);
			if (h.z < rank) {
				continue;
			}
			vec2 middle = (c + 0.25 + h.xy * 0.5) * grid;
			// Whole leaves only, by where their middle is.
			float crown = tops(middle.x, 58.0 * sqrt(pace) + 16.0, seed);
			if (middle.y > bottom || middle.y < top - crown) {
				continue;
			}
			float clump = value_noise(middle * 0.034 / sqrt(pace) + seed) * 0.7 + value_noise(middle * 0.1 + seed) * 0.3;
			if (clump > cover) {
				continue;
			}
			vec2 off = at - middle;
			float angle = (hash12(c + seed + 9.0) - 0.5) * 2.4 + 0.5;
			vec2 way = vec2(cos(angle), sin(angle));
			float u = dot(off, way) / (leaf * 0.82);
			float v = dot(off, vec2(-way.y, way.x)) / (leaf * 0.4);
			if (abs(u) >= 1.0 || abs(v) > 1.0 - u * u) {
				continue;
			}
			rank = h.z;
			// The tops of the crowns are in the sun, the depths of them dark.
			float below = middle.y - (top - crown);
			float sunny = smoothstep(46.0, 0.0, below) * 0.42;
			float level = base + day() * 0.2 + sunny + (h.x - 0.5) * 0.2 + v * -0.1 - (abs(v) < 0.16 ? 0.09 : 0.0);
			// Each crown is round: its right side is in the sun.
			level += side_light(middle.x, 58.0 * sqrt(pace) + 16.0, seed) * smoothstep(70.0, 10.0, below) * 0.16;
			// The violet of the sky falls on them.
			color = mix(green(level - deep * 0.16, pixel), VOID_DIM, deep * 0.45);
			if (hash12(c + seed + 31.0) < deep * 0.07) {
				color = v < 0.0 ? VOID_GLOW : VOID_DIM;
			}
		}
	}
	return vec4(color, rank >= 0.0 ? 1.0 : 0.0);
}

// The gloom between the layers: the trunks of giants, slanting light.
vec3 gloom(vec2 pixel) {
	vec2 at = pixel - vec2(0.0, rise);
	float light = day();
	float level = 0.06 + 0.16 * light + (value_noise(at * vec2(0.03, 0.02) + salt) - 0.5) * 0.14;
	float beam = value_noise(vec2((pixel.x + pixel.y * 0.7) * 0.035, salt + time * 0.2));
	level += smoothstep(0.55, 0.8, beam) * (0.1 + 0.36 * light);
	vec3 color = green(level, pixel);
	for (int i = 0; i < 2; i++) {
		float side = i == 0 ? 0.17 : 0.86;
		float half_wide = i == 0 ? 36.0 : 25.0;
		float edge = (value_noise(vec2(at.y * 0.05, float(i) * 9.0 + salt)) - 0.5) * 5.0;
		float u = (pixel.x - size.x * side + edge) / half_wide;
		if (abs(u) < 1.0) {
			float ridge = value_noise(vec2(asin(u) * 7.0 + value_noise(at * 0.03) * 1.6, at.y * 0.035 + float(i) * 40.0));
			float shade = 0.3 + 0.24 * u + (ridge - 0.5) * 0.7 + 0.22 * light;
			color = bark(abs(u) > 0.95 ? 0.0 : shade, pixel);
		}
	}
	return color;
}

// A bough across the view now and then, its thick end at one side.
vec4 bough(vec2 pixel) {
	float pace = 1.15;
	vec2 at = pixel - vec2(0.0, rise * pace);
	if (at.y > -enter * pace - 40.0 || at.y < -leave * pace + 30.0) {
		return vec4(0.0);
	}
	float cell = floor(at.y / 105.0);
	vec3 h = hash32(vec2(cell, salt + 77.0));
	float along = h.x < 0.5 ? pixel.x : size.x - pixel.x;
	float longest = size.x * (0.45 + h.y * 0.35);
	float line = (cell + 0.5) * 105.0 - along * (0.1 + h.z * 0.18) + (value_noise(vec2(along * 0.05, cell)) - 0.5) * 12.0;
	float thick = 8.0 * (1.0 - along / longest);
	float off = (at.y - line) / max(thick, 0.01);
	if (along > longest || abs(off) > 1.0) {
		return vec4(0.0);
	}
	return vec4(bark(0.42 - off * 0.32 + 0.2 * day() + (value_noise(vec2(along * 0.12, at.y * 0.7)) - 0.5) * 0.4, pixel), 1.0);
}

void fragment() {
	vec2 pixel = floor(UV * size);
	vec4 color = vec4(0.0);
	float at = pixel.y - rise;
	// Its lower edge is ragged; its top is under the farther crowns.
	float edge = -enter - 44.0 + tops(pixel.x, 44.0, salt + 5.0) * 1.3 + value_noise(pixel * 0.3 + salt) * 9.0;
	if (at < edge) {
		color = vec4(at > -leave + 60.0 ? gloom(pixel) : sky(pixel), 1.0);
		if (at <= -leave + 60.0) {
			vec4 far = far_forest(pixel);
			color = far.a > 0.0 ? far : color;
		}
	}
	// The farthest crowns close in as the eye comes up to them: from above there are no holes.
	float closed = smoothstep(leave - size.y * 1.4, leave - size.y * 0.4, rise) * 1.05;
	vec4 over = leaves(pixel, 0.5, 6.0, closed, 0.3, salt + 11.0);
	if (over.a > 0.0) {
		color = over;
	} else if (closed > 0.6 && pixel.y - rise * 0.5 > -leave * 0.5) {
		// Dark between the leaves, not the sky.
		color = vec4(mix(green(0.2, pixel), VOID_DEEP, deep * 0.6), 1.0);
	}
	over = leaves(pixel, 0.85, 9.0, 0.45, 0.26, salt + 23.0);
	color = over.a > 0.0 ? over : color;
	over = bough(pixel);
	color = over.a > 0.0 ? over : color;
	over = leaves(pixel, 1.25, 13.0, 0.42, 0.18, salt + 37.0);
	color = over.a > 0.0 ? over : color;
	over = leaves(pixel, 1.8, 20.0, 0.34, 0.06, salt + 53.0);
	color = over.a > 0.0 ? over : color;
	COLOR = color;
}
