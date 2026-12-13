shader_type spatial;
render_mode cull_front, unshaded, depth_draw_never, shadows_disabled, fog_disabled;

// Project the deformed normals, then widen in display pixels. The back sides
// still depth-test against floors, walls, and the lit front faces of the coat.
uniform bool infected = false;
uniform float focus : hint_range(0.0, 1.0) = 0.0;
varying vec2 paper;
void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 n = MODELVIEW_NORMAL_MATRIX * NORMAL;
	vec2 outward = n.xy / max(0.18, length(n.xy));
	clip.xy += outward * clip.w * (infected ? 4.4 : 1.55 + 1.85 * focus) / VIEWPORT_SIZE;
	POSITION = clip;
	paper = VERTEX.xy * vec2(142.0, 187.0);
}
void fragment() {
	vec2 grain = fract(floor(paper) * vec2(0.1327, 0.618));
	float fleck = fract((grain.x + grain.y) * (7.2 + grain.x * 3.1));
	ALBEDO = mix(vec3(0.68,0.69,0.74),vec3(1.0,0.946,0.8),focus);
	if (infected) {
		ALBEDO = vec3(1.0, 0.24, 0.085);
	}
	ALPHA = (infected ? 0.96 : mix(0.30, 0.84, focus)) * (0.38 + 0.62 * smoothstep(0.05, 0.5, fleck));
}
