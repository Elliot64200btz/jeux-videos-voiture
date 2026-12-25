shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;

// Air brûlant au-dessus du feu : il ondule et déforme ce qu'on voit au travers.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform float strength = 0.0;
uniform vec3 lean = vec3(0.0);

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - at);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to_eye) + vec3(1e-4, 0.0, 0.0));
	vec3 p = at + side * VERTEX.x * size.x + (vec3(0.0, 1.0, 0.0) + lean * UV.y) * (VERTEX.y + 0.5) * size.y + to_eye * 0.35;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float body = smoothstep(1.0, 0.25, abs(q.x)) * smoothstep(0.0, 0.30, UV.y) * smoothstep(0.0, 0.18, 1.0 - UV.y);
	float a = texture(noise_texture, UV * vec2(0.55, 0.42) + vec2(0.0, TIME * 0.62)).r;
	float b = texture(noise_texture, UV * vec2(0.90, 0.75) + vec2(0.31, TIME * 1.05)).r;
	vec2 push = vec2(a - 0.5, b - 0.5) * strength * body * 0.022 * clamp(4.0 / max(-VERTEX.z, 1.0), 0.0, 1.0);
	// jamais une chose placée devant l'air chaud : elle baverait
	float scene = textureLod(depth_texture, SCREEN_UV + push, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4((SCREEN_UV + push) * 2.0 - 1.0, scene, 1.0);
	push *= step(behind.z / behind.w, VERTEX.z);
	ALBEDO = textureLod(screen, SCREEN_UV + push, 0.0).rgb;
	ALPHA = smoothstep(0.0, 0.15, body * strength);
}
