shader_type canvas_item;
// The Ice tomb's frost on the ground (NelvarIceTomb): a cone of texels, opened from the
// Frostbound outward by `progress`, then melted by `fade`. Everything is worked out here, a
// texel at a time: painting it in GDScript stopped the frame of the cast.

/// A texel of the world grid, pixels.
uniform float texel = 3.0;
/// The cone over the ground (depth counts double): its length, where it looks, the cosine of
/// half its angle.
uniform float reach = 420.0;
uniform vec2 aim = vec2(1.0, 0.0);
uniform float half_cos = 0.57;
/// Another pattern of frost each cast.
uniform int pattern = 0;
uniform vec4 frost : source_color = vec4(0.84, 0.93, 1.0, 1.0);
uniform vec4 deep : source_color = vec4(0.59, 0.77, 0.96, 1.0);
uniform vec4 spike : source_color = vec4(1.0);
uniform float progress = 0.0;
uniform float fade = 1.0;

varying vec2 local;

/// 0..1 for a texel, the same every frame.
float roll(ivec2 cell) {
	uint h = uint(cell.x) * 374761393u + uint(cell.y) * 668265263u + uint(pattern) * 2246822519u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	h = (h ^ (h >> 16u)) * 2654435769u;
	return float((h ^ (h >> 15u)) & 65535u) / 65536.0;
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec2 cell = floor(local / texel);
	vec2 ground = (cell + 0.5) * texel * vec2(1.0, 2.0);
	float away = length(ground);
	float share = away / reach;
	float chance = roll(ivec2(cell));
	bool aside = away > texel * 2.0 && dot(ground, aim) < away * half_cos;
	// The frost thins toward the cone's edge.
	if (share > 1.0 || share > progress || aside || chance > 0.97 - share * 0.35) {
		COLOR = vec4(0.0);
	} else {
		vec3 color = chance < 0.05 ? spike.rgb : (chance < 0.2 ? deep.rgb : frost.rgb);
		float front = 1.0 - smoothstep(0.0, 0.06, progress - share);
		COLOR = vec4(mix(color, vec3(1.0), front * 0.8), (0.3 + 0.6 * front) * fade);
	}
}
