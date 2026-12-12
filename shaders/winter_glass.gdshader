shader_type spatial;
render_mode blend_mix, unshaded, fog_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D dust : repeat_enable;
uniform float chill = 0.0;
uniform float seed = 0.0;

void fragment() {
	vec2 v = UV + vec2(seed, 0.0);
	float ice = texture(dust, v * 1.28).r;
	float speck = texture(dust, v * 3.8).r;
	vec2 edge = min(UV, 1.0 - UV);
	float rim = min(edge.x, edge.y * 1.2);
	float crystals = smoothstep(0.22, 0.84, (0.4 - rim) * 2.2 + (ice - 0.57) * 1.8);
	float run = texture(dust, vec2(v.x * 3.9, 0.27 * v.y - TIME * 0.017)).r;
	float beads = smoothstep(0.68, 0.85, run + (speck - 0.6) * 0.6);
	ALBEDO = mix(vec3(0.12, 0.2, 0.24), vec3(0.76, 0.85, 0.95), speck * ice + chill * 0.25);
	ALPHA = min(0.86, (0.06 + chill * 0.61) * crystals + (0.04 + 0.31 * chill) * beads);
}
