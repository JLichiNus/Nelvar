shader_type canvas_item;
render_mode unshaded;

// An island cracking and sinking into the clouds (falling_island.gd): its art made smaller by
// `zoom` as it goes down, still drawn a texel an art pixel of the world, so it does not blur or
// crawl; the cracks of the pieces it will break into (island_cells.gdshader), the Void's light
// in them; at the end it pales and dissolves in the clouds.

uniform float zoom = 1.0;
// Its pieces; without them it does not crack (too far to be seen).
uniform sampler2D cells : filter_nearest;
uniform bool has_cells = false;
// 0..1: how many of the cracks are open and how wide; their light.
uniform float cracks = 0.0;
uniform float glow = 0.5;
// No cracks nearer than this to a point (the Wanderer), art pixels from the art's corner.
uniform vec2 spared = vec2(0.0);
uniform float spare_reach = 0.0;
// 0..1: paling into the clouds, then dissolving in them.
uniform float fog = 0.0;
uniform float melt = 0.0;

#include "res://locations/shared/pixel_noise.gdshaderinc"

const float ART = 4.0;
const vec3 CLOUD = vec3(214.0, 222.0, 242.0) / 255.0;
const vec3 VOID_DEEP = vec3(0.13, 0.06, 0.27);
const vec3 VOID_GLOW = vec3(0.62, 0.38, 1.0);
const vec3 VOID_CORE = vec3(0.95, 0.9, 1.0);

varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 at = floor(world / ART);
	vec2 uv = UV + ((at + 0.5) * ART - world) * TEXTURE_PIXEL_SIZE / (ART * zoom);
	vec4 color = textureLod(TEXTURE, uv, 0.0);
	if (color.a < 0.5 || any(notEqual(clamp(uv, 0.0, 1.0), uv)) || melt * 16.0 > bayer(at) + 0.5) {
		discard;
	}
	if (has_cells && cracks > 0.0) {
		vec4 cell = textureLod(cells, uv, 0.0);
		float far = length(uv / TEXTURE_PIXEL_SIZE - spared);
		float open = clamp(cracks * 1.7 - cell.a * 0.9, 0.0, 1.0);
		open *= smoothstep(spare_reach * 0.6, spare_reach + 1.0, far);
		float wide = open * 2.3;
		float edge = cell.b * 16.0;
		if (edge < wide * 0.34 * glow + 0.1 && open > 0.3) {
			color.rgb = VOID_CORE;
		} else if (edge < wide * 0.6) {
			color.rgb = mix(VOID_DEEP, VOID_GLOW, glow);
		} else if (edge < wide) {
			color.rgb = VOID_DEEP;
		} else if (edge < wide + 2.5 * glow && open > 0.35 && bayer(at) < 6.0) {
			// Its light on the grass beside it.
			color.rgb = mix(color.rgb, VOID_GLOW, 0.45);
		}
	}
	COLOR = vec4(mix(color.rgb, CLOUD, fog), 1.0);
}
