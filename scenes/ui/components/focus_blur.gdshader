shader_type canvas_item;
render_mode unshaded;

// A soft focus shift leaves broad pools of light behind the open ledger.
// The preceding viewport copy includes the HUD and the world post-process.
uniform sampler2D view : hint_screen_texture, repeat_disable, filter_linear_mipmap;

void fragment() {
	vec2 p = SCREEN_UV;
	vec2 d = SCREEN_PIXEL_SIZE * 3.5;
	vec3 c = textureLod(view, p, 2.3).rgb * 0.36;
	c += textureLod(view, p + d, 2.3).rgb * 0.16;
	c += textureLod(view, p - d, 2.3).rgb * 0.16;
	c += textureLod(view, p + d * vec2(1., -1.), 2.3).rgb * 0.16;
	c += textureLod(view, p - d * vec2(1., -1.), 2.3).rgb * 0.16;
	float falloff = smoothstep(0.24, 0.76, length(p - 0.5));
	COLOR = vec4(c * vec3(1.06, 0.995, 0.94) * (1.0 - 0.35 * falloff), 1.0);
}
