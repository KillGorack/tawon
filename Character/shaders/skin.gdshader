shader_type canvas_item;
// A monster's skin (see MonsterSkin): its sheet's dark-to-light becomes `ramp`. Strongly coloured
// spots (the spider's red mark) keep their own colour, brightened to stand out on the new skin.

uniform sampler2D ramp : repeat_disable, filter_linear;
uniform float sheet_brightest = 0.17;  // the base sheet's brightest pixel (the spider is near black)

varying vec4 tint;  // modulate: hit flashes, chill, grade tint

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float light = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 col = texture(ramp, vec2(sqrt(clamp(light / sheet_brightest, 0.0, 1.0)), 0.5)).rgb;
	float saturation = max(tex.r, max(tex.g, tex.b)) - min(tex.r, min(tex.g, tex.b));
	col = mix(col, min(tex.rgb * 3.0, vec3(1.0)), smoothstep(0.03, 0.08, saturation));
	COLOR = vec4(col, tex.a) * tint;
}
