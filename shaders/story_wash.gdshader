shader_type canvas_item;

// Keep the living street behind the text. Pool ink on the reading side,
// then let the actual light of the shelter take over during the move in.
uniform sampler2D paper : repeat_enable, filter_linear;
uniform float shade = 0.8;
uniform float opening = 0.0;
uniform float blackout = 0.0;
uniform vec3 tint : source_color = vec3(0.06, 0.065, 0.075);

void fragment() {
	vec2 p = UV - 0.5;
	float edge = smoothstep(0.09, 0.49, dot(p, p));
	float fibre = texture(paper, FRAGCOORD.xy / 256.0).r - 0.76;
	float ink = smoothstep(0.27, 0.79, UV.x + fibre * 0.1);
	float opacity = shade + edge * 0.16 - ink * opening * 0.26;
	vec3 color = tint + 0.047 * fibre;
	COLOR = vec4(mix(color, vec3(0.012), blackout), mix(clamp(opacity, 0.0, 1.0), 1.0, blackout)) * COLOR;
}
