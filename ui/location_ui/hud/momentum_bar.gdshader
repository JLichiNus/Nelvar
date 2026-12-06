shader_type canvas_item;
render_mode unshaded;

// Напор Вихря (momentum_bar.gd): a bar beside the HP bar, framed like the soul bar —
// white frame, dark glass — and behind the glass cells of wind, `per_cell` Напор in each,
// filling from the left. Lit cells are pale sky with brighter streaks running right
// (`time` already runs faster the more Напор there is); part of a cell lights that part of
// it. Empty cells are dark blue. The wave taking Напор flares the bar white; the cells a
// hit knocked out (from the current Напор up to `lost_to`) blink for a moment.
//
// Drawn in art pixels on a rect `cells` art pixels big: a 1-pixel frame, a 1-pixel gap,
// then the cells, each `cell` pixels wide with a 1-pixel seam.

uniform vec2 cells = vec2(128.0, 14.0);
uniform float cell = 4.0;
uniform float count = 25.0;
uniform float per_cell = 4.0;
uniform float momentum = 0.0;
uniform float time = 0.0;
// 0..1: the wave just took the Напор (fades out).
uniform float flare = 0.0;
// 0..1: a hit just knocked Напор out (fades out), and where the lost cells ended.
uniform float hit = 0.0;
uniform float lost_to = 0.0;

const vec4 BACK = vec4(0.05, 0.06, 0.08, 0.75);
const vec3 FRAME = vec3(1.0);
const vec3 SEAM = vec3(0.04, 0.07, 0.13);
const vec3 EMPTY = vec3(0.06, 0.11, 0.2);
const vec3 EMPTY_LOW = vec3(0.08, 0.15, 0.26);
const vec3 LOST = vec3(0.45, 0.62, 0.78);
const vec3 WIND[5] = vec3[5](
	vec3(0.21, 0.42, 0.66), vec3(0.33, 0.59, 0.82), vec3(0.51, 0.76, 0.91),
	vec3(0.81, 0.93, 0.98), vec3(1.0, 1.0, 1.0)
);

#include "res://locations/shared/pixel_noise.gdshaderinc"

vec3 wind_ramp(float t, vec2 at) {
	t = clamp(t, 0.0, 0.9999) * 4.0;
	int i = int(t);
	if ((t - float(i)) * 16.0 > bayer(at) + 0.5) {
		i += 1;
	}
	return WIND[min(i, 4)];
}

void fragment() {
	vec2 at = floor(UV * cells);
	vec2 inner_from = vec2(2.0);
	vec2 inner_to = cells - 3.0;
	bool frame = at.x == 0.0 || at.y == 0.0 || at.x == cells.x - 1.0 || at.y == cells.y - 1.0;
	vec4 color = BACK;
	if (frame) {
		color = vec4(FRAME, 1.0);
	} else if (all(greaterThanEqual(at, inner_from)) && all(lessThanEqual(at, inner_to))) {
		vec2 local = at - inner_from;
		float index = floor(local.x / (cell + 1.0));
		float within = local.x - index * (cell + 1.0);
		float rows = inner_to.y - inner_from.y + 1.0;
		// 0 at the top of the cells, 1 at the bottom.
		float down = (local.y + 0.5) / rows;
		if (within >= cell) {
			color = vec4(SEAM, 1.0);
		} else {
			float lit = clamp(momentum / per_cell - index, 0.0, 1.0);
			float lost = clamp(lost_to / per_cell - index, 0.0, 1.0);
			bool on = within < lit * cell - 0.01;
			if (on) {
				// Streaks: thin rows of brighter air sliding right, each row its own pace.
				float row = local.y;
				float pace = 6.0 + hash12(vec2(row, 3.0)) * 6.0;
				float streak = value_noise(vec2(at.x * 0.35 - time * pace, row * 1.7));
				float level = 0.35 + (1.0 - down) * 0.25 + (streak - 0.45) * 0.9;
				level += flare * 0.6;
				color = vec4(wind_ramp(level, at), 1.0);
			} else if (hit > 0.0 && within < lost * cell - 0.01 && mod(hit * 10.0, 2.0) > 1.0) {
				// The cells a hit knocked out blink as they go.
				color = vec4(LOST, 1.0);
			} else {
				color = vec4(down > 0.7 ? EMPTY_LOW : EMPTY, 1.0);
				color.rgb = mix(color.rgb, WIND[3], flare * 0.5);
			}
		}
	}
	COLOR = color;
}
