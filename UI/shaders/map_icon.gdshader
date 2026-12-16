shader_type canvas_item;
// A Depth Map's small card icon (map_card.png) washed in its theme's colour (WorldTheme.card_tint), so maps
// tell apart at a glance in a slot: each pixel keeps its light and dark, and takes the colour by `strength`.

uniform vec4 frame_color : source_color = vec4(0.69, 0.44, 0.125, 1.0);
uniform float strength = 0.6;
const float MIDTONE = 0.55;  // the card's usual brightness: it becomes the full colour

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float light = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 tinted = clamp(frame_color.rgb * light / MIDTONE, 0.0, 1.0);
	COLOR = vec4(mix(c.rgb, tinted, strength), c.a);
}
