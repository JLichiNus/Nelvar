shader_type canvas_item;
// The last frame of the run behind its summary: broken into big pixels, drained of
// colour and darkened, so it reads as a memory of the place and not as the game.

// Blocks across the picture's width: about one block per art pixel and a half.
uniform float blocks_across = 280.0;
uniform float saturation = 0.18;
uniform float brightness = 0.26;
// Darker towards the top and bottom edges, where the text is, in whole bands.
uniform float edge_shade = 0.45;
uniform float bands = 8.0;
uniform vec3 tint : source_color = vec3(0.55, 0.6, 0.8);

void fragment() {
	vec2 size = vec2(textureSize(TEXTURE, 0));
	float block = max(1.0, floor(size.x / blocks_across));
	vec2 uv = (floor(UV * size / block) + 0.5) * block / size;
	vec3 color = texture(TEXTURE, uv).rgb;
	float luma = dot(color, vec3(0.299, 0.587, 0.114));
	vec3 drained = mix(vec3(luma) * tint * 1.6, color, saturation) * brightness;
	float edge = abs(UV.y - 0.5) * 2.0;
	edge = floor(edge * bands) / bands;
	drained *= 1.0 - edge_shade * edge * edge;
	COLOR = vec4(drained, 1.0);
}
