shader_type spatial;
render_mode unshaded, depth_draw_never;
// A burn (floor_mark.gd): dark and ragged at the edge, with cracks that glow until they cool.

uniform float heat = 1.0;
uniform float fade = 1.0;
uniform float seed = 0.0;
uniform vec4 glow : source_color = vec4(1.0, 0.3, 0.03, 1.0);
uniform float size = 1.0;  // metres from its middle to its edge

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

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float ragged = noise(p * 4.0 + seed) * 0.6 + noise(p * 11.0 + seed) * 0.4;
	float shape = 1.0 - smoothstep(0.25, 0.95, length(p) + (ragged - 0.5) * 0.7);
	float cracks = 1.0 - smoothstep(0.0, 0.09, abs(noise(p * size * 2.6 + seed * 2.0) - 0.5));
	float lit = heat * clamp(cracks + 0.5 * heat * shape, 0.0, 1.0);
	ALBEDO = mix(vec3(0.015, 0.01, 0.01), glow.rgb, lit);
	ALPHA = shape * fade * mix(0.7, 0.95, lit);
}
