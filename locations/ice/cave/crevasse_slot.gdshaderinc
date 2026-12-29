// The crevasse the cave drops the Wanderer into (cave_expulsion.gd), shared by its picture
// (crevasse.gdshader) and the floor that parts over it (crevasse_floor.gdshader), so that the
// floor ends where the crevasse begins. In art pixels of the floor from the Wanderer's feet.
#ifndef NELVAR_CREVASSE_SLOT
#define NELVAR_CREVASSE_SLOT

// Along the crevasse, and across it (to its south side).
uniform vec2 axis = vec2(1.0, 0.0);
uniform vec2 across = vec2(0.0, 1.0);
// Another crevasse each time.
uniform float salt = 0.0;
// Its half-width at the Wanderer, and how far from them it has split.
uniform float gap = 0.0;
uniform float run = 0.0;

#include "res://locations/shared/pixel_noise.gdshaderinc"

// It closes this far from the Wanderer.
const float LENGTH = 330.0;

float knot(float i, float seed) {
	return hash12(vec2(i, seed + salt)) - 0.5;
}

// A zigzag of straight runs `pitch` long.
float zigzag(float s, float pitch, float seed) {
	float t = s / pitch;
	float i = floor(t);
	return mix(knot(i, seed), knot(i + 1.0, seed), t - i);
}

// The line it splits along: how far across it lies at `s`; through the Wanderer at 0.
float split_line(float s) {
	return (zigzag(s, 23.0, 3.0) - zigzag(0.0, 23.0, 3.0)) * 24.0 + (zigzag(s, 6.0, 9.0) - zigzag(0.0, 6.0, 9.0)) * 5.0;
}

// Its half-width at `s`.
float half_gap(float s) {
	float far = s / LENGTH;
	return gap * max(1.0 - far * far, 0.0) * clamp((run - abs(s)) / 24.0, 0.0, 1.0);
}

#endif
