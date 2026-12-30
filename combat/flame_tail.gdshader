shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// The fire streaming off something that burns as it flies (flame_tail.gd): one flame, wide and hot around it, thinning and
// reddening to a torn tip. Drawn on a quad: the thing is near the bottom, the tip at the top.

uniform vec4 hot : source_color = vec4(1.0, 0.72, 0.2, 1.0);
uniform vec4 flame : source_color = vec4(1.0, 0.3, 0.02, 1.0);
uniform vec4 cool : source_color = vec4(0.45, 0.05, 0.01, 1.0);

const float HEAD = 0.12;   // where the thing's middle is, of the quad's length
const float SPEED = 5.0;   // how fast it streams back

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
	float along = 1.0 - UV.y;
	float back = max(0.0, along - HEAD) / (1.0 - HEAD);  // 0 at the thing, 1 at the tip
	float streaks = noise(vec2(UV.x * 7.0, along * 3.5 - TIME * SPEED)) * 0.6 + noise(vec2(UV.x * 15.0, along * 6.0 - TIME * SPEED * 1.6)) * 0.4;
	float sway = (noise(vec2(3.0, along * 3.0 - TIME * SPEED * 0.6)) - 0.5) * 0.35 * back;
	float width = 0.8 * pow(1.0 - back, 0.75);
	if (along < HEAD) {  // rounded in front of it
		width = 0.8 * sqrt(max(0.0, 1.0 - pow(1.0 - along / HEAD, 2.0)));
	}
	float across = abs(UV.x * 2.0 - 1.0 + sway) / max(width, 0.001);
	float heat = (1.0 - across) - back * 0.35 + (streaks - 0.5) * (0.35 + 0.9 * back);
	ALBEDO = mix(mix(cool.rgb, flame.rgb, smoothstep(0.0, 0.3, heat)), hot.rgb, smoothstep(0.4, 0.8, heat));
	ALPHA = smoothstep(0.0, 0.3, heat) * step(across, 1.6);
}
