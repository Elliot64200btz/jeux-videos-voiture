shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Goutte de pluie : trait fin, invisible trop près de l'œil (et donc dans l'habitacle).

uniform vec3 tone = vec3(0.6);
uniform float amount = 1.0;

void fragment() {
	float far = -VERTEX.z;
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	float ends = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.7, UV.y);
	ALBEDO = tone;
	ALPHA = edge * ends * 0.38 * amount * smoothstep(1.7, 3.2, far) * smoothstep(30.0, 16.0, far);
}
