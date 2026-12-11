shader_type canvas_item;
render_mode unshaded;

// Soft cinematic vignette for the menu panorama. The centre stays clear so the
// three castles keep their detail, while the corners sink into shadow.
uniform float strength : hint_range(0.0, 1.0) = 0.62;
uniform float softness : hint_range(0.1, 1.2) = 0.86;
uniform vec4 tint : source_color = vec4(0.015, 0.012, 0.025, 1.0);

void fragment() {
	vec2 uv = UV - vec2(0.5);
	uv.x *= 1.22;
	float dist = length(uv);
	float shade = smoothstep(0.28, softness, dist);
	COLOR = vec4(tint.rgb, shade * strength);
}
