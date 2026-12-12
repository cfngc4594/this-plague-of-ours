shader_type canvas_item;

// Ink bleed and paper tooth below the HUD. Long marks follow the camera plane.
// Short marks are re-drawn locally, each patch on its own exposure.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec2 u_camera_xy = vec2(0.0, 3.85);
uniform float u_visible_world_h = 15.0;
uniform float u_hatch_strength : hint_range(0.0, 1.0) = 0.15;
uniform float u_edge_strength : hint_range(0.0, 1.0) = 0.32;
uniform float u_grain_strength : hint_range(0.0, 0.15) = 0.040;
uniform float u_vignette_strength : hint_range(0.0, 1.0) = 0.58;
uniform float u_desaturation : hint_range(0.0, 1.0) = 0.54;
uniform float u_boil_fps : hint_range(0.0, 12.0) = 7.0;
uniform float u_night_mode : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1,0)), f.x),
		mix(hash21(i + vec2(0,1)), hash21(i + vec2(1,1)), f.x), f.y);
}

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 uv = SCREEN_UV;
	vec2 p = (uv - 0.5) * vec2(px.y / px.x, -1.0) * u_visible_world_h + u_camera_xy;
	float n = u_night_mode;
	vec3 center = textureLod(screen_tex, uv, 0.0).rgb;
	float lum = luma(center);
	vec3 blur = textureLod(screen_tex, uv, 1.2).rgb;
	vec3 glow = textureLod(screen_tex, uv, 3.8).rgb;
	vec3 mist = textureLod(screen_tex, uv, 5.1).rgb;
	float pigment = smoothstep(0.006, 0.062, lum);
	float edge = luma(blur) - lum;

	// Diffuse the light just outside the bright panes. Avoid a white
	// silhouette on the black cut edges and at the base of the scenery.
	vec3 col = mix(center, blur, 0.15) - max(edge, 0.0) * u_edge_strength;
	col += (max(glow - 0.32, vec3(0.0)) * 0.18 + mist * 0.065) * pigment;
	col = mix(col, vec3(luma(col)), u_desaturation);
	vec3 shade = mix(vec3(0.82, 0.86, 1.02), vec3(0.78, 0.94, 0.90), n);
	vec3 paper = mix(vec3(0.96, 0.97, 1.05), vec3(0.98, 1.04, 0.96), n);
	col *= mix(shade, paper, smoothstep(0.06, 0.54, lum));
	col = max(vec3(0.0), (col - 0.16) * 1.055 + 0.155);

	// Broken parallel graphite marks. Restrict their width in screen
	// pixels to avoid the coarse moving bands of a sine-wave screen.
	vec2 diag = mat2(vec2(0.77, 0.64), vec2(-0.64, 0.77)) * p;
	vec2 h = diag * vec2(3.2, 30.0);
	float stroke = noise2(h + noise2(diag * 2.2) * 1.7);
	float scratch = noise2(vec2(diag.y * 4.2, diag.x * 27.0));
	float clock = TIME * u_boil_fps;
	float grain = hash21(floor(uv/px) + floor(clock) * vec2(11, 3)) - 0.5;
	// Work in pencil widths to keep a short stroke legible at either zoom.
	// Offset the exposure per patch. The long cross-hatch never changes phase.
	vec2 patch_uv = floor(diag * vec2(1.18, 1.76));
	float frame = floor(clock + hash21(patch_uv));
	float slip = hash21(patch_uv + mod(frame, 7.0) * vec2(5.85, 8.32)) - 0.5;
	vec2 nib = diag / max(0.011, px.y * u_visible_world_h);
	float flick = noise2(nib * vec2(0.065, 0.53) + vec2(slip * 3.8, slip * 1.6) + stroke);
	float shade_mass = smoothstep(0.028, 0.17, lum) * (1.0 - smoothstep(0.4, 0.85, lum));
	float dry = smoothstep(0.30, 0.80, flick) - 0.48;
	float tooth = (stroke - 0.5) * 0.95 + (scratch - 0.5) * 0.42;
	tooth += dry * (0.24 + shade_mass * 0.64) + slip * scratch * shade_mass * 0.13;
	col += (tooth * u_hatch_strength * (0.36 + 0.64 * lum) + grain * u_grain_strength) * pigment;

	vec2 radius = (uv - 0.5) * vec2(1.08, 1.24);
	float edge_falloff = smoothstep(0.39, 0.84, length(radius));
	col *= 1.0 - edge_falloff * u_vignette_strength;
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
