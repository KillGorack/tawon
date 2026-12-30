shader_type spatial;
render_mode cull_disabled;
// The crystal bug's rainbow wings, seen half through. The colours run along the wing (UV = where on it), wavy, and slide
// as it turns to or from the camera.

uniform float seen_through = 0.3;

float noise(vec2 at) {
	vec2 cell = floor(at);
	vec2 f = smoothstep(0.0, 1.0, fract(at));
	vec4 r = fract(sin(vec4(dot(cell, vec2(127.1, 311.7)), dot(cell + vec2(1, 0), vec2(127.1, 311.7)),
		dot(cell + vec2(0, 1), vec2(127.1, 311.7)), dot(cell + vec2(1, 1), vec2(127.1, 311.7)))) * 43758.5);
	return mix(mix(r.x, r.y, f.x), mix(r.z, r.w, f.x), f.y);
}

void fragment() {
	float facing = 1.0 - abs(dot(NORMAL, VIEW));
	float hue = fract(UV.y + noise(UV * vec2(4.0, 7.0)) * 0.7 + facing);
	vec3 rainbow = clamp(abs(mod(hue * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
	ALBEDO = mix(rainbow, vec3(1.0), 0.15) * 0.7;
	EMISSION = ALBEDO * 0.35;
	ROUGHNESS = 0.15;
	ALPHA = 1.0 - seen_through;
}
