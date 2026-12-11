shader_type canvas_item;
render_mode unshaded;

// Fine film grain for the menu overlay. It softens the painted backdrop so the
// gold type sits on it like the parchment UI of a FromSoftware title screen.
uniform float amount : hint_range(0.0, 0.3) = 0.06;
uniform float scale = 820.0;
uniform vec3 tint : source_color = vec3(0.92, 0.88, 0.8);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float n = hash(floor(SCREEN_UV * scale));
	// Stronger at the edges, quiet behind the reading area.
	float edge = smoothstep(0.08, 0.62, length(SCREEN_UV - vec2(0.5)));
	COLOR = vec4(tint, n * amount * (0.45 + 0.55 * edge));
}
