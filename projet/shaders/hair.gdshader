shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// Cheveux : chaque mèche renvoie la lumière dans son propre sens (deux reflets, l'un blanc, l'autre teinté).
// Texture : clarté (rouge), sens de la mèche (vert, bleu : angle double), épaisseur (alpha).
uniform sampler2D strands : filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(0.2, 0.12, 0.08);
uniform float cut = 0.40;
uniform float straight = 1.0;      // 0 : boucles serrées, aucun reflet en ruban
global uniform float wetness;
varying vec3 along;
varying float jitter;
varying float comb;                // 1 : mèches lisses, 0 : boucles serrées

void fragment() {
	vec4 t = texture(strands, UV);
	vec2 d = t.gb * 2.0 - 1.0;
	comb = smoothstep(0.12, 0.60, length(d)) * straight;
	float a = 0.5 * atan(d.y, d.x);
	vec3 way = normalize(TANGENT * cos(a) - BINORMAL * sin(a));
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	along = dot(way, up) > 0.0 ? -way : way;
	jitter = t.r - 0.55;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float depth = mix(smoothstep(0.05, 0.95, t.r) * 0.8, smoothstep(0.12, 0.72, t.r), straight);
	ALBEDO = tint * mix(0.28, 1.22, depth) * mix(1.0, 0.62, wetness);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	ROUGHNESS = 0.62 - wetness * 0.2;
	SPECULAR = 0.05;                 // le ciel ne se reflète pas dans une chevelure comme sur du vernis
	AO = mix(0.45, 1.0, depth);
	AO_LIGHT_AFFECT = 0.35;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp(nl * 0.62 + 0.38, 0.0, 1.0);
	DIFFUSE_LIGHT += wrap * wrap * ATTENUATION * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW);
	vec3 t1 = normalize(along + NORMAL * (0.10 + jitter * 0.30));
	vec3 t2 = normalize(along - NORMAL * (0.14 - jitter * 0.40));
	float c1 = dot(t1, h);
	float c2 = dot(t2, h);
	float s1 = pow(sqrt(max(0.0, 1.0 - c1 * c1)), 150.0);
	float s2 = pow(sqrt(max(0.0, 1.0 - c2 * c2)), 26.0);
	float seen = clamp(nl * 1.6 + 0.35, 0.0, 1.0);
	float curl = pow(clamp(dot(NORMAL, h), 0.0, 1.0), 10.0) * clamp(0.5 + jitter * 1.6, 0.0, 1.0);
	SPECULAR_LIGHT += mix(tint * 0.20 * curl + vec3(0.010) * curl, vec3(0.085) * s1 + tint * 0.42 * s2, comb) * seen * ATTENUATION * LIGHT_COLOR / PI;
	// à contre-jour, le bord de la chevelure s'illumine
	float rim = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 6.0) * pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	DIFFUSE_LIGHT += rim * 1.4 * ATTENUATION * LIGHT_COLOR / PI;
}
