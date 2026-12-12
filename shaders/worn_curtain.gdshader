shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D fabric : repeat_enable;
uniform float offset;
void vertex() {
	float billow = sin(TIME * 1.34 + offset + UV.y * 1.1) + sin(TIME * 2.1 + UV.x) * 0.33;
	VERTEX.z += (0.12 * billow + 0.15) * UV.y * UV.y;
	VERTEX.x += 0.081 * billow * UV.y;
	VERTEX.z += sin(UV.x * 22.0) * (0.038 + 0.02 * UV.y);
	VERTEX.x *= 1.0 + UV.y * 0.36;
}
void fragment() {
	float d = texture(fabric, UV * vec2(0.87, 2.0)).r;
	float rips = smoothstep(0.87, 1.0, UV.y);
	if (d < 0.16 + 0.5 * rips || UV.x < (0.07 - d * 0.09) || UV.x > 0.94 + d * 0.08) discard;
	float pleat = 0.6 + 0.36 * sin(UV.x * 22.0 + 0.8);
	vec3 cloth = mix(vec3(0.13, 0.115, 0.09), vec3(0.5, 0.52, 0.55), d);
	ALBEDO = cloth * pleat;
	EMISSION = cloth * pleat * (0.32 + 0.16 * UV.x);
}
