shader_type canvas_item;
render_mode unshaded;

// The intolerance meter (intolerance_bar.gd): an upright capsule in a white frame, a dark
// glass inside, and behind the glass the Void rising from below — slow violet matter
// drifting upwards, sparks of cold light, a bright surface that ripples.
//
// Drawn in art pixels (one art pixel = `art_pixel` screen pixels) on a rect `cells` art
// pixels big: the capsule in its middle, `margin` art pixels round it for its dark edge
// and the glow of a reality that tears (`rupture` 0..1).

uniform vec2 cells = vec2(15.0, 62.0);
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

// Signed distance (in art pixels) from the capsule's outline, at a pixel's centre.
float capsule(vec2 p) {
	vec2 center = cells * 0.5;
	vec2 half_size = cells * 0.5 - margin;
	float radius = half_size.x;
	vec2 q = abs(p - center) - (half_size - radius);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

void fragment() {
	vec2 cell = floor(UV * cells);
	vec2 p = cell + 0.5;
	float d = capsule(p);
	vec4 color = vec4(0.0);
	if (d > 1.0) {
		// The glow of a tearing reality round the capsule, dithered out.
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
		// Inside: rows counted from the bottom of the glass.
		float bottom = cells.y - margin - 2.0;
		float rows = cells.y - margin * 2.0 - 2.0;
		float row = bottom - cell.y;
		float filled = floor(level * rows + 0.5);
		// The surface ripples by a pixel, column by column.
		float ripple = step(0.62, value_noise(vec2(cell.x * 0.9, time * 1.7)));
		float top = filled - (filled > 0.0 && filled < rows ? ripple : 0.0);
		if (row < top) {
			// The Void, drifting upwards; a little brighter towards the surface.
			vec2 drift = vec2(cell.x * 0.33 + sin(time * 0.4 + cell.y * 0.21) * 0.6, cell.y * 0.27 + time * 0.55);
			float matter = fbm(drift);
			float depth = clamp(row / max(top, 1.0), 0.0, 1.0);
			float shade = matter * 0.85 + depth * 0.25 + rupture * beat * 0.25 - 0.08;
			vec3 c = void_ramp(shade, cell);
			// Sparks of cold light, rising and blinking.
			float spark = hash12(vec2(cell.x, floor(cell.y + time * 2.2)) + 3.1);
			if (spark > 0.975) {
				c = mix(c, SURFACE, 0.75);
			}
			if (row >= top - 1.0) {
				c = SURFACE;
			}
			color = vec4(c, 1.0);
		} else {
			color = BACK;
			// The glass catches a faint line of light down its left side.
			if (cell.x == margin + 1.0 && mod(cell.y, 5.0) < 3.0) {
				color.rgb += vec3(0.05, 0.04, 0.08);
			}
		}
	}
	color.rgb = mix(color.rgb, vec3(1.0), flash * color.a);
	COLOR = color;
}
