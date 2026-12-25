shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx, shadows_disabled;
// Vitre du combiné d'instruments : reflet rasant, voile de poussière, traces d'essuyage.
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform float dust = 0.07;
varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float wide = texture(noise_texture, at.xy * 3.1 + 0.4).r;
	float fine = texture(noise_texture, at.xy * 31.0).r;
	float swipe = texture(noise_texture, vec2(at.x * 2.0 + at.y * 5.0, at.y * 34.0)).r;
	float film = dust * (0.05 + 0.22 * smoothstep(0.15, 0.95, wide) * (0.7 + 0.6 * fine) + 0.08 * smoothstep(0.6, 0.8, swipe));
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	ALBEDO = mix(vec3(0.02), vec3(0.40, 0.37, 0.32), smoothstep(0.0, 0.06, film));
	ALPHA = clamp(0.045 + 0.55 * fresnel + film, 0.0, 0.7);
	ROUGHNESS = 0.05 + film;
	SPECULAR = 0.7;
}
