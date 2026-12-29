shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Langue de feu au bout d'un échappement : un carré qui tourne autour de son axe pour toujours faire face à l'œil.
instance uniform float force = 0.0;   // 0 : éteinte
instance uniform float seed = 0.0;

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float soft(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain(i), grain(i + vec2(1.0, 0.0)), f.x), mix(grain(i + vec2(0.0, 1.0)), grain(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec3 axis = normalize(MODEL_MATRIX[1].xyz);
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 eye = CAMERA_POSITION_WORLD - root;
	vec3 side = normalize(cross(axis, eye) + vec3(1e-5));
	float tall = length(MODEL_MATRIX[1].xyz);
	float wide = length(MODEL_MATRIX[0].xyz);
	vec3 at = root + side * VERTEX.x * wide + axis * VERTEX.y * tall;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	MODELVIEW_MATRIX = mat4(1.0);
	MODELVIEW_NORMAL_MATRIX = mat3(1.0);
}

void fragment() {
	float y = 1.0 - UV.y;                                     // 0 à la sortie, 1 à la pointe
	float x = (UV.x - 0.5) * 2.0;
	float wave = soft(vec2(x * 2.2 + seed * 17.0, y * 5.0 - seed * 31.0));
	x += (wave - 0.5) * 0.55 * y;
	float body = mix(0.24, 0.62, smoothstep(0.0, 0.42, y)) * (1.0 - pow(y, 2.4));
	float in_it = smoothstep(body, body * 0.25, abs(x));
	float heart = smoothstep(body * 0.55, 0.0, abs(x)) * (1.0 - smoothstep(0.10, 0.62, y));
	in_it *= 0.45 + 0.75 * wave;
	vec3 root_ = vec3(0.35, 0.55, 1.6);
	vec3 mid = vec3(2.6, 0.95, 0.18);
	vec3 tip = vec3(1.5, 0.22, 0.02);
	vec3 c = mix(mix(root_, mid, smoothstep(0.04, 0.26, y)), tip, smoothstep(0.45, 1.0, y));
	ALBEDO = (c * in_it + vec3(3.2, 2.6, 1.9) * heart) * force * (1.0 - smoothstep(0.86, 1.0, y));
	FOG = vec4(0.0);
}
