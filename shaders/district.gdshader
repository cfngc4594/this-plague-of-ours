shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

// One painted middle distance behind the modeled yard. The plane is wider than
// the image so a wide screen or a long pan never exposes the edge of the set.
uniform sampler2D district : source_color, filter_linear_mipmap, repeat_enable;
uniform bool night = false;
uniform bool graphite = true;

float hash2(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}
float wash(vec2 p) {
	vec2 s = floor(p);
	vec2 n = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash2(s), hash2(s + vec2(1,0)), n.x),
		mix(hash2(s + vec2(0,1)), hash2(s + vec2(1)), n.x), n.y);
}

void fragment() {
	vec2 uv = (UV - vec2(0.5, 1.0)) * vec2(2.0, 1.5) + vec2(0.5, 1.0);
	uv.x = 1.0 - abs(mod(uv.x + 1.0, 2.0) - 1.0);
	uv.y = clamp(uv.y, 0.002, 0.998);
	vec3 plate = texture(district, uv).rgb;
	float value = dot(plate, vec3(0.25, 0.60, 0.15));
	// Silver sky fades into a darker upper wash. Under moonlight the same
	// chimneys and trees are silhouetted against a bank of low cloud.
	vec3 cloud = vec3(0.83, 0.91, 1.04) * (value * 1.04 + 0.018);
	cloud *= mix(0.53, 1.0, smoothstep(0.20, 0.57, uv.y));
	vec3 dusk = vec3(0.165, 0.25, 0.24) * pow(value, 1.65);
	vec3 distance_color = night ? dusk : cloud;
	if (graphite) {
		// Scud crosses the sky. Hold the silhouettes of roofs and tree trunks.
		vec2 air = UV * vec2(19.0, 13.5) - vec2(TIME * 0.068, 0.0);
		float vapor = 0.65 * wash(air) + 0.35 * wash(air * 2.62);
		vec2 streak = vec2(UV.x * 2.7 - UV.y, UV.x * 2.7 + UV.y);
		float redraw = floor(TIME * 6.0 + vapor);
		float r = hash2(vec2(mod(redraw, 5.0), 3.2)) - 0.5;
		float charcoal = wash(streak * vec2(47.0, 402.0) + r + vapor * 3.6);
		float sky = smoothstep(0.3, 0.87, value);
		distance_color *= 1.0 + sky * (0.38 * (vapor - 0.53) + 0.19 * (charcoal - 0.55));
	}
	ALBEDO = distance_color;
}
