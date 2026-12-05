shader_type canvas_item;
// Layered drifting clouds: far layers are larger, darker and slower; near layers are lighter and faster.

uniform vec4 sky_color : source_color = vec4(0.106, 0.063, 0.039, 1.0);  // Near Black
uniform vec4 far_color : source_color = vec4(0.322, 0.224, 0.141, 1.0);  // Dark Copper
uniform vec4 mid_color : source_color = vec4(0.557, 0.459, 0.361, 1.0);  // Antique Brass
uniform vec4 near_color : source_color = vec4(0.812, 0.741, 0.659, 1.0); // Soft Sand
uniform vec2 wind = vec2(0.02, 0.006);
uniform vec2 scroll = vec2(0.0);  // extra offset, e.g. from the camera, so the clouds shift as the view moves

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

// Cloud cover (0..1) for one layer
float layer(vec2 uv, float scale, float speed, float seed, float cover) {
	vec2 p = (uv + scroll * speed * 0.5) * scale + wind * TIME * speed + seed;
	p += 0.6 * vec2(fbm(p + TIME * 0.01), fbm(p + 5.2 - TIME * 0.01));
	return smoothstep(cover, cover + 0.3, fbm(p));
}

void fragment() {
	vec2 uv = FRAGCOORD.xy * SCREEN_PIXEL_SIZE;
	uv.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;

	vec3 col = sky_color.rgb;
	col = mix(col, far_color.rgb, layer(uv, 1.5, 1.0, 0.0, 0.40) * 0.9);
	col = mix(col, mid_color.rgb, layer(uv, 2.5, 2.0, 17.0, 0.50) * 0.6);
	col = mix(col, near_color.rgb, layer(uv, 4.0, 4.0, 43.0, 0.58) * 0.35);
	COLOR = vec4(col, 1.0);
}
