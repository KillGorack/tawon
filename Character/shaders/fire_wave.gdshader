shader_type canvas_item;
render_mode unshaded;
// Fire's burst (frost_wave.gd with FIRE_SHADER: Napalm, Firestorm): a ragged ring of flame flat on the floor,
// yellow-white where it leads and deep orange behind, flickering, leaving glowing embers inside.
// Drawn on a square: the ring's centre is the middle.

uniform float reach = 0.0;  // the ring's radius, 1 = the square's edge
uniform float fade = 1.0;
uniform float seed = 0.0;   // each burst looks a bit different
uniform vec4 flame : source_color = vec4(1.0, 0.42, 0.08, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.9, 0.45, 1.0);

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

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	vec2 dir = p / max(d, 0.0001);  // noise by direction: no seam around the ring
	float flicker = fbm(dir * 3.0 + seed + vec2(TIME * 3.0, 0.0));
	float tongues = pow(fbm(dir * 7.0 + seed * 2.3 - vec2(0.0, TIME * 4.0)), 3.0) * 2.0;  // licks of flame past the front
	float grain = fbm(p * 6.0 + seed * 1.7 + vec2(0.0, TIME * 2.0));
	float r = reach * (0.9 + 0.12 * flicker) + reach * 0.15 * tongues;
	float edge = d - r;  // > 0 outside the front
	float front = (1.0 - smoothstep(0.0, 0.04, edge)) * smoothstep(-0.3 - 0.12 * flicker, 0.0, edge);
	float embers = step(d, r) * smoothstep(0.45, 0.8, grain) * 0.75;
	float scorch = step(d, r) * 0.25;  // the floor it passed darkens a little
	float body = clamp(front * (0.9 + 0.8 * grain), 0.0, 1.0);
	float white = pow(front, 2.5) * smoothstep(0.3, 0.7, grain);
	vec3 color = mix(flame.rgb, hot.rgb, clamp(white * 1.6, 0.0, 1.0));
	color = mix(color, vec3(0.95, 0.25, 0.05), embers * (1.0 - front));
	color = mix(vec3(0.12, 0.04, 0.02), color, clamp(body + embers, 0.0, 1.0));  // scorch: dark between the embers
	COLOR = vec4(color, clamp(body + embers + scorch, 0.0, 1.0) * fade);
}
