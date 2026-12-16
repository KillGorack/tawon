shader_type canvas_item;
// The bare robot (a slot with no part): its copper render as matte brushed steel. Each pixel keeps its
// light and dark, with a little extra contrast; the copper hue is dropped for a cool grey.

uniform vec4 steel : source_color = vec4(0.6, 0.63, 0.67, 1.0);
uniform float midtone = 0.75;   // the render's light that becomes the steel colour: higher = darker, less shine
uniform float contrast = 1.3;   // > 1: darks darker, lights lighter
uniform float brightest = 1.15; // cap on the lights, so nothing turns white

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float light = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 col = steel.rgb * clamp(pow(light / midtone, contrast), 0.0, brightest);
	COLOR = vec4(clamp(col, 0.0, 1.0), tex.a * COLOR.a);
}
