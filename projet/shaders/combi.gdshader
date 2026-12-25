shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Combinaison de pilote : toile ignifugée de deux couleurs, coutures, matelassage, plis simulés (outils/pilote.py).
uniform sampler2D zones : filter_linear_mipmap_anisotropic;          // deuxième couleur (rouge), ombre des plis (vert), noir (bleu)
uniform sampler2D folds : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D weave : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.6, 0.1, 0.08);
uniform vec3 second : source_color = vec3(0.88, 0.86, 0.80);
uniform float density = 1.9;       // mètres de tissu par unité de texture
uniform float grease = 0.0;
global uniform float wetness;

void fragment() {
	vec3 z = texture(zones, UV).rgb;
	float near = 1.0 - smoothstep(1.2, 6.0, length(VERTEX));
	vec3 w = texture(weave, UV * density / 0.22).rgb;
	float n = texture(noise_texture, UV * density * 2.2).r * 0.6 + texture(noise_texture, UV * density * 9.0).r * 0.4;
	vec3 col = mix(tint, second, z.r);
	col *= mix(1.0, 0.74, smoothstep(0.30, 0.85, max(col.r, max(col.g, col.b))));
	col = mix(col, vec3(0.022, 0.022, 0.026), z.b);
	col *= (1.0 + (w.b - 0.5) * 0.55 * near) * mix(0.90, 1.05, n);
	float stain = smoothstep(0.62, 0.90, n) * grease;
	col = mix(col, vec3(0.036, 0.030, 0.024), stain * 0.6);
	ALBEDO = col * mix(vec3(0.55), vec3(1.0), z.g) * mix(1.0, 0.62, wetness);
	vec3 f = texture(folds, UV).xyz * 2.0 - 1.0;
	vec2 slope = f.xy * 1.25 + (w.rg - 0.5) * 0.55 * near;
	NORMAL = normalize(NORMAL + TANGENT * slope.x + BINORMAL * slope.y);
	ROUGHNESS = clamp(0.80 + z.b * 0.08 - stain * 0.3 - wetness * 0.25, 0.2, 1.0);
	SPECULAR = 0.26;
	RIM = 0.10 * (1.0 - wetness);
	RIM_TINT = 0.6;
	AO = z.g;
	AO_LIGHT_AFFECT = 0.40;
}
