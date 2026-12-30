shader_type canvas_item;
// Mysterious liquid inside a round orb: swirling glow, drifting sparks and a rippling surface.
// `fill` is 0 (empty) to 1 (full). Draw the glass texture on top.

uniform float fill : hint_range(0.0, 1.0) = 1.0;
uniform vec4 deep_color : source_color = vec4(0.02, 0.06, 0.22, 1.0);
uniform vec4 glow_color : source_color = vec4(0.25, 0.65, 1.0, 1.0);
uniform vec4 empty_color : source_color = vec4(0.0, 0.0, 0.0, 0.45);
uniform float radius = 0.46;  // inside of the glass, in UV
uniform vec3 light_dir = vec3(-0.5, -0.6, 0.65);  // from the top-left, toward the viewer
uniform float seed = 0.0;  // shifts the pattern and its timing, so two orbs never look the same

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
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.1 + vec2(3.1, 1.7);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	float t = TIME + seed;
	vec2 p = UV - 0.5;
	float r = length(p);
	float inside = 1.0 - smoothstep(radius - 0.01, radius, r);

	// Liquid surface: the fill level plus two travelling ripples
	float surface = (0.5 + radius) - fill * radius * 2.0;
	surface += sin(UV.x * 13.0 + t * 2.2) * 0.008 + sin(UV.x * 7.0 - t * 1.4) * 0.006;
	float liquid = smoothstep(surface - 0.004, surface + 0.004, UV.y);

	// Sphere normal at this point, used to bend the swirl and shade the liquid
	vec2 sp = p / radius;
	float z = sqrt(max(1.0 - dot(sp, sp), 0.0));
	vec3 n = vec3(sp, z);

	// Swirl: noise warped by noise, slowly rising, wrapped around the sphere
	vec2 q = sp / (z + 0.6) * 2.5 + vec2(seed, t * 0.15);
	vec2 warp = vec2(fbm(q + t * 0.1), fbm(q + 7.3 - t * 0.12));
	float swirl = fbm(q + warp * 1.8);
	vec3 col = mix(deep_color.rgb, glow_color.rgb, smoothstep(0.35, 0.85, swirl));

	// Sparks: sparse bright motes drifting upward
	vec2 g = UV * vec2(14.0, 10.0) + vec2(0.0, t * 0.6);
	vec2 cell = floor(g);
	vec2 spot = vec2(hash(cell), hash(cell + 3.7)) * 0.6 + 0.2;
	float twinkle = 0.5 + 0.5 * sin(t * 3.0 + hash(cell) * 6.28);
	float spark = step(0.8, hash(cell + 11.0)) * smoothstep(0.12, 0.0, length(fract(g) - spot)) * twinkle;
	col += glow_color.rgb * spark;

	// Sphere shading: lit side, darker limb, soft highlight, faint glow at the rim
	float diffuse = clamp(dot(n, normalize(light_dir)), 0.0, 1.0);
	col *= mix(0.25, 1.15, diffuse) * mix(0.55, 1.0, z);
	float highlight = pow(clamp(dot(reflect(-normalize(light_dir), n), vec3(0.0, 0.0, 1.0)), 0.0, 1.0), 24.0);
	col += vec3(highlight) * 0.6;
	col += glow_color.rgb * pow(r / radius, 4.0) * 0.25;

	// Bright line at the surface
	col += glow_color.rgb * smoothstep(0.02, 0.0, abs(UV.y - surface)) * 0.8;

	vec4 liquid_col = vec4(col, 1.0);
	COLOR = mix(empty_color, liquid_col, liquid) * vec4(1.0, 1.0, 1.0, inside);
}
