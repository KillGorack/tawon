shader_type canvas_item;
// A Procured part's card (ItemSlot.make_card) and its slot (ui.gd _item_slot): over its panel, two layers of soft noise drifting different
// ways, a deep and a bright shade of its grade colour. Only the panel: the text on it is drawn plain.

uniform vec4 shine_color : source_color = vec4(1.0, 0.63, 0.0, 1.0);
uniform float strength = 0.35;
uniform float scale = 1.0;  // how fine the noise is (a slot's: finer, to suit its size)
varying vec2 local;  // in px from the card's corner

void vertex() {
	local = VERTEX * scale;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {  // smooth value noise, 0..1
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float a = noise(local * 0.012 + vec2(TIME * 0.25, TIME * 0.08));   // big, drifting right
	float b = noise(local * 0.025 + vec2(-TIME * 0.18, TIME * 0.22));  // finer, drifting up-left
	float n = a * 0.6 + b * 0.4;
	vec3 deep = shine_color.rgb * vec3(0.55, 0.3, 0.15);  // a burnt shade
	vec3 bright = mix(shine_color.rgb, vec3(1.0, 0.95, 0.7), 0.35);
	COLOR.rgb = mix(COLOR.rgb, mix(deep, bright, smoothstep(0.3, 0.8, n)), strength * n);
}
