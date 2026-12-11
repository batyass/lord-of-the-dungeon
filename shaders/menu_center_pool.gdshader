shader_type canvas_item;

uniform vec4 tint : source_color = vec4(0.008, 0.007, 0.014, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.8;
uniform float radius : hint_range(0.0, 1.5) = 0.68;
uniform float softness : hint_range(0.01, 1.0) = 0.55;
uniform float bottom_strength : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(1.0, 0.9);
	float d = length(p);
	float center = (1.0 - smoothstep(radius - softness, radius, d)) * strength;
	float bottom = smoothstep(0.74, 1.0, UV.y) * bottom_strength;
	COLOR = vec4(tint.rgb, max(center, bottom));
}
