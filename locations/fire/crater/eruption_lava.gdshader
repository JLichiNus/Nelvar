shader_type canvas_item;
render_mode unshaded;

// The volcano erupting under the Wanderer (crater_expulsion.gd): the lava of the whole lake.
// First it comes over the brim and floods everything, out from the same shores the floor and
// the floes have, round the slab of rock the Wanderer stands on. Then the whole surface swells
// and goes up at once, a wall of lava wider than the screen.
//
// Drawn in a view of its own, a fragment per art pixel of the world's grid. See-through where
// the lava has not come yet.

// The view's corner (world art pixel) and size, art pixels.
uniform vec2 base_pixel;
uniform vec2 size = vec2(320.0, 180.0);
uniform float texel_size = 4.0;
uniform vec2 noise_offset;
uniform float time = 0.0;
// How far the lava has come over the land, art pixels from the shore; under 0 not at all.
uniform float flooded = -1.0;
// 0..1: the whole flooded surface swelling before it bursts.
uniform float swell = 0.0;
// Seconds since the burst; under 0 before it.
uniform float burst = -1.0;
// The floes as they lie: place (world), how many radii, the largest one (world); and their
// outlines, a row of radii each (NelvarCraterData.Isle).
uniform vec4 floes[64];
uniform int floe_count = 0;
uniform sampler2D floe_tex : filter_nearest, repeat_disable;
// The Wanderer's slab: its middle (world art pixel), its radii evenly round it, art pixels.
uniform vec2 slab_center;
uniform float slab_radii[48];
// 0..1: the crack running round it, and how wide the lava has pushed it, art pixels.
uniform float crack = 0.0;
uniform float gap = 0.0;

#include "res://locations/fire/common/fire_common.gdshaderinc"
#include "res://locations/fire/crater/crater_lake.gdshaderinc"
#include "res://locations/fire/crater/lake_lava.gdshaderinc"

// The map's light on the lava (fire_glow.gdshader), which this lies over.
const vec3 GLOW_LIGHT = vec3(0.13, 0.05, 0.015);
const vec3 SOOT = vec3(30.0, 20.0, 24.0) / 255.0;
// Seconds the wall's top takes to go up all of the view; art pixels a second the lava in it.
const float RISE_TIME = 0.26;
const float STREAM = 430.0;

// How far in from the lava a point lies, art pixels: under 0 in it.
float land(vec2 world) {
	float depth = -lava_depth(world);
	for (int i = 0; i < 64; i++) {
		if (i >= floe_count) {
			break;
		}
		vec2 o = world - floes[i].xy;
		float far = length(o);
		if (far > floes[i].w) {
			continue;
		}
		float t = mod(atan(o.y, o.x), TAU) / TAU * floes[i].z;
		int at = int(t) % int(floes[i].z);
		float a = texelFetch(floe_tex, ivec2(at, i), 0).r;
		float b = texelFetch(floe_tex, ivec2((at + 1) % int(floes[i].z), i), 0).r;
		depth = max(depth, mix(a, b, t - floor(t)) - far);
	}
	return depth / texel_size;
}

// How far out of the slab a point is, art pixels (y: the way to it, turns).
vec2 off_slab(vec2 pixel) {
	vec2 o = pixel + 0.5 - slab_center;
	float turn = mod(atan(o.y, o.x), TAU) / TAU;
	float t = turn * 48.0;
	int i = int(t) % 48;
	return vec2(length(o) - mix(slab_radii[i], slab_radii[(i + 1) % 48], t - floor(t)), turn);
}

