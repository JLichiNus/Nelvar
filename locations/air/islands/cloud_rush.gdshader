shader_type canvas_item;
render_mode unshaded;

// Wisps of cloud between the eye and the falling Wanderer (islands_expulsion.gd), a fragment per
// art pixel: single puffs that come out of the depth, grow and fly out past the screen's edges,
// lit like the sea's own. None over the Wanderer.

uniform vec2 view_size = vec2(320.0, 180.0);
uniform vec2 eye = vec2(160.0, 90.0);
// As in cloud_fall.gdshader; how many there are, 0..1.
uniform float rush = 0.0;
uniform float amount = 0.0;
uniform float deep = 0.0;
uniform float salt = 0.0;

#include "res://locations/shared/cloud_sea.gdshaderinc"

const vec3 VOID_DIM = vec3(0.34, 0.19, 0.62);
const vec3 VOID_GLOW = vec3(0.62, 0.38, 1.0);
const vec2 GRID = vec2(30.0, 20.0);

void fragment() {
	vec2 pixel = floor(UV * view_size);
	vec2 from = pixel - eye;
	COLOR = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		// The farthest first: the nearest lies over the others.
		float way = rush * 1.3 + float(i) / 4.0;
		float near = fract(way);
		float grown = exp2(near * 3.4) * 0.8;
		vec2 at = from / grown;
		vec2 cell = floor(at / GRID + 0.5);
		vec3 h = hash32(cell + vec2(floor(way) * 13.0 + float(i) * 57.0 + floor(salt), 3.0));
		if (h.z > amount * 0.42 || cell == vec2(0.0)) {
			continue;
		}
		vec2 middle = (cell + (h.xy - 0.5) * 0.3) * GRID;
		vec2 off = (at - middle) / (vec2(9.5, 5.6) * (0.7 + h.x * 0.5));
		float angle = atan(off.y, off.x);
		float edge = 1.0 + 0.12 * sin(angle * 5.0 + h.y * 6.2832) + 0.07 * sin(angle * 11.0 + h.x * 6.2832);
		float far = length(off) / edge;
		// Out of the haze as it comes, gone before the eye is in it, thin at its rim.
		float thick = smoothstep(0.1, 0.35, near) * (1.0 - smoothstep(0.72, 0.98, near)) * smoothstep(1.0, 0.55, far) * 1.1;
		if (thick * 16.0 <= bayer(pixel) + 0.5) {
			continue;
		}
		vec2 round_off = off / edge;
		float lit = dot(vec3(round_off, sqrt(max(1.0 - dot(round_off, round_off), 0.0))), SUN);
		vec3 color = ramp_cloud(0.38 + 0.55 * lit, pixel);
		COLOR = vec4(mix(color, lit > 0.45 ? VOID_GLOW : VOID_DIM, deep * 0.75), 1.0);
	}
}
