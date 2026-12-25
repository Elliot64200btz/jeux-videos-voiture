shader_type spatial;
render_mode diffuse_burley;
// Accotement : gravillons au ras de la chaussée, puis herbe rase et terre du talus.

uniform sampler2D lawn : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
global uniform float wetness;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(at, CAMERA_POSITION_WORLD);
	VERTEX.y += max(0.0, d - 180.0) * 0.003;
}

void fragment() {
	vec2 p = at.xz;
	float n2 = texture(noise, p * 0.11 + vec2(0.3)).r;
	float broad = dot(texture(lawn, p * 0.047 + vec2(0.37, 0.11)).rgb, vec3(0.333));
	vec3 soil = texture(dirt, p * 0.3).rgb * vec3(0.66, 0.58, 0.47);
	vec3 grass = texture(lawn, p * 0.42).rgb * mix(1.0, broad * 8.0, 0.45) * vec3(1.12, 1.08, 0.86);
	grass = mix(grass, vec3(dot(grass, vec3(0.30, 0.59, 0.11))) * vec3(1.06, 1.0, 0.80), 0.24);
	vec3 col = mix(soil, grass, smoothstep(0.12, 0.42, UV.x + (n2 - 0.5) * 0.55));
	ALBEDO = col * mix(1.0, 0.62, wetness);
	ROUGHNESS = mix(0.95, 0.6, wetness);
	SPECULAR = 0.2;
}
