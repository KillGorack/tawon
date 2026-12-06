shader_type canvas_item;
// Waypoint: the plain stone disc stays still; the swirl (white frame minus plain frame) is tinted
// and turns on the floor. The sprite shows swirl_frame; the plain frame is read alongside it.

uniform vec4 tint : source_color = vec4(1.0);
uniform float spin_speed = 0.8;          // radians per second, negative = the other way
uniform float frame_px = 128.0;
uniform float plain_frame = 0.0;
uniform float swirl_frame = 6.0;
uniform vec2 centre = vec2(64.0, 60.0);  // of the swirl, in frame pixels
uniform float flatten = 0.55;            // iso floor: the circle is this much shorter than wide
uniform float radius = 46.0;             // swirl edge, in frame pixels (across)

varying vec4 modulate;  // the hover highlight

void vertex() {
	modulate = COLOR;
}

vec2 sheet_uv(float frame, vec2 px, vec2 texel) {
	return (vec2(frame * frame_px, 0.0) + px) * texel;
}

void fragment() {
	vec2 px = UV / TEXTURE_PIXEL_SIZE - vec2(swirl_frame * frame_px, 0.0);  // pixel in this frame
	vec4 plain = texture(TEXTURE, sheet_uv(plain_frame, px, TEXTURE_PIXEL_SIZE));

	// Turn the point back around the centre, on the floor (un-flattened), and read the swirl there
	vec2 floor_pos = (px - centre) * vec2(1.0, 1.0 / flatten);
	float a = -TIME * spin_speed;
	floor_pos = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * floor_pos;
	vec2 from = centre + floor_pos * vec2(1.0, flatten);
	vec3 swirl = texture(TEXTURE, sheet_uv(swirl_frame, from, TEXTURE_PIXEL_SIZE)).rgb
		- texture(TEXTURE, sheet_uv(plain_frame, from, TEXTURE_PIXEL_SIZE)).rgb;
	swirl *= 1.0 - smoothstep(radius - 4.0, radius, length(floor_pos));

	COLOR = vec4(plain.rgb + swirl * tint.rgb, plain.a) * modulate;
}
