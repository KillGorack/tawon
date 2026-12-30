shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// A colour laid over a whole model (walker.gd): flat for a flash; for a lasting tint mostly along its edges, so the model's
// own shading stays visible. Both sides, as half of some models (mirrored legs) is inside out.

uniform vec4 color : source_color = vec4(0.0);
uniform float edges = 1.0;  // 0 = flat, 1 = along the edges

void fragment() {
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	ALBEDO = color.rgb;
	ALPHA = clamp(color.a * mix(1.0, 0.3 + 2.6 * edge, edges), 0.0, 1.0);
}
