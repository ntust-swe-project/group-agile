// Look of a machine without power or still to be built (issue #52): greyer and
// darker, or see-through in the colour of a blueprint.
shader_type canvas_item;

uniform float grey : hint_range(0.0, 1.0) = 0.0;
uniform float blueprint : hint_range(0.0, 1.0) = 0.0;
const vec3 BLUE = vec3(0.42, 0.82, 1.0);

void fragment() {
	vec4 pixel = texture(TEXTURE, UV);
	float light = dot(pixel.rgb, vec3(0.299, 0.587, 0.114));
	vec3 shade = mix(pixel.rgb, vec3(light) * 0.5, grey);
	shade = mix(shade, BLUE * (0.35 + 0.65 * light), blueprint);
	// Not times COLOR: that already holds the texture, so the picture would darken itself.
	COLOR = vec4(shade, pixel.a * mix(1.0, 0.45, blueprint));
}
