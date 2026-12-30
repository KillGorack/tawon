shader_type spatial;
// A monster's skin (MonsterSkin): its model's dark-to-light becomes `ramp`, in metal. Strongly coloured
// spots (the spider's red mark) keep their own colour, brightened to stand out on the new skin.

uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D ramp : source_color, repeat_disable, filter_linear;
uniform float brightest = 0.5;  // the lightest the model's own texture gets

void fragment() {
	vec3 own = texture(albedo_texture, UV).rgb * albedo_color.rgb;
	float light = dot(own, vec3(0.299, 0.587, 0.114));
	vec3 skin = texture(ramp, vec2(sqrt(clamp(light / brightest, 0.0, 1.0)), 0.5)).rgb;
	skin = max(mix(vec3(dot(skin, vec3(0.299, 0.587, 0.114))), skin, 1.8), vec3(0.0));  // the light washes colours out
	float saturation = max(own.r, max(own.g, own.b)) - min(own.r, min(own.g, own.b));
	float mark = smoothstep(0.1, 0.25, saturation);
	ALBEDO = mix(skin * 1.4, min(own * 2.0, vec3(1.0)), mark);
	METALLIC = 0.7 * (1.0 - mark);
	ROUGHNESS = 0.42;
}
