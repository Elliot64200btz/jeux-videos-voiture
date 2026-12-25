shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;
// Arbres lointains : une photo par espèce, toujours tournée vers la caméra.

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float near_limit = 110.0;
uniform float thin_out = 480.0;       // au-delà, on n'affiche qu'un arbre sur deux
global uniform vec3 far_light;
varying vec3 tone;

const vec2 SIZES[5] = { vec2(6.97, 8.68), vec2(5.47, 6.64), vec2(4.26, 10.76), vec2(5.56, 12.20), vec2(1.79, 1.21) };

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	vec2 to_cam = CAMERA_POSITION_WORLD.xz - root.xz;
	float d = length(to_cam);
	int kind = int(INSTANCE_CUSTOM.y + 0.5);
	float show = step(near_limit, d);
	float wide = 1.0;
	if (d > thin_out) {
		show *= step(INSTANCE_CUSTOM.z, 0.5);
		wide = 1.22;
	}
	if (kind == 4) {
		show *= step(d, 420.0);
	}
	vec2 face = to_cam / max(d, 0.01);
	vec2 dim = SIZES[kind] * size * show;
	vec3 at = root + vec3(face.y, 0.0, -face.x) * VERTEX.x * dim.x * wide * (INSTANCE_CUSTOM.z > 0.25 ? 1.0 : -1.0);
	at.y += VERTEX.y * dim.y;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	// plus sombre en bas et à l'ombre des voisins
	tone = far_light * INSTANCE_CUSTOM.x * mix(0.48, 0.92, VERTEX.y * 0.0 + UV.y * -1.0 + 1.0) * vec3(0.90, 1.0, 0.86);
	UV = vec2((UV.x * 0.984 + 0.008 + float(kind)) / 5.0, UV.y);
}

void fragment() {
	vec4 c = texture(atlas, UV);
	ALBEDO = c.rgb * tone;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
}
