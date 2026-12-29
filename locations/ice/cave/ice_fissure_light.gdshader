shader_type canvas_item;
render_mode unshaded, blend_add;

// The violet light a crack of the tearing cave throws on the ice round it (ice_fissure.gd), over
// the dusk. The texture is the crack itself, blurred: a texel per few art pixels. The light
// falls in a few flat dithered steps, one per art pixel.

// The crack's map, its start and its way in it, art pixels.
uniform vec2 size = vec2(64.0);
uniform vec2 start;
uniform vec2 way = vec2(1.0, 0.0);
// How far it has run, 0..1, and how bright the Void shines in it.
uniform float reach = 0.0;
uniform float glow = 0.4;

const vec3 VOID_LIGHT = vec3(0.42, 0.2, 0.86);
const float STEPS = 4.0;

#include "res://locations/shared/pixel_noise.gdshaderinc"

void fragment() {
	vec2 p = floor(UV * size);
	float along = dot(p - start, way) / max(dot(way, way), 1.0);
	float lit = texture(TEXTURE, (p + 0.5) / size).r * 2.6 * smoothstep(reach + 0.02, reach - 0.06, along);
	lit = clamp(lit, 0.0, 1.0) * glow;
	lit = floor(lit * STEPS + (bayer(p) + 0.5) / 16.0) / STEPS;
	COLOR = vec4(VOID_LIGHT * lit, 1.0);
}
