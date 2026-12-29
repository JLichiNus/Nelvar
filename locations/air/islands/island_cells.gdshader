shader_type canvas_item;
render_mode unshaded, blend_disabled;

// How an island will break (islands_expulsion.gd): the pieces its ground is made of, drawn once
// into a picture as large as the island's art, a fragment per art pixel. Its cracks
// (falling_island.gdshader) and its pieces (island_pieces.gdshader) are both read from it, so
// the ground breaks just where it was cracked.
//   rg: the piece, its cell's number (0..63 each way) / 255
//   b:  how far the nearest crack is, art pixels / 16
//   a:  that crack's lot, 0..1: the low ones open first

// A site in every cell: where in the cell it is (rg), its lot (b). The same bytes are read by
// NelvarIslandPieces.
uniform sampler2D sites : filter_nearest;
// The picture's size and the world's art pixel at its corner.
uniform vec2 size;
uniform vec2 corner;
// NelvarIslandPieces.CELL.
uniform float cell_size = 42.0;

#include "res://locations/shared/pixel_noise.gdshaderinc"

vec3 lot(ivec2 cell) {
	return texelFetch(sites, cell & ivec2(63), 0).rgb;
}

vec2 site(ivec2 cell) {
	return (vec2(cell) + 0.2 + 0.6 * lot(cell).rg) * cell_size;
}

void fragment() {
	vec2 pixel = floor(UV * size) + corner + 0.5;
	// Ragged edges.
	vec2 p = pixel + (vec2(value_noise(pixel * 0.12), value_noise(pixel * 0.12 + 61.0)) - 0.5) * 9.0
		+ (vec2(value_noise(pixel * 0.4 + 7.0), value_noise(pixel * 0.4 + 33.0)) - 0.5) * 3.0;
	ivec2 here = ivec2(floor(p / cell_size));
	ivec2 mine = here;
	float nearest = 1.0e9;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			ivec2 cell = here + ivec2(i, j);
			vec2 off = site(cell) - p;
			float far = dot(off, off);
			if (far < nearest) {
				nearest = far;
				mine = cell;
			}
		}
	}
	vec2 my_site = site(mine);
	float edge = 16.0;
	float chance = 1.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			if (i == 0 && j == 0) {
				continue;
			}
			ivec2 cell = mine + ivec2(i, j);
			vec2 other = site(cell);
			float far = dot((my_site + other) * 0.5 - p, normalize(other - my_site));
			if (far < edge) {
				edge = far;
				chance = fract(lot(mine).b + lot(cell).b);
			}
		}
	}
	COLOR = vec4(vec2(mine & ivec2(63)) / 255.0, clamp(edge / 16.0, 0.0, 1.0), chance);
}
