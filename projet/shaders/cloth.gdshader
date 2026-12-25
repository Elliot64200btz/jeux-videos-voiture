shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Vêtement : vrais plis, vraie trame, jean délavé, surpiqûres, cambouis.
// Texture : clarté (rouge), ombre des plis (vert), bleu < 0,45 : usure du jean (0,22 : neutre), vers 0,5 : chemise claire,
// au-delà : cuir ou fil orange.
uniform sampler2D cloth : filter_linear_mipmap_anisotropic;
uniform sampler2D folds : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D weave : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.3);
uniform float density = 2.0;       // mètres de tissu par unité de texture
uniform float swatch = 0.27;       // côté du carré de tissu photographié, en mètres
uniform float relief = 1.0;
uniform float fuzz = 0.3;          // duvet qui accroche la lumière rasante
uniform float gloss = 0.0;
uniform float grease = 0.0;
uniform float hide = 0.0;          // 1 : du cuir, lisse et brillant, plus clair là où il frotte
uniform float denim = 0.0;         // 1 : la toile est un jean, son usure est rangée dans le bleu
uniform float fade = 1.0;          // un jean bleu blanchit aux cuisses, une toile beige presque pas
global uniform float wetness;

void fragment() {
	vec3 t = texture(cloth, UV).rgb;
	float far = length(VERTEX);
	float near = 1.0 - smoothstep(1.2, 6.0, far);
	vec3 w = texture(weave, UV * density / swatch).rgb;
	// au loin on ne voit plus les fils : seule leur clarté moyenne compte
	float thread = 1.0 + (w.b - 0.5) * mix(0.75, 0.35, hide) * near;
	float inner = step(0.45, t.b) * step(t.b, 0.57);                 // chemise claire qui dépasse sous une veste
	float worn = (t.b - 0.22) / 0.60 * step(t.b, 0.45) * denim * fade;
	float faded = clamp(worn / 0.30, 0.0, 1.0);
	float leather = smoothstep(0.58, 0.68, t.b);
	float pale = dot(tint, vec3(0.30, 0.59, 0.11));                  // un jean noir s'use en gris foncé, pas en blanc
	vec3 dye = mix(tint, mix(tint, vec3(pale * 1.25 + min(0.10, pale * 1.2 + 0.010)), 0.75), faded);
	float clear = t.r + worn * 0.85;
	float lum = clear * clear * 1.10;
	dye = mix(dye, vec3(0.60, 0.56, 0.47), inner);
	dye *= mix(1.0, 0.72, smoothstep(0.30, 0.85, max(dye.r, max(dye.g, dye.b))));      // même vif, un tissu ne renvoie pas tout le soleil
	vec3 col = dye * lum * thread;
	col = mix(col, vec3(0.44, 0.24, 0.095) * (0.35 + lum), leather * 0.85);
	float n = texture(noise_texture, UV * density * 2.2).r * 0.62 + texture(noise_texture, UV * density * 9.0).r * 0.38;
	float stain = 0.0;
	float skin_ = hide * (1.0 - inner);
	col = mix(col, col * 1.7 + vec3(0.016, 0.011, 0.007), skin_ * smoothstep(0.52, 0.80, n * 0.6 + t.g * 0.4) * 0.45);
	if (grease > 0.01) {
		// cambouis essuyé avec les mains : grandes traces fondues, quelques taches franches
		float wide = texture(noise_texture, UV * density * 0.55 + 0.37).r;
		float wiped = texture(noise_texture, UV * density * vec2(1.1, 3.4) + 0.11).r;
		float rubbed = smoothstep(0.42, 0.86, wide * 0.62 + wiped * 0.38) * grease;
		stain = smoothstep(0.66, 0.90, n * 0.80 + wide * 0.28) * grease;
		col *= mix(vec3(1.0), vec3(0.40, 0.37, 0.34), rubbed * 0.80);
		col = mix(col, vec3(0.036, 0.030, 0.024), stain * 0.70);
	}
	float ao = mix(1.0, t.g, 0.85);
	ALBEDO = col * mix(1.0, 0.60, wetness) * mix(vec3(0.62), vec3(1.0), t.g);
	vec3 f = texture(folds, UV).xyz * 2.0 - 1.0;
	vec2 slope = f.xy * 1.25 * relief + (w.rg - 0.5) * 0.85 * near;
	NORMAL = normalize(NORMAL + TANGENT * slope.x + BINORMAL * slope.y);
	ROUGHNESS = clamp(0.94 - skin_ * (0.50 - (1.0 - w.b) * 0.16 - n * 0.08) - gloss * 0.45 - stain * 0.35 - leather * 0.35 - wetness * 0.25, 0.2, 1.0);
	SPECULAR = 0.22 + skin_ * 0.26 + gloss * 0.25 + stain * 0.2 + leather * 0.2;
	RIM = fuzz * 0.6 * (1.0 - stain) * (1.0 - wetness);
	RIM_TINT = 0.65;
	AO = ao;
	AO_LIGHT_AFFECT = 0.45;
}
