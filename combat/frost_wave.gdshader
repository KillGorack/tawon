shader_type spatial;
render_mode unshaded, depth_draw_never;
// Frozen Gale's ring (ring_wave.gd): a frosty front with ragged edges and ice spikes, white where it
// leads and blue behind, leaving a broken mist inside. Drawn on a square: the ring's centre is the middle.

uniform float reach = 0.0;  // the ring's radius, 1 = the square's edge
uniform float fade = 1.0;
uniform float seed = 0.0;   // each cast looks a bit different
uniform vec4 frost : source_color = vec4(0.45, 0.78, 1.0, 1.0);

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
	float wobble = fbm(dir * 2.5 + seed);
	float spikes = pow(fbm(dir * 6.0 + seed * 3.1), 5.0) * 3.0;  // a few long ice points, unevenly spaced
	float grain = fbm(p * 7.0 + seed * 1.7 + dir * reach * 2.0);
	float r = reach * (0.93 + 0.1 * wobble) + reach * 0.12 * spikes;
	float edge = d - r;  // > 0 outside the front
	float front = (1.0 - smoothstep(0.0, 0.015, edge)) * smoothstep(-0.1 - 0.08 * wobble, 0.0, edge);
	float mist = step(d, r) * smoothstep(r * 0.2, r, d) * smoothstep(0.4, 0.8, grain) * 0.35;
	float body = front * (0.7 + 0.6 * grain);
	float white = pow(front, 2.0) * smoothstep(0.35, 0.7, grain);
	vec3 color = mix(frost.rgb, vec3(1.0), clamp(white * 1.4, 0.0, 1.0));
	ALBEDO = color;
	ALPHA = clamp(body + mist, 0.0, 1.0) * fade;
}
