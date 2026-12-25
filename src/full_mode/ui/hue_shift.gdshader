// Gives a newcomer their own suit and hair colours from an existing sheet
// (issue #52). Strong colours turn, and grey, white and black cloth is dyed.
// Warm pixels of medium strength are skin, light or dark, and keep their look.
shader_type canvas_item;

uniform float hue : hint_range(0.0, 1.0) = 0.0;
// 1.0 for a portrait: its plain backdrop, the colour in the corner, stays.
uniform float keep_backdrop : hint_range(0.0, 1.0) = 0.0;

// The colour of the node alone; in fragment() COLOR already holds the texture.
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

vec3 rgb_to_hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-6)), d / (q.x + 1e-6), q.x);
}

vec3 hsv_to_rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

void fragment() {
	vec4 pixel = texture(TEXTURE, UV);
	vec3 hsv = rgb_to_hsv(pixel.rgb);
	vec3 turned = hsv_to_rgb(vec3(fract(hsv.x + hue), hsv.yz));
	// Black hair and cloth take the dye too, or the figure is a dark blot.
	float is_dark = 1.0 - smoothstep(0.12, 0.42, hsv.z);
	vec3 dye = hsv_to_rgb(vec3(hue, 0.36 + 0.2 * is_dark, 1.0));
	vec3 cloth = pixel.rgb * dye + dye * 0.16 * is_dark;
	float is_warm = 1.0 - smoothstep(0.1, 0.14, abs(fract(hsv.x + 0.45) - 0.5));
	// The hue of a nearly black pixel means nothing, so those are never skin.
	float is_skin = is_warm * smoothstep(0.05, 0.1, hsv.y) * smoothstep(0.16, 0.28, hsv.z);
	vec3 look = mix(cloth, pixel.rgb, is_skin);
	// Orange trims and red hair are warm as well, but stronger or brighter than skin.
	float warm_strong = max(smoothstep(0.66, 0.74, hsv.y),
			smoothstep(0.42, 0.5, hsv.y) * smoothstep(0.52, 0.64, hsv.z));
	float is_strong = mix(smoothstep(0.5, 0.62, hsv.y), warm_strong, is_warm) * smoothstep(0.18, 0.3, hsv.z);
	look = mix(look, turned, is_strong);
	vec3 backdrop = texture(TEXTURE, vec2(0.01)).rgb;
	float is_backdrop = keep_backdrop * (1.0 - smoothstep(0.05, 0.09, distance(pixel.rgb, backdrop)));
	COLOR = vec4(mix(look, pixel.rgb, is_backdrop), pixel.a) * tint;
}
