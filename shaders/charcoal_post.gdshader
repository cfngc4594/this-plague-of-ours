shader_type canvas_item;

// Stage 6 Lightweight Atmospheric Charcoal Finishing Post-Process Shader (WebGL2 / GL Compatibility safe).
// Now that 3D geometry carries true world-space triplanar charcoal cross-hatching via `charcoal_surface.gdshader`,
// this post-pass focuses on cohesive bleak filmic color grading, subtle sketched silhouette ink,
// gentle toothy paper grain, soft vignette, and minimal world-anchored charcoal wash (zero screen-door clutter!).

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

// Exact camera world center (X, Y) and visible world height at Z = 0 updated every frame
uniform vec2 u_camera_xy = vec2(0.0, 3.25);
uniform float u_visible_world_h = 12.9;

// Artistic tuning parameters (calibrated 1:1 to ref_01 / ref_02 high-contrast charcoal chiaroscuro!)
uniform float u_hatch_strength : hint_range(0.0, 1.0) = 0.38;
uniform float u_edge_strength : hint_range(0.0, 1.0) = 0.36;
uniform float u_grain_strength : hint_range(0.0, 0.15) = 0.042;
uniform float u_vignette_strength : hint_range(0.0, 1.0) = 0.44;
uniform float u_desaturation : hint_range(0.0, 1.0) = 0.68;
uniform float u_boil_fps : hint_range(0.0, 12.0) = 4.0;
uniform float u_night_mode : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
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

float luminance(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Gentle world-anchored dry charcoal breath pass (subtle glaze tying sky/backdrop & rooms together)
float charcoal_strokes(vec2 coord, float angle_rad, float density, float break_scale) {
	float s = sin(angle_rad);
	float c = cos(angle_rad);
	vec2 rot = vec2(coord.x * c - coord.y * s, coord.x * s + coord.y * c);
	float wobble = (value_noise(rot * vec2(0.038, 0.016)) - 0.5) * 1.35;
	float wave = sin((rot.x * density) + wobble);
	float stroke_break = value_noise(vec2(rot.x * density * 0.22, rot.y * break_scale));
	float raw_line = smoothstep(-0.32, 0.65, wave);
	return mix(1.0, raw_line, smoothstep(0.22, 0.85, stroke_break));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 col = texture(screen_tex, uv).rgb;
	float lum = luminance(col);

	// Very subtle low-FPS hand-drawn paper breathing jitter
	float step_t = u_boil_fps > 0.1 ? floor(TIME * u_boil_fps) : 0.0;
	vec2 boil_jitter = vec2(
		hash21(vec2(step_t, 11.7)) - 0.5,
		hash21(vec2(step_t, 37.3)) - 0.5
	) * 1.15;

	// World-space meter coordinates on Z = 0 plane so subtle paper/glaze stays locked on pan & zoom
	vec2 vp_size = vec2(1.0) / max(px, vec2(0.00001));
	float aspect = vp_size.x / max(vp_size.y, 1.0);
	vec2 world_m = vec2(
		u_camera_xy.x + (uv.x - 0.5) * u_visible_world_h * aspect,
		u_camera_xy.y - (uv.y - 0.5) * u_visible_world_h
	);
	vec2 hatch_coord = world_m * 48.0 + boil_jitter;

	// 1. Crisp sketched charcoal silhouette accent along luminance edges (gives hand-drawn contour snap)
	float lum_r = luminance(texture(screen_tex, uv + vec2(px.x * 1.25, 0.0)).rgb);
	float lum_d = luminance(texture(screen_tex, uv + vec2(0.0, px.y * 1.25)).rgb);
	float edge = abs(lum - lum_r) + abs(lum - lum_d);
	float edge_ink = smoothstep(0.055, 0.22, edge) * u_edge_strength;

	// 2. World-anchored diagonal graphite pencil hatching across mid-shadows, dark corners & winter sky haze (ref_01!)
	float not_pure_black = smoothstep(0.012, 0.045, lum);
	float shadow_mask = smoothstep(0.56, 0.07, lum) * not_pure_black;
	float deep_mask = smoothstep(0.28, 0.04, lum) * not_pure_black;
	// Subtle diagonal winter-rain / pencil grain also catching upper sky haze
	float sky_mask = smoothstep(0.45, 0.72, lum) * smoothstep(0.75, 0.15, uv.y) * (1.0 - u_night_mode);
	float hatch_diag = charcoal_strokes(hatch_coord, -0.76, 0.72, 0.026);
	float hatch_cross = charcoal_strokes(hatch_coord + vec2(17.3, -9.1), 0.66, 0.66, 0.032);
	float hatch_sky = charcoal_strokes(hatch_coord * 0.78, -0.92, 0.58, 0.016);
	float hatch_factor = 1.0 - (1.0 - hatch_diag) * shadow_mask * (u_hatch_strength * 0.78);
	hatch_factor -= (1.0 - hatch_cross) * deep_mask * (u_hatch_strength * 0.44);
	hatch_factor -= (1.0 - hatch_sky) * sky_mask * (u_hatch_strength * 0.24);

	// 3. Signature This War of Mine near-monochrome icy-slate shadows / warm-sepia tungsten highlights
	vec3 gray = vec3(lum);
	vec3 graded = mix(col, gray, u_desaturation);
	vec3 cold_tint = mix(vec3(0.84, 0.91, 1.03), vec3(0.80, 0.94, 0.96), u_night_mode);
	vec3 warm_tint = mix(vec3(1.10, 1.01, 0.90), vec3(1.01, 1.03, 0.95), u_night_mode);
	graded *= mix(cold_tint, warm_tint, smoothstep(0.18, 0.72, lum));

	// Balanced filmic chiaroscuro S-curve matching ref_01 / ref_02 without crushing floors, coats & furniture
	float contrast_gain = mix(1.08, 1.04, u_night_mode);
	graded = clamp((graded - vec3(0.40)) * contrast_gain + vec3(0.40), vec3(0.0), vec3(1.0));
	// Gentle shadow detail lift strictly on non-black 3D geometry (keeps cut_black pure ink-black!)
	graded += vec3(0.032, 0.034, 0.036) * (1.0 - u_night_mode) * not_pure_black * smoothstep(0.34, 0.04, lum);
	graded += vec3(0.022, 0.028, 0.032) * u_night_mode * not_pure_black * smoothstep(0.44, 0.04, lum);

	// Apply world-anchored charcoal strokes & sketched ink edges
	float min_hatch = mix(0.64, 0.74, u_night_mode);
	graded *= clamp(hatch_factor, min_hatch, 1.0);
	graded = mix(graded, graded * mix(0.40, 0.54, u_night_mode), edge_ink * not_pure_black);

	// 4. Fine charcoal drawing paper tooth
	float paper_a = value_noise(world_m * 32.0 + boil_jitter * 0.4);
	float paper_b = hash21(floor(uv * vp_size * 0.85) + vec2(step_t * 3.1, step_t * 7.7));
	float grain = ((paper_a * 0.55 + paper_b * 0.45) - 0.5) * 2.0 * u_grain_strength;
	graded += vec3(grain) * smoothstep(0.01, 0.06, lum);

	// 5. Soft atmospheric vignette framing the cutaway house
	vec2 vig_uv = (uv - vec2(0.5)) * vec2(1.18, 1.05);
	float vig = smoothstep(0.34, 0.94, length(vig_uv));
	float eff_vig = u_vignette_strength * mix(1.0, 0.56, u_night_mode);
	graded *= (1.0 - vig * eff_vig);

	COLOR = vec4(clamp(graded, vec3(0.0), vec3(1.0)), 1.0);
}
