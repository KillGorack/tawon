shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;  // light, not lit: the night does not darken it
// A Bespoke part's beam of light from the sky (Pickup), in its colour over what is behind it: brightest at the floor (the bottom of the
// rect), fading out toward the top, soft at the sides, with a slow shimmer rising up it.

uniform vec4 beam_color : source_color = vec4(1.0, 0.78, 0.25, 1.0);
uniform float strength = 0.45;
uniform float fade = 0.7;  // how much of its top fades out (a Procured part's: hardly any, it reaches the sky)
uniform float foot = 0.92;  // from here down it fades out again
uniform bool pool = false;  // the pool of light where it lands: a soft circle on the floor
uniform float shown = 0.0;  // fades in to 1

void fragment() {
	if (pool) {
		float d = length(UV * 2.0 - 1.0);  // 0 in the middle, 1 at the circle's edge
		float glow = pow(clamp(1.0 - d, 0.0, 1.0), 1.5);
		float pulse = 0.85 + 0.15 * sin(TIME * 2.0);
		ALBEDO = mix(beam_color.rgb, vec3(1.0), glow * glow * 0.4);
		ALPHA = glow * 0.75 * pulse * strength * shown;
	} else {
		float across = 1.0 - abs(UV.x * 2.0 - 1.0);  // 1 in the middle, 0 at the sides
		float core = pow(across, 3.0);  // a bright thin core in a soft edge
		float rise = smoothstep(0.0, fade, UV.y) * smoothstep(1.0, foot, UV.y);  // UV.y 1 at the floor; its top fades out, its foot is soft
		float shimmer = 0.85 + 0.15 * sin(UV.y * 40.0 + TIME * 4.0);
		float a = (core * 0.7 + across * 0.3) * rise * shimmer * strength * beam_color.a * shown;
		ALBEDO = mix(beam_color.rgb, vec3(1.0), core * 0.35);  // its colour, a paler core
		ALPHA = min(a, 0.95);
	}
}
