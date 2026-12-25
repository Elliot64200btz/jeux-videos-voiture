shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Chaussures : la tige et la chaussette rentrent sous le bas du pantalon qui les recouvre
// (couleur des points : vert = tenues concernées, bleu = de combien ; voir skin.gdshader).
uniform sampler2D leather : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform int outfit = 0;
uniform float grease = 0.0;
global uniform float wetness;
varying float low;

void vertex() {
	int tucked = int(COLOR.g * 255.0 + 0.5);
	VERTEX -= NORMAL * float((tucked >> outfit) & 1) * COLOR.b * 0.02;
}

void fragment() {
	vec3 col = texture(leather, UV).rgb;
	float n = texture(noise_texture, UV * 3.0).r * 0.6 + texture(noise_texture, UV * 13.0).r * 0.4;
	// poussière du chemin, et cambouis pour ceux qui travaillent
	float dust = smoothstep(0.50, 0.85, n) * (0.22 + 0.25 * grease);
	col = mix(col, vec3(0.20, 0.165, 0.12), dust);
	col = mix(col, vec3(0.03, 0.026, 0.02), smoothstep(0.62, 0.80, n) * grease * 0.7);
	ALBEDO = col * mix(1.0, 0.7, wetness);
	NORMAL_MAP = texture(relief, UV).xyz;
	NORMAL_MAP_DEPTH = 1.1;
	ROUGHNESS = clamp(0.42 + n * 0.22 + dust * 0.8 - wetness * 0.25, 0.15, 1.0);
	SPECULAR = 0.45;
}
