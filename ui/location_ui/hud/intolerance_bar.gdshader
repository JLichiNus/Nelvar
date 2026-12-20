shader_type canvas_item;
render_mode unshaded;

// The intolerance meter (intolerance_bar.gd): a lying bar in a white frame, square corners,
// a dark glass inside, and behind the glass the Void pouring in from the left — slow violet
// matter drifting along, sparks of cold light, a bright leading edge that ripples.
//
// Drawn in art pixels (one art pixel = `art_pixel` screen pixels) on a rect `cells` art
// pixels big: the bar in its middle, `margin` art pixels round it for its dark edge
// and the glow of a reality that tears (`rupture` 0..1).

uniform vec2 cells = vec2(109.0, 15.0);
uniform float margin = 3.0;
// Filled share, 0..1.
uniform float level = 0.0;
uniform float time = 0.0;
// 0: calm; 0..1: the reality tears (the rupture's progress).
uniform float rupture = 0.0;
// The beat of a tearing reality, 0..1 (NelvarRifts.beat(): the rifts beat with it).
uniform float beat = 0.0;
// A flash over everything (the meter greets a new map), 0..1.
uniform float flash = 0.0;

const vec4 EDGE = vec4(0.02, 0.03, 0.05, 0.88);
const vec4 BACK = vec4(0.05, 0.05, 0.09, 0.9);
const vec3 FRAME = vec3(1.0);
const vec3 TORN = vec3(0.74, 0.55, 1.0);
const vec3 SURFACE = vec3(0.88, 0.8, 1.0);
const vec3 VOID[5] = vec3[5](
	vec3(0.13, 0.07, 0.27), vec3(0.22, 0.12, 0.43), vec3(0.33, 0.18, 0.62),
	vec3(0.46, 0.28, 0.8), vec3(0.62, 0.45, 0.95)
);

#include "res://locations/shared/pixel_noise.gdshaderinc"

vec3 void_ramp(float t, vec2 cell) {
	t = clamp(t, 0.0, 0.9999) * 4.0;
	int i = int(t);
	if ((t - float(i)) * 16.0 > bayer(cell) + 0.5) {
		i += 1;
	}
	return VOID[min(i, 4)];
}

// Distance (in art pixels, by the larger axis) from the bar's outline at a pixel's
// centre: a plain rectangle, square corners, so its frame, edge and glow stay square too.
float column(vec2 p) {
	vec2 q = abs(p - cells * 0.5) - (cells * 0.5 - margin);
	return max(q.x, q.y);
}

void fragment() {
	vec2 cell = floor(UV * cells);
	vec2 p = cell + 0.5;
	float d = column(p);
	vec4 color = vec4(0.0);
	if (d > 1.0) {
		// The glow of a tearing reality round the bar, dithered out.
		if (rupture > 0.0) {
			float glow = (1.0 - (d - 1.0) / (margin - 0.5)) * (0.35 + 0.65 * beat) * min(1.0, rupture * 4.0);
			if (glow * 16.0 > bayer(cell) + 0.5) {
				color = vec4(TORN, 0.55);
			}
		}
	} else if (d > 0.0) {
		color = EDGE;
	} else if (d > -1.0) {
		vec3 frame = mix(FRAME, TORN, beat * min(1.0, rupture * 3.0));
		// The frame breaks as the reality tears: pixels go dark, flickering.
		float crack = hash12(cell + floor(time * 9.0) * 0.37);
		if (rupture > 0.0 && crack < rupture * 0.22) {
			frame = mix(TORN * 0.35, frame, 0.25);
		}
		color = vec4(frame, 1.0);
	} else {
		// Inside: columns counted from the left of the glass.
		float first = margin + 1.0;
		float columns = cells.x - margin * 2.0 - 2.0;
		float col = cell.x - first;
		float filled = floor(level * columns + 0.5);
		// The leading edge ripples by a pixel, row by row.
		float ripple = step(0.62, value_noise(vec2(cell.y * 0.9, time * 1.7)));
		float end = filled - (filled > 0.0 && filled < columns ? ripple : 0.0);
		if (col < end) {
			// The Void, drifting along; a little brighter towards its edge.
			vec2 drift = vec2(cell.x * 0.27 - time * 0.55, cell.y * 0.33 + sin(time * 0.4 + cell.x * 0.21) * 0.6);
			float matter = fbm(drift);
			float depth = clamp(col / max(end, 1.0), 0.0, 1.0);
			float shade = matter * 0.85 + depth * 0.25 + rupture * beat * 0.25 - 0.08;
			vec3 c = void_ramp(shade, cell);
			// Sparks of cold light, drifting and blinking.
			float spark = hash12(vec2(floor(cell.x - time * 2.2), cell.y) + 3.1);
			if (spark > 0.975) {
				c = mix(c, SURFACE, 0.75);
			}
			if (col >= end - 1.0) {
				c = SURFACE;
			}
			color = vec4(c, 1.0);
		} else {
			color = BACK;
			// The glass catches a faint dashed line of light along its top.
			if (cell.y == first && mod(cell.x, 5.0) < 3.0) {
				color.rgb += vec3(0.05, 0.04, 0.08);
			}
		}
	}
	color.rgb = mix(color.rgb, vec3(1.0), flash * color.a);
	COLOR = color;
}
