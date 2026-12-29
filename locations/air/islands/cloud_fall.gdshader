shader_type canvas_item;
render_mode unshaded;

// The sky under the Wanderer as they fall off the islands (islands_expulsion.gd), a fragment per
// art pixel. At first it is the map's own sea of clouds, pixel for pixel; it comes nearer
// (`zoom`), then they are in it (`inside`): clouds rushing up past them on all sides, which
// thicken to the Void's violet (`deep`), its cracks in them.

// The view, art pixels; the point they fall to in it.
uniform vec2 view_size = vec2(320.0, 180.0);
uniform vec2 eye = vec2(160.0, 90.0);
// The sea's pixel in the view's corner.
uniform vec2 sea = vec2(0.0);
uniform float zoom = 1.0;
uniform float inside = 0.0;
// How far they have fallen through the clouds: a whole number is a third of a layer's way.
uniform float rush = 0.0;
uniform float deep = 0.0;
uniform float time = 0.0;
uniform float salt = 0.0;

#include "res://locations/shared/cloud_sea.gdshaderinc"

const vec3 VOID_DEEP = vec3(0.11, 0.05, 0.24);
const vec3 VOID_DIM = vec3(0.34, 0.19, 0.62);
const vec3 VOID_GLOW = vec3(0.62, 0.38, 1.0);
const vec3 VOID_CORE = vec3(0.95, 0.9, 1.0);

// Noise that comes nearer for ever: three layers, each growing from small to large and
// giving way to the next.
float coming(vec2 from) {
	float sum = 0.0;
	float whole = 0.0;
	for (int i = 0; i < 3; i++) {
		float way = rush + float(i) / 3.0;
		float near = fract(way);
		float grown = exp2(near * 3.6) * 7.0;
		float weight = sin(near * 3.1415927);
		vec2 at = from / grown + vec2(floor(way) * 17.3 + float(i) * 41.0 + salt, floor(way) * 9.1);
		sum += weight * (value_noise(at) * 0.7 + value_noise(at * 2.7 + 5.0) * 0.3);
		whole += weight;
	}
	return sum / whole;
}

void fragment() {
	vec2 pixel = floor(UV * view_size);
	vec2 from = pixel - eye;
	vec2 grid = floor(sea) + pixel;
	vec2 p = floor(sea) + eye + from / zoom + 0.5;
	// Near by, a puff's edge is not smooth.
	p += (vec2(value_noise(pixel * 0.21 + salt), value_noise(pixel * 0.21 + 90.0)) - 0.5) * 5.0 * (1.0 - 1.0 / zoom);
	float cloud = 0.0;
	if (inside > 0.0) {
		cloud = coming(from);
	}
	vec3 color;
	float veil = inside * 1.5 - (1.0 - cloud) * 0.5;
	if (veil * 16.0 > bayer(grid) + 0.5) {
		// Darker straight below, where the clouds are deepest.
		float level = 0.24 + (cloud - 0.32) * 1.5 + smoothstep(0.0, view_size.x * 0.5, length(from)) * 0.22;
		color = ramp_cloud(level, grid);
	} else {
		color = sea_color(p, grid);
	}
	if (deep > 0.0) {
		float dark = deep * 1.9 - smoothstep(0.0, view_size.x * 0.62, length(from)) * 0.7 - cloud * 0.75 + 0.1;
		float grain = (bayer(grid) / 16.0 - 0.5) * 0.24;
		if (dark + grain > 0.95) {
			color = VOID_DEEP;
		} else if (dark + grain > 0.55) {
			color = VOID_DIM;
		} else if (dark + grain > 0.2) {
			color = mix(color, VOID_GLOW, 0.5);
		}
		vec2 bent = pixel + (vec2(value_noise(pixel * 0.11 + salt), value_noise(pixel * 0.11 - salt)) - 0.5) * 22.0;
		float line = abs(value_noise(bent * vec2(0.024, 0.02) + 90.0 + salt) - 0.5);
		// Broken off here and there: cracks, not loops.
		float broad = clamp(dark - 0.5, 0.0, 1.0) * 0.05 * (value_noise(pixel * 0.024 + 50.0 + salt) - 0.42);
		if (line < broad * 0.35) {
			color = VOID_CORE;
		} else if (line < broad) {
			color = VOID_GLOW;
		}
	}
	COLOR = vec4(color, 1.0);
}
