shader_type spatial;
render_mode diffuse_burley;
// Sols, tôles et murs unis : photo, relief, rugosité et creux mesurés (outils/matieres_pbr.py), posés selon l'orientation de chaque face.
// Deux lectures là où la matière standard en faisait six ; quatre seulement sur les arrondis, où deux orientations se mêlent.

uniform sampler2D diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pbr : filter_linear_mipmap_anisotropic, repeat_enable;      // relief x, relief y, rugosité, creux
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float scale = 0.3;
uniform float rough = 1.0;             // multiplie la rugosité mesurée
uniform float metal = 0.0;             // part de métal nu
uniform float depth = 1.0;             // force du relief et des creux
uniform float soak = 1.0;              // 0 : la pluie n'y change rien
global uniform float wetness;
const vec4 SHELTER = vec4(-96.2, 25.6, -63.8, 46.2);      // l'atelier de Marcel, au sec : x mini, z mini, x maxi, z maxi

varying vec3 at;
varying vec3 way;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	way = mat3(MODEL_MATRIX) * NORMAL;
}

// Une face regarde surtout vers un axe : la photo se pose dans les deux autres.
void lay(int axis, vec3 dx, vec3 dy, out vec3 col, out vec4 fine) {
	vec2 q = axis == 0 ? at.zy : (axis == 1 ? at.xz : at.xy);
	vec2 gx = axis == 0 ? dx.zy : (axis == 1 ? dx.xz : dx.xy);
	vec2 gy = axis == 0 ? dy.zy : (axis == 1 ? dy.xz : dy.xy);
	q = axis == 1 ? q : vec2(q.x, -q.y);
	gx = axis == 1 ? gx : vec2(gx.x, -gx.y);
	gy = axis == 1 ? gy : vec2(gy.x, -gy.y);
	col = textureGrad(diff, q * scale, gx * scale, gy * scale).rgb;
	fine = textureGrad(pbr, q * scale, gx * scale, gy * scale);
}

vec3 bump(int axis, vec2 slope) {
	return axis == 0 ? vec3(0.0, slope.y, slope.x) : (axis == 1 ? vec3(slope.x, 0.0, -slope.y) : vec3(slope.x, slope.y, 0.0));
}

void fragment() {
	vec3 n = normalize(way);
	vec3 w = abs(n);
	int first = w.y >= w.x && w.y >= w.z ? 1 : (w.x > w.z ? 0 : 2);
	int second = first == 1 ? (w.x > w.z ? 0 : 2) : (first == 0 ? (w.y > w.z ? 1 : 2) : (w.y > w.x ? 1 : 0));
	vec3 dx = dFdx(at);
	vec3 dy = dFdy(at);
	vec3 col;
	vec4 fine;
	lay(first, dx, dy, col, fine);
	vec3 lean = bump(first, fine.rg * 2.0 - 1.0);
	float share = 0.5 * smoothstep(0.16, 0.0, w[first] - w[second]);
	if (share > 0.01) {
		vec3 col2;
		vec4 fine2;
		lay(second, dx, dy, col2, fine2);
		col = mix(col, col2, share);
		lean = mix(lean, bump(second, fine2.rg * 2.0 - 1.0), share);
		fine = mix(fine, fine2, share);
	}
	col *= tint * mix(1.0, 0.72 + 0.40 * fine.a, depth);
	float r = clamp(fine.b * rough, 0.04, 1.0);
	float bare = metal * smoothstep(0.95, 0.55, r);
	float pool = 0.0;
	vec2 in_ = step(SHELTER.xy, at.xz) * step(at.xz, SHELTER.zw);
	float rain = wetness * soak * (1.0 - in_.x * in_.y);
	if (rain > 0.01) {
		// l'eau fonce la matière, comble les joints, puis fait des flaques dans les creux du sol
		float level = smoothstep(0.55, 1.0, n.y);
		float low = texture(noise, at.xz * 0.05).r * 0.65 + texture(noise, at.xz * 0.27 + 0.4).r * 0.35;
		pool = level * smoothstep(0.35, 1.0, rain) * smoothstep(0.05, -0.12, fine.a * 0.42 - (low - 0.26));
		col *= mix(1.0, mix(0.80, 0.56, level), rain);
		col *= mix(1.0, 0.55, pool);
		r = mix(r, mix(r * 0.75, r * 0.36, level), rain);
		r = mix(r, 0.03, pool);
	}
	n = normalize(n + lean * depth * 0.9 * (1.0 - pool));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = r;
	METALLIC = bare * (1.0 - pool);
	SPECULAR = mix(0.4, 0.6, rain);
}
