uniform vec4 u_albedo_color : source_color = vec4(0.36, 0.34, 0.31, 1.0);
uniform sampler2D u_grunge_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D u_hatch_light : filter_linear_mipmap, repeat_enable;
uniform sampler2D u_hatch_mid : filter_linear_mipmap, repeat_enable;
uniform sampler2D u_hatch_dark : filter_linear_mipmap, repeat_enable;
uniform float u_roughness : hint_range(0.0, 1.0) = 0.88;
uniform float u_metallic : hint_range(0.0, 1.0) = 0.0;
uniform float u_grunge_scale = 0.42;
uniform float u_hatch_scale = 0.72;
uniform float u_charcoal_strength = 0.85;
uniform float u_use_object_space = 0.0;
uniform vec3 u_emission_color : source_color = vec3(0.0);
uniform float u_emission_energy = 0.0;

// Per-bay coordinates join the four pieces around each real window opening.
// w selects the finish. 0 = prop, 1 = plaster, 2 = paper, 3 = tiled dado,
// 4 = boards, 5 = tile floor, 6 = outdoor render. xyz = left edge, floor level, bay width.
uniform vec4 u_bay = vec4(0.0);
uniform sampler2D u_masonry : source_color, filter_linear_mipmap, repeat_disable;
uniform float u_window_x = 1000.0;
uniform float u_variation = 0.0;
uniform bool u_wet_road = false;

varying vec3 v_pos;
varying vec3 v_normal;

