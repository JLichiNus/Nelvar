shader_type canvas_item;

// The Fire Giant's body (NelvarFireGiant): its rock as painted (TEXTURE), its seams from a
// mask painted with it (NelvarFireGiantArt.mask): R how much a texel is a seam, G its height
// up the body (0 the feet, 1 the top), B the core in its chest, A the boulder slot it belongs
// to (1: the body itself, (k + 1) / 8: slot k). The heat is drawn here, so the poses are
// never painted again when it changes:
// - seams lit below `fill` burn with `glow` (a flicker through them); above it they are grey
//   crust (it cools from the top down, lights again from the feet up);
// - `flash` turns them white before the steam;
// - `core` lights the core of its second phase;
// - a slot whose boulder is gone (`slots`) is a dark hollow, its seams still burning;
// - below `wade_line` (UV) it is under the lava, a bright line at the surface.
// The node's modulate (the hit flash) comes through a varying: COLOR in fragment() already
// holds the texture.

uniform sampler2D mask_tex : filter_nearest;
uniform float glow = 1.0;
uniform float fill = 1.0;
uniform float flash = 0.0;
uniform float core = 0.0;
uniform float time = 0.0;
uniform vec4 slots = vec4(1.0);
uniform float wade_line = 2.0;
uniform vec4 seam_hot : source_color = vec4(1.0, 0.46, 0.09, 1.0);
uniform vec4 seam_bright : source_color = vec4(1.0, 0.87, 0.38, 1.0);
uniform vec4 seam_cool : source_color = vec4(0.38, 0.35, 0.34, 1.0);
uniform vec4 seam_flash : source_color = vec4(1.0, 1.0, 0.94, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.69, 1.0);
uniform vec4 eye_color : source_color = vec4(1.0, 0.77, 0.25, 1.0);
uniform vec4 hollow_color : source_color = vec4(0.07, 0.04, 0.03, 1.0);
uniform vec4 lava_color : source_color = vec4(1.0, 0.55, 0.12, 1.0);

varying vec4 tint;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 rock = texture(TEXTURE, UV);
	if (rock.a < 0.01) {
		discard;
	}
	vec4 m = texture(mask_tex, UV);
	vec2 texel = floor(UV / TEXTURE_PIXEL_SIZE);
	if (UV.y > wade_line) {
		discard;
	}
	vec3 c = rock.rgb;
	float seam = m.r;
	// A boulder torn off: a hollow in its place.
	if (m.a < 0.9) {
		int slot = clamp(int(round(m.a * 8.0)) - 1, 0, 3);
		if (slots[slot] < 0.5) {
			c = hollow_color.rgb;
			seam = seam > 0.05 ? 1.0 : (hash(texel) < 0.12 ? 0.6 : 0.0);
		}
	}
	if (seam > 0.05) {
		bool lit = m.g <= fill + 0.001;
		float flicker = hash(texel + floor(time * 7.0)) * 0.25;
		vec3 hot = mix(seam_hot.rgb, seam_bright.rgb, clamp(seam * glow - 0.35 + flicker, 0.0, 1.0));
		vec3 cold = seam_cool.rgb * (0.85 + 0.15 * seam);
		vec3 burning = mix(cold, hot, clamp(glow * 1.2, 0.0, 1.0));
		c = lit ? burning : cold;
		// The edge of the fill burns brightest (the lava running up the seams).
		if (lit && fill < 0.999 && fill - m.g < 0.04) {
			c = seam_bright.rgb;
		}
		c = mix(c, seam_flash.rgb, flash);
	} else if (flash > 0.0) {
		c = mix(c, seam_flash.rgb, flash * 0.25);
	}
	if (m.b > 0.5 && core > 0.0) {
		float pulse = 0.75 + 0.25 * sin(time * 5.0 + hash(texel) * 2.0);
		c = mix(c, core_color.rgb * pulse + vec3(0.1), core * clamp(m.b, 0.0, 1.0));
	}
	// The surface of the lava it wades.
	if (UV.y > wade_line - TEXTURE_PIXEL_SIZE.y * 1.5) {
		c = lava_color.rgb;
	}
	COLOR = vec4(c * tint.rgb, rock.a * tint.a);
}
