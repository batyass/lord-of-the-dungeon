shader_type canvas_item;

// Teinte les textures blanches des particules Kenney, garde un coeur
// presque blanc et assombrit le bord de la lueur : les particules restent
// lisibles sur les fonds sombres comme sur les fonds clairs (niveau 3).
uniform float core_white : hint_range(0.0, 1.0) = 0.3;
uniform float core_power : hint_range(0.5, 8.0) = 2.2;
uniform float rim_dark : hint_range(0.0, 1.0) = 0.08;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float a = tex.a;
	float body = smoothstep(0.06, 0.55, a);
	vec3 base = mix(COLOR.rgb * rim_dark, COLOR.rgb, body);
	vec3 col = mix(base, vec3(1.0), pow(clamp(a, 0.0, 1.0), core_power) * core_white);
	COLOR = vec4(col, a * COLOR.a);
}
