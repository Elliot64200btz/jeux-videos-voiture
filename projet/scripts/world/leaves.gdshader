shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Feuillage : éclairé comme un volume, traversé par le soleil et agité par le vent.

uniform sampler2D leaf : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(0.92, 0.95, 0.9);

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float height = clamp(VERTEX.y / 4.0, 0.0, 1.0);
	VERTEX.x += sin(TIME * 1.1 + at.x * 0.35 + at.z * 0.21) * 0.055 * height + sin(TIME * 3.7 + at.x * 2.1 + at.y * 1.7) * 0.014;
	VERTEX.z += cos(TIME * 0.9 + at.z * 0.3) * 0.035 * height;
}

void fragment() {
	vec4 c = texture(leaf, UV);
	ALBEDO = c.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
	ROUGHNESS = 0.85;
	BACKLIGHT = c.rgb * 0.45;
	// les deux faces d'une feuille gardent la même normale « en boule »
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
