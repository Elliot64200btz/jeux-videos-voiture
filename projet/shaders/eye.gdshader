shader_type spatial;
render_mode cull_back;

// Œil : iris en profondeur sous la cornée, humide, à l'ombre des paupières.
uniform sampler2D eye : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D lids : hint_default_white, filter_linear;
const vec2 CENTER = vec2(0.5, 0.498);
const float IRIS = 0.209;

instance uniform vec2 gaze = vec2(0.0);      // où l'œil regarde, en écart sur la texture (voir FaceLife)
uniform float straight = 0.0;                 // ce qui manque à l'œil du modèle pour regarder droit devant (vers le nez)
varying vec2 turned;

void vertex() {
	// les deux yeux tournent du même côté, même si leur texture est retournée ; vrai aussi quand la tête est tournée
	turned = vec2(gaze.x * (dot(cross(NORMAL, TANGENT), BINORMAL) < 0.0 ? -1.0 : 1.0) + straight, gaze.y);
}

void fragment() {
	vec2 here = UV - turned;
	vec2 d = here - CENTER;
	float r = length(d) / IRIS;
	// la cornée dévie le regard : l'iris paraît creux
	vec3 v = normalize(vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), max(dot(VIEW, NORMAL), 0.25)));
	float inside = 1.0 - smoothstep(0.55, 1.05, r);
	vec2 at = here - vec2(v.x, -v.y) / v.z * 0.030 * inside;
	vec3 col = texture(eye, at).rgb;
	float open = texture(lids, UV).r;
	float shadow = mix(0.16, 1.0, smoothstep(0.02, 0.80, open));
	// l'iris est plus clair du côté opposé à la lumière, donc en bas
	col *= 1.0 + 0.55 * inside * clamp(d.y / IRIS, -0.6, 1.0) * smoothstep(0.36, 0.5, r);
	// bord de l'iris plus sombre ; le blanc de l'œil n'est pas blanc, et rougit vers les coins
	col *= 1.0 - 0.60 * smoothstep(0.74, 0.96, r) * (1.0 - smoothstep(1.00, 1.16, r));
	col *= mix(vec3(0.74, 0.69, 0.66), vec3(1.0), 1.0 - smoothstep(1.02, 1.14, r));
	ALBEDO = col * mix(vec3(0.62, 0.42, 0.38), vec3(1.0), smoothstep(0.0, 0.7, open));
	// bombé de la cornée
	float bulge = smoothstep(1.35, 0.95, r) * smoothstep(0.0, 0.9, r) * 0.24;
	vec2 out_ = r > 0.001 ? d / (r * IRIS) : vec2(0.0);
	NORMAL = normalize(NORMAL + (TANGENT * out_.x - BINORMAL * out_.y) * bulge);
	ROUGHNESS = 0.06;
	SPECULAR = mix(0.24, 0.42, inside) * shadow;
	AO = shadow;
	AO_LIGHT_AFFECT = 0.75;
}
