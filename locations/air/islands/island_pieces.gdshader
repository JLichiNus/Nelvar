shader_type canvas_item;
render_mode unshaded;

// The pieces of the Wanderer's island, falling with them (island_pieces.gd): a quad a piece, a
// fragment an art pixel. Each shows the ground of its own piece only (island_cells.gdshader),
// turned with it, and the broken earth of its side under it.
//   UV:    the ground's art pixel, from the island's corner
//   COLOR: the piece (rg, as in the cells), how lost it is in the clouds (b), its turn (a) / TAU

uniform sampler2D ground : filter_nearest;
uniform sampler2D cells : filter_nearest;
uniform vec2 size = vec2(1.0);
// The Void's light on their broken edges; how violet the clouds are they are lost in.
uniform float glow = 1.0;
uniform float deep = 0.0;

#include "res://locations/shared/pixel_noise.gdshaderinc"

const vec3 CLOUD = vec3(214.0, 222.0, 242.0) / 255.0;
const vec3 VOID_DIM = vec3(0.34, 0.19, 0.62);
const vec3 VOID_GLOW = vec3(0.62, 0.38, 1.0);
// The islands' earth (NelvarTerrainPainter): the lip, the strata, the body, the bottom.
const vec3 SIDE[5] = vec3[5](vec3(84.0, 78.0, 100.0) / 255.0, vec3(168.0, 150.0, 140.0) / 255.0,
	vec3(146.0, 128.0, 124.0) / 255.0, vec3(114.0, 100.0, 104.0) / 255.0, vec3(72.0, 68.0, 90.0) / 255.0);
const float DEPTH[5] = float[5](1.0, 3.0, 5.0, 8.0, 11.0);

varying vec4 piece;

void vertex() {
	piece = COLOR;
}

// The cell and whether it is this piece's ground.
bool is_mine(vec2 at, out vec4 cell) {
	if (at.x < 0.0 || at.y < 0.0 || at.x >= size.x || at.y >= size.y) {
		return false;
	}
	cell = texelFetch(cells, ivec2(at), 0);
	return all(lessThan(abs(cell.rg - piece.rg), vec2(0.5 / 255.0))) && texelFetch(ground, ivec2(at), 0).a > 0.5;
}

void fragment() {
	vec2 pixel = floor(FRAGCOORD.xy);
	vec4 cell;
	vec3 color = vec3(-1.0);
	if (is_mine(UV, cell)) {
		color = texelFetch(ground, ivec2(UV), 0).rgb;
		if (cell.b * 16.0 < 1.3) {
			color = mix(color * 0.7, VOID_GLOW, glow);
		}
	} else {
		float turn = piece.a * 6.2831853;
		vec2 down = vec2(sin(turn), cos(turn));
		for (int i = 0; i < 5; i++) {
			if (is_mine(UV - down * DEPTH[i], cell)) {
				vec2 clod = floor(UV / 3.0);
				color = SIDE[i] * (0.88 + 0.24 * hash12(clod));
				break;
			}
		}
	}
	if (color.r < 0.0 || max(piece.b - 0.6, 0.0) * 40.0 > bayer(pixel) + 0.5) {
		discard;
	}
	COLOR = vec4(mix(color, mix(CLOUD, VOID_DIM, deep), min(piece.b * 1.1 + deep * 0.25, 0.9)), 1.0);
}
