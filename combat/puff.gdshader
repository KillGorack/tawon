shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// One particle of puff.gd, facing the camera: a lick of flame or wisp of mist (ragged, eaten away as it ages), or a spark
// (small and round). Its colour is the particle's, deeper toward its edge.

uniform float ragged : hint_range(0.0, 1.0) = 1.0;

varying float age;
varying float seed;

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

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
	MODELVIEW_MATRIX[3].z += 0.6;  // toward the camera: it looks the same from there, but the floor doesn't cut it off
	age = INSTANCE_CUSTOM.y;
	seed = fract(INSTANCE_CUSTOM.x * 7.13) * 50.0;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float flicker = noise(p * 1.8 + vec2(seed, seed + age * 3.0)) * 0.65 + noise(p * 4.5 + vec2(seed, age * 5.0)) * 0.35;
	float shape = 1.0 - length(p) - ragged * ((1.0 - flicker) * 0.75 + age * 0.35);
	ALBEDO = mix(pow(COLOR.rgb, vec3(1.0 + 2.2 * ragged)), COLOR.rgb, smoothstep(0.05, 0.42, shape));
	ALPHA = COLOR.a * smoothstep(0.0, mix(0.6, 0.16, ragged), shape);
}
