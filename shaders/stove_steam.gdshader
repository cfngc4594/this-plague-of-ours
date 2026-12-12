shader_type spatial;
render_mode blend_add, unshaded, shadows_disabled, depth_draw_never;
uniform sampler2D smoke : repeat_enable;
void fragment() {
	float rise = 1.0 - UV.y;
	float t = TIME * 0.49;
	vec2 swirl = UV * vec2(0.87, 0.56) + vec2(0.14 * sin(t * 2.0), t);
	float n = texture(smoke, swirl).r;
	float v = texture(smoke, swirl * 1.82 + n * 0.16).r;
	float x = UV.x - 0.5 + 0.13 * sin(rise * 7.2 - t * 5.0) * rise + (v - 0.7) * 0.24;
	float cloud = 1.0 - smoothstep(0.006, 0.10 + rise * 0.34, abs(x));
	ALBEDO = vec3(0.84, 0.9, 0.97);
	ALPHA = cloud * smoothstep(0.23, 0.78, v * n) * 0.56 * smoothstep(0.0, 0.12, rise) * (1.0 - rise);
}
