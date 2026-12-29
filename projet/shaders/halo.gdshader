shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Halo des phares et des feux, visible de loin la nuit. UV : coin du carré ; UV2.x : numéro du feu.
// UV2.y vaut 1 pour le faisceau d'un phare dans l'air (UV.y y va de la lampe au bout), 2 pour le reflet du feu sur le sol mouillé.

instance uniform vec4 lamps = vec4(0.0);     // avant gauche, avant droit, arrière gauche, arrière droit
uniform float air = 0.0;                     // brume, pluie ou poussière à éclairer (mood.gd)
uniform float mirror = 1.0;                  // force des reflets au sol
uniform float indoors = 0.0;                 // 1 : l'œil est sous un toit, le sol est sec autour de lui
global uniform float wetness;
#include "res://scripts/world/shelter.gdshaderinc"
varying vec3 tone;
varying float fall;
varying float beam;
varying vec3 out_;
varying vec3 seen;
varying vec2 spot;

// Reflet étiré d'une lampe sur le sol mouillé : une bande posée au sol, entre le pied de la lampe et l'œil.
// up : hauteur de la lampe ; k : coin de la bande (x en travers, y de la lampe vers l'œil). Rend le point, et la distance au vrai reflet dans off.
vec3 streak(vec3 lamp, float up, vec3 from, vec2 k, float wide, out float off) {
	vec3 foot = lamp - vec3(0.0, up, 0.0);
	vec2 to = from.xz - foot.xz;
	float far_ = max(length(to), 0.1);
	vec2 dir = to / far_;
	float glint = up / (up + max(from.y - foot.y, 0.4));      // là où un miroir la montrerait
	float t = k.y < 0.5 ? glint * 0.45 : mix(glint, 1.0, 0.72);
	off = (t - glint) / (k.y < 0.5 ? glint * 0.55 : (1.0 - glint) * 0.72);
	vec2 q = foot.xz + dir * far_ * t + vec2(-dir.y, dir.x) * (k.x * 2.0 - 1.0) * (wide + far_ * (1.0 - t) * 0.012);
	return vec3(q.x, foot.y + 0.035, q.y);
}

void vertex() {
	vec3 center = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	beam = UV2.y;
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
	fall = 0.0;
	spot = vec2(0.0);
	if (beam > 1.5) {
		vec3 lamp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 at = streak(lamp, 0.66, CAMERA_POSITION_WORLD, UV, 0.15, fall);
		spot = at.xz;
		float gain = mirror * power * smoothstep(0.25, 0.9, wetness) * smoothstep(140.0, 70.0, d) * smoothstep(0.0, 0.35, facing);
		// lampe plus haute que l'œil (côte), voiture en l'air ou sur le toit : pas de sol où se refléter
		gain *= smoothstep(0.1, 0.4, CAMERA_POSITION_WORLD.y - lamp.y + 0.66) * smoothstep(0.7, 0.9, normalize(MODEL_MATRIX[1].xyz).y);
		gain *= smoothstep(0.7, 0.25, (CAMERA_POSITION_WORLD.y - at.y) / max(distance(CAMERA_POSITION_WORLD.xz, lamp.xz), 0.1));      // vu d'en haut, un reflet ne s'étire pas
		POSITION = gain > 0.001 ? PROJECTION_MATRIX * (VIEW_MATRIX * vec4(at, 1.0)) : vec4(0.0, 0.0, 2.0, 1.0);
		tone = (front ? vec3(1.0, 0.92, 0.78) * 0.42 : vec3(1.0, 0.05, 0.02) * 0.36) * gain;
	} else if (beam > 0.5) {
		seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		out_ = n;
		float gain = air * lamps[i] * smoothstep(110.0, 60.0, d);
		POSITION = gain > 0.001 ? PROJECTION_MATRIX * vec4(seen, 1.0) : vec4(0.0, 0.0, 2.0, 1.0);
		tone = vec3(1.0, 0.91, 0.75) * gain * 0.34;
	} else {
		tone = (front ? vec3(1.0, 0.93, 0.80) * 1.5 * pow(facing, 5.0) + vec3(0.05) * facing : vec3(1.0, 0.05, 0.02) * 0.55 * pow(facing, 1.5)) * power;
	}
}

void fragment() {
	if (beam > 1.5) {
		float x = UV.x * 2.0 - 1.0;
		ALBEDO = tone * exp(-x * x * 5.0) * exp(-fall * fall * 3.2);
		// le grain du bitume casse le trait
		float wave = 0.5 + 0.25 * sin(spot.x * 23.0 + spot.y * 11.0) + 0.25 * sin(spot.y * 31.0 - spot.x * 17.0);
		ALBEDO *= mix(0.45, 1.0, wave) * (1.0 - sheltered(spot)) * mix(1.0, smoothstep(5.0, 9.0, distance(spot, CAMERA_POSITION_WORLD.xz)), indoors);
	} else if (beam > 0.5) {
		float face = abs(dot(normalize(out_), normalize(seen)));
		ALBEDO = tone * pow(face, 2.4) * pow(clamp(1.0 - UV.y, 0.0, 1.0), 2.4) * smoothstep(0.0, 0.02, UV.y) * smoothstep(0.4, 3.0, -seen.z);
	} else {
		float r = length(UV * 2.0 - 1.0);
		float g = pow(max(1.0 - r, 0.0), 3.0) * 0.45 + exp(-r * r * 60.0) * 1.6;
		ALBEDO = tone * g;
	}
}
