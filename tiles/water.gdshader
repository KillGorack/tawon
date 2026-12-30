shader_type spatial;
// Two copies of the water image drifting over each other.

uniform sampler2D albedo_texture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 deep_color : source_color = vec3(0.01, 0.05, 0.11);
uniform float speed = 0.03;
uniform float ripple = 0.35;   // how much the surface catches the light

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = world.xz / 2.8;
	vec3 a = texture(albedo_texture, at + TIME * speed * vec2(1.0, 0.4)).rgb;
	vec3 b = texture(albedo_texture, at * 0.7 - TIME * speed * vec2(0.5, 1.0)).rgb;
	float crest = dot(a * b, vec3(1.0));
	ALBEDO = mix(deep_color, (a + b) * 0.5, 0.6);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4((a.b - 0.5) * ripple, 0.0, (b.b - 0.5) * ripple, 0.0)).xyz);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	EMISSION = vec3(0.1, 0.35, 0.5) * smoothstep(0.35, 0.9, crest) * 0.6;
}
