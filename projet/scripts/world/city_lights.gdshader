shader_type spatial;
render_mode diffuse_burley;
// Feux tricolores : toutes les lampes de la ville dans un seul maillage. La couleur du sommet dit laquelle c'est :
// r = 0 vert, 0,5 orange, 1 rouge ; g = décalage du carrefour ; b = 1 pour l'axe nord-sud. Même horloge que city_plan.gd.

uniform float clock = 0.0;
uniform float cycle = 39.0;
uniform float green = 15.0;
uniform float amber = 3.0;
varying flat vec3 which;

void vertex() {
	which = COLOR.rgb;
}

void fragment() {
	float t = mod(clock + which.g * cycle + (which.b > 0.5 ? 0.0 : cycle * 0.5), cycle);
	float now = t < green ? 0.0 : (t < green + amber ? 0.5 : 1.0);
	float on = step(abs(now - which.r), 0.2);
	vec3 tone = which.r < 0.25 ? vec3(0.05, 1.0, 0.45) : (which.r < 0.75 ? vec3(1.0, 0.50, 0.04) : vec3(1.0, 0.05, 0.03));
	float d = length(UV - 0.5) * 2.0;
	float grid = 0.75 + 0.25 * step(0.35, fract(UV.x * 9.0)) * step(0.35, fract(UV.y * 9.0));
	ALBEDO = tone * mix(0.05, 0.5, on) * smoothstep(1.02, 0.96, d);
	EMISSION = tone * on * (2.6 + 2.2 * smoothstep(0.9, 0.0, d)) * grid * smoothstep(1.0, 0.92, d);
	ROUGHNESS = 0.25;
}
