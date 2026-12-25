shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Air chaud au-dessus d'un moteur : l'image derrière ondule en montant.
uniform sampler2D screen_texture : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform float strength = 0.0;

void vertex() {
	// toujours tourné vers l'œil, mais debout
	vec3 to_eye = normalize(INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to_eye));
	vec3 at = MODEL_MATRIX[3].xyz + side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	vec2 q = UV - 0.5;
	float edge = smoothstep(0.5, 0.18, abs(q.x)) * smoothstep(0.5, 0.25, abs(q.y));
	vec2 flow = vec2(UV.x * 0.55, UV.y * 0.32 + TIME * 0.19);
	float a = texture(noise_texture, flow).r - 0.5;
	float b = texture(noise_texture, flow * 1.9 + vec2(0.4, TIME * 0.13)).r - 0.5;
	vec2 bend = vec2(a + b * 0.6, b * 0.5) * 0.020 * strength * edge;
	ALBEDO = textureLod(screen_texture, SCREEN_UV + bend, 0.0).rgb;
	ALPHA = edge * step(0.001, strength);
}
