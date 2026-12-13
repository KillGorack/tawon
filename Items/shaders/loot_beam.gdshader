shader_type canvas_item;
render_mode unshaded;  // light, not lit: the night does not darken it
// A Bespoke part's beam of light from the sky (Pickup), in its colour over what is behind it: brightest at the floor (the bottom of the
// rect), fading out toward the top, soft at the sides, with a slow shimmer rising up it.

uniform vec4 beam_color : source_color = vec4(1.0, 0.78, 0.25, 1.0);
uniform float strength = 1.0;

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);  // 1 in the middle, 0 at the sides
	float core = pow(across, 3.0);  // a bright thin core in a soft edge
	float rise = smoothstep(0.0, 0.7, UV.y);  // UV.y 1 at the floor; the top third fades out
	float shimmer = 0.85 + 0.15 * sin(UV.y * 40.0 + TIME * 4.0);
	float a = (core * 0.7 + across * 0.3) * rise * shimmer * strength * beam_color.a * COLOR.a;  // COLOR.a: the fade-in
	COLOR = vec4(mix(beam_color.rgb, vec3(1.0), core * 0.35), min(a, 0.85));  // its colour, a paler core
}
