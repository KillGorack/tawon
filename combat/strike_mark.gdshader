shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;
// Where lightning is about to land (strike_mark.gd): threads of static crackling round its edge, flaring up as the bolt
// comes, and the floor inside starting to glow.

uniform vec4 color : source_color = vec4(1.0, 0.8, 0.31, 1.0);
uniform float filled = 0.0;  // 0 to 1: how near the bolt is
uniform float seed = 0.0;
uniform float room = 1.25;   // the drawn square reaches this far past the edge, for the threads

const float FLICKER = 14.0;  // times a second the threads jump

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
	vec2 p = (UV * 2.0 - 1.0) * room;
	float out_from = length(p);
	float jump = floor(TIME * FLICKER) * 3.7 + seed;
	float ring = pow(thread(p, 0.95, 0.2, 0.014, jump), 1.3) + 0.7 * pow(thread(p, 0.93, 0.32, 0.009, jump + 40.0), 1.4);
	ring *= 0.5 + 0.8 * noise(p * 2.5 + jump);  // brighter here, fainter there
	float inside = 1.0 - smoothstep(0.1, 1.05, out_from + (rough(p * 3.0 + seed) - 0.5) * 0.5);
	float heat = ring * mix(1.0, 1.6, filled * filled) + inside * filled * 0.3;
	heat *= 1.0 - smoothstep(1.0, room - 0.01, out_from);
	float dark = inside * 0.35;  // so it shows on a light floor too
	ALBEDO = mix(color.rgb * min(heat, 1.0), vec3(1.0, 0.95, 0.75), smoothstep(0.75, 1.5, heat)) * 1.3;
	ALPHA = clamp(max(heat, dark), 0.0, 0.95);
}
