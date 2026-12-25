shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Traces de pneus : gomme sombre sur le bitume, terre retournée ailleurs. Dessinées un peu devant le sol pour ne pas clignoter.

uniform float rain = 0.0;
varying flat vec3 mark;

void vertex() {
	mark = COLOR.rgb;
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	seen.xyz *= 0.997;
	POSITION = PROJECTION_MATRIX * seen;
}

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float edge = 1.0 - smoothstep(0.72, 1.0, x);
	// les bords d'un pneu appuient plus fort que le milieu, et la bande de roulement laisse des sillons
	float press = mix(0.55, 1.0, smoothstep(0.35, 0.85, x));
	float ribs = 0.72 + 0.28 * smoothstep(0.25, 0.6, abs(sin(UV.x * 15.7)));
	float speck = 0.75 + 0.25 * grain(floor(UV * vec2(24.0, 40.0)) + mark.b * 31.0);
	ALBEDO = mix(vec3(0.012, 0.012, 0.013), vec3(0.060, 0.042, 0.026), mark.g);
	ROUGHNESS = mix(0.62, 0.95, mark.g);
	SPECULAR = 0.35;
	ALPHA = edge * press * ribs * speck * mark.r * mix(0.78, 0.60, mark.g) * mix(1.0, 0.25, rain);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
