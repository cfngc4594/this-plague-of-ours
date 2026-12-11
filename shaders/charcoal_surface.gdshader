shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// 3D World-Space Charcoal Cross-Hatching Surface Shader (WebGL2 / GL Compatibility safe).
// Projects weathered grunge & 3-tier hand-drawn charcoal strokes directly onto 3D geometry
// via triplanar world coordinates (or local coordinates for moving/skinned characters),
// so hatching stays physically anchored to walls, furniture, and coats during pan & zoom.

uniform vec4 u_albedo_color : source_color = vec4(0.36, 0.34, 0.31, 1.0);
uniform sampler2D u_grunge_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D u_hatch_light : filter_linear_mipmap, repeat_enable;
uniform sampler2D u_hatch_mid : filter_linear_mipmap, repeat_enable;
uniform sampler2D u_hatch_dark : filter_linear_mipmap, repeat_enable;

uniform float u_roughness : hint_range(0.0, 1.0) = 0.88;
uniform float u_metallic : hint_range(0.0, 1.0) = 0.0;
uniform float u_grunge_scale : hint_range(0.05, 4.0) = 0.42;
uniform float u_hatch_scale : hint_range(0.1, 6.0) = 0.72;
uniform float u_charcoal_strength : hint_range(0.0, 1.0) = 0.85;
uniform float u_use_object_space : hint_range(0.0, 1.0) = 0.0;

uniform vec3 u_emission_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float u_emission_energy : hint_range(0.0, 4.0) = 0.0;

varying vec3 v_sample_pos;
varying vec3 v_sample_norm;

// Clean triplanar texture sample (uses 3-axis weights so vertical walls, floors, and props never stretch)
float sample_triplanar_r(sampler2D tex, vec3 pos, vec3 norm, float scale) {
	vec3 w = abs(norm);
	w = max(w - vec3(0.15), vec3(0.0001));
	w /= (w.x + w.y + w.z);
	vec3 p = pos * scale;
	float sx = texture(tex, p.zy).r;
	float sy = texture(tex, p.xz).r;
	float sz = texture(tex, p.xy).r;
	return sx * w.x + sy * w.y + sz * w.z;
}

void vertex() {
	vec3 world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_sample_pos = mix(world_p, VERTEX, u_use_object_space);
	v_sample_norm = normalize(mix(world_n, NORMAL, u_use_object_space));
}

void fragment() {
	float grunge = sample_triplanar_r(u_grunge_tex, v_sample_pos, v_sample_norm, u_grunge_scale);
	// Secondary large-scale mottled grime so walls never look flat or evenly painted
	float macro_grunge = sample_triplanar_r(u_grunge_tex, v_sample_pos + vec3(3.7, 1.9, 2.3), v_sample_norm, u_grunge_scale * 0.36);
	float combined_grunge = clamp(grunge * 0.68 + macro_grunge * 0.32, 0.0, 1.0);

	// Architectural room-height soot & crevice AO for static interior geometry (ref_01 / ref_02 chiaroscuro!)
	float room_ao = 1.0;
	if (u_use_object_space < 0.5 && abs(v_sample_pos.x) < 8.85 && v_sample_pos.y > -0.15 && v_sample_pos.y < 6.55 && v_sample_pos.z > -2.35 && v_sample_pos.z < 2.15) {
		float local_y = mod(max(v_sample_pos.y, 0.0), 3.2);
		// Smoky soot darkening near ceiling rafters & dusty baseboard grime near floor
		float ceil_soot = smoothstep(2.35, 3.18, local_y);
		float floor_dust = smoothstep(0.42, 0.0, local_y);
		// Subtle vertical corner darkening near main wall bays (-8.6, -3.0, +3.0, +8.6)
		float d_w0 = abs(v_sample_pos.x + 8.6);
		float d_w1 = abs(v_sample_pos.x + 3.0);
		float d_w2 = abs(v_sample_pos.x - 3.0);
		float d_w3 = abs(v_sample_pos.x - 8.6);
		float min_wall_d = min(min(d_w0, d_w1), min(d_w2, d_w3));
		float corner_ao = smoothstep(0.90, 0.05, min_wall_d) * 0.24;
		room_ao = clamp(1.0 - ceil_soot * 0.34 - floor_dust * 0.14 - corner_ao, 0.54, 1.0);
	}

	// Dry-charcoal shading anchored to downward surfaces, ceiling soot & crevices (stays visible in ambient shadows!)
	float h_light = sample_triplanar_r(u_hatch_light, v_sample_pos, v_sample_norm, u_hatch_scale);
	float h_mid = sample_triplanar_r(u_hatch_mid, v_sample_pos, v_sample_norm, u_hatch_scale * 1.08);
	float crevice = clamp((0.56 - v_sample_norm.y * 0.24) + (1.0 - room_ao) * 0.95, 0.0, 1.0);
	float ambient_stroke = mix(h_light, h_mid, smoothstep(0.45, 0.95, crevice));
	float ambient_hatch = mix(1.0, mix(0.62, 1.0, ambient_stroke), crevice * u_charcoal_strength * 0.52);

	vec3 base_col = u_albedo_color.rgb * mix(0.56, 1.15, combined_grunge) * room_ao * ambient_hatch;
	ALBEDO = clamp(base_col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(u_roughness + (1.0 - combined_grunge) * 0.10, 0.12, 1.0);
	METALLIC = u_metallic;
	EMISSION = u_emission_color * u_emission_energy;
}

void light() {
	float ndotl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float lit_val = ndotl * ATTENUATION;

	// Bold 3-tier world-space hand-drawn charcoal cross-hatching across lamplight pools & shadow falloff:
	//   Bright hot-spot (> 0.78): clean illuminated plaster/wood
	//   Midtone zone (0.34..0.82): crisp diagonal charcoal strokes (hatch_light)
	//   Shadow zone  (0.12..0.44): opposing cross-hatching (hatch_mid)
	//   Deep shadow  (< 0.20):     dense gritty charcoal shadow (hatch_dark)
	float hatch_mult = 1.0;
	if (u_charcoal_strength > 0.01 && lit_val < 0.86) {
		float w_light = smoothstep(0.84, 0.34, lit_val);
		float w_mid = smoothstep(0.46, 0.14, lit_val);
		float w_dark = smoothstep(0.22, 0.03, lit_val);

		float hl = sample_triplanar_r(u_hatch_light, v_sample_pos, v_sample_norm, u_hatch_scale);
		float hm = sample_triplanar_r(u_hatch_mid, v_sample_pos, v_sample_norm, u_hatch_scale * 1.05);
		float hd = sample_triplanar_r(u_hatch_dark, v_sample_pos, v_sample_norm, u_hatch_scale * 1.14);

		float strokes = 1.0;
		strokes = mix(strokes, hl, w_light * 0.74);
		strokes = mix(strokes, min(strokes, hm), w_mid * 0.80);
		strokes = mix(strokes, min(strokes, hd), w_dark * 0.68);

		hatch_mult = mix(1.0, clamp(strokes, 0.14, 1.0), u_charcoal_strength);
	}

	vec3 diffuse_contrib = (LIGHT_COLOR / 3.14159265) * lit_val * hatch_mult;
	DIFFUSE_LIGHT += diffuse_contrib;
}
