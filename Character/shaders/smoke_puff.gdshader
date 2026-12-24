shader_type canvas_item;
// A smoke puff (ground_aura.gd's particles): plays the 8 x 8 sheet once over its life, as CanvasItemMaterial's
// particle animation does, fades in and out (the sheet loops, so the fade comes from here), and glows in the
// buff's element colour; the sheet's dark parts are see-through.

uniform int h_frames = 8;
uniform int v_frames = 8;
uniform vec4 color : source_color = vec4(1.0, 1.0, 1.0, 1.0);  // the element's
uniform float emission = 1.4;  // how brightly the coloured smoke glows
uniform float opacity = 0.6;   // how see-through it is overall (the gear shows through)

varying float life;

void vertex() {
	float h = float(h_frames);
	float v = float(v_frames);
	float total = h * v;
	float frame = clamp(floor(INSTANCE_CUSTOM.z * total), 0.0, total - 1.0);  // through its life, once
	VERTEX.xy /= vec2(h, v);
	UV /= vec2(h, v);
	UV += vec2(mod(frame, h) / h, floor((frame + 0.5) / h) / v);
	life = INSTANCE_CUSTOM.y;  // 0 when it starts, 1 when it ends
}

void fragment() {
	vec4 smoke = texture(TEXTURE, UV);
	float light = dot(smoke.rgb, vec3(0.299, 0.587, 0.114));
	float fade = sin(life * PI);  // in, then out
	// the sheet's dark parts are see-through: only its light shows, in the element's colour
	float alpha = smoke.a * smoothstep(0.05, 0.6, light) * fade * opacity;
	COLOR = vec4(color.rgb * emission, alpha * COLOR.a);
}
