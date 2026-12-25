shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Petites plantes en carton découpé (géraniums aux fenêtres).
uniform sampler2D leaf : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 bloom : source_color = vec3(1.0);

void fragment() {
	vec4 c = texture(leaf, UV);
	float red = smoothstep(0.02, 0.12, c.r - c.g);
	ALBEDO = mix(c.rgb, c.rgb * bloom, red);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.8;
	BACKLIGHT = c.rgb * 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + (FRONT_FACING ? NORMAL : -NORMAL) * 0.8);
}
