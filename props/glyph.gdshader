shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;
// The waypoint's glyph: glowing swirls turning slowly on the stone.

uniform sampler2D glyph : source_color, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float glow = 1.5;
uniform float spin_speed = 0.8;  // radians per second, negative = the other way

void fragment() {
	float a = TIME * spin_speed;
	vec2 at = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * (UV - 0.5) + 0.5;
	ALBEDO = tint.rgb * glow;
	ALPHA = texture(glyph, at).a * (0.85 + 0.15 * sin(TIME * 2.0));
}
