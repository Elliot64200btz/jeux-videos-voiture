shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
// Montagnes et collines de l'horizon.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 at;
varying vec3 up;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = NORMAL;
}

void fragment() {
	float n1 = texture(noise, at.xz * 0.0011).r;
	float n2 = texture(noise, at.xz * 0.0047 + vec2(0.4)).r;
	vec3 wood = vec3(0.026, 0.045, 0.017) * (0.7 + 0.7 * n2);
	vec3 field = mix(vec3(0.095, 0.135, 0.036), vec3(0.24, 0.19, 0.075), smoothstep(0.5, 0.62, n2));
	vec3 col = mix(field, wood, smoothstep(0.40, 0.54, n1 + smoothstep(60.0, 220.0, at.y) * 0.3));
	vec3 alp = vec3(0.105, 0.125, 0.050);
	col = mix(col, alp, smoothstep(360.0, 430.0, at.y + (n2 - 0.5) * 120.0));
	vec3 stone = vec3(0.21, 0.20, 0.19) * (0.7 + 0.6 * n2);
	col = mix(col, stone, smoothstep(0.62, 0.42, up.y + (n2 - 0.5) * 0.25) * smoothstep(120.0, 300.0, at.y));
	col = mix(col, stone, smoothstep(520.0, 640.0, at.y + (n2 - 0.5) * 160.0));
	// ravines et crêtes : on incline la surface selon le bruit, sinon la montagne paraît lisse
	vec3 bend = vec3(0.0);
	float amount = smoothstep(40.0, 260.0, at.y);
	for (int i = 0; i < 3; i++) {
		float f = 0.0016 * pow(2.3, float(i));
		vec2 q = at.xz * f + vec2(0.13 * float(i));
		float e = 0.006;
		float h0 = abs(texture(noise, q).r - 0.5);
		float hx = abs(texture(noise, q + vec2(e, 0.0)).r - 0.5);
		float hz = abs(texture(noise, q + vec2(0.0, e)).r - 0.5);
		bend += vec3(hx - h0, 0.0, hz - h0) * (9.0 / (1.0 + float(i) * 0.5));
		col *= mix(1.0, 0.62 + 1.6 * h0, amount * 0.5);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(up + bend * amount), 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
