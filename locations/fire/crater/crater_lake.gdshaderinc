// The lake of lava and its capes, exactly as NelvarCraterData.lava_depth() has them: the
// floor (crater_ground.gdshader) draws the shore from it, the eruption (eruption_lava.gdshader)
// floods the map out from the same shore. NelvarCraterMain gives the floor the uniforms, the
// eruption copies them from it.

// The lake (a NelvarRadial).
uniform vec2 lake_center;
uniform vec2 lake_axes = vec2(1640.0, 1540.0);
uniform float lake_amp[6];
uniform float lake_phase[6];
// Capes: base and tip (world), then the half width at the base and at the tip, the
// wobble and its phase.
uniform vec4 cape_line[6];
uniform vec4 cape_form[6];
uniform int cape_count = 0;
uniform float cape_blend = 48.0;

float smooth_max(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return max(a, b) + h * h * k * 0.25;
}

// NelvarRadial.signed_distance of the lake.
float lake_sd(vec2 world) {
	vec2 offset = world - lake_center;
	float angle = atan(offset.y, offset.x);
	float c = cos(angle);
	float s = sin(angle);
	float radius = lake_axes.x * lake_axes.y
		/ sqrt(lake_axes.y * lake_axes.y * c * c + lake_axes.x * lake_axes.x * s * s);
	float bend = 1.0;
	for (int i = 0; i < 6; i++) {
		bend += lake_amp[i] * cos(float(i + 2) * angle + lake_phase[i]);
	}
	return radius * bend - length(offset);
}

// NelvarCraterData.Cape.signed_distance.
float cape_sd(int c, vec2 world) {
	vec2 base = cape_line[c].xy;
	vec2 axis = cape_line[c].zw - base;
	float t = clamp(dot(world - base, axis) / max(dot(axis, axis), 0.0001), 0.0, 1.0);
	float width = mix(cape_form[c].x, cape_form[c].y, t) * (1.0 + cape_form[c].z * sin(t * 9.0 + cape_form[c].w));
	return width - length(world - (base + axis * t));
}

// NelvarCraterData.lava_depth: positive in the lake's lava, world units.
float lava_depth(vec2 world) {
	float ground = -lake_sd(world);
	if (ground > 600.0) {
		return -ground;
	}
	for (int c = 0; c < 6; c++) {
		if (c >= cape_count) {
			break;
		}
		ground = smooth_max(ground, cape_sd(c, world), cape_blend);
	}
	return -ground;
}
