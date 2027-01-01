shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, shadows_disabled;
// The white-hot middle of a charged weapon's blast (shock_dome.gd), with rays: a square that always faces the camera.

uniform vec4 color : source_color = vec4(1.0);
uniform float fade = 1.0;
uniform float seed = 0.0;

float hash(float n) {
	return fract(sin(n * 127.1 + seed) * 43758.5453);
}

float ray(float turn, float count) {
	float at = turn * count;
	float i = floor(at);
	float u = smoothstep(0.0, 1.0, fract(at));
	return mix(hash(mod(i, count)), hash(mod(i + 1.0, count)), u);
}

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float turn = atan(p.y, p.x) / TAU + 0.5;
	float rays = pow(ray(turn, 23.0) * 0.6 + ray(turn, 57.0) * 0.4, 3.0);
	float edge = 1.0 - smoothstep(0.3, 1.0, d);
	float hot = 0.016 / (d * d + 0.012);
	float glow = pow(max(0.0, 1.0 - d), 2.5) * (0.5 + 1.6 * rays);
	ALBEDO = (mix(color.rgb, vec3(1.0), clamp(hot * 1.2, 0.0, 1.0)) * hot + color.rgb * glow) * edge * fade;
}
