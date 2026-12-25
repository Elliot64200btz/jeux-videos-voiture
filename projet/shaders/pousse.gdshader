shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_prepass_alpha;

// Plantes d'une voiture abandonnée : elles frémissent au vent, se couchent en roulant, et disparaissent une à une.
// Couleur de sommet : rouge = ordre de disparition, vert = ombre, bleu = souplesse, alpha = 0 pour une feuille volante.
uniform sampler2D plants : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 airflow = vec3(0.0);       // vent relatif, dans le repère de la voiture (m/s)
uniform float leaves = 1.0;             // feuilles mortes encore posées
global uniform float wetness;
instance uniform float panel_growth : instance_index(6) = 1.0;

varying float shade;
varying float loose;

void vertex() {
	float id = COLOR.r;
	shade = COLOR.g;
	loose = 1.0 - COLOR.a;
	float alive = loose > 0.5 ? min(leaves, panel_growth * 1.4) : panel_growth;
	if (id > alive) {
		VERTEX = vec3(0.0, -50.0, 0.0);
	} else {
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float speed = length(airflow);
		float sway = sin(TIME * (1.7 + id * 1.3) + at.x * 2.0 + at.z * 1.6 + id * 6.0) * 0.010
			+ sin(TIME * (9.0 + speed * 1.1) + id * 40.0) * min(speed * 0.0011, 0.022);
		vec3 push = airflow / max(speed, 0.001) * (1.0 - exp(-speed * 0.075)) * 0.075;
		VERTEX += (push + vec3(sway, -length(push) * 0.45, sway * 0.6)) * COLOR.b;
	}
}

void fragment() {
	vec4 t = texture(plants, UV);
	float far = smoothstep(4.0, 16.0, length(VERTEX));
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = mix(0.45, 0.28, far);
	ALBEDO = t.rgb * mix(0.45, 1.0, shade) * mix(1.0, 0.72, wetness);
	ROUGHNESS = mix(0.72, 0.35, wetness);
	SPECULAR = 0.28;
	BACKLIGHT = t.rgb * 0.45 * (1.0 - loose * 0.6) * shade;
	AO = shade;
	AO_LIGHT_AFFECT = 0.5;
}
