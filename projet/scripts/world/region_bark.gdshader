shader_type spatial;
render_mode specular_disabled;
// Troncs des forêts, affichés seulement à la bonne distance.

uniform sampler2D bark : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark_nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 reach = vec2(0.0, 40.0);
varying float shade;
varying float hollow;

void vertex() {
	float d = distance(MODEL_MATRIX[3].xz, MAIN_CAM_INV_VIEW_MATRIX[3].xz);
	shade = INSTANCE_CUSTOM.x;
	hollow = COLOR.r;
	if (d < reach.x || d >= reach.y) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec3 b = texture(bark, UV).rgb;
	b = mix(b, vec3(dot(b, vec3(0.35, 0.5, 0.15))), 0.55);
	ALBEDO = b * vec3(0.46, 0.43, 0.39) * shade * mix(0.7, 1.0, hollow);
	NORMAL_MAP = texture(bark_nor, UV).rgb;
	ROUGHNESS = 0.95;
}
