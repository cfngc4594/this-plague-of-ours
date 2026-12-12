shader_type spatial;
render_mode blend_add, unshaded, fog_disabled, shadows_disabled, depth_draw_never;
uniform float offset;

void fragment() {
	// A soft fan cut into three shafts by the mullions. The falloff goes to
	// zero on every border of the quad and still respects the depth buffer.
	float t = UV.y;
	float x = (UV.x - 0.656 + (t - 0.25) * 0.40) / (0.45 + t * 0.19);
	float aperture = (1.0 - smoothstep(0.30, 0.56, abs(x)));
	float shadow = smoothstep(0.0, 0.09, abs(abs(x) - 0.18));
	float motes = sin(x * 101.0 + offset) * sin(x * 49.0 - TIME * 0.24);
	float glow = aperture * smoothstep(0.02, 0.26, t) * (1.0 - smoothstep(0.30, 1.0, t));
	ALBEDO = vec3(0.69, 0.80, 1.0);
	ALPHA = glow * (0.10 + shadow * 0.15 + motes * 0.026);
}
