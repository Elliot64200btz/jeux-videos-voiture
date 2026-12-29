shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Lampadaires allumés : le cône de lumière dans l'air, et le halo autour de l'ampoule. Un seul maillage pour toutes les lampes.

uniform float power = 0.0;
uniform float air = 0.1;                       // brume, pluie, poussière
uniform vec3 tone : source_color = vec3(1.0, 0.80, 0.52);

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float mirror = 1.0;                    // force des reflets au sol
uniform float indoors = 0.0;                   // 1 : l'œil est sous un toit, le sol est sec autour de lui
global uniform float wetness;
#include "res://scripts/world/shelter.gdshaderinc"

varying float gain;
varying float ring;            // 0 : cône ; 1 : halo ; 2 : reflet au sol
varying float fall;
varying vec2 spot;
varying vec3 local;           // dans le cône d'un mètre de haut
varying vec3 eye;
varying float ahead;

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
	ring = UV2.y;
	vec3 center = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float d = max(length(center), 0.1);
	fall = 0.0;
	if (ring > 1.5) {
		vec3 at = streak(MODEL_MATRIX[3].xyz, length(MODEL_MATRIX[1]), CAMERA_POSITION_WORLD, UV, 0.28, fall);
		spot = at.xz;
		gain = power * mirror * smoothstep(0.25, 0.9, wetness) * smoothstep(260.0, 120.0, d) * smoothstep(16.0, 40.0, d);      // les plus proches ont leur vrai reflet
		gain *= smoothstep(0.1, 0.4, CAMERA_POSITION_WORLD.y - at.y);      // au pied plus haut que l'œil, le reflet monterait dans le ciel
		gain *= smoothstep(0.7, 0.25, (CAMERA_POSITION_WORLD.y - at.y) / max(distance(CAMERA_POSITION_WORLD.xz, MODEL_MATRIX[3].xz), 0.1));      // vu d'en haut, un reflet ne s'étire pas
		POSITION = gain > 0.001 ? PROJECTION_MATRIX * (VIEW_MATRIX * vec4(at, 1.0)) : vec4(0.0, 0.0, 2.0, 1.0);
	} else if (ring > 0.5) {
		float size = mix(0.30, 1.9, clamp(d / 220.0, 0.0, 1.0)) * (1.0 + 1.6 * air);
		vec3 v = center + (-center / d) * 0.35;
		v.xy += (UV * 2.0 - 1.0) * size;
		POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
		gain = power * mix(0.5, 1.0, clamp(d / 120.0, 0.0, 1.0)) * smoothstep(900.0, 500.0, d);
	} else {
		vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		gain = power * air * smoothstep(130.0, 80.0, d);
		POSITION = gain > 0.001 ? PROJECTION_MATRIX * vec4(v, 1.0) : vec4(0.0, 0.0, 2.0, 1.0);
		local = VERTEX;
		vec3 size = vec3(length(MODEL_MATRIX[0]), length(MODEL_MATRIX[1]), length(MODEL_MATRIX[2]));
		eye = (transpose(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz)) / (size * size);
		ahead = -v.z;
	}
}

void fragment() {
	float g;
	if (ring > 1.5) {
		float x = UV.x * 2.0 - 1.0;
		float wave = texture(noise, spot * 0.9).r;
		g = exp(-x * x * 5.0) * exp(-fall * fall * 3.2) * mix(0.35, 1.0, smoothstep(0.2, 0.8, wave)) * 0.6;
		g *= (1.0 - sheltered(spot)) * mix(1.0, smoothstep(5.0, 9.0, distance(spot, CAMERA_POSITION_WORLD.xz)), indoors);
	} else if (ring > 0.5) {
		float r = length(UV * 2.0 - 1.0);
		g = pow(max(1.0 - r, 0.0), 3.0) * 0.55 + exp(-r * r * 40.0) * 1.2;
	} else {
		// les bords fondent, calculés sur un vrai cône : on ne doit jamais deviner ses facettes
		vec2 out_ = local.xz / max(length(local.xz), 0.001);
		float face = abs(dot(normalize(vec3(out_.x, 1.0, out_.y)), normalize(local - eye)));
		g = pow(face, 2.3) * pow(clamp(1.0 - UV.y, 0.0, 1.0), 2.0) * smoothstep(0.0, 0.05, UV.y) * smoothstep(0.6, 3.5, ahead) * 0.55;
	}
	ALBEDO = tone * g * gain;
}
