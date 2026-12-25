shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Halo des phares et des feux, visible de loin la nuit. UV : coin du carré ; UV2.x : numéro du feu.

instance uniform vec4 lamps = vec4(0.0);     // avant gauche, avant droit, arrière gauche, arrière droit
varying vec3 tone;

void vertex() {
	vec3 center = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	float d = max(length(center), 0.1);
	float facing = max(dot(n, -center / d), 0.0);
	int i = int(UV2.x + 0.5);
	float power = lamps[i];
	bool front = i < 2;
	float size = mix(front ? 0.16 : 0.10, front ? 1.5 : 0.7, clamp(d / 160.0, 0.0, 1.0));
	center += (-center / d) * 0.15;
	center.xy += (UV * 2.0 - 1.0) * size * step(0.001, power);
	POSITION = PROJECTION_MATRIX * vec4(center, 1.0);
	tone = (front ? vec3(1.0, 0.93, 0.80) * 1.5 * pow(facing, 5.0) + vec3(0.05) * facing : vec3(1.0, 0.05, 0.02) * 0.55 * pow(facing, 1.5)) * power;
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float g = pow(max(1.0 - r, 0.0), 3.0) * 0.45 + exp(-r * r * 60.0) * 1.6;
	ALBEDO = tone * g;
}
