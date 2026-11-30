shader_type canvas_item;

// =====================================================
// Shader background malam sekolah (Godot 4)
// Pasang di TextureRect / Sprite2D yang memakai gambar bg
// =====================================================

group_uniforms kamera;
uniform float zoom_base : hint_range(1.0, 1.2) = 1.06;
uniform float zoom_breathe : hint_range(0.0, 0.05) = 0.012;
uniform float drift_amount : hint_range(0.0, 0.03) = 0.012;
uniform float drift_speed : hint_range(0.0, 0.5) = 0.08;

group_uniforms bintang;
uniform float star_twinkle : hint_range(0.0, 1.0) = 0.6;
uniform float star_speed : hint_range(0.0, 8.0) = 2.5;
uniform float star_area_y : hint_range(0.1, 0.8) = 0.5;
uniform float star_sensitivity : hint_range(0.01, 0.2) = 0.05;
uniform bool debug_star_mask = false;

group_uniforms bulan;
uniform vec2 moon_pos = vec2(0.582, 0.309);
uniform float moon_radius : hint_range(0.05, 0.6) = 0.22;
uniform float moon_glow : hint_range(0.0, 1.0) = 0.25;
uniform vec3 moon_color : source_color = vec3(0.75, 0.82, 1.0);

group_uniforms kabut;
uniform float mist_strength : hint_range(0.0, 0.6) = 0.18;
uniform vec3 mist_color : source_color = vec3(0.25, 0.35, 0.55);

group_uniforms warna;
uniform vec3 tint : source_color = vec3(0.92, 0.98, 1.08);
uniform float saturation : hint_range(0.0, 1.5) = 0.9;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.55;
uniform float grain_strength : hint_range(0.0, 0.1) = 0.03;
// gelapkan sisi kiri supaya tombol/teks menu lebih kebaca
uniform float ui_dim_left : hint_range(0.0, 0.8) = 0.25;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.0;
		a *= 0.5;
	}
	return v;
}

float lum(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	float t = TIME;

	// --- gerak kamera pelan (zoom napas + melayang) ---
	float zoom = zoom_base + sin(t * 0.25) * zoom_breathe;
	vec2 drift = vec2(sin(t * drift_speed), cos(t * drift_speed * 0.7)) * drift_amount;
	vec2 suv = clamp((UV - 0.5) / zoom + 0.5 + drift, vec2(0.0), vec2(1.0));
	vec3 col = texture(TEXTURE, suv).rgb;

	// --- bintang berkedip ---
	// bintang = titik terang kecil di langit (high-pass dari 4 tetangga)
	vec2 px = TEXTURE_PIXEL_SIZE * 3.0;
	float l = lum(col);
	float ln = (lum(texture(TEXTURE, suv + vec2(px.x, 0.0)).rgb)
			+ lum(texture(TEXTURE, suv - vec2(px.x, 0.0)).rgb)
			+ lum(texture(TEXTURE, suv + vec2(0.0, px.y)).rgb)
			+ lum(texture(TEXTURE, suv - vec2(0.0, px.y)).rgb)) * 0.25;
	float hp = l - ln;
	float sky = 1.0 - smoothstep(star_area_y - 0.1, star_area_y, suv.y);
	float star = smoothstep(star_sensitivity, star_sensitivity * 3.0, hp) * sky;
	float phase = hash21(floor(suv / (TEXTURE_PIXEL_SIZE * 6.0)));
	float tw = 0.5 + 0.5 * sin(t * star_speed + phase * 18.8496);
	col *= 1.0 + star * (tw - 0.5) * star_twinkle * 2.0;
	col += vec3(0.6, 0.7, 1.0) * star * tw * star_twinkle * 0.25;

	// --- glow bulan berdenyut pelan ---
	float aspect = TEXTURE_PIXEL_SIZE.y / TEXTURE_PIXEL_SIZE.x;
	float md = length((suv - moon_pos) * vec2(aspect, 1.0));
	float glow = 1.0 - smoothstep(0.0, moon_radius, md);
	glow *= glow;
	float pulse = 0.85 + 0.15 * sin(t * 0.6);
	col += moon_color * glow * moon_glow * pulse;

	// --- kabut tipis di dekat tanah ---
	vec2 muv = vec2(UV.x * 3.0 + t * 0.02, UV.y * 6.0);
	float m = fbm(muv + fbm(muv * 0.5 - t * 0.01));
	float band = smoothstep(0.62, 0.82, UV.y) * (1.0 - 0.5 * smoothstep(0.9, 1.0, UV.y));
	col += mist_color * m * band * mist_strength;

	// --- color grading ---
	col *= tint;
	col = mix(vec3(lum(col)), col, saturation);

	// --- redup sisi kiri untuk area UI ---
	col *= 1.0 - ui_dim_left * (1.0 - smoothstep(0.0, 0.5, UV.x));

	// --- vignette ---
	float vig = 1.0 - smoothstep(0.25, 0.85, length((UV - 0.5) * vec2(1.0, 1.1)));
	col *= mix(1.0, vig, vignette_strength);

	// --- film grain ---
	float gr = hash21(UV * vec2(1920.0, 1080.0) + fract(t) * 100.0) - 0.5;
	col += gr * grain_strength;

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
	if (debug_star_mask) {
		COLOR = vec4(vec3(star), 1.0);
	}
}