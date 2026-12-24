shader_type canvas_item;
render_mode unshaded;  // light, not lit: the night does not darken it
// A Bespoke part's beam of light from the sky (Pickup), in its colour over what is behind it: brightest at the floor (the bottom of the
// rect), fading out toward the top, soft at the sides, with a slow shimmer rising up it.

uniform vec4 beam_color : source_color = vec4(1.0, 0.78, 0.25, 1.0);
uniform float strength = 1.0;
uniform float fade = 0.7;  // how much of its top fades out (a Procured part's: hardly any, it reaches the sky)
uniform bool pool = false;  // the pool of light where it lands: a soft iso ellipse on the floor (its rect is 2:1)

void fragment() {
	if (pool) {
		float d = length(UV * 2.0 - 1.0);  // 0 in the middle, 1 at the ellipse's edge
		float glow = pow(clamp(1.0 - d, 0.0, 1.0), 1.5);
		float pulse = 0.85 + 0.15 * sin(TIME * 2.0);
		COLOR = vec4(mix(beam_color.rgb, vec3(1.0), glow * glow * 0.4), glow * 0.95 * pulse * strength * COLOR.a);
	} else {
		float across = 1.0 - abs(UV.x * 2.0 - 1.0);  // 1 in the middle, 0 at the sides
		float core = pow(across, 3.0);  // a bright thin core in a soft edge
		float rise = smoothstep(0.0, fade, UV.y);  // UV.y 1 at the floor; its top fades out
		float shimmer = 0.85 + 0.15 * sin(UV.y * 40.0 + TIME * 4.0);
		float a = (core * 0.7 + across * 0.3) * rise * shimmer * strength * beam_color.a * COLOR.a;  // COLOR.a: the fade-in
		COLOR = vec4(mix(beam_color.rgb, vec3(1.0), core * 0.35), min(a, 0.95));  // its colour, a paler core
	}
}
