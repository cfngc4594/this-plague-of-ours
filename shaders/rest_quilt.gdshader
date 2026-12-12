shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D yarn : repeat_enable;
void vertex() {
	// Drape the cover over the bent knees, then down to the mattress edge.
	float x = VERTEX.x;
	float z = abs(VERTEX.z);
	float fold = sin(x * 36.0 + z * 3.0) * 0.014 + cos(x * 71.0 - z * 7.0) * 0.006;
	float arch = 0.18 + 0.27 * exp(-pow(abs(x - 0.345) * 4.8, 2.0));
	float hem = smoothstep(0.18, 0.408, z);
	VERTEX.y += mix(arch, -0.1, hem) + fold + 0.005 * sin(TIME * 1.9) * (1.0 - hem);
	VERTEX.x += z * 0.045 * sin(x * 7.0);
}
void fragment() {
	float seam = 1.0 - smoothstep(0.014, 0.025, abs(UV.x - 0.12));
	float roll = 0.79 + 0.19 * sin(UV.x * 32.0 + UV.y * 3.0);
	float nap = texture(yarn, UV * 2.0).r;
	ALBEDO = mix(vec3(0.16, 0.2, 0.24), vec3(0.45, 0.38, 0.33), seam) * roll * nap;
	EMISSION = ALBEDO * 0.17;
}
