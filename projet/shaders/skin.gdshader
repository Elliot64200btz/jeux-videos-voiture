shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Peau : teint photographié, relief calculé sur le vrai visage (pores, sillons, rides), barbe poil par poil,
// lumière qui diffuse sous la surface. La couleur des points dit quelles tenues cachent chaque morceau :
// rouge = caché, vert = à rentrer sous le tissu, bleu = de combien ; alpha = ombre logée dans les creux.
const float HEAD = 0.375;          // part de la texture réservée à la tête
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D hairs : hint_default_black, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D zones : hint_default_black, filter_linear_mipmap;      // sang (rouge), gras (vert), barbe rasée et cernes (bleu), cuir chevelu (alpha)
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform vec3 hair_color : source_color = vec3(0.1);
uniform bool hairy = false;
uniform int outfit = 0;
uniform float grease = 0.0;        // cambouis sur les mains et les avant-bras
uniform float gloves = 0.0;        // 1 : des gants de pilote
uniform float crown = 0.0;         // 1 : des cheveux poussent, la peau du crâne disparaît dans leur ombre
uniform float shaved = 0.0;        // 1 : visage rasé, la barbe se devine sous la peau
uniform float fair = 0.6;          // clarté du teint : plus il est clair, plus le sang se voit à contre-jour
uniform float helmet = 0.0;        // 1 : un casque intégral arrête tout ce qui ne vient pas de devant
global uniform float wetness;

varying float covered;
varying float shade;
varying vec3 calm;                 // peau sans ses pores : la lumière qui a traversé ne les voit plus
varying float thin;
varying vec3 ahead;                // où regarde le visage

void vertex() {
	ahead = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
	int hidden = int(COLOR.r * 255.0 + 0.5);
	int tucked = int(COLOR.g * 255.0 + 0.5);
	covered = float((hidden >> outfit) & 1);
	shade = COLOR.a;
	thin = UV2.y;
	VERTEX -= NORMAL * float((tucked >> outfit) & 1) * COLOR.b * 0.02;
}

void fragment() {
	if (covered > 0.0005) {
		discard;
	}
	vec3 tone = texture(skin, UV).rgb;
	float far = length(VERTEX);
	float near = 1.0 - smoothstep(1.4, 5.0, far);
	float rough = 0.50;
	float spec = 0.34;
	vec2 slope = vec2(0.0);
	float hollow = 1.0;
	float stubble = 0.0;
	if (UV.x < HEAD) {
		vec2 at = vec2(UV.x / HEAD, UV.y);
		vec3 r = texture(relief, at).rgb;
		slope = (r.rg - 0.5) * 2.1;
		hollow = r.b;
		tone *= mix(0.62, 1.0, hollow);
		// le sang affleure aux joues, au nez et aux oreilles ; la barbe rasée et les cernes tirent vers le bleu
		vec4 z = texture(zones, at);
		float mottle = texture(noise_texture, at * 3.1).r * 0.5 + texture(noise_texture, at * 9.0 + 0.3).r * 0.5;
		tone *= mix(vec3(1.0), vec3(1.06, 0.76, 0.72), z.r * mix(0.35, 0.95, fair) * mix(0.70, 1.15, mottle));
		tone *= mix(vec3(1.0), vec3(0.80, 0.86, 0.93), z.b * mix(0.45, 0.85, shaved) * 0.75);
		rough -= z.g * mix(0.06, 0.13, mottle);
		spec += z.g * 0.06;
		// le front, le nez et le menton brillent plus que les joues
		float oily = exp(-pow((UV.y - 0.5) / 0.055, 2.0)) * smoothstep(0.10, 0.16, UV.x) * (1.0 - smoothstep(0.33, 0.36, UV.x));
		rough -= oily * 0.10;
		// lèvres : la peau y est rose, lisse et humide
		float lips = smoothstep(0.10, 0.22, tone.r - tone.g * 1.02) * oily * smoothstep(0.24, 0.255, UV.x);
		rough -= lips * 0.12;
		spec += lips * 0.10;
		if (hairy) {
			vec2 h = texture(hairs, at).rg;
			stubble = h.r;
			tone = mix(tone, hair_color * (0.30 + 1.15 * h.g * h.g), stubble * 0.95);
			rough = mix(rough, 0.72, stubble);
		}
		tone = mix(tone, hair_color * 0.42, z.a * crown * 0.90);
		rough = mix(rough, 0.85, z.a * crown);
	} else if (grease > 0.01) {
		// mains de mécano : la crasse reste dans les plis
		// elle s'estompe le long de l'avant-bras
		float hand = smoothstep(0.10, 1.0, UV2.x);
		// au poignet, deux morceaux de texture se rejoignent : la crasse s'y efface
		float seam = smoothstep(0.03, 0.22, abs(UV2.x - 1.0));
		float n = texture(noise_texture, UV * 6.0).r * 0.6 + texture(noise_texture, UV * 23.0).r * 0.4;
		float dirt = smoothstep(0.62 - grease * 0.30, 0.88 - grease * 0.25, n * mix(0.45, 1.0, hand) + (1.0 - shade) * 0.35 * hand) * smoothstep(0.02, 0.45, UV2.x) * seam;
		tone *= mix(vec3(1.0), vec3(0.80, 0.74, 0.68), hand * grease);      // un voile gris sous les taches
		tone = mix(tone, vec3(0.030, 0.024, 0.019), dirt * 0.72);
		rough = mix(rough, 0.42, dirt);
	}
	if (gloves > 0.5 && UV2.x > 0.90) {
		// gants : toile sombre, paume plus rêche, sous la manche
		float knit = texture(grain, UV * vec2(150.0, 100.0)).b;
		tone = vec3(0.030, 0.030, 0.034) * (0.6 + 0.8 * knit);
		rough = 0.88;
		spec = 0.12;
	}
	vec3 g = texture(grain, UV * vec2(38.0, 26.0)).rgb;
	slope += (g.rg - 0.5) * 0.42 * near;
	calm = NORMAL;
	NORMAL = normalize(NORMAL + (TANGENT * slope.x + BINORMAL * slope.y) * mix(0.35, 1.0, near));
	float ao = mix(0.30, 1.0, smoothstep(0.05, 0.92, shade));
	// dans les creux, la lumière rebondit sur la peau : l'ombre est chaude, pas grise
	ALBEDO = tone * mix(vec3(0.72, 0.44, 0.38), vec3(1.0), smoothstep(0.0, 0.85, shade));
	ROUGHNESS = clamp(rough + (1.0 - g.b) * 0.10 * near - wetness * 0.18, 0.18, 1.0);
	float under = smoothstep(0.05, -0.65, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);      // sous le nez et le menton, pas de reflet du ciel
	SPECULAR = spec * mix(0.45, 1.0, hollow) * smoothstep(0.30, 0.90, shade) * (1.0 - 0.9 * under);
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	BACKLIGHT = vec3(0.0);
}

