shader_type spatial;
render_mode diffuse_burley, specular_disabled;
// Campagne lointaine : parcelles de champs bordées de haies, bois sur les collines.

uniform sampler2D parcels : filter_nearest, repeat_enable;
uniform sampler2D borders : filter_linear_mipmap, repeat_enable;
uniform sampler2D woods : filter_linear, repeat_enable;
uniform sampler2D detail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 half_size = vec2(640.0, 540.0);

varying vec2 ground_pos;

void vertex() {
	ground_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 uv = (ground_pos + half_size) / (2.0 * half_size);
	float kind = texture(parcels, uv).r;
	vec3 col = vec3(0.085, 0.135, 0.030);              // prairie
	if (kind > 0.22) { col = vec3(0.115, 0.175, 0.038); }  // prairie claire
	if (kind > 0.45) { col = vec3(0.330, 0.255, 0.080); }  // blé
	if (kind > 0.64) { col = vec3(0.145, 0.095, 0.050); }  // labour
	if (kind > 0.80) { col = vec3(0.060, 0.105, 0.028); }  // pâture
	float grain = dot(texture(detail, ground_pos * 0.09).rgb, vec3(0.333)) * 7.0;
	float furrow = 1.0;
	if (kind > 0.45 && kind <= 0.80) {
		furrow = 0.88 + 0.12 * sin((ground_pos.x * cos(kind * 40.0) + ground_pos.y * sin(kind * 40.0)) * 1.6);
	}
	col *= mix(1.0, grain, 0.35) * furrow;
	col = mix(col, vec3(0.030, 0.060, 0.016), 1.0 - smoothstep(0.035, 0.075, texture(borders, uv).r));
	col = mix(col, vec3(0.028, 0.055, 0.016), smoothstep(0.60, 0.66, texture(woods, uv).r));
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
