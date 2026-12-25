shader_type spatial;
render_mode diffuse_burley;
// Bois brut laissé dehors : fil étiré dans la longueur, planches grisées par la pluie, bouts sciés plus sombres.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
global uniform float wetness;
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float cut = 1.0 - COLOR.g;
	float broad = texture(noise, UV * vec2(0.30, 4.0)).r;
	float thin = texture(noise, UV * vec2(0.9, 21.0) + 0.37).r;
	float cloud = texture(noise, at.xz * 0.55 + at.y).r;
	float grain = mix(broad * 0.55 + thin * 0.45, texture(noise, UV * 9.0).r, cut);
	vec3 col = mix(vec3(0.115, 0.078, 0.046), vec3(0.330, 0.245, 0.155), smoothstep(0.22, 0.78, grain));
	col = mix(col, vec3(0.215, 0.200, 0.178) * (0.55 + 0.9 * grain), 0.75 * smoothstep(0.25, 0.70, cloud * 0.6 + COLOR.r * 0.4));
	col *= mix(0.70, 1.15, COLOR.r) * (1.0 - 0.45 * cut);
	col = mix(col, col * vec3(0.55, 0.50, 0.44), smoothstep(0.55, 0.82, cloud) * 0.7);          // taches d'huile et de terre
	col *= 1.0 - 0.7 * smoothstep(0.30, 0.16, thin) * (1.0 - cut);                              // fentes
	ALBEDO = col * mix(1.0, 0.60, wetness);
	ROUGHNESS = mix(0.93, 0.55, wetness);
	SPECULAR = 0.25;
}
