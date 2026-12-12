shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// Carve fine openings in each drooping bough. The inner edge is a continuous
// twig, the outer fringe breaks into small bunches of needles.
uniform float haze = 0.25;
varying vec3 local_pos;

float random_value(vec2 xy) {
	vec3 p = fract(vec3(xy.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float r = length(local_pos.xz);
	float y = local_pos.y;
	float tuft = random_value(floor(vec2(r * 7.8 + y * 1.8, y * 1.8)));
	float barb = random_value(floor(vec2(r * 35.0 + y * 11.0, y * 4.2)));
	float fibre = random_value(floor(local_pos.xy * 72.0));
	float limit = 0.13 + 0.41 * tuft + 0.39 * barb + 0.14 * fibre;
	if (UV.y > limit) { discard; }
	vec3 tint = mix(vec3(0.12, 0.14, 0.19), vec3(0.78, 0.81, 0.94), haze);
	ALBEDO = tint + (fibre - 0.45) * 0.12 + (tuft - 0.5) * 0.09;
}
