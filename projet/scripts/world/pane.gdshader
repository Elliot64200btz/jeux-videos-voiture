shader_type spatial;
render_mode diffuse_burley;
// Fenêtre : châssis peint et petits-bois, rideaux, et derrière la vitre une vraie pièce vue en perspective.
// La pièce est une image de 3,6 x 2,6 m prise à 3,6 m de la façade (outils/pieces_maisons.py) : on cherche où le
// regard touche ses murs, puis on relit l'image à cet endroit.

uniform sampler2D rooms : source_color, filter_linear_mipmap, repeat_disable;   // 8 pièces de jour, puis les mêmes le soir
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float lit = 0.0;                    // part des fenêtres allumées
uniform float flat_from = 48.0;             // au-delà, les murs n'ont plus de trous : la vitre vient affleurer
global uniform vec3 far_light;
const vec3 ROOM = vec3(1.8, 1.3, 3.6);
varying vec3 at;
varying vec3 out_dir;
varying vec3 side;
varying flat vec4 info;                     // pièce, rideaux, bois, heure de la lampe

void vertex() {
	if (distance((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD) > flat_from) {
		VERTEX += NORMAL * 0.185;
	}
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_dir = normalize(mat3(MODEL_MATRIX) * NORMAL);
	side = normalize(cross(vec3(0.0, 1.0, 0.0), out_dir));
	info = COLOR;
}

float hash1(float x) {
	return fract(sin(x * 127.1) * 43758.5453);
}

vec3 room_color(vec3 hit, float evening, float lod) {
	float pick = floor(info.r * 7.999);
	hit.x *= fract(info.r * 53.0) < 0.5 ? 1.0 : -1.0;
	vec2 uv = 0.5 + 0.5 * vec2(hit.x / ROOM.x, -hit.y / ROOM.y) * ROOM.z / (ROOM.z + hit.z);
	uv = clamp(uv, 0.012, 0.988);
	vec2 cell = vec2(mod(pick, 4.0), floor(pick / 4.0) + evening * 2.0);
	return textureLod(rooms, (cell + uv) * 0.25, lod).rgb;
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * UV2;                 // mètres depuis le centre
	vec2 h = UV2 * 0.5;
	vec2 foot = fwidth(p);
	float px = max(max(foot.x, foot.y), 0.0004);
	float seed = floor(info.a * 255.0) + floor(info.r * 255.0) * 0.37;
	// châssis : dormant, deux vantaux, petits-bois
	bool two = h.x > 0.32;
	vec2 leaf = two ? vec2(abs(p.x) - h.x * 0.5, p.y) : p;
	vec2 leaf_half = two ? vec2(h.x * 0.5, h.y) : h;
	vec2 inner = leaf_half - vec2(two ? 0.052 : 0.075, 0.075);
	vec2 edge = inner - abs(leaf);
	float glass = clamp(min(edge.x, edge.y) / px + 0.5, 0.0, 1.0);
	float bars = info.b > 0.9 || hash1(seed + 2.0) < 0.62 ? 1.0 : 0.0;
	float rows = h.y > 0.62 ? 3.0 : 2.0;
	float step_y = inner.y * 2.0 / rows;
	float from_bar = abs(mod(leaf.y + inner.y + step_y * 0.5, step_y) - step_y * 0.5);
	float inside_bar = bars * step(0.06, inner.y - abs(leaf.y));
	glass *= 1.0 - inside_bar * clamp((0.011 - from_bar) / px + 0.5, 0.0, 1.0);
	float joint = two ? clamp((0.0025 - abs(p.x)) / px + 0.5, 0.0, 1.0) * min(1.0, 0.005 / px) : 0.0;
	joint = max(joint, clamp((0.003 - abs(h.x - 0.030 - abs(p.x))) / px + 0.5, 0.0, 1.0) * min(1.0, 0.006 / px));
	vec3 paint = info.b < 0.2 ? vec3(0.70, 0.69, 0.65) : info.b < 0.5 ? vec3(0.46, 0.47, 0.45) : info.b < 0.8 ? vec3(0.20, 0.115, 0.060) : vec3(0.13, 0.20, 0.17);
	float worn = texture(noise, at.xy * 0.8 + at.z * 0.8).r;
	paint *= (0.82 + 0.3 * worn) * mix(1.0, 0.25, joint) * mix(0.70, 1.0, smoothstep(-h.y, -h.y + 0.12, p.y));
	vec2 lean = (smoothstep(vec2(0.018), vec2(0.0), abs(edge)) * -sign(leaf)) * step(-0.018, min(edge.x, edge.y)) * (1.0 - glass);
	if (two) {
		lean.x *= sign(p.x);
	}

	// regard qui entre dans la pièce
	vec3 v = normalize(at - CAMERA_POSITION_WORLD);
	vec3 ray = vec3(dot(v, side), v.y, max(0.06, -dot(v, out_dir)));
	vec3 from = vec3(p.x, p.y + 0.25, 0.0);
	vec3 reach = (sign(ray) * vec3(ROOM.xy, ROOM.z) - from) / (ray + vec3(1e-5));
	reach.z = ROOM.z / ray.z;
	vec3 hit = from + ray * min(reach.x, min(reach.y, reach.z));
	float lod = clamp(log2(px * 142.0), 0.0, 6.0);
	vec2 cloth = p + ray.xy / ray.z * 0.09;
	float ripple = sin(cloth.x * 78.0 + sin(cloth.y * 2.3 + seed) * 1.7) * 0.6 + sin(cloth.x * 173.0 + seed) * 0.4;
	ripple *= clamp(1.0 - px * 28.0, 0.0, 1.0);
	float folds = 0.5 + 0.5 * ripple;
	vec3 linen = vec3(0.72, 0.70, 0.65);
	float veil = 0.0;
	float choice = info.g;
	if (choice < 0.36) {
		float gather = h.x * (0.62 - 0.20 * smoothstep(-h.y, h.y * 0.2, cloth.y) + 0.12 * smoothstep(0.0, h.y, cloth.y));
		veil = clamp((abs(cloth.x) - gather) / (px * 1.5) + 0.5, 0.0, 1.0);
		float tone = hash1(seed + 5.0);
		linen = tone < 0.35 ? vec3(0.62, 0.55, 0.42) : tone < 0.55 ? vec3(0.42, 0.13, 0.09) : tone < 0.75 ? vec3(0.22, 0.30, 0.40) : vec3(0.66, 0.64, 0.58);
	} else if (choice < 0.66) {
		veil = 0.52 + 0.30 * folds;
	} else if (choice < 0.82) {
		veil = clamp((-0.04 + 0.014 * abs(sin(cloth.x * 46.0)) - cloth.y) / px + 0.5, 0.0, 1.0) * (0.66 + 0.22 * folds);
	}
	float on = clamp((lit - info.a) * 18.0, 0.0, 1.0);
	float gloom = mix(0.45, 1.0, smoothstep(-h.y, h.y * 0.6, -p.y));
	vec3 daylight = far_light * gloom;
	vec3 inside = room_color(hit, 0.0, lod) * daylight * 0.17;
	vec3 fabric = linen * mix(0.45, 1.0, folds) * daylight * 0.24;
	if (on > 0.0) {
		vec3 evening = room_color(hit, 1.0, lod);
		vec3 lamp = mix(vec3(1.0, 0.86, 0.66), vec3(1.0, 0.97, 0.92), hash1(seed + 11.0));
		inside += evening * lamp * on * 1.25;
		fabric += linen * mix(0.55, 1.0, folds) * vec3(1.0, 0.66, 0.36) * on * 0.62;
	}
	vec3 behind = mix(inside, fabric, veil);

	// verre ancien : chaque carreau penche un peu, le reflet se brise d'un carreau à l'autre
	vec2 tile = vec2(two ? sign(p.x) : 0.0, floor((leaf.y + inner.y) / step_y) * bars);
	vec2 tip = vec2(hash1(seed + tile.x * 3.1 + tile.y * 7.7), hash1(seed + tile.x * 5.3 + tile.y * 11.9)) - 0.5;
	vec2 wave = vec2(texture(noise, p * 0.55 + seed).r, texture(noise, p * 0.55 + seed + 0.4).r) - 0.5;
	vec2 bend = mix(lean * 0.8, tip * 0.030 + wave * 0.030, glass);
	NORMAL = normalize((VIEW_MATRIX * vec4(out_dir + side * bend.x + vec3(0.0, bend.y, 0.0), 0.0)).xyz);
	ALBEDO = mix(paint, vec3(0.012), glass);
	EMISSION = behind * glass;
	ROUGHNESS = mix(0.50, 0.035, glass);
	SPECULAR = mix(0.45, 0.74, glass);
	AO = mix(0.62, 1.0, smoothstep(0.0, 0.22, h.y - p.y));
}