void light() {
	// la lumière entre dans la peau et ressort un peu plus loin, le rouge plus que le vert et le bleu
	float nl = dot(NORMAL, LIGHT);
	vec3 wrap = vec3(0.21, 0.13, 0.105) * mix(0.6, 1.0, fair);
	// le rouge voyage loin sous la peau : il ne voit que la forme du visage, pas les pores
	vec3 lit = mix(vec3(nl), vec3(dot(calm, LIGHT)), vec3(0.85, 0.60, 0.50));
	vec3 soft = clamp((lit + wrap) / ((1.0 + wrap) * (1.0 + wrap)), 0.0, 1.0);
	// à contre-jour, les oreilles et les narines rougeoient
	float through = pow(clamp(dot(VIEW, -normalize(LIGHT + NORMAL * 0.35)), 0.0, 1.0), 5.0) * 0.35 * fair * mix(0.03, 1.0, thin);
	float glow = thin * mix(0.35, 1.0, fair) * clamp(-dot(calm, LIGHT) * 0.8 + 0.25, 0.0, 1.0) * 0.55;
	float open = 1.0;                 // part de la lumière que la tête et le casque laissent passer
	if (UV.x < HEAD) {
		float front = dot(normalize(ahead), LIGHT);
		open = 1.0 - helmet * (1.0 - smoothstep(-0.05, 0.40, front));
		// la tête cache au nez tout ce qui vient de derrière elle ; les oreilles, elles, dépassent
		float nose = exp(-pow((UV.y - 0.5) / 0.09, 2.0));
		float past = open * (1.0 - nose * (1.0 - smoothstep(-0.10, 0.30, front)));
		glow *= past;
		through *= past;
	}
	if (!LIGHT_IS_DIRECTIONAL) {      // les phares n'ont pas tous une ombre : on ne garde qu'une lueur
		glow *= 0.12;
		through *= 0.25;
	}
	DIFFUSE_LIGHT += vec3(0.95, 0.20, 0.08) * glow * (LIGHT_IS_DIRECTIONAL ? mix(ATTENUATION, 1.0, 0.45) : ATTENUATION) * LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += (soft * open + vec3(0.85, 0.16, 0.07) * through) * ATTENUATION * LIGHT_COLOR / PI;
	if (nl > 0.0) {
		vec3 h = normalize(VIEW + LIGHT);
		float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
		float nv = clamp(dot(NORMAL, VIEW), 0.02, 1.0);
		float f = 0.028 + 0.972 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0);
		// deux reflets : un film gras assez net, une surface plus terne dessous
		float a = ROUGHNESS * ROUGHNESS;
		float a1 = a * a * 0.45;
		float a2 = min(1.0, a * a * 3.2);
		float d1 = a1 / (PI * pow(nh * nh * (a1 - 1.0) + 1.0, 2.0));
		float d2 = a2 / (PI * pow(nh * nh * (a2 - 1.0) + 1.0, 2.0));
		float k = a * 0.5 + 0.02;
		float vis = 0.25 / ((nl * (1.0 - k) + k) * (nv * (1.0 - k) + k));
		SPECULAR_LIGHT += mix(d2, d1, 0.42) * vis * f * nl * SPECULAR_AMOUNT * open * ATTENUATION * LIGHT_COLOR / PI * 2.4;
	}
}
