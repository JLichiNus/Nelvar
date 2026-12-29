shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Where the frozen cave breaks (cave_expulsion.gd): a map of its plates, painted once, a texel per
// art pixel, for crystal_floor.gdshader to read. Straight-sided cells. RG: the way to the plate's
// middle, art pixels / REACH + 0.5; B: how far inside the plate, from its nearest side, cells * 4;
// A: a number of its own.

uniform vec2 size = vec2(340.0, 200.0);
// The Wanderer's feet in it, art pixels.
uniform vec2 center = vec2(170.0, 100.0);
uniform float salt = 0.0;

#include "res://locations/shared/pixel_noise.gdshaderinc"

// The same in crystal_floor.gdshader.
const vec2 PLATE = vec2(43.0, 27.0);
const float REACH = 160.0;

vec2 cell_site(vec2 cell, float seed) {
	return cell + 0.02 + 0.96 * hash32(cell + seed).xy;
}

// The cell of the point nearest to `p` (cells a unit apart).
vec2 cell_of(vec2 p, float seed) {
	vec2 base = floor(p);
	vec2 best = base;
	float nearest = 9.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 cell = base + vec2(float(i), float(j));
			vec2 off = cell_site(cell, seed) - p;
			float d = dot(off, off);
			if (d < nearest) {
				nearest = d;
				best = cell;
			}
		}
	}
	return best;
}

// How far `p` is inside `cell`, from its nearest side; negative: out of it.
float inside_cell(vec2 p, vec2 cell, float seed) {
	vec2 own = cell_site(cell, seed);
	float least = 9.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			if (i == 0 && j == 0) {
				continue;
			}
			vec2 other = cell_site(cell + vec2(float(i), float(j)), seed);
			least = min(least, dot((own + other) * 0.5 - p, normalize(other - own)));
		}
	}
	return least;
}

void fragment() {
	vec2 at = floor(UV * size) + 0.5 - center;
	vec2 p = at / PLATE;
	vec2 cell = cell_of(p, salt);
	vec2 way = cell_site(cell, salt) * PLATE - at;
	COLOR = vec4(way / REACH + 0.5, clamp(inside_cell(p, cell, salt) * 4.0, 0.0, 1.0), 0.1 + 0.9 * hash12(cell + salt));
}
