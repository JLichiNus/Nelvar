shader_type canvas_item;
render_mode unshaded;

// The Soul Devourer's souls (soul_bar.gd): a bar beside the HP bar, framed the same way —
// white frame, dark glass — and behind the glass cells of crimson soul-fire, `per_cell`
// souls in each. Lit cells burn: hot at the bottom, tongues licking up and drifting; part
// of a cell's souls lights that part of it from the left. Empty cells smoulder dark. While
// souls burn out the last lit cell gutters; a soul gained makes the fire flare.
//
// Drawn in art pixels on a rect `cells` art pixels big: a 1-pixel frame, a 1-pixel gap,
// then the cells, each `cell` pixels wide with a 1-pixel seam.

uniform vec2 cells = vec2(128.0, 14.0);
uniform float cell = 4.0;
uniform float count = 25.0;
// Souls in one cell.
uniform float per_cell = 2.0;
// Souls, halves count.
uniform float souls = 0.0;
uniform float time = 0.0;
// 1 while souls burn out.
uniform float burning = 0.0;
// 0..1: a soul just came (fades out).
uniform float flare = 0.0;

const vec4 BACK = vec4(0.05, 0.06, 0.08, 0.75);
const vec3 FRAME = vec3(1.0);
const vec3 SEAM = vec3(0.09, 0.03, 0.05);
const vec3 EMPTY = vec3(0.16, 0.04, 0.07);
const vec3 EMPTY_GLOW = vec3(0.26, 0.06, 0.09);
const vec3 SOUL[6] = vec3[6](
	vec3(0.18, 0.02, 0.07), vec3(0.41, 0.05, 0.11), vec3(0.69, 0.09, 0.14),
	vec3(0.91, 0.23, 0.18), vec3(1.0, 0.5, 0.38), vec3(1.0, 0.89, 0.81)
);

#include "res://locations/shared/pixel_noise.gdshaderinc"

vec3 soul_ramp(float t, vec2 at) {
	t = clamp(t, 0.0, 0.9999) * 5.0;
	int i = int(t);
	if ((t - float(i)) * 16.0 > bayer(at) + 0.5) {
		i += 1;
	}
	return SOUL[min(i, 5)];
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
			float lit = clamp(souls / per_cell - index, 0.0, 1.0);
			bool on = within < lit * cell - 0.01;
			if (on) {
				float n = fbm(vec2(at.x * 0.55, at.y * 0.45 + time * 5.5));
				float lick = fbm(vec2(at.x * 0.9 + 7.0, time * 3.0 + index));
				float heat = down * 0.95 + (n - 0.5) * 0.6 + 0.05;
				// The top rows are tongues: some burn, some are gone.
				if (down < 0.35 && lick < 0.55 - down) {
					heat -= 0.45;
				}
				// The last lit cell gutters while souls burn out.
				bool last = index == ceil(souls / per_cell) - 1.0;
				if (burning > 0.5 && last && mod(time * 8.0, 2.0) < 1.0) {
					heat -= 0.55;
				}
				heat += flare * 0.45;
				color = vec4(heat < 0.05 ? EMPTY_GLOW : soul_ramp(heat, at), 1.0);
			} else {
				// Empty: dark embers, faintly warmer at the bottom.
				color = vec4(down > 0.7 ? EMPTY_GLOW : EMPTY, 1.0);
			}
		}
	}
	COLOR = color;
}