float random_cell(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

void vertex() {
	v_pos = mix((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, VERTEX, u_use_object_space);
	v_normal = mix(MODEL_NORMAL_MATRIX * NORMAL, NORMAL, u_use_object_space);
}

float seam(vec2 grid, float width) {
	vec2 f = abs(fract(grid - 0.5) - 0.5);
	vec2 aa = max(fwidth(grid) * 0.42, vec2(0.001));
	vec2 mask = smoothstep(vec2(width) - aa, vec2(width) + aa, f);
	return mask.x * mask.y;
}

void fragment() {
	vec3 n = normalize(v_normal);
	vec3 p = v_pos;
	// Use the dominant face for fibrous details, triplanar blend for stains.
	vec3 w = max(abs(n) - 0.15, 0.0001);
	w /= dot(w, vec3(1.0));
	vec3 q = p * u_grunge_scale;
	float wear = dot(w, vec3(texture(u_grunge_tex, q.zy).r,
		texture(u_grunge_tex, q.xz).r, texture(u_grunge_tex, q.xy).r));
	vec2 plane = w.x > w.z ? p.zy : p.xy;
	if (w.y > max(w.x, w.z)) { plane = p.xz; }
	vec2 hatch = plane * u_hatch_scale;
	float light_hatch = texture(u_hatch_light, hatch).r;
	float mid_hatch = texture(u_hatch_mid, hatch * 1.13).r;
	float dark_hatch = texture(u_hatch_dark, hatch * 1.21).r;
	float grain = mix(0.62, 1.24, wear);
	vec3 color = u_albedo_color.rgb;
	float ao = 1.0;
	float kind = u_bay.w;
	if (kind == 6.0) {
		vec2 st = (p.xy - u_bay.xy) / vec2(u_bay.z, 3.2);
		st.x = 0.52 * st.x + 0.48 * u_variation;
		st.y = 1.0 - st.y;
		vec3 plaster = texture(u_masonry, st).rgb;
		float soot = texture(u_grunge_tex, p.xy * vec2(2.7, 0.17)).r;
		color *= clamp((plaster - 0.54) * 2.2 + 0.80, 0.32, 1.19) * (0.45 + 0.91 * soot);
		ao = mix(0.53, 1.0, smoothstep(0.0, 0.28, st.y));
	} else if (kind > 0.5) {
		vec2 local = p.xy - u_bay.xy;
		float side = min(local.x, u_bay.z - local.x);
		float y = local.y;
		ao = mix(0.46, 1.0, smoothstep(0.0, 0.90, side));
		if (kind < 3.5) {
			vec2 st = vec2(local.x / u_bay.z, 1.0 - y / 3.2);
			if (u_variation > 0.5) { st.x = 1.0 - st.x; }
			st.x = st.x * (0.75 + 0.24 * u_variation) + 0.19 * (1.0 - u_variation);
			vec3 plaster = texture(u_masonry, st).rgb;
			color *= clamp((plaster - 0.57) * 1.96 + 0.81, 0.24, 1.26);
			ao *= mix(0.34, 1.0, smoothstep(0.0, 0.75, y));
			ao *= mix(1.0, 0.32, smoothstep(2.17, 3.05, y));
			// The original green oil paint survives in patches below hand height.
			if (kind == 1.0) {
				float chip = smoothstep(0.17, 0.43, plaster.r + 0.16 * (wear - 0.5));
				float stripe = step(1.36, y) * step(y, 1.41);
				vec3 dado = mix(vec3(0.40, 0.82, 0.68), vec3(0.23, 0.38, 0.32), stripe);
				color *= mix(vec3(1.0), dado, chip * (1.0 - step(1.41, y)));
			}
			if (kind == 2.0) {
				float band = smoothstep(0.36, 0.44, abs(fract(p.x * 4.5) - 0.5));
				color *= mix(vec3(0.67, 0.72, 0.69), vec3(1.0), band * 0.62 + wear * 0.38);
			} else if (kind == 3.0 && y < 1.37) {
				vec2 tiles = local * 5.1;
				color *= vec3(0.71, 0.86, 0.88) * (0.72 + 0.40 * random_cell(floor(tiles)));
				color *= mix(0.28, 1.18, seam(tiles, 0.037));
			}
		} else {
			vec2 grid = p.xz / vec2(0.19, 1.78);
			grid.y += random_cell(vec2(floor(grid.x), 0.0));
			if (kind == 5.0) { grid = p.xz * 2.65; }
			color *= (0.82 + 0.49 * random_cell(floor(grid))) * mix(0.45, 1.03, seam(grid, 0.016));
			if (kind == 5.0) { color *= 1.25 - mod(floor(grid.x) + floor(grid.y), 2.0) * 0.54; }
			ao *= mix(0.30, 1.0, smoothstep(-2.0, -1.16, p.z)) * (1.0 - 0.63 * smoothstep(0.94, 2.0, p.z));
			if (n.y < -0.5) { ao *= 0.56; }
		}
	}
	// Anchor the exposure on each small cluster. A lighter pass lifts wisps
	// from the dark hatch without sliding the masonry or wood grain.
	vec2 block = floor(plane * vec2(2.4, 3.8));
	float tick = floor(TIME * 6.0 + random_cell(block));
	float pressure = random_cell(block + vec2(mod(tick, 5.0), 2.1)) - 0.5;
	float depth = clamp(0.4 - n.y * 0.34 + (1.0 - ao), 0.0, 1.0);
	float ink = mix(light_hatch, mid_hatch, smoothstep(0.2, 0.65, depth));
	ink = mix(ink, dark_hatch, smoothstep(0.61, 1.0, depth));
	color *= grain * ao * mix(1.0, ink, (0.55 + pressure * 0.13 * depth) * u_charcoal_strength);
	vec3 puddles = vec3(0.0);
	// Project the window's panes and uprights on the floor, broken up by
	// gaps in the floorboards. Only daylight rooms have a window coordinate.
	if (kind > 3.5 && kind < 5.5 && u_window_x < 100.0 && n.y > 0.7) {
		float z = p.z + 1.65;
		float dx = (p.x - u_window_x + z * 0.42) / (1.0 + 0.085 * z);
		float beam = (1.0 - smoothstep(0.69, 0.86, abs(dx))) * smoothstep(0.2, 0.55, z)
			* (1.0 - smoothstep(2.77, 3.15, z));
		float panes = smoothstep(0.0, 0.076, abs(abs(dx) - 0.24)) * smoothstep(0.0, 0.11, abs(z - 1.54));
		puddles += (color + vec3(0.15, 0.17, 0.21)) * beam * (0.17 + panes * 0.61) * grain;
	}
	if (u_wet_road && n.y > 0.9) {
		// Wet cobbles with interrupted streaks of reflected lamplight.
		vec2 stone = p.xz / vec2(0.52, 0.35);
		stone.x += mod(floor(stone.y), 2.0) * 0.5;
		float joints = seam(stone, 0.048);
		float rough = texture(u_grunge_tex, p.xz * vec2(0.32, 0.98)).r;
		color *= mix(0.36, 0.71 + random_cell(floor(stone)) * 0.38, joints);
		float gleam = exp(-abs(abs(p.x) - 10.5 + (rough - 0.55) * 0.9) * 1.9);
		puddles = vec3(0.45, 0.58, 0.55) * smoothstep(0.55, 0.79, rough) * (0.12 + gleam * 0.74);
	}
#ifdef STAIR_CUTAWAY
	// Project each tread onto the walking plane. The opening stays over
	// the encounter even when the player pans or zooms in from the side.
	vec3 ray = v_pos - CAMERA_POSITION_WORLD;
	vec2 behind = v_pos.xy - ray.xy * (v_pos.z / min(ray.z, -0.01));
	vec2 d = behind - u_encounter.xy;
	d.x = max(abs(d.x) - u_encounter.z, 0.0);
	float radius = length(d * vec2(1.24, 0.86));
	float gap = 1.0 - smoothstep(0.68, 1.22, radius);
	ALPHA = 1.0 - gap * u_encounter.w * 0.92;
#endif
	ALBEDO = color;
	ROUGHNESS = u_roughness;
	METALLIC = u_metallic;
	// Soft bounced light on moving bodies keeps the outline distinct when
	// entering an unlit passage. Static scenery still reaches deep black.
	EMISSION = puddles + u_emission_color * u_emission_energy + color * (kind == 6.0 ? 0.44 : u_use_object_space * 0.21);
}

void light() {
	float diffuse = max(dot(NORMAL, LIGHT), 0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * (ATTENUATION * diffuse / PI);
}
