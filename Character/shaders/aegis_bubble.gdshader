shader_type canvas_item;
// Frost Aegis (aegis_bubble.gd): the resource orbs' glass, tinted frost: clear-ish in the middle with a
// light drifting frost noise, thicker toward the edge, a glowing rim that breathes, and a holographic
// foil sheen (like a foil trading card) sweeping across it.

uniform vec4 frost : source_color = vec4(0.55, 0.85, 1.0, 1.0);
uniform float hollow = 0.55;  // how far out (0 = centre, 1 = edge) the glass starts to show
uniform float glow = 1.0;     // the rim's brightness (aegis_bubble.gd pulses it)
uniform float foil = 0.55;    // the rainbow sheen's strength
uniform float mist = 0.12;    // the noise in the middle
uniform float half_size = 128.0;  // px, half the glass frame (UV spans the whole sheet)

varying vec2 local;  // -1..1 across the frame

void vertex() {
	local = VERTEX / half_size;
}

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
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

vec3 rainbow(float t) {
	return 0.5 + 0.5 * cos(6.2832 * (t + vec3(0.0, 0.33, 0.67)));
}

void fragment() {
	vec4 glass = texture(TEXTURE, UV);
	float d = length(local);
	float inside = 1.0 - smoothstep(0.96, 1.0, d);
	float rim = smoothstep(hollow, 0.97, d);
	float band = exp(-pow((d - 0.93) / 0.06, 2.0)) * glow;  // the glowing edge
	// foil: diagonal rainbow bands sliding across, bent by noise and by the sphere's curve
	float n = fbm(local * 3.0 + TIME * 0.15);
	float sweep = dot(local, vec2(0.8, 0.6)) * 0.9 + d * d * 0.4 + n * 0.25 - TIME * 0.3;
	float sheen = pow(0.5 + 0.5 * sin(sweep * 6.2832), 2.0) * inside;
	vec3 holo = mix(rainbow(sweep * 0.7 + n * 0.2), vec3(1.0), 0.35) * sheen * foil;
	float frost_noise = smoothstep(0.45, 0.8, fbm(local * 5.0 - TIME * 0.1)) * mist * inside;
	vec3 color = mix(frost.rgb, glass.rgb, 0.45) + frost.rgb * band * 0.7 + holo;
	float alpha = glass.a * (0.1 + 0.75 * rim) + band * 0.6 + sheen * foil * 0.6 + frost_noise;
	COLOR = vec4(color, clamp(alpha, 0.0, 1.0));
}
