shader_type canvas_item;
// A gem on the floor: every `interval` seconds a bright band sweeps across it, corner to corner.
// `region`: the frame's place in its sheet (UV x, y, w, h), so the sweep spans the gem, not the sheet.

uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
uniform float interval = 3.0;  // seconds from one glint to the next
uniform float sweep = 0.45;    // seconds one takes to cross
uniform float phase = 0.0;     // each gem's own offset, so they don't glint together
uniform float width = 0.04;    // of the gem
uniform float strength = 0.9;

void fragment() {
	vec4 tex = texture(TEXTURE, UV) * COLOR;
	vec2 p = (UV - region.xy) / region.zw;
	float t = mod(TIME + phase, interval) / sweep;  // 0..1 while crossing, then resting
	float d = abs((p.x + p.y) * 0.5 - mix(-0.2, 1.2, t));
	float band = (1.0 - smoothstep(0.0, width, d)) * step(t, 1.0);
	tex.rgb += vec3(band * strength) * tex.a;
	COLOR = tex;
}
