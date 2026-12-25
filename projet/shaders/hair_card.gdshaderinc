// Mèches de cheveux, barbe, sourcils et cils : des rubans fins, un reflet allongé et doux, des racines plus sombres.
// Planche : clarté de chaque cheveu (rouge), dessous ou dessus de la mèche (vert), hasard (bleu), épaisseur (alpha).
// Couleur des points : hasard de la mèche (rouge), profondeur dans la chevelure (vert), distance à la racine (bleu),
// hasard fin (alpha ; 1 : un cil, toujours sombre). La tangente suit la mèche, de la racine à la pointe.
uniform sampler2D strands : filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(0.2, 0.12, 0.08);
uniform float salt = 0.0;          // cheveux gris : part de fils restés sombres
uniform float sleek = 1.0;         // 0 : boucles, reflets cassés
uniform float roots = 0.55;        // clarté des racines
uniform float face = 0.0;          // 1 : sourcils et barbe, que la tête cache de tout ce qui est derrière elle
global uniform float wetness;
varying vec3 along;
varying float jitter;
varying float shine;
varying vec3 dye;
varying vec3 ahead;

void fragment() {
	vec4 t = texture(strands, UV, -1.0);
	float luck = COLOR.r - 0.5;
	float lash = step(0.97, COLOR.a);
	// chaque mèche a sa teinte : un peu plus claire, plus sombre ou plus chaude que sa voisine
	vec3 col = tint * (1.0 + luck * 0.34 + (t.b - 0.5) * 0.30);
	col *= mix(vec3(1.0), vec3(1.05, 0.98, 0.90), COLOR.a * 0.6 * (1.0 - salt));
	col = mix(col, tint * 0.30, salt * smoothstep(0.60, 0.25, t.b + luck * 0.4));
	float tip = COLOR.b;
	float deep = mix(0.38, 1.0, COLOR.g) * mix(0.66, 1.0, t.g);
	col *= mix(roots, 1.0, smoothstep(0.0, 0.42, tip)) * mix(1.0, 1.14, smoothstep(0.55, 1.0, tip));
	col *= mix(0.45, 1.35, t.r);
	col = mix(col, vec3(0.012, 0.008, 0.007), lash);
	dye = col;
	ALBEDO = col * mix(0.60, 1.0, deep) * mix(1.0, 0.60, wetness);
	along = TANGENT;
	ahead = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
	jitter = t.r - 0.6 + luck * 0.5;
	shine = mix(0.25, 1.0, deep) * smoothstep(0.02, 0.30, tip) * (1.0 - lash);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// une mèche n'est jamais éclairée tout à fait par l'arrière : on la redresse vers le regard
	NORMAL = normalize(NORMAL + VIEW * 0.25);
	ROUGHNESS = 0.60 - wetness * 0.2;
	SPECULAR = 0.10;
	AO = deep;
	AO_LIGHT_AFFECT = 0.45;
	ALPHA = t.a;
#ifdef TRAMEE
	// tramage qui change à chaque image : le lissage temporel en fait des bords fondus
	vec2 at = FRAGCOORD.xy + 5.588238 * mod(floor(TIME * 60.0), 64.0);
	float noise = fract(52.9829189 * fract(dot(at, vec2(0.06711056, 0.00583715))));
	vec2 dx = dFdx(UV) * vec2(textureSize(strands, 0));
	vec2 dy = dFdy(UV) * vec2(textureSize(strands, 0));
	float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))) - 1.0);
	ALPHA = clamp(t.a * (1.0 + mip * 0.30), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = mix(0.18, 0.82, noise);
#else
	ALPHA_SCISSOR_THRESHOLD = 0.28;
	ALPHA_ANTIALIASING_EDGE = 0.40;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(strands, 0));
#endif
}

// part de cette lumière qui atteint la mèche
float seen_from(vec3 from) {
	return 1.0 - face * (1.0 - smoothstep(-0.25, 0.25, dot(normalize(ahead), from)));
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp(nl * 0.60 + 0.40, 0.0, 1.0);
	float tl = dot(along, LIGHT);
	float fibre = sqrt(max(0.0, 1.0 - tl * tl));
	DIFFUSE_LIGHT += wrap * wrap * mix(0.72, 1.12, fibre) * seen_from(LIGHT) * ATTENUATION * LIGHT_COLOR / PI;
	// deux reflets : l'un net et clair vers la racine, l'autre large et teinté vers la pointe
	vec3 h = normalize(LIGHT + VIEW);
	float c1 = dot(normalize(along - NORMAL * (0.06 + jitter * 0.22)), h);
	float c2 = dot(normalize(along + NORMAL * (0.16 + jitter * 0.30)), h);
	float s1 = pow(sqrt(max(0.0, 1.0 - c1 * c1)), mix(24.0, 90.0, sleek));
	float s2 = pow(sqrt(max(0.0, 1.0 - c2 * c2)), mix(8.0, 18.0, sleek));
	float seen = clamp(nl * 1.5 + 0.30, 0.0, 1.0) * shine;
	vec3 gleam = vec3(0.050) * s1 * mix(0.35, 1.0, sleek) + dye * 0.55 * s2;
	SPECULAR_LIGHT += gleam * seen * seen_from(LIGHT) * ATTENUATION * LIGHT_COLOR / PI * (1.0 + wetness * 0.8);
	// à contre-jour, le bord de la chevelure s'illumine
	float back = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 5.0) * (1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0));
	DIFFUSE_LIGHT += back * 1.6 * shine * seen_from(LIGHT) * ATTENUATION * LIGHT_COLOR / PI;
}
