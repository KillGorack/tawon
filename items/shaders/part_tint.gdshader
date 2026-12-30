shader_type canvas_item;
// A body part tinted by its prefix's colour (AffixData.color): each pixel keeps its light and dark,
// the colour replaces its hue. Black bits stay dark; the brightest highlights stay near white.
// With glow_color set (a Bespoke part's icon), a pulsing halo of it surrounds the part.

uniform vec4 tint_color : source_color = vec4(1.0);
uniform float strength = 1.0;   // 1 = all tint, 0 = the part's own colours
uniform float midtone = 0.45;   // the parts' usual light (copper): it becomes the full colour
uniform vec4 glow_color : source_color = vec4(0.0);  // alpha 0 = no halo
uniform float glow_radius = 5.0;  // in texels
uniform bool grey = false;  // a shattered part: grey and faded, none of its own colour

varying vec4 modulate;  // the node's modulate alone, without the texture

void vertex() {
	modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float light = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 tinted = tint_color.rgb * clamp(light / midtone, 0.0, 1.6);
	tinted = mix(tinted, vec3(1.0), smoothstep(0.6, 1.0, light) * 0.35);
	// only the modulate: the render's own colour (copper or grey) never colours the tint
	vec4 part = vec4(mix(tex.rgb, clamp(tinted, 0.0, 1.0), strength), tex.a) * modulate;
	if (grey) {
		part = vec4(vec3(light * 0.8), tex.a * modulate.a * 0.4);
	}
	if (glow_color.a > 0.0) {
		float near = 0.0;  // how close the part is: 1 next to it, 0 glow_radius away
		for (int ring = 1; ring <= 3; ring++) {
			float r = glow_radius * float(ring) / 3.0;
			for (int i = 0; i < 12; i++) {
				float a = float(i) * 0.5236;
				float seen = texture(TEXTURE, UV + vec2(cos(a), sin(a)) * r * TEXTURE_PIXEL_SIZE).a;
				near = max(near, seen * (1.0 - float(ring - 1) / 3.0));
			}
		}
		float pulse = 0.75 + 0.25 * sin(TIME * 3.0);
		float halo = near * glow_color.a * pulse;
		part = vec4(mix(glow_color.rgb, part.rgb, part.a), max(part.a, halo));
	}
	COLOR = part;
}
