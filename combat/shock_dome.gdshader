shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
// One dome of a charged weapon's blast (shock_dome.gd): a lumpy, boiling shell, its rim torn into streaks and gaps, with
// shreds of smoke across it.

uniform vec4 color : source_color = vec4(1.0);
uniform float fade = 1.0;
uniform float seed = 0.0;

const float LUMPS = 0.16;  // how far it strays from a sphere, of its radius

varying vec3 local;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1, 0, 0)), u.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), u.x), u.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), u.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), u.x), u.y), u.z);
}

float fbm(vec3 p) {
	return noise(p) * 0.5 + noise(p * 2.1 + 5.0) * 0.28 + noise(p * 4.3 + 11.0) * 0.14 + noise(p * 8.7 + 3.0) * 0.08;
}

vec3 lumpy(vec3 way) {
	float far = noise(way * 2.2 + seed + TIME * 0.8) * 0.65 + noise(way * 6.0 - seed + TIME * 1.5) * 0.35;
	return way * (1.0 + (far - 0.6) * LUMPS);
}

void vertex() {
	local = normalize(VERTEX);
	vec3 side = normalize(cross(local, abs(local.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 up = cross(side, local);
	vec3 here = lumpy(local);
	vec3 along = lumpy(normalize(local + side * 0.05)) - here;
	vec3 above = lumpy(normalize(local + up * 0.05)) - here;
	vec3 out_from = normalize(cross(along, above));
	NORMAL = dot(out_from, local) < 0.0 ? -out_from : out_from;
	VERTEX = here * length(VERTEX);
}

void fragment() {
	vec3 to_eye = PROJECTION_MATRIX[3][3] > 0.5 ? vec3(0.0, 0.0, 1.0) : VIEW;  // the game's camera has no perspective
	float across = 1.0 - clamp(dot(normalize(NORMAL), to_eye), 0.0, 1.0);  // 1 at the rim
	vec3 drift = local * 3.0 + seed + vec3(0.0, -TIME * 0.7, 0.0);
	float smoke = fbm(drift + 1.6 * fbm(drift * 1.7));  // bent by itself: wisps, not blobs
	float torn = smoothstep(0.36, 0.66, smoke);
	float streaks = smoothstep(0.35, 0.8, noise(vec3(local.x * 16.0, local.y * 3.0, local.z * 16.0) + seed));
	float rim = pow(across, 4.0) * torn * (0.35 + 1.1 * streaks);
	float shreds = pow(across, 1.3) * pow(torn, 2.0) * 0.28;
	float hot = pow(across, 9.0) * torn * streaks;
	ALBEDO = (color.rgb * (rim + shreds) + vec3(1.0, 0.95, 0.85) * hot * 0.7) * fade;
}
