shader_type canvas_item;

// Animated battle backgrounds, one look per level:
//   1 - The Underworld    : flowing lava, rising embers, drifting nebula motes
//   2 - The Surface       : sunlit pollen, slow mist
//   3 - The Celestial Realm: twinkling stars, aurora ribbons, golden stardust
//
// Everything is procedural, so the backgrounds animate without extra textures
// or particle nodes. effect_strength fades the whole layer in and out when the
// level (and therefore the artwork) changes.

uniform int effect_mode : hint_range(0, 3) = 0;
uniform float effect_strength : hint_range(0.0, 2.0) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	float n = hash21(p);
	return vec2(n, hash21(p + n + 17.17));
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 4; i++) {
		value += amplitude * value_noise(p);
		p = p * 2.03 + vec2(11.7, 5.3);
		amplitude *= 0.5;
	}
	return value;
}

// Glowing motes on a jittered grid. `drift` is measured in cells per second.
// Each mote fades out before it wraps, so the tiling never shows a seam.
float mote_field(vec2 uv, float scale, vec2 drift, float seed, float radius, float twinkle_speed, float aspect) {
	vec2 grid = uv * vec2(scale * aspect, scale);
	vec2 cell = floor(grid);
	vec2 local = fract(grid);
	float total = 0.0;
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		vec2 rnd = hash22(cell + vec2(seed + fi * 37.0, seed * 1.7 + fi * 11.0));
		float speed = 0.55 + 0.9 * rnd.x;
		vec2 center = fract(vec2(rnd.x, rnd.y) + drift * TIME * speed);
		float shape = smoothstep(radius, 0.0, length(local - center));
		float twinkle = 0.45 + 0.55 * (0.5 + 0.5 * sin(TIME * twinkle_speed * (0.6 + rnd.x) + rnd.y * 40.0));
		float fade_x = smoothstep(0.0, 0.18, center.x) * smoothstep(1.0, 0.82, center.x);
		float fade_y = smoothstep(0.0, 0.18, center.y) * smoothstep(1.0, 0.82, center.y);
		total += shape * twinkle * fade_x * fade_y;
	}
	return total;
}

// Fixed stars with a soft four-point flare and an individual twinkle phase.
float star_field(vec2 uv, float scale, float seed, float aspect) {
	vec2 grid = uv * vec2(scale * aspect, scale);
	vec2 cell = floor(grid);
	vec2 local = fract(grid);
	float total = 0.0;
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		vec2 rnd = hash22(cell + vec2(seed + fi * 23.0, seed * 2.3 + fi * 5.0));
		if (rnd.x > 0.62) {
			vec2 center = vec2(0.2 + hash21(cell + fi * 3.1) * 0.6, 0.2 + rnd.y * 0.6);
			vec2 d = local - center;
			float core = smoothstep(0.035, 0.0, length(d));
			float flare = smoothstep(0.11, 0.0, abs(d.x)) * smoothstep(0.015, 0.0, abs(d.y))
				+ smoothstep(0.11, 0.0, abs(d.y)) * smoothstep(0.015, 0.0, abs(d.x));
			float twinkle = pow(0.5 + 0.5 * sin(TIME * (1.3 + rnd.y * 2.4) + rnd.x * 47.0), 3.0);
			total += (core + flare * 0.45) * (0.35 + 0.65 * twinkle);
		}
	}
	return total;
}

// Aurora curtain: vertical rays of varying height rise from a wavy base and
// fade upward, the way the painted aurora in the Underworld sky reads.
float aurora_curtains(vec2 uv, float seed, float base_y, float height, float speed) {
	float total = 0.0;
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		float x = uv.x + fi * 0.09;
		float base = base_y + fi * 0.035
			+ sin(x * 4.6 + TIME * 0.10 * speed + seed + fi * 1.9) * 0.03
			+ (fbm(vec2(x * 3.0 + TIME * 0.02 * speed, seed + fi)) - 0.5) * 0.075;
		float n = fbm(vec2(x * 24.0 + TIME * 0.05 * speed, seed * 2.0 + fi * 4.0));
		float ray_height = height * (0.25 + 0.75 * n);
		float above = base - uv.y;
		float curtain = smoothstep(-0.004, 0.012, above)
			* (1.0 - smoothstep(ray_height * 0.25, ray_height, above));
		float rays = 0.15 + 0.85 * smoothstep(0.34, 0.7, n);
		total += curtain * rays;
	}
	float edge = smoothstep(0.0, 0.12, uv.x) * smoothstep(1.0, 0.88, uv.x);
	return total * edge;
}

