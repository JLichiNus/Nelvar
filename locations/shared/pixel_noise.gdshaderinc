// Noise and dither shared by the maps' shaders (the same rules as NelvarPixelArt on the
// CPU side). Included once even if a shader's own include pulls it in again.
#ifndef NELVAR_PIXEL_NOISE
#define NELVAR_PIXEL_NOISE

// Ordered 4x4 Bayer thresholds 0..15 (bayer()).
const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0);

// Sine-free hashes stay stable for large cell coordinates.
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 hash32(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yzz) * p3.zyx);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Three octaves of value_noise, 0..1.
float fbm(vec2 p) {
	return (value_noise(p) * 0.5 + value_noise(p * 2.0 + 17.0) * 0.25
		+ value_noise(p * 4.0 + 41.0) * 0.125) / 0.875;
}

// The Bayer threshold (0..15) of an art pixel.
float bayer(vec2 art_pixel) {
	vec2 m = mod(art_pixel, 4.0);
	return BAYER[int(m.y) * 4 + int(m.x)];
}

// Ordered 4x4 Bayer threshold in [0, 1), computed (bayer4(); bayer2() is its 2x2 step).
float bayer2(vec2 a) {
	a = floor(a);
	return fract(a.x / 2.0 + a.y * a.y * 0.75);
}

float bayer4(vec2 a) {
	return bayer2(0.5 * a) * 0.25 + bayer2(a);
}

#endif
