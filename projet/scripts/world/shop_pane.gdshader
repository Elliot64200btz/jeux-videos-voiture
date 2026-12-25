shader_type spatial;
render_mode diffuse_burley;
// Vitrine : l'étalage juste derrière la vitre, puis la salle en perspective (images de outils/vitrines.py),
// et par-dessus le reflet de la rue.

uniform sampler2D rooms : source_color, filter_linear_mipmap, repeat_disable;    // café et boulangerie, de jour puis le soir
uniform sampler2D stalls : source_color, filter_linear_mipmap, repeat_disable;   // quatre étalages détourés
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float kind = 0.0;                   // 0 café, 1 boulangerie
uniform vec3 paint : source_color = vec3(0.3, 0.06, 0.05);
uniform float lit = 0.0;
global uniform vec3 far_light;
const vec3 ROOM = vec3(4.7, 1.4, 4.2);
const float EYE = 5.0;
varying vec3 at;
varying vec3 out_dir;
varying vec3 side;
varying flat vec4 info;                     // étalage, écart au milieu de la boutique, hauteur du bas de la vitre

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_dir = normalize(mat3(MODEL_MATRIX) * NORMAL);
	side = normalize(cross(vec3(0.0, 1.0, 0.0), out_dir));
	info = COLOR;
}

vec3 hall(vec3 hit, float evening, float lod) {
	vec2 uv = 0.5 + 0.5 * vec2(hit.x / ROOM.x, -hit.y / ROOM.y) * EYE / (EYE + hit.z);
	uv = clamp(uv, vec2(0.004), vec2(0.996, 0.985));
	return textureLod(rooms, vec2(uv.x, (uv.y + kind * 2.0 + evening) * 0.25), lod).rgb;
}

void fragment() {
	vec2 h = UV2 * 0.5;
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * UV2;
	vec2 foot = fwidth(p);
	float px = max(max(foot.x, foot.y), 0.0004);
	// châssis de bois : cadre, meneau, imposte à petits carreaux
	vec2 edge = h - 0.045 - abs(p);
	float glass = clamp(min(edge.x, edge.y) / px + 0.5, 0.0, 1.0);
	float transom = h.y - 0.42;
	float bar = min(abs(p.x) - 0.018, abs(p.y - transom) - 0.022);
	if (p.y > transom) {
		bar = min(bar, abs(mod(p.x + 0.17, 0.34) - 0.17) - 0.009);
	}
	glass *= clamp(bar / px + 0.5, 0.0, 1.0);

	vec3 v = normalize(at - CAMERA_POSITION_WORLD);
	vec3 ray = vec3(dot(v, side), v.y, max(0.06, -dot(v, out_dir)));
	vec3 from = vec3((info.g - 0.5) * 20.0 + p.x, info.b * 2.0 + h.y + p.y - ROOM.y, 0.0);
	vec3 reach = (sign(ray) * ROOM - from) / (ray + vec3(1e-5));
	reach.z = ROOM.z / ray.z;
	vec3 hit = from + ray * min(reach.x, min(reach.y, reach.z));
	float lod = clamp(log2(px * 218.0), 0.0, 6.0);
	vec3 daylight = far_light;
	vec3 inside = hall(hit, 0.0, lod) * daylight * 0.20 + hall(hit, 1.0, lod) * mix(0.10, 1.35, lit);
	// étalage, 35 cm derrière la vitre
	vec2 q = p + ray.xy / ray.z * 0.35;
	vec2 uv = vec2(q.x / 2.8 + 0.5, 1.0 - (q.y + h.y + 0.05) / 1.4);
	if (uv.x > 0.003 && uv.x < 0.997 && uv.y > 0.006 && uv.y < 0.994) {
		vec2 cell = vec2(info.r > 0.5 ? 1.0 : 0.0, 1.0 - kind);
		vec4 goods = textureLod(stalls, (cell + uv) * 0.5, clamp(log2(px * 366.0), 0.0, 6.0));
		vec3 light = daylight * 0.55 + vec3(1.0, 0.80, 0.55) * mix(0.10, 1.05, lit);
		inside = mix(inside, goods.rgb * light, goods.a);
	}
	vec2 wave = vec2(texture(noise, p * 0.21 + info.g).r, texture(noise, p * 0.21 + info.g + 0.4).r) - 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(out_dir + (side * wave.x + vec3(0.0, wave.y, 0.0)) * 0.016 * glass, 0.0)).xyz);
	ALBEDO = mix(paint * (0.8 + 0.3 * texture(noise, at.xy + at.z).r), vec3(0.012), glass);
	EMISSION = inside * glass;
	ROUGHNESS = mix(0.42, 0.03, glass);
	SPECULAR = mix(0.5, 0.70, glass);
	AO = mix(0.55, 1.0, smoothstep(0.0, 0.35, h.y - p.y));
}