// Bright veins crawling through the lava lake at the bottom of the map.
float lava_flow(vec2 uv) {
	vec2 flow_uv = vec2(uv.x * 5.0 - TIME * 0.10, uv.y * 9.0 + TIME * 0.045);
	float flow = fbm(flow_uv);
	float veins = smoothstep(0.38, 0.72, flow);
	float band = smoothstep(0.76, 0.93, uv.y);
	float pulse = 0.65 + 0.35 * sin(TIME * 1.9 - uv.x * 8.0 + flow * 7.0);
	return band * (0.18 + veins * 0.82 * pulse);
}

void fragment() {
	vec2 uv = UV;
	float aspect = SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 0.000001);

	float warp_x = 0.0;
	vec3 glow = vec3(0.0);

	if (effect_mode == 1) {
		// Heat shimmer above the lava, then embers rising out of it.
		float heat_zone = smoothstep(0.5, 0.66, uv.y) * (1.0 - smoothstep(0.78, 0.92, uv.y));
		float shimmer = sin(uv.y * 70.0 - TIME * 4.0 + value_noise(vec2(uv.x * 6.0, uv.y * 5.0 - TIME * 0.7)) * 8.0);
		warp_x = shimmer * 0.0024 * heat_zone;

		float embers = mote_field(uv, 7.0, vec2(0.04, -0.62), 3.7, 0.075, 3.6, aspect);
		float embers_fine = mote_field(uv, 14.0, vec2(-0.03, -1.0), 13.1, 0.06, 5.2, aspect);
		// Same particles as `embers` with a wider radius, used as a warm halo.
		float ember_glow = mote_field(uv, 7.0, vec2(0.04, -0.62), 3.7, 0.17, 3.6, aspect);
		float ember_mask = 0.18 + 0.82 * smoothstep(0.3, 0.92, uv.y);
		glow += vec3(1.0, 0.46, 0.14) * (embers * 0.9 + embers_fine * 0.4) * ember_mask;
		glow += vec3(1.0, 0.32, 0.08) * ember_glow * ember_mask * 0.18;

		float nebula_dust = mote_field(uv, 7.0, vec2(0.02, 0.015), 27.4, 0.04, 1.4, aspect);
		float sky_mask = smoothstep(0.72, 0.2, uv.y);
		glow += vec3(0.55, 0.38, 1.0) * nebula_dust * sky_mask * 0.5;

		glow += vec3(1.0, 0.62, 0.22) * lava_flow(uv) * 0.32;
	} else if (effect_mode == 2) {
		// Pollen catching the sunset light over the field.
		float pollen = mote_field(uv, 8.0, vec2(0.09, -0.05), 5.1, 0.05, 2.0, aspect);
		float pollen_fine = mote_field(uv, 16.0, vec2(0.14, -0.09), 9.4, 0.06, 3.4, aspect);
		float field_mask = smoothstep(0.2, 0.5, uv.y) * (1.0 - smoothstep(0.86, 1.0, uv.y));
		glow += vec3(1.0, 0.84, 0.55) * (pollen * 0.7 + pollen_fine * 0.38) * field_mask;

		float mist_mask = smoothstep(0.4, 0.62, uv.y) * (1.0 - smoothstep(0.8, 0.98, uv.y));
		float mist = fbm(vec2(uv.x * 2.2 + TIME * 0.035, uv.y * 5.0 - TIME * 0.015));
		glow += vec3(1.0, 0.66, 0.42) * smoothstep(0.42, 0.8, mist) * mist_mask * 0.16;

		float sun_haze = mote_field(uv, 5.0, vec2(0.01, 0.008), 41.0, 0.09, 0.8, aspect);
		float sun_mask = 1.0 - smoothstep(0.1, 0.4, distance(uv, vec2(0.5, 0.36)));
		glow += vec3(1.0, 0.75, 0.45) * sun_haze * sun_mask * 0.5;
	} else if (effect_mode == 3) {
		float stars = star_field(uv, 11.0, 2.0, aspect);
		float sky_mask = 1.0 - smoothstep(0.5, 0.72, uv.y);
		glow += vec3(0.82, 0.88, 1.0) * stars * sky_mask;

		float aurora_a = aurora_curtains(uv, 1.7, 0.27, 0.15, 0.8);
		float aurora_b = aurora_curtains(uv, 8.3, 0.20, 0.09, 0.5);
		glow += vec3(0.28, 0.95, 0.65) * aurora_a * 0.20;
		glow += vec3(0.6, 0.4, 1.0) * aurora_b * 0.11;

		float stardust = mote_field(uv, 9.0, vec2(0.05, -0.16), 7.3, 0.05, 2.6, aspect);
		float cloud_mask = smoothstep(0.58, 0.8, uv.y);
		glow += vec3(1.0, 0.82, 0.55) * stardust * cloud_mask * 0.55;
	}

	warp_x *= effect_strength;
	vec2 sample_uv = clamp(uv + vec2(warp_x, 0.0), vec2(0.0), vec2(1.0));
	vec4 base = texture(TEXTURE, sample_uv);
	COLOR = vec4(base.rgb + glow * effect_strength, base.a);
}
