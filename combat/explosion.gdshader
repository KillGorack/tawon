shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;  // night doesn't dim it
// Makes the explosion look drawn: softens the fine detail, then paints it in six flat colours by brightness.
// The sheet's transparency stays.

uniform sampler2D sheet : filter_linear_mipmap;  // the colours below are picked by its values as they are in the file
uniform vec3 white_hot : source_color = vec3(1.0, 0.97, 0.82);
uniform vec3 yellow : source_color = vec3(1.0, 0.8, 0.3);
uniform vec3 orange : source_color = vec3(0.95, 0.5, 0.14);
uniform vec3 red : source_color = vec3(0.68, 0.22, 0.1);
uniform vec3 smoke : source_color = vec3(0.36, 0.31, 0.3);
uniform vec3 smoke_dark : source_color = vec3(0.23, 0.2, 0.21);
uniform float soften : hint_range(0.0, 8.0) = 4.0;  // px of the sheet blurred first: more = bigger, simpler shapes

const float EDGE = 0.012;  // how soft the line between two colours is

void fragment() {
	vec4 sum = vec4(0.0);
	float weights = 0.0;
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			vec2 at = vec2(float(x), float(y)) / 3.0;
			float weight = exp(-2.0 * dot(at, at));
			vec4 c = texture(sheet, UV + at * soften / vec2(textureSize(sheet, 0)));
			sum += vec4(c.rgb * c.a, c.a) * weight;
			weights += weight;
		}
	}
	vec3 rgb = sum.rgb / max(sum.a, 0.001);
	float bright = max(rgb.r, max(rgb.g, rgb.b));
	vec3 paint = mix(smoke_dark, smoke, smoothstep(0.13 - EDGE, 0.13 + EDGE, bright));
	paint = mix(paint, red, smoothstep(0.3 - EDGE, 0.3 + EDGE, bright));
	paint = mix(paint, orange, smoothstep(0.52 - EDGE, 0.52 + EDGE, bright));
	paint = mix(paint, yellow, smoothstep(0.8 - EDGE, 0.8 + EDGE, bright));
	paint = mix(paint, white_hot, smoothstep(0.65, 0.68, rgb.g) * smoothstep(0.38, 0.41, rgb.b));
	float alpha = sum.a / weights;
	ALBEDO = paint;
	ALPHA = alpha * smoothstep(0.08, 0.4, alpha);  // less haze around the shape
}
