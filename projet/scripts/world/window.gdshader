shader_type spatial;
// Vitres des bâtiments : sombres le jour, certaines s'allument le soir.

uniform float lit = 0.0;
varying vec3 at;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = vec3(0.03, 0.05, 0.07);
	METALLIC = 0.6;
	ROUGHNESS = 0.05;
	if (lit > 0.0) {
		vec3 room = floor(at / vec3(3.1, 2.8, 3.1) + vec3(0.5, 0.0, 0.5));
		float r = hash(room + 7.0);
		float on = step(r, 0.42) * smoothstep(0.0, 0.4, lit - r * 0.8);
		vec3 warm = mix(vec3(1.0, 0.62, 0.28), vec3(0.75, 0.82, 1.0), step(0.9, fract(r * 57.0)));
		EMISSION = warm * on * (0.55 + 0.5 * fract(r * 131.0)) * mix(0.7, 1.0, fract(at.y / 2.8));
	}
}
