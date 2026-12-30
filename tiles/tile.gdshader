shader_type spatial;
// Every block and tree.

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 albedo_color : source_color = vec3(1.0);
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform float normal_depth = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D glow_texture : hint_default_black, filter_linear_mipmap;  // where it glows, in its own colour
uniform float glow = 1.5;

void fragment() {
	vec3 color = texture(albedo_texture, UV).rgb * albedo_color;
	ALBEDO = color;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	EMISSION = color * texture(glow_texture, UV).r * glow;
}
