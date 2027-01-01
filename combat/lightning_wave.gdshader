shader_type spatial;
render_mode unshaded, depth_draw_never;
// An EMP's ring (ring_wave.gd): threads of static racing outward, jumping as they go, and sparks left crawling over the
// floor inside. Drawn on a square: the ring's centre is the middle. The threads are strike_mark.gdshader's.

uniform float reach = 0.0;  // the ring's radius, 1 = the square's edge
uniform float fade = 1.0;
uniform float seed = 0.0;   // each one looks a bit different
uniform vec4 color : source_color = vec4(1.0, 0.8, 0.31, 1.0);

const float FLICKER = 20.0;  // times a second the threads jump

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

float rough(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.3 + 7.0) * 0.3 + noise(p * 5.1 + 3.0) * 0.15;
}

// A jagged ring `at` from the middle, straying up to half of `jag` either way
float thread(vec2 p, float at, float jag, float thin, float jump) {
	float out_from = length(p);
	float stray = (rough(p / max(out_from, 0.001) * 5.0 + jump) - 0.5) * jag;
	return thin / (abs(out_from - at - stray) + thin);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float out_from = length(p);
	float jump = floor(TIME * FLICKER) * 3.7 + seed;
	float ring = pow(thread(p, reach * 0.97, 0.10, 0.006, jump), 1.2) + 0.8 * pow(thread(p, reach * 0.92, 0.18, 0.004, jump + 40.0), 1.3)
		+ 0.6 * pow(thread(p, reach * 0.8, 0.25, 0.003, jump + 80.0), 1.3);
	ring *= 0.5 + 0.9 * noise(p * 6.0 + jump);
	float inside = 1.0 - smoothstep(reach * 0.9, reach, out_from);
	float crawl = abs(rough(p * 9.0 + jump) - 0.5);  // thin lines where the noise crosses its middle
	float sparks = inside * pow(0.012 / (crawl + 0.012), 1.5) * smoothstep(0.45, 0.7, noise(p * 5.0 + jump));
	float front = inside * smoothstep(reach * 0.55, reach, out_from) * 0.35;
	float heat = ring + sparks + front;
	ALBEDO = mix(color.rgb * min(heat, 1.0), vec3(1.0, 0.95, 0.75), smoothstep(0.75, 1.5, heat)) * 1.3;
	ALPHA = clamp(heat, 0.0, 0.95) * fade * (1.0 - smoothstep(0.9, 1.0, out_from));
}
