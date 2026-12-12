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
	vec2 air = UV * vec2(21.0, 13.0) + vec2(offset - TIME * 0.21, TIME * 0.31);
	vec2 cell = floor(air);
	float salt = fract(sin(dot(cell, vec2(15.23, 94.11))) * 1273.81);
	vec2 at = vec2(0.27 + salt * 0.5 + 0.11 * sin(TIME + cell.y), 0.21 + 0.58 * fract(salt * 5.3));
	float motes = (1.0 - smoothstep(0.01, 0.11, length(fract(air) - at))) * step(0.58, salt);
	float film = 0.95 + 0.05 * sin(offset + TIME * 0.7);
	float glow = aperture * smoothstep(0.02, 0.26, t) * (1.0 - smoothstep(0.30, 1.0, t));
	ALBEDO = vec3(0.69, 0.80, 1.0);
	ALPHA = glow * (0.085 + shadow * 0.16 + motes * 0.60) * film;
}
