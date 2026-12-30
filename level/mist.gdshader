shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Layered drifting clouds: far layers are larger, darker and slower; near layers are lighter and faster.

uniform vec3 mist : source_color = vec3(0.812, 0.741, 0.659);  // the clouds' lightest shade
uniform vec2 wind = vec2(0.02, 0.006);
const float PARALLAX = 0.025;  // screens the clouds shift for each metre the view moves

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
float layer(vec2 uv, vec2 scroll, float scale, float speed, float seed, float cover) {
	vec2 p = (uv + scroll * speed * 0.5) * scale + wind * TIME * speed + seed;
	p += 0.6 * vec2(fbm(p + TIME * 0.01), fbm(p + 5.2 - TIME * 0.01));
	return smoothstep(cover, cover + 0.3, fbm(p));
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);  // the whole screen, behind everything
}

void fragment() {
	vec2 uv = SCREEN_UV * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, -1.0);
	vec2 scroll = vec2(dot(CAMERA_POSITION_WORLD, INV_VIEW_MATRIX[0].xyz), -dot(CAMERA_POSITION_WORLD, INV_VIEW_MATRIX[1].xyz)) * PARALLAX;

	vec3 col = mist * 0.1;
	col = mix(col, mist * 0.35, layer(uv, scroll, 1.5, 1.0, 0.0, 0.40) * 0.9);
	col = mix(col, mist * 0.6, layer(uv, scroll, 2.5, 2.0, 17.0, 0.50) * 0.6);
	col = mix(col, mist * 0.9, layer(uv, scroll, 4.0, 4.0, 43.0, 0.58) * 0.35);
	ALBEDO = col;
}
