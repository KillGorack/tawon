shader_type canvas_item;
// Only the shape of a picture, in one pale colour: a thing not found yet

uniform vec4 shade : source_color = vec4(0.81, 0.74, 0.66, 0.3);

void fragment() {
	COLOR = vec4(shade.rgb, shade.a * texture(TEXTURE, UV).a);
}
