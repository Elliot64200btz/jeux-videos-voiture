shader_type spatial;
render_mode diffuse_burley;
// Pelouse : deux échelles de texture, plaques sèches et terre au bord des routes.

uniform sampler2D lawn : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lawn_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dry : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soft_mask : filter_linear, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec2 half_size = vec2(220.0, 170.0);

varying vec2 ground_pos;

#include "res://scripts/world/meadow.gdshaderinc"

void vertex() {
	ground_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = ground_pos;
	vec3 close = texture(lawn, p * 0.42).rgb;
	float broad = dot(texture(lawn, p * 0.047 + vec2(0.37, 0.11)).rgb, vec3(0.333));
	float n1 = texture(noise, p * 0.0045).r;
	float n2 = texture(noise, p * 0.026 + vec2(0.5)).r;
	vec3 col = meadow(close, broad, texture(dry, p * 0.22).rgb, n1, n2);
	float n4 = texture(noise, p * 0.0125 + vec2(0.7, 0.3)).r;
	col *= mix(1.0, (0.78 + 0.44 * n4) * 0.92, smoothstep(14.0, 60.0, length(VERTEX)));
	float edge = texture(soft_mask, (p + half_size) / (2.0 * half_size)).r;
	vec3 soil = texture(dirt, p * 0.3).rgb * vec3(0.72, 0.62, 0.48);
	col = mix(col, soil, smoothstep(0.16, 0.46, edge + (n2 - 0.5) * 0.45));
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	NORMAL_MAP = texture(lawn_nor, p * 0.42).rgb;
	NORMAL_MAP_DEPTH = 0.9;
}
