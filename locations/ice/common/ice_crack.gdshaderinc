// The cracks round a point where the ice gives: under the Wanderer on thin and melting ice
// (ice_common.gdshaderinc), before the crevasse opens (cave/crevasse.gdshader).
#ifndef NELVAR_ICE_CRACK
#define NELVAR_ICE_CRACK

#include "res://locations/shared/pixel_noise.gdshaderinc"

// Lines of a crack spreading from its centre: a few jagged rays and their branches.
bool on_crack(vec2 rel, float radius, float growth, vec2 seed) {
	float r = length(rel);
	if (r > radius * growth + 0.5) {
		return false;
	}
	if (r < 1.2) {
		return true;
	}
	float angle = atan(rel.y, rel.x);
	float a0 = hash12(seed) * 6.2831;
	for (int k = 0; k < 6; k++) {
		float ak = a0 + float(k) * 1.0472 + (hash12(seed + float(k) * 3.1) - 0.5) * 0.7;
		ak += sin(r * 0.55 + float(k) * 1.7) * 0.14;
		float da = abs(mod(angle - ak + 3.14159, 6.2831) - 3.14159);
		float reach = radius * (0.65 + hash12(seed + float(k) * 7.7) * 0.35);
		if (r < reach * growth && da * r < 0.6) {
			return true;
		}
		float fork = reach * 0.45;
		if (r > fork && r < reach * 0.85 * growth) {
			float side = hash12(seed + float(k)) < 0.5 ? -0.55 : 0.55;
			float db = abs(mod(angle - ak - side + 3.14159, 6.2831) - 3.14159);
			if (db * r < 0.55 && (r - fork) < reach * 0.4) {
				return true;
			}
		}
	}
	return false;
}

#endif