// The wall: lava torn upward in broad folds, white-hot and sooty by turns, plates of crust
// and veins of the Void carried up in it. `under` art pixels below its top.
vec3 wall(vec2 p, float under) {
	float x = p.x + (value_noise(vec2(p.x * 0.02, p.y * 0.013 + time * 2.0)) - 0.5) * 26.0;
	float flow = p.y + time * STREAM;
	float fold = value_noise(vec2(x * 0.031, flow * 0.0035));
	float streak = value_noise(vec2(x * 0.21, flow * 0.017)) - 0.5;
	float lump = value_noise(vec2(x * 0.085 + 30.0, flow * 0.043)) - 0.5;
	float heat = 0.12 + fold * 0.82 + streak * 0.55 + lump * 0.42 + 0.5 * smoothstep(22.0, 0.0, under)
		+ (bayer(p) / 16.0 - 0.5) * 0.07;
	vec3 color = heat < 0.13 ? SOOT : PAL[LAVA + int(clamp(heat, 0.0, 0.999) * 6.0)];
	// Plates of the crust torn up with it.
	vec2 q = vec2(p.x, flow) / 27.0;
	vec2 cell = floor(q);
	vec3 h = hash32(cell + 17.0);
	if (h.z > 0.83) {
		vec2 d = q - cell - 0.5;
		float angle = h.x * TAU + time * (h.y - 0.5) * 11.0;
		d = vec2(d.x * cos(angle) + d.y * sin(angle), d.y * cos(angle) - d.x * sin(angle));
		float plate = max(abs(d.x) * 1.1, abs(d.y) * (1.6 + h.y)) - 0.1 - 0.2 * h.y;
		if (plate < -0.04) {
			color = d.y < 0.0 ? PAL[CRUST + 1] : PAL[CRUST];
		} else if (plate < 0.0) {
			color = PAL[LAVA + 1];
		}
	}
	// The Void winding up through it, a vein about every 90 pixels.
	float lane = floor(x / 90.0);
	float wind = (lane + 0.5) * 90.0 + sin(flow * 0.034 + lane * 2.6) * 22.0 + sin(flow * 0.011 + lane) * 14.0;
	float off = abs(x - wind);
	if (off < 2.0 && value_noise(vec2(flow * 0.03, lane * 7.0)) > 0.3) {
		color = off < 0.8 ? VOID_CORE : VOID_GLOW;
	}
	return color;
}

// The picture at an art pixel of the view; clear where the lava has not come.
vec4 picture(vec2 p) {
	if (burst >= 0.0) {
		// Its top is torn into tongues.
		float top = burst / RISE_TIME * (size.y + 98.0) - value_noise(vec2(p.x * 0.045, 3.0)) * 74.0 - value_noise(vec2(p.x * 0.19, time * 8.0)) * 24.0;
		float under = top - (size.y - p.y);
		if (under > 0.0) {
			return vec4(wall(p, under), 1.0);
		}
	}
	vec2 middle = size * 0.5;
	vec2 out_way = (p - middle) / (size.y * 0.6);
	float far = dot(out_way, out_way);
	// The surface bulges at the camera: what lies on it spreads from the middle.
	vec2 q = floor(middle + (p - middle) * (1.0 - 0.42 * swell * exp(-far)));
	vec2 pixel = base_pixel + p;
	vec2 np = base_pixel + q + noise_offset;
	vec2 slab = off_slab(pixel);
	float over = -1.0;
	float rough = (value_noise(np * 0.07) - 0.5) * 15.0 + (value_noise(np * 0.24) - 0.5) * 5.0;
	if (swell > 0.0) {
		over = 99.0;
	} else if (slab.x >= 0.0) {
		if (flooded >= 0.0) {
			over = flooded - land((pixel + 0.5) * texel_size) + rough * min(flooded / 12.0, 1.0);
		}
		// The crack round the slab runs both ways from one place and meets on the other side.
		float run = abs(slab.y - 0.5) * 2.0;
		if (run < crack) {
			over = max(over, gap + rough * min(gap / 14.0, 0.5) - slab.x);
		}
	}
	if (over < 0.0) {
		if (over > -5.0 && flooded > 0.0 && slab.x >= 0.0 && (5.0 + over) * 3.2 > bayer(pixel) + 0.5) {
			// Rock scorched just ahead of it.
			return vec4(SCORCH, 1.0);
		}
		return vec4(0.0);
	}
	vec3 color = risen_lava(np, lava_swirl(np) * 0.8 + 0.12 * swell, 1.0, time);
	if (over < 1.6) {
		color = PAL[LAVA + 5];
	} else if (over < 5.0) {
		color = PAL[LAVA + 4];
	} else if (flooded > 4.0 && over < 20.0 && hash12(floor(np / vec2(3.0, 2.0))) < 0.07) {
		// Burnt scraps of what it rolled over.
		color = PAL[CRUST];
	}
	if (swell > 0.0) {
		// Waves running out from the middle, the bulge's sides falling away into the red.
		float ring = sin(sqrt(far) * 15.0 - time * 17.0 + (value_noise(np * 0.03) - 0.5) * 5.0);
		float tone = swell * (0.62 * exp(-far * 1.6) + 0.26 * ring - 0.12) + (bayer(p) / 16.0 - 0.5) * 0.1;
		if (tone > 0.34) {
			color = PAL[LAVA + 5];
		} else if (tone > 0.17) {
			color = mix(color, PAL[LAVA + 4], 0.7);
		} else if (tone < -0.16) {
			color = mix(color, PAL[LAVA + 1], 0.75);
		}
	}
	return vec4(min(color + GLOW_LIGHT, vec3(1.0)), 1.0);
}

void fragment() {
	COLOR = picture(floor(UV * size));
}
