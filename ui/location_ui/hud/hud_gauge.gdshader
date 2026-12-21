shader_type canvas_item;
render_mode unshaded;

// A horizontal gauge of the HUD (NelvarHudGauge: the HP bar, the adaptation meter), in the
// look of the intolerance meter: a dark edge, a white frame, dark glass, and behind the
// glass a living fill — slow matter drifting along it, dithered over five shades of one
// colour, a bright leading edge that ripples row by row, now and then a spark. Square
// corners only.
//
// Drawn in art pixels on a rect `cells` art pixels big: the dark edge (1), the frame (1),
// `gap` rows and columns of bare glass, then the fill's room. A share lost stays as a pale
// `chip` that the fill left behind; `wave` (0..1, <0: none) is a bright band crossing
// the fill (healing), `flash` lights the frame (a hit), `glow` brightens the fill (a pulse).

uniform vec2 cells = vec2(114.0, 16.0);
uniform float gap = 1.0;
// Filled share, 0..1; the chip reaches `chip` (>= level while it catches up).
uniform float level = 0.0;
uniform float chip = 0.0;
uniform float time = 0.0;
uniform vec4 base_color : source_color = vec4(0.3, 0.82, 0.36, 1.0);
uniform vec4 flash_color : source_color = vec4(1.0, 0.45, 0.4, 1.0);
uniform float flash = 0.0;
uniform float glow = 0.0;
uniform float wave = -1.0;
// Which way the matter drifts along the bar (1: right, -1: left) and how fast.
uniform float drift = 1.0;

const vec4 EDGE = vec4(0.02, 0.03, 0.05, 0.88);
const vec4 BACK = vec4(0.05, 0.06, 0.08, 0.8);
const vec3 FRAME = vec3(1.0);
// The chip is a muted rose: it reads against a green fill and a red one alike, and the
// white digits still read over it.
const vec3 CHIP_DARK = vec3(0.6, 0.45, 0.45);
const vec3 CHIP_LIGHT = vec3(0.8, 0.64, 0.61);

#include "res://locations/shared/pixel_noise.gdshaderinc"

// Five shades of the base colour, darkest first; t 0..1 dithered between them.
vec3 ramp(float t, vec2 cell) {
	vec3 base = base_color.rgb;
	vec3 shades[5] = vec3[5](base * 0.38, base * 0.62, base * 0.86,
		mix(base, vec3(1.0), 0.28), mix(base, vec3(1.0), 0.62));
	t = clamp(t, 0.0, 0.9999) * 4.0;
	int i = int(t);
	if ((t - float(i)) * 16.0 > bayer(cell) + 0.5) {
		i += 1;
	}
	return shades[min(i, 4)];
}

void fragment() {
	vec2 cell = floor(UV * cells);
	// Rings counted from the outside: 0 the dark edge, 1 the frame, then the glass.
	float ring = min(min(cell.x, cell.y), min(cells.x - 1.0 - cell.x, cells.y - 1.0 - cell.y));
	vec4 color;
	if (ring < 1.0) {
		color = EDGE;
	} else if (ring < 2.0) {
		color = vec4(mix(FRAME, flash_color.rgb, flash), 1.0);
	} else if (ring < 2.0 + gap) {
		color = BACK;
	} else {
		float inset = 2.0 + gap;
		float columns = cells.x - inset * 2.0;
		float rows = cells.y - inset * 2.0;
		float col = cell.x - inset;
		float row = cell.y - inset;
		float filled = floor(level * columns + 0.5);
		float chipped = floor(chip * columns + 0.5);
		// The leading edge ripples by a pixel, row by row.
		float ripple = step(0.6, value_noise(vec2(row * 1.3, time * 1.9)));
		float end = filled - (filled > 0.0 && filled < columns ? ripple : 0.0);
		if (col < end) {
			vec2 flow = vec2(col * 0.3 - time * 0.9 * drift + sin(time * 0.5 + row * 0.7) * 0.5,
				row * 0.45 + sin(time * 0.3 + col * 0.11) * 0.4);
			float matter = fbm(flow);
			// Lighter towards the leading edge and along the top row (the glass's sheen).
			float lead = clamp(col / max(end, 1.0), 0.0, 1.0);
			float shade = matter * 0.8 + lead * 0.22 + glow * 0.3 - 0.05;
			if (row < 1.0) {
				shade += 0.22;
			} else if (row >= rows - 1.0) {
				shade -= 0.12;
			}
			if (wave >= 0.0) {
				shade += max(0.0, 1.0 - abs(col / columns - wave) * 14.0) * 0.6;
			}
			vec3 c = ramp(shade, cell);
			// Sparks drifting with the matter, blinking.
			float spark = hash12(vec2(floor(col - time * 3.0 * drift), row) + 5.7);
			if (spark > 0.985) {
				c = mix(c, vec3(1.0), 0.7);
			}
			if (col >= end - 1.0) {
				c = mix(base_color.rgb, vec3(1.0), 0.75 + glow * 0.25);
			}
			color = vec4(c, 1.0);
		} else if (col < chipped) {
			color = vec4((bayer(cell) < 3.0 || row >= rows - 1.0) ? CHIP_DARK : CHIP_LIGHT, 1.0);
		} else {
			color = BACK;
			// The empty glass catches a faint dashed line of light along its top.
			if (row < 1.0 && mod(cell.x, 5.0) < 3.0) {
				color.rgb += vec3(0.05, 0.05, 0.06);
			}
		}
	}
	COLOR = color;
}
