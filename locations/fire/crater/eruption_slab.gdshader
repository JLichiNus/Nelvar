shader_type canvas_item;
render_mode unshaded;

// The slab of rock the Wanderer is left on as the volcano floods (crater_expulsion.gd): the
// very ground that was under them (`ground`, a texel per art pixel), cut out by its outline,
// risen out of the lava so that its side shows; then broken into pieces that fly apart.
// Drawn over the lava in its view, a fragment per art pixel.

const int PIECES = 9;
const int WAYS = 48;

// The view and the slab's middle in it, art pixels.
uniform vec2 size = vec2(320.0, 180.0);
uniform vec2 center;
uniform sampler2D ground : filter_nearest, repeat_disable;
// Its outline: radii evenly round its middle, art pixels.
uniform float radii[48];
// How far any of it reaches from its middle, art pixels.
uniform float reach = 40.0;
// How much of its side stands out of the lava, art pixels.
uniform float side = 0.0;
// 0..1: the cracks between its pieces.
uniform float broken = 0.0;
// The pieces' middles, and how far each has flown (xy) and turned (z).
uniform vec2 seeds[9];
uniform vec3 flown[9];
uniform float time = 0.0;

#include "res://locations/fire/common/fire_common.gdshaderinc"

const vec3 VOID_GLOW = vec3(0.62, 0.38, 1.0);
// The light of the lava all round.
const vec3 GLOW_LIGHT = vec3(0.1, 0.035, 0.01);

float inside(vec2 q) {
	float t = mod(atan(q.y, q.x), TAU) / TAU * float(WAYS);
	int i = int(t) % WAYS;
	return mix(radii[i], radii[(i + 1) % WAYS], t - floor(t)) - length(q);
}

// The piece a point of the slab belongs to (x) and how far it is from the crack to the next (y).
vec2 piece_at(vec2 q) {
	q += (vec2(value_noise(q * 0.31 + 5.0), value_noise(q * 0.31 + 40.0)) - 0.5) * 7.0;
	float near = 1e6;
	float next = 1e6;
	int best = 0;
	for (int i = 0; i < PIECES; i++) {
		float d = distance(q, seeds[i]);
		if (d < near) {
			next = near;
			near = d;
			best = i;
		} else if (d < next) {
			next = d;
		}
	}
	return vec2(float(best), next - near);
}

// A point of the view on piece `i` before it flew.
vec2 back(vec2 r, int i) {
	vec2 o = r - seeds[i] - flown[i].xy;
	float c = cos(flown[i].z);
	float s = sin(flown[i].z);
	return vec2(o.x * c + o.y * s, o.y * c - o.x * s) + seeds[i];
}

bool on_piece(vec2 q, int i) {
	return inside(q) >= 0.0 && int(piece_at(q).x) == i;
}

void fragment() {
	vec2 r = floor(UV * size) + 0.5 - center;
	vec3 color = vec3(0.0);
	float shown = 0.0;
	for (int i = 0; i < PIECES; i++) {
		if (length(r - seeds[i] - flown[i].xy) > reach + side) {
			continue;
		}
		vec2 q = floor(back(r, i)) + 0.5;
		if (on_piece(q, i)) {
			color = texelFetch(ground, ivec2(floor(q)) + textureSize(ground, 0) / 2, 0).rgb + GLOW_LIGHT;
			float edge = inside(q);
			float crack = piece_at(q).y;
			if (edge < 1.0) {
				color = PAL[LAVA + 1];
			} else if (edge < 2.0) {
				color = mix(color, SCORCH, 0.6);
			}
			if (crack < broken * 2.4) {
				color = value_noise(q * 0.2 + vec2(0.0, time * 3.0)) > 0.62 ? VOID_GLOW : PAL[LAVA + 4];
			} else if (crack < broken * 4.0) {
				color = PAL[BASALT];
			}
			shown = 1.0;
			break;
		}
		if (shown < 0.5) {
			// Its side: strata of basalt, red-hot where they come out of the lava.
			for (float k = 1.0; k <= side; k += 1.0) {
				if (on_piece(floor(back(r - vec2(0.0, k), i)) + 0.5, i)) {
					float low = k / max(side, 1.0);
					color = low > 0.8 ? PAL[LAVA + 1] : (hash12(vec2(k, floor((r.x + k) / 5.0))) < 0.4 ? PAL[BASALT + 2] : PAL[BASALT]);
					shown = 0.75;
					break;
				}
			}
		}
	}
	if (shown < 0.5) {
		discard;
	}
	COLOR = vec4(color, 1.0);
}
