shader_type canvas_item;
// Recolours grey art (the map card's bezel and stone panel) in the game's palette: each pixel's brightness
// picks a colour along dark -> mid -> light, so the grain and highlights stay and only the hue changes
uniform vec4 dark : source_color = vec4(0.165, 0.094, 0.047, 1.0);   // #2a180c
uniform vec4 mid : source_color = vec4(0.624, 0.463, 0.286, 1.0);    // #9f7649, the UI's bronze
uniform vec4 light : source_color = vec4(0.953, 0.886, 0.769, 1.0);  // #f3e2c4, the UI's cream

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 rgb = l < 0.5 ? mix(dark.rgb, mid.rgb, l * 2.0) : mix(mid.rgb, light.rgb, (l - 0.5) * 2.0);
	COLOR = vec4(rgb, c.a);
}
