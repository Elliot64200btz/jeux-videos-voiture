shader_type spatial;
render_mode diffuse_burley;
// Murs et toits : une photo posée selon la pente de chaque face, avec salissures au pied et coulures.

uniform sampler2D diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pbr : filter_linear_mipmap_anisotropic, repeat_enable;      // relief x, relief y, rugosité, creux
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float scale = 0.3;
uniform float rough = 0.9;
uniform float grime = 0.0;
uniform float relief = 1.0;
global uniform float wetness;
varying vec3 at;
varying vec3 wall_n;
varying vec3 flat_dir;
varying vec3 slope_dir;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wall_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	if (abs(wall_n.y) > 0.99) {
		flat_dir = vec3(1.0, 0.0, 0.0);
		slope_dir = vec3(0.0, 0.0, -1.0);
	} else {
		flat_dir = normalize(cross(vec3(0.0, 1.0, 0.0), wall_n));
		slope_dir = cross(wall_n, flat_dir);
	}
	mat3 to_local = transpose(mat3(MODEL_MATRIX));
	TANGENT = normalize(to_local * flat_dir);
	BINORMAL = normalize(to_local * slope_dir);
}

void fragment() {
	vec2 q = vec2(dot(at, flat_dir), -dot(at, slope_dir));
	vec4 fine = texture(pbr, q * scale);
	vec3 col = texture(diff, q * scale).rgb * tint * (0.74 + 0.38 * fine.a);
	if (grime > 0.0) {
		float cloud = texture(noise, q * 0.021).r;
		float streak = texture(noise, vec2(q.x * 0.55, q.y * 0.035)).r;
		float foot = smoothstep(1.35, 0.05, at.y + (cloud - 0.5) * 1.6) * step(-0.5, at.y);
		float stain = smoothstep(0.52, 0.80, streak * 0.65 + cloud * 0.35);
		col *= 1.0 - grime * (0.45 * foot + 0.34 * stain);
		col = mix(col, col * vec3(0.86, 0.95, 0.80), foot * grime);              // mousse au pied du mur
		col *= mix(1.0, 0.80 + 0.40 * cloud, grime);
	}
	ALBEDO = col * mix(1.0, 0.72, wetness);
	float r = min(rough * (fine.b + 0.12), 1.0);
	ROUGHNESS = mix(r, r * 0.55, wetness);
	SPECULAR = 0.3;
	NORMAL_MAP = vec3(fine.rg, 1.0);
	NORMAL_MAP_DEPTH = relief;
}
