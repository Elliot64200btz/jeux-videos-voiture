shader_type spatial;
render_mode cull_back;

// Casque intégral : coque peinte et vernie, joints et garniture mats.
uniform sampler2D zones : filter_linear_mipmap_anisotropic;          // deuxième couleur (rouge), ombre (vert), noir mat (bleu)
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.6, 0.1, 0.08);
uniform vec3 second : source_color = vec3(0.88, 0.86, 0.80);

void fragment() {
	vec3 z = texture(zones, UV).rgb;
	float n = texture(noise_texture, UV * vec2(14.0, 7.0)).r;
	float paint = 1.0 - z.b;
	ALBEDO = mix(mix(tint, second, z.r) * 0.86, vec3(0.018), z.b) * z.g;
	ROUGHNESS = mix(0.85, 0.26 + 0.14 * smoothstep(0.55, 0.85, n), paint);
	SPECULAR = mix(0.15, 0.5, paint);
	CLEARCOAT = paint * 0.8;
	CLEARCOAT_ROUGHNESS = 0.05 + 0.12 * smoothstep(0.5, 0.9, n);
	AO = z.g;
}
